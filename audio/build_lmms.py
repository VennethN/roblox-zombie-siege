#!/usr/bin/env python3
"""Build every game sound with LMMS.

    python3 audio/build_lmms.py              # write the projects, render, pack, check (a few minutes)
    python3 audio/build_lmms.py --projects   # only (re)write audio/lmms/projects/*.mmp

1. The Python descriptions in audio/lmms/ (music.py, ambience.py, weapons.py, world.py, fantasy.py) write one LMMS
   project per cue family to audio/lmms/projects/ (plain .mmp XML: open them in LMMS to listen or tweak).
2. LMMS renders each project headless (audio/lmms/render.py; renders are cached by project content in
   audio/.cache/, so an unchanged project is not rendered again).
3. Each cue is cut from its render: one-shots are trimmed to their attack and to the end of their tail,
   faded and normalised to their peak level; loops keep the last of the passes rendered and cross-fade
   their end into what precedes it, so the join is seamless, then are normalised to their loudness.
4. The cues are packed into the sprite files of docs/AUDIO.md (loops padded with 0.3 s of their own end
   and start), encoded to OGG Vorbis with ffmpeg, decoded again and checked. The build writes
   assets/audio/regions.json, src/shared/Generated/AudioRegions.luau (tools/gen_audio_regions.py),
   audio/quality_report.json and assets/previews/audio_*.png.

LMMS renders are bit-identical from run to run (see render.py), so a rebuild produces the same files.
Needs LMMS 1.2, numpy, scipy, soundfile, pyloudnorm, matplotlib and ffmpeg with libvorbis.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import math
import shutil
import subprocess
import sys
import tempfile
import time
from concurrent.futures import ThreadPoolExecutor
from dataclasses import dataclass
from pathlib import Path

import numpy as np
import pyloudnorm
import soundfile as sf
from scipy import signal
from scipy.ndimage import maximum_filter1d

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent
sys.path.insert(0, str(HERE))

from lmms import ambience, fantasy, music, weapons, world  # noqa: E402
from lmms.mmp import Project  # noqa: E402
from lmms.render import CACHE, SR, lmms_version, read, render  # noqa: E402
from lmms.sheet import Cue  # noqa: E402

PROJECTS_DIR = HERE / "lmms" / "projects"
OUT_DIR = ROOT / "assets" / "audio"
PREVIEW_DIR = ROOT / "assets" / "previews"
REPORT_PATH = HERE / "quality_report.json"
GEN_REGIONS = ROOT / "tools" / "gen_audio_regions.py"

LOOP_ROLL = 0.3  # seconds of a loop's own end/start copied around it in the file
FILES = {
    # name: (channels, gap between cues in seconds, Vorbis quality, what it holds)
    "Music": (2, 0.5, 5, "music loops (lobby, calm, supply, stalker) and stingers"),
    "Music_Combat": (2, 0.5, 5, "the five 32-bar combat, boss and evacuation loops"),
    "Ambience": (2, 0.5, 4, "ambience loops"),
    "SFX_Weapons": (1, 0.3, 6, "gunshots, gun mechanics, melee, impacts, explosions"),
    "SFX_World": (1, 0.3, 6, "body, infected, story, UI and world sounds"),
}
MAX_SECONDS = 6.5 * 60
MAX_BYTES = 19 * 1024 * 1024
OLD_FILES = ["Ambience_Night.ogg", "SFX.ogg"]  # replaced by Ambience.ogg and the two SFX files


def db(x: float) -> float:
    return 10 ** (x / 20)


def to_db(x: float) -> float:
    return 20 * math.log10(max(x, 1e-12))


def seconds(samples: int) -> float:
    return round(samples / SR, 6)


# --------------------------------------------------------------------------------------------------
# Projects


@dataclass
class Job:
    name: str
    project: Project
    cues: list[Cue]
    cycles: int  # loops render several passes

    def render_xml(self) -> str:
        if self.cycles > 1:
            return self.project.xml(repeat=self.cycles, period=self.project.length_ticks)
        return self.project.xml()


def collect() -> list[Job]:
    jobs: list[Job] = []
    for module in (music, ambience, weapons, world, fantasy):
        for project, cues in module.build():
            cycles = max([c.cycles for c in cues if c.loop] + [1])
            jobs.append(Job(project.name, project, cues, cycles))
    names = [c.name for j in jobs for c in j.cues]
    dupes = {n for n in names if names.count(n) > 1}
    if dupes:
        raise SystemExit(f"duplicate cue names: {sorted(dupes)}")
    return jobs


def contract_check(jobs: list[Job]) -> list[str]:
    """Compares the cues with the tables in docs/AUDIO.md (names, variant counts, loops). Returns problems."""
    import re

    doc = ROOT / "docs" / "AUDIO.md"
    if not doc.exists():
        return ["docs/AUDIO.md not found"]
    have = {c.name: c for j in jobs for c in j.cues}
    problems = []
    for line in doc.read_text().splitlines():
        cells = [c.strip() for c in line.strip().strip("|").split("|")]
        if len(cells) < 2 or not cells[0].startswith("`"):
            continue
        names = re.findall(r"`([A-Za-z_]+)`", cells[0])
        second = cells[1]
        for name in names:
            if second == "loop":
                count, loop_ = 0, True
            elif re.fullmatch(r"\d+( each)?", second):
                count, loop_ = int(second.split()[0]), False
            else:  # music and ambience tables: one cue each
                count, loop_ = 0, None
            wanted = [f"{name}{i + 1}" for i in range(count)] if count > 1 else [name]
            for w in wanted:
                if w not in have:
                    problems.append(f"missing cue {w}")
                elif loop_ is not None and have[w].loop != loop_:
                    problems.append(f"{w} should {'' if loop_ else 'not '}loop")
    return problems


def write_projects(jobs: list[Job]) -> None:
    PROJECTS_DIR.mkdir(parents=True, exist_ok=True)
    keep = set()
    for job in jobs:
        path = PROJECTS_DIR / f"{job.name}.mmp"
        text = job.project.xml()
        keep.add(path.name)
        if not path.exists() or path.read_text() != text:
            path.write_text(text)
    for stale in PROJECTS_DIR.glob("*.mmp"):
        if stale.name not in keep:
            stale.unlink()


def render_jobs(jobs: list[Job], workers: int, prune: bool = True) -> dict[str, np.ndarray]:
    renders_dir = CACHE / "renders"
    renders_dir.mkdir(parents=True, exist_ok=True)
    version = lmms_version()

    def one(job: Job) -> tuple[str, Path]:
        xml = job.render_xml()
        digest = hashlib.sha1((version + xml).encode()).hexdigest()[:16]
        wav = renders_dir / f"{job.name}-{digest}.wav"
        if not wav.exists():
            with tempfile.TemporaryDirectory() as tmp:
                project = Path(tmp) / f"{job.name}.mmp"
                project.write_text(xml)
                part = Path(tmp) / "out.wav"
                started = time.time()
                render(project, part)
                shutil.move(str(part), wav)
                print(f"  rendered {job.name} in {time.time() - started:.1f} s", flush=True)
        return job.name, wav

    with ThreadPoolExecutor(workers) as pool:
        results = dict(pool.map(one, jobs))
    if prune:  # drop renders of projects that no longer exist or have changed
        live = {p.name for p in results.values()}
        for old in renders_dir.glob("*.wav"):
            if old.name not in live:
                old.unlink()
    return {name: read(path) for name, path in results.items()}


# --------------------------------------------------------------------------------------------------
# Cutting and shaping


def highpass(x: np.ndarray, hz: float = 22.0) -> np.ndarray:
    sos = signal.butter(2, hz, "high", fs=SR, output="sos")
    return signal.sosfilt(sos, x, axis=-1)


def circular_highpass(x: np.ndarray, hz: float = 22.0) -> np.ndarray:
    """High-pass by FFT over the whole loop, so the loop stays exactly periodic."""
    spectrum = np.fft.rfft(x, axis=-1)
    f = np.fft.rfftfreq(x.shape[-1], 1 / SR)
    gain = 1 / np.sqrt(1 + (hz / np.maximum(f, 1e-3)) ** 8)
    gain[0] = 0
    return np.fft.irfft(spectrum * gain, x.shape[-1], axis=-1)


def raised(n: int) -> np.ndarray:
    return 0.5 - 0.5 * np.cos(np.pi * np.arange(n) / max(n, 1))


def limiter(x: np.ndarray, ceiling_db: float, periodic: bool = False, window: float = 0.012) -> np.ndarray:
    """Look-ahead peak limiter. The gain each sample needs is min-filtered over a window and then
    averaged over the same window: the result never exceeds what any sample needs (no overshoot) and
    moves in smooth ramps. Wraps around for loops."""
    from scipy.ndimage import minimum_filter1d, uniform_filter1d

    ceiling = db(ceiling_db)
    level = np.max(np.abs(x), axis=0) if x.ndim == 2 else np.abs(x)
    if level.max() <= ceiling:
        return x
    w = int(SR * window) | 1
    need = np.minimum(1.0, ceiling / np.maximum(level, 1e-12))
    mode = "wrap" if periodic else "nearest"
    gain = uniform_filter1d(minimum_filter1d(need, w, mode=mode), w, mode=mode)
    return x * np.minimum(gain, need)


def oneshot(audio: np.ndarray, cue: Cue, mono: bool) -> np.ndarray:
    start = int(round(cue.start * SR))
    length = int(round(cue.length * SR))
    seg = audio[:, start : start + length]
    seg = seg.mean(axis=0, keepdims=True) if mono else seg
    seg = highpass(seg)
    level = np.max(np.abs(seg), axis=0)
    peak = level.max()
    if peak <= 0:
        raise SystemExit(f"{cue.name} is silent")
    if cue.trim:
        onset = int(np.flatnonzero(level > peak * db(-45))[0])
        onset = max(0, onset - int(SR * 0.0005))
        envelope = maximum_filter1d(level, int(SR * 0.01))
        loud = np.flatnonzero(envelope > max(peak * db(-58), db(-90)))
        end = min(seg.shape[1], int(loud[-1]) + int(SR * 0.02))
        seg = seg[:, onset:end]
    n = seg.shape[1]
    fade_in = min(int(SR * 0.0005), n // 4)
    seg[:, :fade_in] *= raised(fade_in)
    fade_out = min(int(SR * 0.06), n // 4)
    seg[:, n - fade_out :] *= raised(fade_out)[::-1]
    if cue.lufs is not None:  # stingers: the loudness target, with the same peak limiter as the loops
        meter = pyloudnorm.Meter(SR)
        for _ in range(6):
            seg = seg * db(cue.lufs - meter.integrated_loudness(seg.T))
            seg = limiter(seg, -1.5)
        return seg
    return seg * (db(cue.peak_db if cue.peak_db is not None else -1.5) / np.max(np.abs(seg)))


def best_length(audio: np.ndarray, start: int, length: int, search: float = 0.02, window: float = 0.03) -> int:
    """For loops that are not music: the length within +-`search` seconds of the nominal one whose
    last `window` seconds best match (by correlation) the audio just before the loop start, so tones
    whose period does not divide the loop still join in phase."""
    mono = audio.mean(axis=0)
    w, d = int(window * SR), int(search * SR)
    ref = mono[start - w : start]
    ends = mono[start + length - d - w : start + length + d]
    # correlation of ref with every window of `ends` (via FFT), normalised by each window's energy
    corr = signal.correlate(ends, ref, mode="valid", method="fft")
    energy = np.sqrt(np.convolve(ends**2, np.ones(w), mode="valid")) * (np.linalg.norm(ref) + 1e-12)
    score = corr / (energy + 1e-12)
    return length - d + int(np.argmax(score))


def loop(audio: np.ndarray, cue: Cue, mono: bool) -> np.ndarray:
    length = int(round(cue.length * SR))
    start = int(round((cue.start + cue.length * (cue.cycles - 1)) * SR))
    if not cue.bpm:  # musical loops keep their exact bar length; rhythmic ones move by 2 ms at most
        length = best_length(audio, start, length, search=0.002 if cue.period else 0.012)
    region = audio[:, start : start + length].copy()
    if region.shape[1] < length:
        raise SystemExit(f"{cue.name}: render too short for its loop")
    # Cross-fade the end of the loop into what precedes its start in the render (the end of the
    # previous pass), so the last sample flows into the first. The gains keep the power constant for
    # the measured correlation between the two (1 for identical audio, 0 for independent noise).
    xf = min(int(SR * (0.6 if cue.file == "Ambience" else 0.12)), length // 4, start)
    tail = region[:, length - xf :]
    before = audio[:, start - xf : start]
    rho = float(np.sum(tail * before) / (np.sqrt(np.sum(tail**2) * np.sum(before**2)) + 1e-12))
    rho = max(0.0, rho)
    w = raised(xf)
    a, b = 1 - w, w
    region[:, length - xf :] = (a * tail + b * before) / np.sqrt(a * a + b * b + 2 * rho * a * b)
    if mono:
        region = region.mean(axis=0, keepdims=True)
    region = circular_highpass(region)
    if cue.lufs is not None:
        meter = pyloudnorm.Meter(SR)
        for _ in range(6):  # the limiter takes a little loudness away; a few passes settle on the target
            loudness = meter.integrated_loudness(np.concatenate([region, region], axis=1).T)
            region = region * db(cue.lufs - loudness)
            region = limiter(region, -1.5, periodic=True)
    else:
        region = region * (db(cue.peak_db if cue.peak_db is not None else -6) / np.max(np.abs(region)))
    return region


# --------------------------------------------------------------------------------------------------
# Packing, encoding and checks


def with_rolls(x: np.ndarray, roll: float = LOOP_ROLL) -> np.ndarray:
    k = int(round(roll * SR))
    return np.concatenate([x[:, -k:], x, x[:, :k]], axis=1)


def pack(name: str, cues: list[Cue], sounds: dict[str, np.ndarray], gains: dict[str, float]) -> tuple[np.ndarray, dict]:
    channels, gap, _, _ = FILES[name]
    lead = int(SR * 0.1)
    parts = [np.zeros((channels, lead))]
    cursor = lead
    regions: dict[str, list[float]] = {}
    roll = int(round(LOOP_ROLL * SR))
    for cue in cues:
        x = sounds[cue.name] * gains.get(cue.name, 1.0)
        if x.shape[0] != channels:
            x = np.repeat(x, channels, axis=0) if x.shape[0] == 1 else x.mean(axis=0, keepdims=True)
        if cue.loop:
            parts.append(with_rolls(x))
            regions[cue.name] = [seconds(cursor + roll), seconds(cursor + roll + x.shape[1])]
            cursor += x.shape[1] + 2 * roll
        else:
            parts.append(x)
            regions[cue.name] = [seconds(cursor), seconds(cursor + x.shape[1])]
            cursor += x.shape[1]
        parts.append(np.zeros((channels, int(SR * gap))))
        cursor += int(SR * gap)
    return np.concatenate(parts, axis=1), regions


def encode(name: str, audio: np.ndarray, quality: int) -> Path:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    path = OUT_DIR / f"{name}.ogg"
    with tempfile.TemporaryDirectory() as tmp:
        wav = Path(tmp) / f"{name}.wav"
        sf.write(wav, audio.T.astype(np.float32), SR, subtype="FLOAT")
        subprocess.run(
            # bitexact + a fixed Ogg serial number so a rebuild produces byte-identical files.
            ["ffmpeg", "-y", "-loglevel", "error", "-i", str(wav), "-c:a", "libvorbis", "-q:a", str(quality),
             "-ar", str(SR), "-flags:a", "+bitexact", "-fflags", "+bitexact", "-serial_offset", "1",
             "-map_metadata", "-1", str(path)],
            check=True,
        )
    return path


def decode(path: Path) -> np.ndarray:
    data, rate = sf.read(path, always_2d=True, dtype="float64")
    assert rate == SR
    return data.T


np.seterr(divide="ignore")  # silent stretches in spectrograms


def seam_report(audio: np.ndarray, start: float, end: float, period: float | None) -> dict:
    """How cleanly a loop joins after encoding (same method as the old build): plays the region's end
    into its start and compares the energy above 6 kHz in the 4 ms across the join with the same point
    one musical period away (music) or with neighbouring windows (everything else). Clean if within 3x
    of the reference or below -55 dBFS. Also reports the sample step at the join."""
    mono = audio.mean(axis=0)
    a, b = int(round(start * SR)), int(round(end * SR))
    region = mono[a:b]
    hf = signal.sosfiltfilt(signal.butter(4, 6000, "high", fs=SR, output="sos"), np.concatenate([region, region]))
    window = int(SR * 0.004)
    seam_at = len(region)

    def energy(centre: int) -> float:
        return float(np.mean(hf[centre - window // 2 : centre + window // 2] ** 2))

    seam_energy = energy(seam_at)
    if period:
        step = int(round(period * SR))
        refs = [energy(seam_at + k * step) for k in range(1, max(2, int(len(region) / step)))
                if seam_at + k * step + window < len(hf)]
        if not refs:
            refs = [energy(seam_at + k * window) for k in (-8, -6, -4, -3, 3, 4, 6, 8)]
    else:
        refs = [energy(seam_at + k * window) for k in (-8, -6, -4, -3, 3, 4, 6, 8)]
    reference = float(np.median(refs)) + 1e-14
    ratio = seam_energy / reference
    seam_db = 10 * math.log10(seam_energy + 1e-14)
    # sample step across the join compared with typical steps inside the loop
    steps = np.abs(np.diff(region))
    join = abs(region[0] - region[-1])
    return {
        "seam_hf_dbfs": round(seam_db, 1),
        "reference": f"same phase every {period:.3f} s" if period else "neighbouring windows",
        "seam_vs_reference": round(ratio, 2),
        "seam_ok": bool(ratio < 3 or seam_db < -55),
        "sample_jump": round(float(join), 5),
        "typical_step_p99": round(float(np.percentile(steps, 99)), 5),
    }


def loudness_curve(x: np.ndarray, window: float = 0.4, hop: float = 0.1) -> tuple[np.ndarray, np.ndarray]:
    """Momentary loudness (K-weighted, LUFS) of `window`-second blocks every `hop` seconds: (times, levels)."""
    meter = pyloudnorm.Meter(SR)
    weighted = x.copy()
    for stage in meter._filters.values():  # the K-weighting filters pyloudnorm itself uses, per channel
        weighted = np.stack([stage.apply_filter(channel) for channel in weighted])
    power = np.sum(weighted**2, axis=0)
    w, h = int(SR * window), int(SR * hop)
    if len(power) < w:
        power = np.pad(power, (0, w - len(power)))
    csum = np.concatenate([[0.0], np.cumsum(power)])
    starts = np.arange(0, len(power) - w + 1, h)
    mean = (csum[starts + w] - csum[starts]) / w
    return (starts + w / 2) / SR, -0.691 + 10 * np.log10(np.maximum(mean, 1e-12))


def momentary_max(x: np.ndarray) -> float:
    """Loudest 400 ms window (momentary loudness, LUFS) of a region."""
    return round(float(np.max(loudness_curve(x)[1])), 1)


def attack_ms(x: np.ndarray) -> float:
    level = np.max(np.abs(x), axis=0)
    peak = level.max()
    onset = int(np.flatnonzero(level > peak * db(-30))[0])
    return round((int(np.argmax(level)) - onset) / SR * 1000, 2)


def band_shares(x: np.ndarray) -> dict:
    mono = x.mean(axis=0)
    # rectangular window over the zero-padded sound: a tapered window would hide the attack at t = 0
    seg = np.pad(mono[: int(SR * 0.5)], (int(SR * 0.05), int(SR * 0.05)))
    f, p = signal.periodogram(seg, SR, window="boxcar")
    total = p.sum() + 1e-20
    bands = [(0, 100), (100, 300), (300, 1000), (1000, 3000), (3000, 8000), (8000, 22050)]
    return {f"{lo}-{hi}": round(100 * float(p[(f >= lo) & (f < hi)].sum() / total), 1) for lo, hi in bands}


def check_file(name: str, path: Path, cues: list[Cue], regions: dict) -> dict:
    audio = decode(path)
    meter = pyloudnorm.Meter(SR)
    report = {
        "file": path.name,
        "holds": FILES[name][3],
        "size_kb": round(path.stat().st_size / 1024, 1),
        "seconds": round(audio.shape[1] / SR, 3),
        "channels": audio.shape[0],
        "peak_dbfs": round(to_db(float(np.max(np.abs(audio)))), 2),
        "clipped_samples": int(np.sum(np.abs(audio) >= 0.999)),
        "dc_offset": round(float(np.mean(audio)), 6),
        "cues": len(cues),
        "regions": {},
    }
    for cue in cues:
        start, end = regions[cue.name]
        seg = audio[:, int(round(start * SR)) : int(round(end * SR))]
        entry = {
            "seconds": round(end - start, 3),
            "peak_dbfs": round(to_db(float(np.max(np.abs(seg)))), 2),
            "dc_offset": round(float(np.mean(seg)), 6),
        }
        if seg.shape[1] > SR * 0.4:
            entry["lufs"] = round(meter.integrated_loudness(seg.T), 1)
        entry["momentary_max_lufs"] = momentary_max(seg)
        if cue.loop:
            if cue.bpm:
                beat = 60.0 / cue.bpm
                entry["bpm"] = cue.bpm
                entry["bars"] = round((end - start) / (4 * beat), 4)
                entry["expected_seconds"] = round((cue.bars or 0) * 4 * beat, 6)
            entry["loop"] = seam_report(audio, start, end, cue.period)
        else:
            entry["attack_ms"] = attack_ms(seg)
            if cue.file.startswith("SFX"):
                entry["bands_pct"] = band_shares(seg)
        report["regions"][cue.name] = entry
    return report


# --------------------------------------------------------------------------------------------------
# Previews


def _save(fig, path: Path, **kw) -> None:
    """Saves a figure as a palette PNG (a quarter of the size of a full-colour one, the same to the eye)."""
    from PIL import Image

    PREVIEW_DIR.mkdir(parents=True, exist_ok=True)
    fig.savefig(path, **kw)
    image = Image.open(path).convert("RGB").quantize(colors=128, method=Image.Quantize.MEDIANCUT, dither=Image.Dither.NONE)
    image.save(path, optimize=True)


def _style(ax):
    ax.set_facecolor("#111418")
    ax.tick_params(colors="#9aa4b2", labelsize=7)
    for spine in ax.spines.values():
        spine.set_color("#333a44")


def preview_file(name: str, path: Path, regions: dict) -> None:
    import matplotlib

    matplotlib.use("Agg")
    import matplotlib.pyplot as plt

    audio = decode(path)
    mono = audio.mean(axis=0)
    t = np.arange(len(mono)) / SR
    fig, (ax1, ax2) = plt.subplots(2, 1, figsize=(18, 7), sharex=True, gridspec_kw={"height_ratios": [1, 2]})
    fig.patch.set_facecolor("#111418")
    for ax in (ax1, ax2):
        _style(ax)
    bins = 5000
    per = max(1, len(mono) // bins)
    usable = per * (len(mono) // per)
    envelope = np.abs(mono[:usable]).reshape(-1, per).max(axis=1)
    centres = t[:usable].reshape(-1, per).mean(axis=1)
    ax1.fill_between(centres, -envelope, envelope, color="#4fd1c5", linewidth=0)
    ax1.set_ylim(-1, 1)
    ax1.set_title(f"{path.name}: {len(regions)} regions, {len(mono) / SR:.1f} s", color="white", fontsize=12, loc="left")
    ax2.specgram(mono, NFFT=2048, Fs=SR, noverlap=1024, cmap="magma", vmin=-120)
    ax2.set_ylim(0, 16000)
    ax2.set_ylabel("Hz", color="#9aa4b2")
    ax2.set_xlabel("seconds", color="#9aa4b2")
    for i, (cue, (start, end)) in enumerate(regions.items()):
        colour = "#ffb347" if i % 2 else "#7fdbff"
        ax1.axvspan(start, end, color=colour, alpha=0.12)
        ax1.text((start + end) / 2, 0.92 - 0.3 * (i % 3), cue, color=colour, fontsize=5.5, ha="center",
                 rotation=0 if len(regions) < 15 else 90, va="top")
    fig.tight_layout()
    _save(fig, PREVIEW_DIR / f"audio_{name.lower()}.png", dpi=100, facecolor=fig.get_facecolor())
    plt.close(fig)


def preview_cues(name: str, path: Path, regions: dict, columns: int = 6) -> None:
    """A contact sheet: each cue's waveform (top) and spectrogram (bottom), one cell per cue."""
    import matplotlib

    matplotlib.use("Agg")
    import matplotlib.pyplot as plt

    audio = decode(path)
    mono = audio.mean(axis=0)
    items = list(regions.items())
    rows = math.ceil(len(items) / columns)
    fig = plt.figure(figsize=(3.2 * columns, 2.3 * rows))
    fig.patch.set_facecolor("#111418")
    grid = fig.add_gridspec(rows * 2, columns, height_ratios=[1, 2] * rows, hspace=0.45, wspace=0.18)
    for i, (cue, (start, end)) in enumerate(items):
        r, c = divmod(i, columns)
        seg = mono[int(round(start * SR)) : int(round(end * SR))]
        ax1 = fig.add_subplot(grid[2 * r, c])
        ax2 = fig.add_subplot(grid[2 * r + 1, c])
        for ax in (ax1, ax2):
            _style(ax)
        tt = np.arange(len(seg)) / SR
        ax1.plot(tt, seg, color="#4fd1c5", linewidth=0.4)
        ax1.set_ylim(-1, 1)
        ax1.set_xlim(0, max(tt[-1], 1e-3))
        ax1.set_xticks([])
        ax1.set_title(f"{cue} ({len(seg) / SR:.2f} s)", color="white", fontsize=7, loc="left", pad=2)
        nfft = 512 if len(seg) < SR * 2 else 2048
        if len(seg) > nfft:
            ax2.specgram(seg, NFFT=nfft, Fs=SR, noverlap=nfft * 3 // 4, cmap="magma", vmin=-110)
        ax2.set_ylim(0, 14000)
        ax2.set_yticks([0, 2000, 5000, 10000])
        ax2.set_yticklabels(["0", "2k", "5k", "10k"])
    _save(fig, PREVIEW_DIR / f"audio_{name.lower()}_cues.png", dpi=80, facecolor=fig.get_facecolor(), bbox_inches="tight")
    plt.close(fig)


def preview_rows(name: str, path: Path, regions: dict, cues: list[Cue]) -> None:
    """Music and ambience: one wide row per cue with a log-frequency spectrogram, the short-term
    loudness (400 ms, LUFS-like) and, for music, a line every 4 bars."""
    import matplotlib

    matplotlib.use("Agg")
    import matplotlib.pyplot as plt

    audio = decode(path)
    by_name = {c.name: c for c in cues}
    items = list(regions.items())
    fig, axes = plt.subplots(len(items), 1, figsize=(18, 2.6 * len(items)), squeeze=False)
    fig.patch.set_facecolor("#111418")
    for ax, (cue_name, (start, end)) in zip(axes[:, 0], items):
        _style(ax)
        seg = audio[:, int(round(start * SR)) : int(round(end * SR))]
        mono = seg.mean(axis=0)
        f, t, spec = signal.spectrogram(mono, SR, nperseg=4096, noverlap=3072)
        keep = (f >= 30) & (f <= 12000)
        level = 10 * np.log10(spec[keep] + 1e-14)
        top = float(np.percentile(level, 99.5))
        ax.pcolormesh(t, f[keep], level, cmap="magma", vmin=top - 75, vmax=top, shading="auto")
        ax.set_yscale("log")
        ax.set_ylim(30, 12000)
        ax.set_yticks([50, 100, 200, 500, 1000, 2000, 5000, 10000])
        ax.set_yticklabels(["50", "100", "200", "500", "1k", "2k", "5k", "10k"])
        cue = by_name[cue_name]
        times, levels = loudness_curve(seg)
        twin = ax.twinx()
        twin.plot(times, np.maximum(levels, -60), color="#4fd1c5", linewidth=1.0)
        twin.set_ylim(-60, -5)
        twin.tick_params(colors="#4fd1c5", labelsize=7)
        title = f"{cue_name}: {end - start:.2f} s"
        if cue.bpm:
            bar = 4 * 60 / cue.bpm
            for k in range(0, int((end - start) / bar) + 1, 4):
                ax.axvline(k * bar, color="#7fdbff", alpha=0.35, linewidth=0.8)
                ax.text(k * bar + 0.1, 35, str(k + 1), color="#7fdbff", fontsize=7)
            title += f", {cue.bpm:g} BPM, {(end - start) / bar:.2f} bars"
        ax.set_title(title + " (cyan: short-term loudness, right axis)", color="white", fontsize=9, loc="left")
    fig.tight_layout()
    _save(fig, PREVIEW_DIR / f"audio_{name.lower()}_cues.png", dpi=72, facecolor=fig.get_facecolor())
    plt.close(fig)


# --------------------------------------------------------------------------------------------------


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--projects", action="store_true", help="only write the LMMS projects")
    parser.add_argument("--workers", type=int, default=4, help="LMMS renders in parallel")
    parser.add_argument("--only", nargs="*", help="limit to these output files (for quick iteration; skips regions.json)")
    args = parser.parse_args()

    for tool in ("ffmpeg",):
        if not shutil.which(tool):
            raise SystemExit(f"{tool} is required")
    started = time.time()
    jobs = collect()
    problems = contract_check(jobs)
    for problem in problems:
        print(f"contract: {problem}")
    write_projects(jobs)
    print(f"wrote {len(jobs)} LMMS projects to {PROJECTS_DIR.relative_to(ROOT)}")
    if args.projects:
        return 0

    if args.only:
        jobs = [j for j in jobs if any(c.file in args.only for c in j.cues)]
    print("rendering…", flush=True)
    renders = render_jobs(jobs, args.workers, prune=not args.only)

    print("cutting and normalising…", flush=True)
    sounds: dict[str, np.ndarray] = {}
    by_file: dict[str, list[Cue]] = {name: [] for name in FILES}
    for job in jobs:
        audio = renders[job.name]
        for cue in job.cues:
            mono = FILES[cue.file][0] == 1
            sounds[cue.name] = loop(audio, cue, mono) if cue.loop else oneshot(audio, cue, mono)
            by_file[cue.file].append(cue)

    files = [f for f in FILES if by_file[f]]
    regions_all: dict[str, dict] = {}
    report: dict[str, dict] = {"lmms": lmms_version(), "files": {}}
    for name in files:
        cues = by_file[name]
        gains: dict[str, float] = {}
        for attempt in range(4):
            audio, regions = pack(name, cues, sounds, gains)
            if audio.shape[1] / SR > MAX_SECONDS:
                raise SystemExit(f"{name}: {audio.shape[1] / SR:.1f} s is over the {MAX_SECONDS:.0f} s limit")
            path = encode(name, audio, FILES[name][2])
            decoded = decode(path)
            over = {}
            for cue in cues:
                start, end = regions[cue.name]
                seg = decoded[:, int(round(start * SR)) : int(round(end * SR))]
                peak = to_db(float(np.max(np.abs(seg))))
                if peak > -1.0:
                    over[cue.name] = peak
            if not over:
                break
            for cue_name, peak in over.items():  # the codec overshot: turn those cues down and encode again
                gains[cue_name] = gains.get(cue_name, 1.0) * db(-1.1 - peak)
        if path.stat().st_size > MAX_BYTES:
            raise SystemExit(f"{name}: {path.stat().st_size / 1e6:.1f} MB is over the size limit")
        regions_all[name] = regions
        report["files"][name] = check_file(name, path, cues, regions)
        preview_file(name, path, regions)
        if name.startswith("Music") or name == "Ambience":
            preview_rows(name, path, regions, cues)
        else:
            preview_cues(name, path, regions, columns=8)
        item = report["files"][name]
        print(f"{name}.ogg: {item['size_kb']} KB, {item['seconds']} s, {len(cues)} cues, peak {item['peak_dbfs']} dBFS, "
              f"clipped {item['clipped_samples']}, dc {item['dc_offset']}")

    if args.only:
        print("partial build: regions.json and the report were not written")
        return 0

    regions_json = {
        "SampleRate": SR,
        "Usage": "Play a region with Sound.PlaybackRegion = NumberRange(start, end) and PlaybackRegionsEnabled = true. "
        "For names listed in Loops also set Looped = true and LoopRegion to the same range; each loop has "
        f"{LOOP_ROLL} s of padding around it in the file, so start playback at the region start.",
        "Files": {
            name: {"File": f"{name}.ogg", "Regions": regions_all[name], "Loops": [c.name for c in by_file[name] if c.loop]}
            for name in files
        },
    }
    (OUT_DIR / "regions.json").write_text(json.dumps(regions_json, indent=2) + "\n")
    subprocess.run([sys.executable, str(GEN_REGIONS)], check=True)
    REPORT_PATH.write_text(json.dumps(report, indent=2) + "\n")
    for old in OLD_FILES:  # the new files exist now; the old sprite files they replace can go
        if (OUT_DIR / old).exists() and all((OUT_DIR / f"{n}.ogg").exists() for n in files):
            (OUT_DIR / old).unlink()
            print(f"removed the old {old}")
    for stale in PREVIEW_DIR.glob("audio_*.png"):
        if not any(stale.name in (f"audio_{n.lower()}.png", f"audio_{n.lower()}_cues.png") for n in files):
            stale.unlink()
    print(f"done in {time.time() - started:.0f} s")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
