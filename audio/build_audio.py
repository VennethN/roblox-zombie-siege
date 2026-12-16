#!/usr/bin/env python3
"""Synthesise every sound in Zombie Siege from scratch (no samples, so the audio is licence-clean).

    python3 audio/build_audio.py

Writes three files to assets/audio/, packed so the game needs only three audio uploads:

* Ambience_Night.ogg  60 s seamless loop: jungle night wind, rustling, a far drone, distant creaks.
* Music.ogg           three seamless loop regions: Prep, Wave, Boss.
* SFX.ogg             an audio sprite of one-shots (weapons, impacts, zombies, alarms, UI) and the
                      looping chopper rotor.

assets/audio/regions.json lists every sound's [start, end] in seconds (play it with
Sound.PlaybackRegion, and Sound.LoopRegion + Looped for the loops). The script also renders waveform and
spectrogram previews to assets/previews/audio_*.png and writes audio/quality_report.json (peaks,
clipping, DC offset, loudness, loop seams).

Everything is seeded, so a rebuild produces the same sounds. Needs numpy, scipy, soundfile,
pyloudnorm, matplotlib and ffmpeg with libvorbis.
"""

from __future__ import annotations

import json
import shutil
import subprocess
import tempfile
from pathlib import Path

import numpy as np
import pyloudnorm
import soundfile as sf
from scipy import signal

ROOT = Path(__file__).resolve().parent.parent
OUT_DIR = ROOT / "assets" / "audio"
PREVIEW_DIR = ROOT / "assets" / "previews"
REPORT_PATH = Path(__file__).resolve().parent / "quality_report.json"

SR = 44100
NYQ = SR / 2
SFX_GAP = 0.3  # silence between sprite entries (seconds)
MUSIC_GAP = 0.5
PEAK_DB = -1.5  # target peak before encoding; Vorbis can overshoot a little


# --------------------------------------------------------------------------------------------------
# Basic helpers


def rng(seed: int) -> np.random.Generator:
    return np.random.default_rng(seed)


def n_samples(seconds: float) -> int:
    return int(round(seconds * SR))


def seconds(samples: int) -> float:
    """Exact time of a sample index (rounded to a millionth of a second, well under one sample)."""
    return round(samples / SR, 6)


def time_axis(n: int) -> np.ndarray:
    return np.arange(n) / SR


def db(x: float) -> float:
    return 10 ** (x / 20)


def sos(kind: str, freq, order: int = 2):
    return signal.butter(order, freq, btype=kind, fs=SR, output="sos")


def filt(x: np.ndarray, kind: str, freq, order: int = 2) -> np.ndarray:
    return signal.sosfilt(sos(kind, freq, order), x, axis=-1)


def exp_decay(n: int, seconds: float) -> np.ndarray:
    return np.exp(-time_axis(n) / max(seconds, 1e-4))


def fade(x: np.ndarray, fade_in: float = 0.002, fade_out: float = 0.01) -> np.ndarray:
    y = x.copy()
    a, b = n_samples(fade_in), n_samples(fade_out)
    if a > 0:
        y[..., :a] *= np.linspace(0, 1, a)
    if b > 0:
        y[..., -b:] *= np.linspace(1, 0, b)
    return y


def normalise_peak(x: np.ndarray, peak_db: float = PEAK_DB) -> np.ndarray:
    peak = np.max(np.abs(x))
    return x if peak == 0 else x * (db(peak_db) / peak)


def place(buffer: np.ndarray, sound: np.ndarray, start: float, gain: float = 1.0, wrap: bool = False) -> None:
    """Adds `sound` into `buffer` at `start` seconds; with wrap, what runs past the end continues at the start."""
    i = n_samples(start)
    n = buffer.shape[-1]
    if not wrap:
        end = min(n, i + sound.shape[-1])
        if end > i:
            buffer[..., i:end] += gain * sound[..., : end - i]
        return
    remaining = sound
    position = i % n
    while remaining.shape[-1] > 0:
        take = min(n - position, remaining.shape[-1])
        buffer[..., position : position + take] += gain * remaining[..., :take]
        remaining = remaining[..., take:]
        position = 0


def pan(mono: np.ndarray, position: float) -> np.ndarray:
    """Equal-power pan, position -1 (left) to 1 (right)."""
    angle = (position + 1) * np.pi / 4
    return np.stack([mono * np.cos(angle), mono * np.sin(angle)])


def noise(n: int, gen: np.random.Generator, colour: str = "white") -> np.ndarray:
    white = gen.standard_normal(n)
    if colour == "white":
        return white
    spectrum = np.fft.rfft(white)
    freqs = np.fft.rfftfreq(n, 1 / SR)
    freqs[0] = freqs[1]
    if colour == "pink":
        spectrum /= np.sqrt(freqs)
    elif colour == "brown":
        spectrum /= freqs
    out = np.fft.irfft(spectrum, n)
    return out / (np.std(out) + 1e-12)


def circular_filter(x: np.ndarray, response) -> np.ndarray:
    """Filters with an FFT over the whole signal, so a periodic signal stays perfectly periodic."""
    spectrum = np.fft.rfft(x, axis=-1)
    freqs = np.fft.rfftfreq(x.shape[-1], 1 / SR)
    return np.fft.irfft(spectrum * response(freqs), x.shape[-1], axis=-1)


def stft_shape(x: np.ndarray, gain, nperseg: int = 1024) -> np.ndarray:
    """Time-varying filter: gain(freqs[:, None], times[None, :]) multiplies the short-time spectrum."""
    overlap = nperseg * 3 // 4
    freqs, times, spectrum = signal.stft(x, fs=SR, nperseg=nperseg, noverlap=overlap, boundary="even")
    _, y = signal.istft(spectrum * gain(freqs[:, None], times[None, :]), fs=SR, nperseg=nperseg, noverlap=overlap, boundary=True)
    if len(y) < len(x):
        y = np.pad(y, (0, len(x) - len(y)))
    return y[: len(x)]


def gaussian_band(freqs, centre, width):
    return np.exp(-0.5 * ((freqs - centre) / width) ** 2)


def phase_from(freq) -> np.ndarray:
    return 2 * np.pi * np.cumsum(freq) / SR


def additive(freq, harmonics: int = 60, odd_only: bool = False, rolloff: float = 1.0) -> np.ndarray:
    """Band-limited saw (or square with odd_only) for a scalar or per-sample frequency."""
    freq = np.asarray(freq, dtype=float)
    phase = phase_from(freq)
    out = np.zeros_like(phase)
    for k in range(1, harmonics + 1):
        if odd_only and k % 2 == 0:
            continue
        limit = np.clip((NYQ * 0.92 - k * freq) / (NYQ * 0.05), 0, 1)
        if np.all(limit == 0):
            break
        out += limit * np.sin(k * phase) / (k**rolloff)
    return out


def reverb_ir(rt60: float, seconds: float, seed: int, stereo: bool = False, brightness: float = 7000, predelay: float = 0.012) -> np.ndarray:
    gen = rng(seed)
    n = n_samples(seconds)
    channels = 2 if stereo else 1
    t = time_axis(n)
    tail = gen.standard_normal((channels, n)) * np.exp(-6.9 * t / rt60)
    tail = filt(tail, "low", brightness)
    tail[:, : n_samples(0.004)] *= np.linspace(0, 1, n_samples(0.004))
    ir = np.concatenate([np.zeros((channels, n_samples(predelay))), tail], axis=1)
    ir /= np.sqrt(np.sum(ir**2, axis=1, keepdims=True)) + 1e-12
    return ir if stereo else ir[0]


def reverb(x: np.ndarray, rt60: float, wet: float, seed: int = 1, brightness: float = 7000) -> np.ndarray:
    """One-shot reverb: returns the dry sound with its tail appended."""
    ir = reverb_ir(rt60, rt60 * 1.2, seed, brightness=brightness)
    tail = signal.fftconvolve(x, ir)
    dry = np.pad(x, (0, len(tail) - len(x)))
    return dry * (1 - wet * 0.5) + tail * wet


def circular_reverb(x: np.ndarray, rt60: float, wet: float, seed: int, brightness: float = 7000) -> np.ndarray:
    """Reverb that wraps its tail around, for loops (x is channels × samples)."""
    stereo = x.ndim == 2
    ir = reverb_ir(rt60, min(rt60 * 1.2, x.shape[-1] / SR * 0.9), seed, stereo=stereo, brightness=brightness)
    n = x.shape[-1]
    wet_signal = np.fft.irfft(np.fft.rfft(x, axis=-1) * np.fft.rfft(ir, n, axis=-1), n, axis=-1)
    return x * (1 - wet * 0.5) + wet_signal * wet


def soft_clip(x: np.ndarray, drive: float) -> np.ndarray:
    return np.tanh(x * drive) / np.tanh(drive)


def limiter(x: np.ndarray, ceiling_db: float = PEAK_DB, periodic: bool = False) -> np.ndarray:
    """Simple peak limiter: gain follows a smoothed max envelope (wraps around for loops)."""
    from scipy.ndimage import maximum_filter1d

    ceiling = db(ceiling_db)
    level = np.max(np.abs(x), axis=0) if x.ndim == 2 else np.abs(x)
    pad = n_samples(0.05)
    padded = np.pad(level, pad, mode="wrap" if periodic else "edge")
    envelope = maximum_filter1d(padded, n_samples(0.006))
    envelope = signal.sosfiltfilt(sos("low", 30), envelope)[pad:-pad]
    gain = np.minimum(1.0, ceiling / np.maximum(envelope, 1e-9))
    y = x * gain
    return np.clip(y, -ceiling, ceiling)


# --------------------------------------------------------------------------------------------------
# Instruments and building blocks


def kick(gen, start_hz=150, end_hz=45, length=0.45, punch=1.0):
    n = n_samples(length)
    t = time_axis(n)
    freq = end_hz + (start_hz - end_hz) * np.exp(-t / 0.04)
    body = np.sin(phase_from(freq)) * np.exp(-t / (length * 0.35))
    click = filt(gen.standard_normal(n), "high", 2500) * np.exp(-t / 0.004) * 0.4
    return soft_clip(body + click * punch, 1.5)


def snare(gen, length=0.3, tone_hz=190):
    n = n_samples(length)
    t = time_axis(n)
    tone = np.sin(2 * np.pi * tone_hz * t) * np.exp(-t / 0.05) * 0.5
    rattle = filt(gen.standard_normal(n), "band", [1500, 8000]) * np.exp(-t / 0.09)
    return tone + rattle


def hat(gen, length=0.08, open_hat=False):
    n = n_samples(0.35 if open_hat else length)
    t = time_axis(n)
    return filt(gen.standard_normal(n), "high", 7000) * np.exp(-t / (0.12 if open_hat else 0.02))


def tom(gen, hz, length=0.4):
    n = n_samples(length)
    t = time_axis(n)
    freq = hz * (1 + 0.5 * np.exp(-t / 0.03))
    return np.sin(phase_from(freq)) * np.exp(-t / 0.18) + filt(gen.standard_normal(n), "band", [200, 2000]) * np.exp(-t / 0.02) * 0.3


def crash(gen, length=2.5):
    n = n_samples(length)
    t = time_axis(n)
    return filt(gen.standard_normal(n), "high", 4000) * np.exp(-t / 0.7) * 0.5


def riser(gen, length):
    n = n_samples(length)
    t = time_axis(n)
    x = gen.standard_normal(n)
    shaped = stft_shape(x, lambda f, tt: gaussian_band(f, 400 + 6000 * (tt / length) ** 2, 300 + 1500 * tt / length))
    return shaped * (t / length) ** 2


def midi_hz(note: float) -> float:
    return 440.0 * 2 ** ((note - 69) / 12)


_note_cache: dict = {}


def synth_note(kind: str, note: float, length: float, seed: int = 0, **options) -> np.ndarray:
    key = (kind, round(note, 3), round(length, 4), seed, tuple(sorted(options.items())))
    if key in _note_cache:
        return _note_cache[key]
    hz = midi_hz(note)
    n = n_samples(length)
    t = time_axis(n)
    gen = rng(seed + int(note * 10))
    if kind == "bass":
        cutoff = options.get("cutoff", 900)
        drive = options.get("drive", 1.2)
        raw = additive(np.full(n, hz), harmonics=40) + 0.6 * np.sin(phase_from(np.full(n, hz / 2)))
        env_cut = cutoff * (0.3 + 0.7 * np.exp(-t / 0.08))
        raw = stft_shape(raw, lambda f, tt: 1 / (1 + (f / np.interp(tt, t, env_cut)) ** 4), nperseg=512)
        amp = np.minimum(1, t / 0.004) * np.exp(-t / (length * 0.9))
        out = soft_clip(raw * amp, drive)
    elif kind == "pad":
        voices = sum(additive(np.full(n, hz * 2 ** (d / 1200)), harmonics=24) for d in (-9, 0, 8))
        out = filt(voices, "low", options.get("cutoff", 1400)) / 3
        attack, release = options.get("attack", 1.5), options.get("release", 1.5)
        amp = np.minimum(1, t / attack) * np.minimum(1, (length - t) / release).clip(0, 1)
        out *= amp
    elif kind == "arp":
        raw = additive(np.full(n, hz), harmonics=20, odd_only=True)
        out = filt(raw, "low", options.get("cutoff", 3200)) * np.exp(-t / options.get("decay", 0.12)) * np.minimum(1, t / 0.003)
    elif kind == "bell":
        ratio, index = options.get("ratio", 3.5), options.get("index", 4.0)
        mod = np.sin(2 * np.pi * hz * ratio * t) * index * np.exp(-t / 0.6)
        out = np.sin(2 * np.pi * hz * t + mod) * np.exp(-t / options.get("decay", 1.8)) * np.minimum(1, t / 0.002)
    elif kind == "stab":
        voices = sum(additive(np.full(n, hz * 2 ** (d / 1200)), harmonics=30) for d in (-12, 0, 11))
        cut = 300 + 3500 * np.exp(-t / 0.09)
        out = stft_shape(voices / 3, lambda f, tt: 1 / (1 + (f / np.interp(tt, t, cut)) ** 4), nperseg=512)
        out *= np.minimum(1, t / 0.003) * np.exp(-t / (length * 0.6))
    elif kind == "alarm":
        f = np.full(n, hz) * (1 - 0.12 * t / length)
        out = additive(f, harmonics=9, odd_only=True) * np.exp(-t / (length * 0.5)) * np.minimum(1, t / 0.002)
        out = filt(out, "low", 5000)
    elif kind == "pulse":
        out = (np.sin(2 * np.pi * hz * t) + 0.3 * np.sin(4 * np.pi * hz * t)) * np.exp(-t / (length * 0.5)) * np.minimum(1, t / 0.01)
    else:
        raise ValueError(kind)
    _note_cache[key] = out
    return out


# --------------------------------------------------------------------------------------------------
# Ambience


def build_ambience() -> np.ndarray:
    length = 60.0
    extra = 4.0
    n = n_samples(length)
    total = n_samples(length + extra)
    t = time_axis(total)
    gen = rng(11)
    out = np.zeros((2, total))

    # Wind: two decorrelated noise beds whose band and level drift with periods that divide 60 s.
    def control(phase_shift: float) -> np.ndarray:
        return (
            0.5
            + 0.25 * np.sin(2 * np.pi * t / 20 + phase_shift)
            + 0.15 * np.sin(2 * np.pi * t / 12 + 1.3 + phase_shift)
            + 0.1 * np.sin(2 * np.pi * t / 7.5 + 0.4 + phase_shift)
        )

    for channel, shift in enumerate((0.0, 0.9)):
        bed = noise(total, gen, "pink")
        level = control(shift)
        centre = 250 + 700 * level
        shaped = stft_shape(bed, lambda f, tt: gaussian_band(f, np.interp(tt, t, centre), 220 + 260 * np.interp(tt, t, level)) + 0.05, nperseg=2048)
        whistle = stft_shape(noise(total, gen), lambda f, tt: gaussian_band(f, 1400 + 900 * np.interp(tt, t, level), 60) * 0.15, nperseg=2048)
        out[channel] += (shaped + whistle) * (0.35 + 0.65 * level**2)

    # Seamless loop: cross-fade the extra seconds over the start (equal power for uncorrelated noise).
    xf = n_samples(extra)
    fade_in = np.sqrt(np.linspace(0, 1, xf))
    fade_out = np.sqrt(np.linspace(1, 0, xf))
    looped = out[:, :n].copy()
    looped[:, :xf] = out[:, :xf] * fade_in + out[:, n : n + xf] * fade_out
    out = looped * 0.6
    tt = time_axis(n)

    # Far drone: an inharmonic low cluster with whole cycles in 60 s (so it loops exactly).
    drone = np.zeros(n)
    for hz, amp, lfo in ((41.25, 1.0, 15), (43.6, 0.7, 20), (61.8, 0.45, 12), (82.5, 0.25, 30)):
        drone += amp * np.sin(2 * np.pi * hz * tt) * (0.6 + 0.4 * np.sin(2 * np.pi * tt / lfo))
    drone = circular_filter(drone, lambda f: 1 / (1 + (f / 120) ** 4))
    out += np.stack([drone, drone]) * 0.12

    # Leaf rustles and soft alien insects, placed with wrap-around.
    events = rng(12)
    for _ in range(26):
        dur = events.uniform(0.4, 1.4)
        m = n_samples(dur)
        rustle = filt(events.standard_normal(m), "band", [1800, 7000]) * np.sin(np.pi * np.linspace(0, 1, m)) ** 2
        rustle *= 1 + 0.8 * (events.random(m) > 0.97)
        place(out, pan(rustle, events.uniform(-0.9, 0.9)), events.uniform(0, length), gain=0.05, wrap=True)
    for _ in range(14):
        burst = np.zeros(n_samples(0.4))
        hz = events.uniform(3800, 5200)
        for k in range(events.integers(3, 6)):
            pulse_t = time_axis(n_samples(0.012))
            pulse = np.sin(2 * np.pi * hz * pulse_t) * np.sin(np.pi * pulse_t / 0.012)
            place(burst, pulse, k * 0.028)
        place(out, pan(burst, events.uniform(-1, 1)), events.uniform(0, length), gain=0.025, wrap=True)

    # Distant creaks: stick-slip impulses through a woody resonance, far away.
    resonance_t = time_axis(n_samples(0.06))
    resonance = sum(np.sin(2 * np.pi * hz * resonance_t) * np.exp(-resonance_t / 0.02) for hz in (640, 1030, 1680))
    for start in (7.5, 23.0, 41.0, 52.5):
        dur = events.uniform(1.0, 1.8)
        m = n_samples(dur)
        rate = np.linspace(events.uniform(28, 40), events.uniform(10, 16), m)
        clicks = np.zeros(m)
        clicks[np.flatnonzero(np.diff(np.floor(np.cumsum(rate) / SR)) > 0)] = 1.0
        creak = signal.fftconvolve(clicks, resonance)[:m] * np.sin(np.pi * np.linspace(0, 1, m))
        creak = filt(creak, "low", 1800)
        place(out, pan(creak, events.uniform(-0.8, 0.8)), start, gain=0.05, wrap=True)

    out = circular_reverb(out, rt60=2.6, wet=0.35, seed=13, brightness=4000)
    out = circular_filter(out, lambda f: (f > 25).astype(float))
    return out


# --------------------------------------------------------------------------------------------------
# Music


def render_track(bpm: float, bars: int, build) -> np.ndarray:
    beat = 60 / bpm
    length = bars * 4 * beat
    buffer = np.zeros((2, n_samples(length)))
    build(buffer, beat, length)
    return buffer, length


def master_loop(buffer: np.ndarray, target_lufs: float, rt60: float, wet: float, seed: int) -> np.ndarray:
    out = circular_reverb(buffer, rt60, wet, seed)
    out = circular_filter(out, lambda f: 1 / np.sqrt(1 + (30 / np.maximum(f, 1)) ** 8))
    meter = pyloudnorm.Meter(SR)
    for _ in range(3):
        loudness = meter.integrated_loudness(out.T)
        out = out * db(target_lufs - loudness)
        out = limiter(out, PEAK_DB, periodic=True)
    return out


def music_prep() -> np.ndarray:
    def build(buf, beat, length):
        gen = rng(21)
        bar = 4 * beat
        chords = [(50, 53, 57), (46, 50, 53), (43, 46, 50), (45, 49, 52)]  # Dm Bb Gm A
        for b in range(16):
            chord = chords[(b // 4) % 4]
            root = chord[0] - 12
            for half in range(2):
                place(buf, pan(synth_note("pulse", root, 1.8), 0), b * bar + half * 2 * beat, gain=0.55, wrap=True)
            if b % 4 == 0:
                for i, note in enumerate(chord):
                    place(buf, pan(synth_note("pad", note, 4 * bar + 1.5, cutoff=900, attack=2.5, release=2.0), -0.5 + 0.5 * i), b * bar, gain=0.12, wrap=True)
            for eighth in range(8):
                tick = hat(gen, 0.03) * (0.5 if eighth % 2 else 1.0)
                place(buf, pan(tick, 0.4), b * bar + eighth * beat / 2, gain=0.06, wrap=True)
            if b % 2 == 1:
                motif = [74, 77, 69, 72][(b // 2) % 4]
                place(buf, pan(synth_note("bell", motif, 3.0, ratio=3.5, index=3.0, decay=1.6), -0.3 + 0.6 * ((b // 2) % 2)), b * bar + 2 * beat, gain=0.1, wrap=True)
            if b % 8 == 7:
                place(buf, pan(riser(gen, bar), 0), b * bar, gain=0.05, wrap=True)

    buf, _ = render_track(80, 16, build)
    return master_loop(buf, -16, rt60=3.2, wet=0.45, seed=22)


def music_wave() -> np.ndarray:
    def build(buf, beat, length):
        gen = rng(31)
        bar = 4 * beat
        chords = [(52, 55, 59), (48, 52, 55), (45, 48, 52), (47, 51, 54)]  # Em C Am B
        riff = [0, 0, 12, 0, 0, 0, 3, 0, 0, 0, 12, 0, 7, 5, 3, 2]
        kicks = [kick(gen) for _ in range(4)]
        snares = [snare(gen) for _ in range(4)]
        hats = [hat(gen) for _ in range(4)]
        for b in range(24):
            chord = chords[(b // 2) % 4]
            start = b * bar
            for q in range(4):
                place(buf, pan(kicks[q], 0), start + q * beat, gain=0.9, wrap=True)
                if q in (1, 3):
                    place(buf, pan(snares[q], 0.05), start + q * beat, gain=0.45, wrap=True)
            for s in range(16):
                accent = 1.0 if s % 4 == 2 else 0.55
                place(buf, pan(hats[s % 4], 0.35), start + s * beat / 4, gain=0.12 * accent, wrap=True)
                note = chord[0] - 12 + riff[s]
                place(buf, pan(synth_note("bass", note, beat / 4 * 0.95, cutoff=1100, drive=1.6), 0), start + s * beat / 4, gain=0.32, wrap=True)
                if b >= 2:
                    arp_note = chord[s % 3] + 12 + (12 if (s // 3) % 2 else 0)
                    place(buf, pan(synth_note("arp", arp_note, beat / 4, cutoff=2600, decay=0.09), -0.6 if s % 2 else 0.6), start + s * beat / 4, gain=0.07, wrap=True)
            if b % 2 == 0:
                for i, note in enumerate(chord):
                    place(buf, pan(synth_note("pad", note, 2 * bar + 0.8, cutoff=1600, attack=0.6, release=0.8), -0.6 + 0.6 * i), start, gain=0.07, wrap=True)
            if b % 8 == 0:
                place(buf, pan(crash(gen), 0), start, gain=0.25, wrap=True)
            if b % 8 == 7:
                place(buf, pan(riser(gen, bar), 0), start, gain=0.12, wrap=True)

    buf, _ = render_track(110, 24, build)
    return master_loop(buf, -16, rt60=1.6, wet=0.22, seed=32)


def music_boss() -> np.ndarray:
    def build(buf, beat, length):
        gen = rng(41)
        bar = 4 * beat
        riff = [0, 0, 0, 1, 0, 0, -5, -4]  # C C C Db C C G Ab (phrygian)
        kicks = [kick(gen, 170, 40, 0.4, 1.4) for _ in range(4)]
        snares = [snare(gen, 0.35, 170) for _ in range(2)]
        for b in range(28):
            start = b * bar
            for e in range(8):
                if e % 2 == 0 or e in (3, 7):
                    place(buf, pan(kicks[e % 4], 0), start + e * beat / 2, gain=0.95, wrap=True)
                place(buf, pan(synth_note("bass", 36 + riff[e], beat / 2 * 0.95, cutoff=700, drive=4.0), 0), start + e * beat / 2, gain=0.36, wrap=True)
            for q in (1, 3):
                place(buf, pan(snares[q // 2], 0), start + q * beat, gain=0.55, wrap=True)
            for s in range(16):
                place(buf, pan(hat(gen, 0.05), 0.4), start + s * beat / 4, gain=0.1 if s % 2 else 0.16, wrap=True)
                if b >= 4:
                    note = [60, 63, 67, 68][s % 4] + (12 if b % 4 >= 2 else 0)
                    place(buf, pan(synth_note("arp", note, beat / 4, cutoff=3500, decay=0.07), -0.5 if s % 2 else 0.5), start + s * beat / 4, gain=0.06, wrap=True)
            if b % 2 == 0:
                for note in (72, 78):
                    place(buf, pan(synth_note("alarm", note, 0.6), 0.2), start, gain=0.07, wrap=True)
                for note, at in ((48, 0), (48, 2.5)):
                    for voice in (0, 3, 7):
                        place(buf, pan(synth_note("stab", note + voice, beat * 0.9), -0.3 + 0.3 * (voice / 3.5)), start + at * beat, gain=0.08, wrap=True)
            if b % 4 == 3:
                for i, hz in enumerate((180, 140, 110, 85)):
                    place(buf, pan(tom(gen, hz), -0.5 + i * 0.33), start + 3 * beat + i * beat / 4, gain=0.35, wrap=True)
            if b % 8 == 0:
                place(buf, pan(crash(gen, 3.0), 0), start, gain=0.3, wrap=True)
            if b % 8 == 7:
                place(buf, pan(riser(gen, bar), 0), start, gain=0.15, wrap=True)

    buf, _ = render_track(140, 28, build)
    return master_loop(buf, -16, rt60=1.4, wet=0.2, seed=42)


# --------------------------------------------------------------------------------------------------
# Sound effects (mono)


def sfx_rifle(seed: int) -> np.ndarray:
    gen = rng(seed)
    n = n_samples(0.9)
    t = time_axis(n)
    crack = filt(gen.standard_normal(n), "high", 1500) * np.exp(-t / 0.0025) * 1.4
    body = filt(gen.standard_normal(n), "low", gen.uniform(3500, 5000)) * np.exp(-t / gen.uniform(0.05, 0.07))
    thump = np.sin(phase_from(55 + 70 * np.exp(-t / 0.02))) * np.exp(-t / 0.08) * 0.9
    mech = filt(gen.standard_normal(n), "band", [2200, 4200]) * np.exp(-t / 0.012) * 0.25
    tail = filt(gen.standard_normal(n), "low", 1400) * np.exp(-t / 0.28) * 0.18
    shot = soft_clip(crack + body + thump + mech + tail, 2.2)
    echo = np.zeros(n)
    place(echo, filt(shot, "low", 1800), gen.uniform(0.11, 0.16), gain=0.22)
    return reverb(shot + echo, rt60=0.9, wet=0.18, seed=seed)[: n_samples(1.0)]


def metal_ping(gen, length=0.06, freqs=(2200, 3600, 5100)):
    n = n_samples(length)
    t = time_axis(n)
    return sum(np.sin(2 * np.pi * f * t * gen.uniform(0.97, 1.03)) * np.exp(-t / (length * 0.3)) for f in freqs) / len(freqs)


def click(gen, brightness=3000, length=0.03):
    n = n_samples(length)
    t = time_axis(n)
    return filt(gen.standard_normal(n), "band", [brightness * 0.6, min(brightness * 1.8, 18000)]) * np.exp(-t / 0.003) + metal_ping(gen, length) * 0.5


def sfx_reload() -> np.ndarray:
    gen = rng(51)
    out = np.zeros(n_samples(2.0))
    place(out, click(gen, 3000), 0.10, 0.7)
    slide_n = n_samples(0.3)
    slide = filt(gen.standard_normal(slide_n), "band", [1000, 3200]) * np.sin(np.pi * np.linspace(0, 1, slide_n)) ** 2
    place(out, slide, 0.16, 0.25)
    thunk_t = time_axis(n_samples(0.12))
    thunk = np.sin(2 * np.pi * 160 * thunk_t) * np.exp(-thunk_t / 0.03) + filt(gen.standard_normal(len(thunk_t)), "low", 1200) * np.exp(-thunk_t / 0.02)
    place(out, thunk, 0.9, 0.8)
    place(out, click(gen, 2600), 0.92, 0.6)
    for i in range(7):
        place(out, click(gen, 4000, 0.015), 1.33 + i * 0.018, 0.25)
    place(out, click(gen, 2400, 0.1) * 1.3 + metal_ping(gen, 0.1, (1800, 2900, 4300)), 1.56, 0.9)
    return reverb(out, rt60=0.5, wet=0.12, seed=52)[: len(out)]


def sfx_empty_click() -> np.ndarray:
    gen = rng(53)
    out = np.zeros(n_samples(0.18))
    place(out, click(gen, 3500, 0.02), 0.0, 0.8)
    place(out, click(gen, 2800, 0.02), 0.05, 0.6)
    return out


def whoosh(seed: int, length: float, low: float, high: float, weight: float) -> np.ndarray:
    gen = rng(seed)
    n = n_samples(length)
    t = time_axis(n)
    x = gen.standard_normal(n)
    shape = np.sin(np.pi * np.clip(t / length, 0, 1)) ** 2
    peak = 0.4
    centre = low + (high - low) * np.sin(np.pi * np.clip(t / length / (2 * peak), 0, 1)) ** 2
    out = stft_shape(x, lambda f, tt: gaussian_band(f, np.interp(tt, t, centre), 0.35 * np.interp(tt, t, centre) + 80), nperseg=512)
    rumble = filt(gen.standard_normal(n), "band", [120, 320]) * weight
    return (out + rumble) * shape


def sfx_melee_hit(seed: int) -> np.ndarray:
    gen = rng(seed)
    n = n_samples(0.5)
    t = time_axis(n)
    thump = np.sin(phase_from(45 + 45 * np.exp(-t / 0.03))) * np.exp(-t / 0.1)
    body = filt(gen.standard_normal(n), "low", 1500) * np.exp(-t / 0.06) * 0.7
    crunch = filt(gen.standard_normal(n), "band", [1300, 3200]) * np.exp(-t / 0.035) * 0.5
    hit = soft_clip(thump + body + crunch, 2.0)
    return reverb(hit, rt60=0.4, wet=0.1, seed=seed)[:n]


def sfx_bullet_impact() -> np.ndarray:
    gen = rng(61)
    n = n_samples(0.25)
    t = time_axis(n)
    snap = filt(gen.standard_normal(n), "band", [1500, 4500]) * np.exp(-t / 0.02)
    thump = np.sin(phase_from(60 + 60 * np.exp(-t / 0.015))) * np.exp(-t / 0.04) * 0.7
    grit = (gen.random(n) > 0.995) * gen.standard_normal(n) * np.exp(-t / 0.08) * 0.6
    return snap + thump + filt(grit, "high", 2000)


def sfx_hitmarker() -> np.ndarray:
    n = n_samples(0.08)
    t = time_axis(n)
    tone = np.sin(2 * np.pi * 2600 * t) + 0.35 * np.sin(2 * np.pi * 5200 * t)
    return tone * np.exp(-t / 0.018) * np.minimum(1, t / 0.0008)


def sfx_shield_hit() -> np.ndarray:
    gen = rng(71)
    n = n_samples(0.4)
    t = time_axis(n)
    carrier = 400 + 500 * np.exp(-t / 0.08)
    modulation = np.sin(2 * np.pi * 330 * t) * 4 * np.exp(-t / 0.1)
    zap = np.sin(phase_from(carrier) + modulation) * np.exp(-t / 0.12)
    fizz = filt(gen.standard_normal(n), "high", 2500) * np.exp(-t / 0.03) * 0.4
    ring = zap * np.sin(2 * np.pi * 57 * t) * 0.3
    return reverb(zap + fizz + ring, rt60=0.6, wet=0.2, seed=72)[:n]


def sfx_shield_break() -> np.ndarray:
    gen = rng(73)
    out = np.zeros(n_samples(1.1))
    t_all = time_axis(len(out))
    sweep = np.sin(phase_from(150 + 1050 * np.exp(-t_all / 0.15))) * np.exp(-t_all / 0.25) * 0.6
    out += sweep
    for i in range(45):
        at = 0.5 * (gen.random() ** 1.8)
        ping_n = n_samples(gen.uniform(0.05, 0.2))
        pt = time_axis(ping_n)
        hz = gen.uniform(2200, 8000)
        ping = np.sin(2 * np.pi * hz * pt) * np.exp(-pt / (ping_n / SR * 0.3))
        place(out, ping, at, gain=gen.uniform(0.1, 0.3))
    thud_t = time_axis(n_samples(0.2))
    place(out, np.sin(2 * np.pi * 70 * thud_t) * np.exp(-thud_t / 0.06), 0.0, 0.7)
    return reverb(out, rt60=1.0, wet=0.25, seed=74)[: len(out)]


def sfx_explosion(seed: int) -> np.ndarray:
    gen = rng(seed)
    length = 3.0
    n = n_samples(length)
    t = time_axis(n)
    crack = filt(gen.standard_normal(n), "high", 800) * np.exp(-t / 0.006)
    rumble_source = noise(n, gen, "brown") * 0.6 + gen.standard_normal(n) * 0.4
    cutoff = 180 + 1800 * np.exp(-t / 0.25)
    body = stft_shape(rumble_source, lambda f, tt: 1 / (1 + (f / np.interp(tt, t, cutoff)) ** 3), nperseg=1024)
    body *= np.minimum(1, t / 0.006) * np.exp(-t / gen.uniform(0.55, 0.75))
    sub = np.sin(phase_from(28 + 50 * np.exp(-t / 0.25))) * np.exp(-t / 0.5) * 1.2
    debris = filt((gen.random(n) > 0.997) * gen.standard_normal(n), "band", [1500, 6000]) * np.exp(-t / 0.6) * 0.8
    boom = soft_clip(crack * 0.8 + body * 1.4 + sub + debris, 2.5)
    return reverb(boom, rt60=2.0, wet=0.3, seed=seed, brightness=3500)[: n_samples(3.4)]


def sfx_thunder(seed: int, close: bool) -> np.ndarray:
    gen = rng(seed)
    length = 6.0
    n = n_samples(length)
    t = time_axis(n)
    source = noise(n, gen, "brown")
    rolling = signal.sosfiltfilt(sos("low", 3), gen.standard_normal(n))
    rolling = np.abs(rolling) / (np.max(np.abs(rolling)) + 1e-9)
    shape = np.minimum(1, t / (0.15 if close else 0.9)) * np.exp(-t / (1.6 if close else 2.0))
    rumble = filt(source, "low", 380 if close else 200, order=4) * (0.3 + rolling) * shape
    out = rumble
    if close:
        for i in range(5):
            at = gen.uniform(0, 0.35)
            m = n_samples(gen.uniform(0.06, 0.18))
            ct = time_axis(m)
            burst = filt(gen.standard_normal(m), "band", [900, 5000]) * np.exp(-ct / 0.03)
            place(out, burst, at, gain=gen.uniform(0.4, 0.9))
    return reverb(out, rt60=3.0, wet=0.35, seed=seed, brightness=2500)[: n_samples(6.5)]


def sfx_siren() -> np.ndarray:
    length = 3.2
    n = n_samples(length)
    t = time_axis(n)
    freq = 480 + 420 * (0.5 - 0.5 * np.cos(2 * np.pi * t / 1.6))
    tone = additive(freq, harmonics=11, odd_only=True) * 0.7 + additive(freq * 1.5, harmonics=7) * 0.15
    tone = soft_clip(filt(tone, "low", 3800), 1.6)
    tone *= np.minimum(1, t / 0.08) * np.minimum(1, (length - t) / 0.4).clip(0, 1)
    return reverb(tone, rt60=1.4, wet=0.3, seed=81)[: n_samples(3.8)]


def voice(seed: int, length: float, f0_start: float, f0_end: float, vowels, roughness: float, breath: float, subharmonic: float, formant_scale: float, drive: float = 1.5) -> np.ndarray:
    """Non-verbal creature voice: a jittery glottal saw through moving vowel formants."""
    gen = rng(seed)
    n = n_samples(length)
    t = time_axis(n)
    contour = f0_start + (f0_end - f0_start) * (t / length) + (f0_start * 0.12) * np.sin(np.pi * t / length)
    jitter = signal.sosfiltfilt(sos("low", 18), gen.standard_normal(n)) * 0.6
    f0 = contour * (1 + 0.035 * jitter)
    source = additive(f0, harmonics=90, rolloff=1.0) + subharmonic * additive(f0 / 2, harmonics=60)
    am = 1 + roughness * np.sin(2 * np.pi * gen.uniform(22, 32) * t + signal.sosfiltfilt(sos("low", 8), gen.standard_normal(n)) * 2)
    source = source * am + gen.standard_normal(n) * breath
    table = {
        "uh": (600, 1170, 2400),
        "oh": (500, 880, 2400),
        "oo": (330, 800, 2250),
        "aa": (760, 1220, 2600),
        "ah": (700, 1100, 2500),
    }
    keys = [table[v] for v in vowels]
    positions = np.linspace(0, length, len(keys))
    formants = [np.interp(t, positions, [k[i] * formant_scale for k in keys]) for i in range(3)]

    def gain(f, tt):
        total = 0.04
        for i, (amp, width) in enumerate(((1.0, 90), (0.7, 120), (0.35, 180))):
            total = total + amp * gaussian_band(f, np.interp(tt, t, formants[i]), width * formant_scale)
        return total

    shaped = stft_shape(source, gain, nperseg=1024)
    envelope = np.minimum(1, t / (length * 0.18)) * np.minimum(1, (length - t) / (length * 0.35)).clip(0, 1)
    return soft_clip(shaped * envelope, drive)


def sfx_zombie_groan(index: int) -> np.ndarray:
    presets = [
        (1.6, 95, 70, ("uh", "oh", "oo"), 0.35, 0.10, 0.25, 0.85),
        (1.3, 120, 85, ("aa", "uh"), 0.45, 0.12, 0.30, 0.9),
        (1.9, 80, 75, ("oh", "ah", "uh"), 0.30, 0.08, 0.40, 0.8),
        (1.1, 140, 95, ("ah", "uh"), 0.55, 0.14, 0.20, 0.92),
        (1.5, 105, 90, ("oo", "oh", "aa"), 0.40, 0.10, 0.35, 0.82),
        (1.2, 90, 60, ("uh", "uh", "oh"), 0.50, 0.12, 0.45, 0.78),
    ]
    length, f0a, f0b, vowels, rough, breath, sub, scale = presets[index]
    groan = voice(100 + index, length, f0a, f0b, vowels, rough, breath, sub, scale)
    return reverb(groan, rt60=0.8, wet=0.15, seed=110 + index)[: n_samples(length + 0.4)]


def sfx_zombie_attack(index: int) -> np.ndarray:
    length = 0.6
    snarl = voice(120 + index, length, 190 + 30 * index, 140, ("aa", "ah"), 0.7, 0.25, 0.3, 0.88, drive=2.2)
    swipe = whoosh(130 + index, 0.35, 500, 1600, 0.2)
    out = np.zeros(n_samples(0.8))
    place(out, snarl, 0.0)
    place(out, swipe, 0.22, 0.5)
    return out


def sfx_boss_roar() -> np.ndarray:
    roar = voice(140, 2.6, 58, 42, ("aa", "ah", "oh"), 0.6, 0.25, 0.7, 0.68, drive=3.0)
    sub_t = time_axis(len(roar))
    sub = np.sin(2 * np.pi * 34 * sub_t) * np.minimum(1, sub_t / 0.4) * np.exp(-sub_t / 1.6) * 0.5
    return reverb(roar + sub, rt60=2.2, wet=0.3, seed=141, brightness=3000)[: n_samples(3.2)]


def sfx_turret() -> np.ndarray:
    gen = rng(151)
    n = n_samples(0.3)
    t = time_axis(n)
    zap = np.sin(phase_from(300 + 1200 * np.exp(-t / 0.02))) * np.exp(-t / 0.05)
    crack = filt(gen.standard_normal(n), "high", 2000) * np.exp(-t / 0.004)
    body = filt(gen.standard_normal(n), "low", 3000) * np.exp(-t / 0.03) * 0.6
    return soft_clip(zap * 0.7 + crack + body, 1.8)


def sfx_dodge() -> np.ndarray:
    gen = rng(161)
    out = np.zeros(n_samples(0.65))
    place(out, whoosh(162, 0.38, 380, 1400, 0.4), 0.0, 0.9)
    for i in range(4):
        place(out, metal_ping(gen, 0.05, (3100, 4700, 6200)), 0.05 + i * gen.uniform(0.04, 0.07), 0.12)
    thud_t = time_axis(n_samples(0.15))
    thud = np.sin(2 * np.pi * 70 * thud_t) * np.exp(-thud_t / 0.04) + filt(gen.standard_normal(len(thud_t)), "low", 900) * np.exp(-thud_t / 0.03) * 0.6
    place(out, thud, 0.42, 0.8)
    return out


def sfx_footstep(seed: int) -> np.ndarray:
    gen = rng(seed)
    out = np.zeros(n_samples(0.3))
    thud_t = time_axis(n_samples(0.12))
    place(out, np.sin(phase_from(60 + 40 * np.exp(-thud_t / 0.01))) * np.exp(-thud_t / 0.04), 0.0, 0.8)
    for _ in range(30):
        grain_n = n_samples(gen.uniform(0.002, 0.006))
        grain = filt(gen.standard_normal(grain_n), "band", [1200, 5000])
        place(out, grain, gen.uniform(0.0, 0.08), gain=gen.uniform(0.1, 0.35))
    place(out, metal_ping(gen, 0.06, (3100, 4800)), 0.01, 0.12)
    return out


def sfx_ui_click() -> np.ndarray:
    n = n_samples(0.06)
    t = time_axis(n)
    gen = rng(171)
    return np.sin(2 * np.pi * 1800 * t) * np.exp(-t / 0.012) + filt(gen.standard_normal(n), "high", 4000) * np.exp(-t / 0.002) * 0.4


def sfx_card_reveal() -> np.ndarray:
    gen = rng(181)
    out = np.zeros(n_samples(1.4))
    for i, note in enumerate((76, 79, 83, 88)):
        place(out, synth_note("bell", note, 1.0, seed=181, ratio=3.5, index=2.5, decay=0.6), i * 0.08, gain=0.5)
    shimmer_t = time_axis(len(out))
    shimmer = filt(gen.standard_normal(len(out)), "high", 6000) * np.exp(-shimmer_t / 0.4) * np.minimum(1, shimmer_t / 0.1) * 0.25
    out += shimmer
    return reverb(out, rt60=1.5, wet=0.35, seed=182)[: n_samples(1.6)]


def sfx_core_alarm() -> np.ndarray:
    out = np.zeros(n_samples(1.0))
    for i, hz in enumerate((1180, 1180, 880)):
        n = n_samples(0.14)
        t = time_axis(n)
        beep = additive(np.full(n, hz), harmonics=7, odd_only=True) * np.minimum(1, t / 0.004) * np.minimum(1, (0.14 - t) / 0.01).clip(0, 1)
        place(out, filt(beep, "low", 5000), i * 0.24, 0.8)
    return reverb(out, rt60=0.8, wet=0.2, seed=191)[: len(out)]


def sfx_chopper_loop() -> np.ndarray:
    """3 s rotor loop built only from parts that repeat exactly every 3 s, so the loop has no seam."""
    length = 3.0
    n = n_samples(length)
    t = time_axis(n)
    gen = rng(201)
    beat = 0.2  # 5 blade passes per second
    since = t % beat
    since_half = (t + beat / 2) % beat
    # Fast (3 ms) attack so each blade pass has no click, then a 35 ms decay.
    whop = np.exp(-since / 0.035) * (1 - np.exp(-since / 0.003)) + 0.3 * np.exp(-since_half / 0.02) * (1 - np.exp(-since_half / 0.002))
    low = circular_filter(gen.standard_normal(n), lambda f: 1 / (1 + (f / 500) ** 4))
    slap = circular_filter(gen.standard_normal(n), lambda f: gaussian_band(f, 650, 250))
    tail_rotor = circular_filter(gen.standard_normal(n), lambda f: gaussian_band(f, 900, 300)) * (0.5 + 0.5 * np.sin(2 * np.pi * 20 * t))
    whine = np.sin(2 * np.pi * 1900 * t + 0.3 * np.sin(2 * np.pi * t)) * 0.05
    hum = np.sin(2 * np.pi * 50 * t) * 0.3 + np.sin(2 * np.pi * 100 * t) * 0.15
    out = low * whop * 0.9 + slap * whop * 0.5 + tail_rotor * 0.15 + whine + hum
    return out / np.max(np.abs(out))


def build_sfx() -> tuple[np.ndarray, dict, list]:
    sounds: list[tuple[str, np.ndarray, float]] = []

    def add(name: str, x: np.ndarray, peak_db: float = PEAK_DB):
        x = x - np.mean(x)
        x = filt(x, "high", 25)
        sounds.append((name, normalise_peak(fade(x, 0.0005, 0.02), peak_db), peak_db))

    for i in range(3):
        add(f"RifleShot{i + 1}", sfx_rifle(1 + i))
    add("RifleReload", sfx_reload(), -4)
    add("EmptyClick", sfx_empty_click(), -6)
    add("SwordSwing1", whoosh(301, 0.5, 250, 1100, 0.6), -3)
    add("SwordSwing2", whoosh(302, 0.45, 300, 1300, 0.5), -3)
    add("AxeSwing", whoosh(303, 0.32, 450, 1700, 0.3), -3)
    add("MeleeHit1", sfx_melee_hit(311))
    add("MeleeHit2", sfx_melee_hit(312))
    add("BulletImpact", sfx_bullet_impact(), -3)
    add("HitMarker", sfx_hitmarker(), -8)
    add("ShieldHit", sfx_shield_hit(), -3)
    add("ShieldBreak", sfx_shield_break(), -2)
    add("Explosion1", sfx_explosion(321))
    add("Explosion2", sfx_explosion(322))
    add("Thunder1", sfx_thunder(331, close=True))
    add("Thunder2", sfx_thunder(332, close=False), -3)
    add("Siren", sfx_siren(), -3)
    add("BossRoar", sfx_boss_roar())
    for i in range(6):
        add(f"ZombieGroan{i + 1}", sfx_zombie_groan(i), -3)
    for i in range(2):
        add(f"ZombieAttack{i + 1}", sfx_zombie_attack(i), -3)
    add("TurretShot", sfx_turret(), -3)
    add("Dodge", sfx_dodge(), -4)
    add("Footstep1", sfx_footstep(341), -8)
    add("Footstep2", sfx_footstep(342), -8)
    add("UIClick", sfx_ui_click(), -8)
    add("CardReveal", sfx_card_reveal(), -5)
    chopper = sfx_chopper_loop()
    sounds.append(("ChopperLoop", with_rolls(normalise_peak(chopper, -3)), -3))  # loops: no fades
    add("CoreAlarm", sfx_core_alarm(), -4)

    regions: dict = {}
    parts = [np.zeros(n_samples(0.1))]
    cursor = n_samples(0.1)  # in samples, so region times are exact
    roll = n_samples(LOOP_ROLL)
    for name, x, _ in sounds:
        start = cursor
        parts.append(x)
        cursor += len(x)
        if name == "ChopperLoop":
            regions[name] = [seconds(start + roll), seconds(cursor - roll)]
        else:
            regions[name] = [seconds(start), seconds(cursor)]
        parts.append(np.zeros(n_samples(SFX_GAP)))
        cursor += n_samples(SFX_GAP)
    return np.concatenate(parts), regions, ["ChopperLoop"]


# --------------------------------------------------------------------------------------------------
# Output, checks and previews

LOOP_ROLL = 0.3  # seconds of the loop's own end/start copied around each loop


def with_rolls(loop: np.ndarray, roll: float = LOOP_ROLL) -> np.ndarray:
    """Pads a loop with its own last/first `roll` seconds. The codec smears audio at hard edges; with
    the copies around it, those edges fall outside the loop region, so the loop joins cleanly."""
    k = n_samples(roll)
    return np.concatenate([loop[..., -k:], loop, loop[..., :k]], axis=-1)


def encode(name: str, audio: np.ndarray, quality: int) -> Path:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    path = OUT_DIR / f"{name}.ogg"
    data = audio.T if audio.ndim == 2 else audio
    with tempfile.TemporaryDirectory() as tmp:
        wav = Path(tmp) / f"{name}.wav"
        sf.write(wav, data.astype(np.float32), SR, subtype="FLOAT")
        subprocess.run(
            # bitexact + a fixed Ogg serial number so a rebuild produces byte-identical files.
            ["ffmpeg", "-y", "-loglevel", "error", "-fflags", "+bitexact", "-i", str(wav), "-c:a", "libvorbis", "-q:a", str(quality), "-ar", str(SR),
             "-flags:a", "+bitexact", "-serial_offset", "1", "-map_metadata", "-1", str(path)],
            check=True,
        )
    return path


def seam_report(audio: np.ndarray, start: float, end: float, period: float | None = None) -> dict:
    """How well a loop joins after encoding. Plays the region's end into its start and measures the
    high-frequency (> 6 kHz) energy of a 4 ms window across the join, where a click would show up.
    It is compared with windows at the same musical phase (one `period` apart, e.g. every bar, so a
    kick drum on beat one isn't mistaken for a seam) or, without a period, with windows a few
    milliseconds either side. A join counts as clean if it is no more than 3x its reference or is
    below -55 dBFS (inaudible)."""
    mono = audio.mean(axis=0) if audio.ndim == 2 else audio
    a, b = n_samples(start), n_samples(end)
    region = mono[a:b]
    hf = signal.sosfiltfilt(sos("high", 6000, 4), np.concatenate([region, region]))
    window = n_samples(0.004)
    seam_at = len(region)

    def energy(centre: int) -> float:
        return float(np.mean(hf[centre - window // 2 : centre + window // 2] ** 2))

    seam_energy = energy(seam_at)
    if period:
        step = n_samples(period)
        references = [energy(seam_at + k * step) for k in range(1, int(len(region) / step)) if seam_at + k * step + window < len(hf)]
    else:
        references = [energy(seam_at + k * window) for k in (-8, -6, -4, -3, 3, 4, 6, 8)]
    reference = float(np.median(references)) + 1e-14
    ratio = seam_energy / reference
    seam_db = 10 * np.log10(seam_energy + 1e-14)
    return {
        "seam_hf_dbfs": round(float(seam_db), 1),
        "reference": "same phase every %.3f s" % period if period else "neighbouring windows",
        "seam_vs_reference": round(float(ratio), 2),
        "seam_ok": bool(ratio < 3 or seam_db < -55),
        "sample_jump": round(float(abs(region[0] - region[-1])), 5),
    }


def check_file(path: Path, regions: dict, loops: list, periods: dict | None = None) -> dict:
    data, rate = sf.read(path, always_2d=True)
    audio = data.T
    mono = audio.mean(axis=0)
    meter = pyloudnorm.Meter(rate)
    report = {
        "file": path.name,
        "size_kb": round(path.stat().st_size / 1024, 1),
        "seconds": round(audio.shape[1] / rate, 3),
        "channels": audio.shape[0],
        "peak_dbfs": round(20 * np.log10(np.max(np.abs(audio)) + 1e-12), 2),
        "clipped_samples": int(np.sum(np.abs(audio) >= 0.999)),
        "dc_offset": round(float(np.mean(mono)), 6),
        "regions": {},
    }
    for name, (start, end) in regions.items():
        segment = audio[:, n_samples(start) : n_samples(end)]
        entry = {"peak_dbfs": round(20 * np.log10(np.max(np.abs(segment)) + 1e-12), 2)}
        if segment.shape[1] > rate * 0.4:
            entry["lufs"] = round(meter.integrated_loudness(segment.T), 1)
        if name in loops:
            entry["loop"] = seam_report(audio, start, end, (periods or {}).get(name))
        report["regions"][name] = entry
    return report


def preview(path: Path, regions: dict, title: str, out_name: str) -> None:
    import matplotlib

    matplotlib.use("Agg")
    import matplotlib.pyplot as plt

    data, rate = sf.read(path, always_2d=True)
    mono = data.mean(axis=1)
    t = np.arange(len(mono)) / rate
    fig, (ax1, ax2) = plt.subplots(2, 1, figsize=(16, 7), sharex=True, gridspec_kw={"height_ratios": [1, 2]})
    fig.patch.set_facecolor("#111418")
    for ax in (ax1, ax2):
        ax.set_facecolor("#111418")
        ax.tick_params(colors="#9aa4b2", labelsize=8)
        for spine in ax.spines.values():
            spine.set_color("#333a44")
    bins = 4000
    per = max(1, len(mono) // bins)
    usable = per * (len(mono) // per)
    envelope = np.abs(mono[:usable]).reshape(-1, per).max(axis=1)
    centres = t[:usable].reshape(-1, per).mean(axis=1)
    ax1.fill_between(centres, -envelope, envelope, color="#4fd1c5", linewidth=0)
    ax1.set_ylim(-1, 1)
    ax1.set_title(title, color="white", fontsize=12, loc="left")
    ax2.specgram(mono, NFFT=2048, Fs=rate, noverlap=1024, cmap="magma", vmin=-120)
    ax2.set_ylim(0, 12000)
    ax2.set_ylabel("Hz", color="#9aa4b2")
    ax2.set_xlabel("seconds", color="#9aa4b2")
    for i, (name, (start, end)) in enumerate(regions.items()):
        colour = "#ffb347" if i % 2 else "#7fdbff"
        ax1.axvspan(start, end, color=colour, alpha=0.12)
        ax1.text((start + end) / 2, 0.85 - 0.25 * (i % 3), name, color=colour, fontsize=6.5, ha="center", rotation=0 if len(regions) < 6 else 90)
    fig.tight_layout()
    PREVIEW_DIR.mkdir(parents=True, exist_ok=True)
    fig.savefig(PREVIEW_DIR / out_name, dpi=110, facecolor=fig.get_facecolor())
    plt.close(fig)


def main() -> int:
    if not shutil.which("ffmpeg"):
        raise SystemExit("ffmpeg is required")

    print("ambience…")
    ambience = build_ambience()
    meter = pyloudnorm.Meter(SR)
    ambience = ambience * db(-22 - meter.integrated_loudness(ambience.T))
    ambience = limiter(ambience, PEAK_DB, periodic=True)
    ambience_path = encode("Ambience_Night", with_rolls(ambience), 4)

    print("music…")
    tracks = [("Prep", music_prep()), ("Wave", music_wave()), ("Boss", music_boss())]
    music_parts = []
    music_regions: dict = {}
    cursor = 0  # samples
    roll = n_samples(LOOP_ROLL)
    for i, (name, track) in enumerate(tracks):
        if i > 0:
            music_parts.append(np.zeros((2, n_samples(MUSIC_GAP))))
            cursor += n_samples(MUSIC_GAP)
        music_regions[name] = [seconds(cursor + roll), seconds(cursor + roll + track.shape[1])]
        music_parts.append(with_rolls(track))
        cursor += track.shape[1] + 2 * roll
    music_path = encode("Music", np.concatenate(music_parts, axis=1), 5)

    print("sound effects…")
    sfx, sfx_regions, sfx_loops = build_sfx()
    sfx_path = encode("SFX", sfx, 6)

    regions = {
        "SampleRate": SR,
        "Usage": "Play a region with Sound.PlaybackRegion = NumberRange(start, end) and PlaybackRegionsEnabled = true. "
        "For names listed in Loops also set Looped = true and LoopRegion to the same range; each loop has "
        f"{LOOP_ROLL} s of padding around it in the file, so start playback at the region start.",
        "Files": {
            "Ambience_Night": {
                "File": ambience_path.name,
                "Regions": {"Loop": [seconds(n_samples(LOOP_ROLL)), seconds(n_samples(LOOP_ROLL) + ambience.shape[1])]},
                "Loops": ["Loop"],
            },
            "Music": {"File": music_path.name, "Regions": music_regions, "Loops": list(music_regions)},
            "SFX": {"File": sfx_path.name, "Regions": sfx_regions, "Loops": sfx_loops},
        },
    }
    (OUT_DIR / "regions.json").write_text(json.dumps(regions, indent=2) + "\n")

    print("checks and previews…")
    report = {
        "Ambience_Night": check_file(ambience_path, regions["Files"]["Ambience_Night"]["Regions"], ["Loop"]),
        "Music": check_file(music_path, music_regions, list(music_regions), {"Prep": 4 * 60 / 80, "Wave": 4 * 60 / 110, "Boss": 4 * 60 / 140}),
        "SFX": check_file(sfx_path, sfx_regions, sfx_loops, {"ChopperLoop": 0.2}),
    }
    REPORT_PATH.write_text(json.dumps(report, indent=2) + "\n")
    preview(ambience_path, regions["Files"]["Ambience_Night"]["Regions"], "Ambience_Night.ogg — 60 s loop", "audio_ambience.png")
    preview(music_path, music_regions, "Music.ogg — Prep / Wave / Boss loops", "audio_music.png")
    preview(sfx_path, sfx_regions, "SFX.ogg — sound sprite", "audio_sfx.png")
    for key, item in report.items():
        print(f"{key}: {item['size_kb']} KB, {item['seconds']} s, peak {item['peak_dbfs']} dBFS, clipped {item['clipped_samples']}, dc {item['dc_offset']}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
