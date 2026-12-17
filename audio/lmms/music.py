"""Music (Music.ogg and Music_Combat.ogg): dark ambient and industrial-orchestral loops and stingers.

Instruments are LMMS synths standing in for an orchestra: low strings (three detuned saws, low-passed,
slow attack), spiccato strings (the same with a filter snap), brass (saws whose filter swells open
like a horn), a choir (saws and breath through the vowel formant filter), taiko-like drums (Kicker
with a band-passed skin slap), metallic hits (inharmonic phase modulation), basses, mallets and bells.
Every piece is composed in Python below: a key, a chord progression, bass ostinati, drum patterns and a
motif with variations, arranged in sections (statement, development, climax, breakdown, build) whose
end leads back into the start, because the game loops them. Filter openings and swells are song
automation, which returns to its starting value by the loop point.

Song.write() turns the notes into one LMMS pattern per track per section, so the song editor shows the
form; the mixer has a group channel per section of the band (drums, low end, strings, brass, choir,
keys, effects) sending to a hall and a room reverb, and a gentle compressor on the master.
"""

from __future__ import annotations

import math
import random
from dataclasses import dataclass, field

from .mmp import (TICKS_PER_BAR, TICKS_PER_BEAT, Amplifier, CalfCompressor, Delay, Env, Eq, Flanger, Instrument,
                  Kicker, Mallets, Note, Osc, Param, Pattern, Project, ReverbSC, Shaping, StereoEnhancer, TripleOsc,
                  Waveshaper, tanh_curve, vol_env)
from .sheet import Cue

NAMES = {"C": 0, "C#": 1, "Db": 1, "D": 2, "D#": 3, "Eb": 3, "E": 4, "F": 5, "F#": 6, "Gb": 6, "G": 7, "G#": 8,
         "Ab": 8, "A": 9, "A#": 10, "Bb": 10, "B": 11}
QUALITIES = {"m": (0, 3, 7), "": (0, 4, 7), "sus4": (0, 5, 7), "sus2": (0, 2, 7), "dim": (0, 3, 6), "m7": (0, 3, 7, 10),
             "7": (0, 4, 7, 10), "maj7": (0, 4, 7, 11), "madd9": (0, 3, 7, 14), "add9": (0, 4, 7, 14), "5": (0, 7),
             "m6": (0, 3, 7, 9), "7sus4": (0, 5, 7, 10), "mb6": (0, 3, 8)}


def chord(symbol: str) -> tuple[int, tuple[int, ...]]:
    """'Dm' -> (pitch class 2, intervals of a minor triad)."""
    root = symbol[:2] if len(symbol) > 1 and symbol[1] in "#b" else symbol[:1]
    return NAMES[root], QUALITIES[symbol[len(root):]]


def voicing(symbol: str, low: int, high: int) -> list[int]:
    """Every note of the chord between MIDI notes low and high."""
    pc, intervals = chord(symbol)
    pcs = {(pc + i) % 12 for i in intervals}
    return [n for n in range(low, high + 1) if n % 12 in pcs]


def close(symbol: str, around: int, count: int = 3) -> list[int]:
    """A close voicing of `count` notes starting at the chord tone nearest to `around`."""
    notes = voicing(symbol, around - 12, around + 24)
    start = min(range(len(notes)), key=lambda i: abs(notes[i] - around))
    return notes[start : start + count]


def root(symbol: str, octave_c: int) -> int:
    """The chord's root in the octave starting at MIDI note octave_c (e.g. 36 = C2)."""
    return octave_c + chord(symbol)[0]


def pc_note(name: str, octave_c: int) -> int:
    return octave_c + NAMES[name]


# --------------------------------------------------------------------------------------------------
# Instrument patches: (instrument, shaping, insert effects, group)


@dataclass
class Patch:
    instrument: Instrument
    shaping: Shaping
    effects: list = field(default_factory=list)
    group: str = "Keys"
    db: float = 0.0  # calibration: noise patches are much quieter than oscillators at the same settings


def amp_stages(db: float) -> list:
    """Amplifier effects adding up to `db` (each LMMS Amplifier goes up to +6 dB)."""
    stages = []
    while db > 0.01:
        step = min(db, 6.0)
        stages.append(Amplifier(100 * 10 ** (step / 20)))
        db -= step
    if db < -0.01:
        stages.append(Amplifier(100 * 10 ** (db / 20)))
    return stages


def strings_pad(cutoff: float | Param = 1800.0, attack: float = 0.35, release: float = 0.9) -> Patch:
    oscs = [Osc("saw", 55, fine_l=-8, fine_r=7), Osc("saw", 55, fine_l=7, fine_r=-9, stereo_phase=90),
            Osc("saw", 35, coarse=-12, fine_l=3, fine_r=-3)]
    shaping = Shaping(vol=vol_env(attack=attack, decay=0.6, sustain=0.9, release=release), filter="lowpass2x",
                      cutoff=cutoff, resonance=0.6)
    return Patch(TripleOsc(oscs), shaping, [], "Strings")


def spiccato(cutoff: float = 900.0, decay: float = 0.12) -> Patch:
    oscs = [Osc("saw", 60, fine_l=-6, fine_r=6), Osc("saw", 50, fine_l=6, fine_r=-6, stereo_phase=60), Osc("noise", 5)]
    shaping = Shaping(vol=vol_env(attack=0.003, decay=decay, sustain=0.0, release=0.08), filter="lowpass2x",
                      cutoff=cutoff, resonance=0.7, cut_env=Env(amount=0.35, attack=0.004, decay=decay, sustain=0.1))
    return Patch(TripleOsc(oscs), shaping, [], "Strings")


def brass(cutoff: float = 450.0, attack: float = 0.05, swell_amt: float = 0.6, release: float = 0.3) -> Patch:
    oscs = [Osc("saw", 60), Osc("saw", 60, fine_l=5, fine_r=-5, stereo_phase=45), Osc("square", 30, coarse=-12)]
    shaping = Shaping(vol=vol_env(attack=attack, decay=0.25, sustain=0.8, release=release), filter="lowpass2x",
                      cutoff=cutoff, resonance=0.65,
                      cut_env=Env(amount=swell_amt, attack=attack + 0.04, decay=0.35, sustain=0.45, release=release))
    return Patch(TripleOsc(oscs), shaping, [Waveshaper(tanh_curve(1.6))], "Brass")


def choir(vowel: float = 600.0, attack: float = 0.8, release: float = 1.4) -> Patch:
    """Saws and breath through the vowel formant filter ('ah' near 0-1000 on LMMS's scale), slowly
    moving between 'ah' and 'eh', with a flanger for an ensemble."""
    oscs = [Osc("saw", 55, fine_l=-11, fine_r=9), Osc("saw", 55, fine_l=9, fine_r=-12, stereo_phase=120), Osc("noise", 10)]
    shaping = Shaping(vol=vol_env(attack=attack, decay=0.5, sustain=0.95, release=release), filter="formant",
                      cutoff=vowel, resonance=1.3, cut_env=Env(lfo_amount=0.08, lfo_hz=0.15, lfo_shape="sine"))
    return Patch(TripleOsc(oscs), shaping, [Flanger(0.004, 0.25, 0.003, 0.2, wet=0.35), Eq(hp=180)], "Choir")


def bass(cutoff: float = 380.0, drive: float = 0.0, decay: float = 0.3) -> Patch:
    oscs = [Osc("saw", 70), Osc("sine", 70, coarse=-12), Osc("square", 20, fine_l=6, fine_r=6)]
    shaping = Shaping(vol=vol_env(attack=0.003, decay=decay, sustain=0.75, release=0.08), filter="moog", cutoff=cutoff,
                      resonance=0.8, cut_env=Env(amount=0.4, decay=0.15, sustain=0.2, release=0.08))
    effects = [Waveshaper(tanh_curve(drive)), Eq(hp=35, lp=5000)] if drive else []
    return Patch(TripleOsc(oscs), shaping, effects, "Low")


def drone(cutoff: float | Param = 260.0, lfo_hz: float = 0.07) -> Patch:
    oscs = [Osc("saw", 60, fine_l=-6, fine_r=6), Osc("saw", 60, fine_l=5, fine_r=-5, stereo_phase=90), Osc("sine", 50, coarse=-12)]
    shaping = Shaping(vol=vol_env(attack=1.5, decay=0.5, sustain=1.0, release=2.0), filter="lowpass2x", cutoff=cutoff,
                      resonance=0.9, cut_env=Env(lfo_amount=0.06, lfo_hz=lfo_hz, lfo_shape="sine"))
    return Patch(TripleOsc(oscs), shaping, [], "Low")


def taiko(start: float = 140.0, end: float = 52.0, decay: float = 460.0) -> Patch:
    return Patch(Kicker(start, end, decay, dist=15, dist_end=4, gain=1.0, env_slope=0.32, noise=0.12, click=0.12, slope=0.08),
                 Shaping(vol=vol_env(0, 0.5, 1.0, 0.05)), [], "Drums")


def skin(cutoff: float = 900.0) -> Patch:
    """The slap of a big drum skin (layered on the taiko)."""
    return Patch(TripleOsc([Osc("noise", 100)]),
                 Shaping(vol=vol_env(0.002, 0.025, 0.15, 0.08), filter="sv_bandpass", cutoff=cutoff, resonance=0.8),
                 [Waveshaper(tanh_curve(2.0))], "Drums", db=20)


def kick() -> Patch:
    return Patch(Kicker(110, 42, 300, dist=12, dist_end=2, gain=1.0, env_slope=0.25, noise=0.05, click=0.15, slope=0.07),
                 Shaping(vol=vol_env(0, 0.5, 1.0, 0.05)), [], "Drums")


def snare() -> Patch:
    """A low, dry snare: a Kicker body with plenty of noise."""
    return Patch(Kicker(240, 170, 180, dist=20, gain=1.0, env_slope=0.2, noise=0.75, click=0.2, slope=0.05),
                 Shaping(vol=vol_env(0, 0.5, 1.0, 0.05), filter="sv_highpass", cutoff=150, resonance=0.5), [], "Drums")


def hat(decay: float = 0.03, cutoff: float = 7500.0) -> Patch:
    return Patch(TripleOsc([Osc("noise", 100)]),
                 Shaping(vol=vol_env(0.0015, decay, 0.0, decay), filter="sv_highpass", cutoff=cutoff, resonance=0.6),
                 [], "Drums", db=3)


def shaker() -> Patch:
    return Patch(TripleOsc([Osc("noise", 100)]),
                 Shaping(vol=vol_env(0.012, 0.05, 0.0, 0.03), filter="sv_bandpass", cutoff=5500, resonance=0.6),
                 [], "Drums", db=18)


def tom() -> Patch:
    """Pitched toms: Kicker starting from the played note."""
    inst = Kicker(150, 70, 320, dist=10, gain=1.0, env_slope=0.3, noise=0.1, click=0.3, slope=0.1)
    inst.attrs["startnote"] = 1
    return Patch(inst, Shaping(vol=vol_env(0, 0.5, 1.0, 0.05)), [], "Drums")


def metal_hit(decay: float = 1.4) -> Patch:
    """An anvil/plate hit: a sine phase-modulated at an inharmonic ratio, with a long ring."""
    oscs = [Osc("sine", 100), Osc("sine", 85, coarse=6, fine_l=-31, fine_r=-28), Osc("sine", 30, coarse=-5, fine_l=13, fine_r=13)]
    shaping = Shaping(vol=vol_env(0.0, decay * 0.25, 0.3, decay), filter="lowpass", cutoff=6000, resonance=0.5)
    return Patch(TripleOsc(oscs, "pm", "pm"), shaping, [Eq(hp=200)], "FX")


def boom(decay: float = 1400.0) -> Patch:
    return Patch(Kicker(85, 26, decay, dist=25, dist_end=6, gain=1.0, env_slope=0.45, noise=0.35, click=0.5, slope=0.1),
                 Shaping(vol=vol_env(0, 0.5, 1.0, 0.2)), [], "FX")


def riser(length: float) -> Patch:
    """Band-passed noise sweeping up over `length` seconds, swelling in."""
    return Patch(TripleOsc([Osc("noise", 100)]),
                 Shaping(vol=vol_env(attack=length, decay=0.05, sustain=1.0, release=0.05), filter="sv_bandpass", cutoff=300,
                         resonance=0.8, cut_env=Env(amount=1.0, attack=length, decay=0.1, sustain=1.0, release=0.05)),
                 [], "FX", db=12)


def pulse_pluck(cutoff: float | Param = 700.0, echo: float = 0.0) -> Patch:
    """A muted, plucked saw for pulses and arpeggios; echo: delay time in seconds (0 = none)."""
    oscs = [Osc("saw", 60), Osc("triangle", 50, coarse=12)]
    shaping = Shaping(vol=vol_env(0.002, 0.25, 0.0, 0.15), filter="lowpass2x", cutoff=cutoff, resonance=0.9,
                      cut_env=Env(amount=0.3, decay=0.12, sustain=0.0))
    effects = [Delay(echo, 0.35, wet=0.25)] if echo else []
    return Patch(TripleOsc(oscs), shaping, effects, "Keys")


def mallet_keys(hardness: float = 45.0) -> Patch:
    return Patch(Mallets("vibraphone", hardness=hardness, position=50, vib_gain=0, vib_freq=0, stick_mix=40),
                 Shaping(vol=vol_env(0.0, 3.0, 1.0, 1.5)), [Eq(hp=120)], "Keys")


def felt_piano() -> Patch:
    """A soft, piano-like tone: a sine with a quiet octave and twelfth, a hammer of phase modulation."""
    oscs = [Osc("sine", 100), Osc("sine", 22, coarse=12), Osc("triangle", 10, coarse=19)]
    shaping = Shaping(vol=vol_env(0.003, 2.2, 0.0, 1.2), filter="lowpass", cutoff=2600, resonance=0.5,
                      cut_env=Env(amount=0.25, decay=0.3, sustain=0.0))
    return Patch(TripleOsc(oscs, "mix", "pm"), shaping, [], "Keys")


def bell(decay: float = 3.5) -> Patch:
    """A distant bell: FM at a 3.5:1 ratio with a long decay."""
    oscs = [Osc("sine", 100), Osc("sine", 45, coarse=21, fine_l=69, fine_r=66)]
    shaping = Shaping(vol=vol_env(0.002, decay * 0.3, 0.25, decay))
    return Patch(TripleOsc(oscs, "pm"), shaping, [], "Keys")


def tick_block(cutoff: float = 2200.0) -> Patch:
    """A woodblock-like tick for clock pulses."""
    oscs = [Osc("sine", 100), Osc("noise", 30)]
    shaping = Shaping(vol=vol_env(0.0, 0.04, 0.0, 0.03), filter="sv_bandpass", cutoff=cutoff, resonance=1.4)
    return Patch(TripleOsc(oscs), shaping, [], "Drums", db=6)


def heartbeat() -> Patch:
    return Patch(Kicker(60, 36, 150, dist=8, gain=1.0, env_slope=0.35, noise=0.05, click=0.05, slope=0.08),
                 Shaping(vol=vol_env(0, 0.5, 1.0, 0.05), filter="lowpass", cutoff=420), [], "Low")


# --------------------------------------------------------------------------------------------------
# Song: tracks, notes in bars and beats, sections, buses


GROUP_SENDS = {  # group: (hall send, room send)
    "Drums": (0.18, 0.25), "Low": (0.06, 0.0), "Strings": (0.32, 0.0), "Brass": (0.28, 0.05), "Choir": (0.45, 0.0),
    "Keys": (0.4, 0.0), "FX": (0.35, 0.0),
}


class Song:
    def __init__(self, name: str, file: str, cue: str, bpm: float, bars: int, notes: str, hall: float = 0.86,
                 hall_color: float = 5500.0, sections: list[tuple[int, str]] | None = None, loop: bool = True):
        self.project = Project(name, bpm, notes)
        self.name, self.file, self.cue, self.bpm, self.bars, self.loop = name, file, cue, bpm, bars, loop
        self.sections = sections or [(1, "A")]
        self.tracks: dict[str, tuple] = {}
        hall_ch = self.project.bus("Hall", [ReverbSC(hall, hall_color, wet=1.0), Eq(hp=120)])
        room_ch = self.project.bus("Room", [ReverbSC(0.6, 7000, wet=1.0), Eq(hp=200)])
        self.groups: dict[str, int] = {}
        for group, (h, r) in GROUP_SENDS.items():
            ch = self.project.bus(group, [])
            if h:
                self.project.send(ch, hall_ch, h)
            if r:
                self.project.send(ch, room_ch, r)
            self.groups[group] = ch
        # master: tame the low end, open the presence range, then glue with a gentle compressor
        self.project.fx[0].effects = [
            Eq(hp=28, low_shelf=(120, -5), high_shelf=(3500, 4), peaks=[(2200, 3, 1.5), (300, -2, 1.2)]),
            CalfCompressor(threshold=0.25, ratio=2.5, attack_ms=15, release_ms=180, makeup=1.0),
        ]
        self.length_ticks = bars * TICKS_PER_BAR

    def track(self, name: str, patch: Patch, db: float = 0.0, pan: float = 0.0) -> str:
        """A track playing `patch`, turned up or down by `db` (track volume, then Amplifier stages)."""
        total = db + patch.db
        vol = min(200.0, 100 * 10 ** (total / 20))
        extra = total - 20 * math.log10(vol / 100) if total > 6.02 else 0.0
        self.tracks[name] = (patch, [], vol, pan, amp_stages(extra))
        return name

    def note(self, track: str, bar: float, beat: float, beats: float, keys, vel: float = 100.0, pan: float = 0.0,
             bend=None) -> None:
        """Adds notes at `bar` (1-based) + `beat` (0-based, quarter notes), `beats` long."""
        pos = int(round((bar - 1) * TICKS_PER_BAR + beat * TICKS_PER_BEAT))
        length = max(1, int(round(beats * TICKS_PER_BEAT)))
        for key in ([keys] if isinstance(keys, int) else keys):
            self.tracks[track][1].append(Note(key, pos, length, vel, pan, bend))

    def pattern(self, track: str, bar: int, steps: str, key: int, vel: float = 100.0, accent: float = 1.25,
                step: float = 0.25, beats: float | None = None) -> None:
        """A drum/ostinato line from a string, one character per step: 'x' hit, 'X' accent, '.' rest."""
        for i, ch in enumerate(steps):
            if ch in "xX":
                self.note(track, bar, i * step, beats or step, key, min(200, vel * (accent if ch == "X" else 1.0)))

    def automate(self, param: Param, points: list[tuple[float, float]], curve: str = "linear") -> None:
        """points: (bar, value) with fractional bars; must end where it starts for a loop."""
        self.project.automate(param, [(int(round((b - 1) * TICKS_PER_BAR)), v) for b, v in points], curve=curve,
                              name=f"{self.cue} automation")

    def write(self) -> Project:
        starts = [s for s, _ in self.sections] + [self.bars + 1]
        for name, (patch, notes, vol, pan, gain) in self.tracks.items():
            if not notes:
                continue
            patterns = []
            for (s, label), e in zip(self.sections, starts[1:]):
                lo, hi = (s - 1) * TICKS_PER_BAR, (e - 1) * TICKS_PER_BAR
                inside = [Note(n.key, n.pos - lo, n.length, n.vol, n.pan, n.bend) for n in notes if lo <= n.pos < hi]
                if inside:
                    patterns.append(Pattern(lo, hi - lo, inside, f"{name} {label}"))
            self.project.track(name, patch.instrument, patch.shaping, vol=vol, pan=pan,
                               fx_channel=self.groups[patch.group], effects=patch.effects + gain, patterns=patterns)
        self.project.length_ticks = self.length_ticks
        return self.project

    def cue_info(self, lufs: float = -16.0, cycles: int = 2) -> Cue:
        seconds = self.bars * 4 * 60.0 / self.bpm
        return Cue(self.cue, self.file, self.name, 0.0, seconds, loop=self.loop, lufs=lufs, cycles=cycles if self.loop else 1,
                   period=4 * 60.0 / self.bpm, bpm=self.bpm, bars=self.bars, mono=False, trim=not self.loop)


# --------------------------------------------------------------------------------------------------
# Combat1: 100 BPM, D minor. Acts I-II: low drums, a bass ostinato, restrained.


def combat1() -> tuple:
    s = Song("music_combat1", "Music_Combat", "Combat1", 100, 32,
             "Combat1 - 100 BPM, 32 bars, D minor. Acts I-II. Form: A (1-8) taiko and bass ostinato under a dark "
             "string bed; A' (9-16) spiccato strings and the horn motif; B (17-24) the progression climbs (Bb-C-Dm-Eb) "
             "and the strings open; breakdown (25-28) on a pulse; build (29-32) a taiko roll and a riser back into "
             "bar 1.",
             sections=[(1, "A"), (9, "A2"), (17, "B"), (25, "break"), (29, "build")])
    rng = random.Random(1)
    cut = Param(700.0)
    s.track("strings", strings_pad(cut, attack=0.5), db=-10.5)
    s.track("spiccato", spiccato(850), db=4)
    s.track("horns", brass(420, attack=0.08), db=-6.5)
    s.track("bass", bass(340), db=6)
    s.track("taiko", taiko(), db=-0.5)
    s.track("taiko skin", skin(800), db=0)
    s.track("low tom", tom(), db=-5)
    s.track("shaker", shaker(), db=-6)
    s.track("rim", snare(), db=-4)
    s.track("metal", metal_hit(1.6), db=-2.5)
    s.track("riser", riser(4 * 2.4 - 0.3), db=-8)
    s.track("boom", boom(), db=-6.5)
    prog_a = ["Dm", "Dm", "Bb", "Bb", "Gm", "Gm", "Asus4", "A"]
    prog_b = ["Bb", "Bb", "C", "C", "Dm", "Dm", "Eb", "A"]
    prog = prog_a + prog_a + prog_b + ["Dm", "Dm", "Bb", "A"] + ["Dm", "Dm", "Bb", "A"]
    ostinato = [0, 0, 12, 0, 7, 0, 10, 7]  # eighths, relative to the chord root
    for bar in range(1, 33):
        c = prog[bar - 1]
        r = root(c, 36 if chord(c)[0] < 5 else 24)  # D2 .. E2 or F1 .. B1
        section_break = 25 <= bar <= 28
        # strings: whole-bar chords, re-struck every two bars
        if bar % 2 == 1 or bar >= 25:
            span = 2 if bar < 25 else 1
            s.note("strings", bar, 0, 4 * span - 0.1, close(c, 50, 4), vel=70 if bar < 17 else 85)
        # bass ostinato (held notes in the breakdown)
        if section_break:
            s.note("bass", bar, 0, 3.9, r, 80)
        else:
            for i, step in enumerate(ostinato):
                # the seventh is diatonic to D minor: a minor 7th over Dm, Gm and C, a 6th over Bb, the
                # octave over the dominant A and the borrowed Eb
                if c in ("Asus4", "A", "Eb"):
                    step = [0, 0, 12, 0, 7, 0, 12, 7][i]
                elif c == "Bb" and step == 10:
                    step = 9
                s.note("bass", bar, i * 0.5, 0.45, r + step, 95 if i % 2 == 0 else 75)
        # drums
        if bar <= 24:
            s.pattern("taiko", bar, "x.....x.x.......", 60, vel=100 if bar % 2 else 85)
            s.note("taiko skin", bar, 0, 0.25, 60, 80)
            if bar > 8:
                s.pattern("shaker", bar, "x.x.x.x.x.x.x.x.", 60, vel=60)
                s.pattern("rim", bar, "....x.......x...", 60, vel=70)
            if bar in (8, 16, 24):
                for i, key in enumerate((50, 48, 45, 43)):
                    s.note("low tom", bar, 2 + i * 0.5, 0.5, key, 90 + 5 * i)
        elif section_break:
            s.note("taiko", bar, 0, 1, 60, 70)
            s.pattern("shaker", bar, "x...x...x...x...", 60, vel=45)
        else:  # build: the taiko roll grows into the loop point
            density = {29: "x...x...x...x...", 30: "x.x.x.x.x.x.x.x.", 31: "xxxxxxxxxxxxxxxx", 32: "xxxxxxxxxxxxxxxx"}[bar]
            for i, ch in enumerate(density):
                if ch == "x":
                    s.note("taiko", bar, i * 0.25, 0.25, 60, 55 + 50 * ((bar - 29) * 16 + i) / 64)
            s.pattern("rim", bar, "....x.......x..." if bar < 31 else "..x...x...x.x.xx", 60, vel=70 + 8 * (bar - 29))
        if bar in (1, 17):
            s.note("metal", bar, 0, 2, 50, 90)
            s.note("boom", bar, 0, 4, 60, 90)
        # spiccato: off-beat eighths on the chord in A2 and B
        if 9 <= bar <= 24:
            tones = close(c, 57, 3)
            for i in range(8):
                if i % 2 == 1 or bar >= 17:
                    s.note("spiccato", bar, i * 0.5, 0.4, tones[(i // 2) % 3], 70 if i % 2 else 55)
    # the horn motif D E F E | D C D, stated twice in A2 (the second time turning to the C# of the A
    # chord), then sequenced up over Bb-C and F-A over Dm-Eb-A in B, ending on the leading tone
    horn_lines = [
        [(9, 0, 2, 50), (9, 2, 1, 52), (9, 3, 1, 53), (10, 0, 2, 52), (10, 2, 1, 50), (10, 3, 1, 48), (11, 0, 6, 50)],
        [(13, 0, 2, 50), (13, 2, 1, 52), (13, 3, 1, 53), (14, 0, 2, 52), (14, 2, 1, 50), (14, 3, 1, 48), (15, 0, 4, 50),
         (16, 0, 2, 49), (16, 2, 2, 52)],
        [(17, 0, 2, 55), (17, 2, 1, 57), (17, 3, 1, 58), (18, 0, 2, 57), (18, 2, 1, 55), (18, 3, 1, 53), (19, 0, 6, 55)],
        [(21, 0, 2, 53), (21, 2, 1, 55), (21, 3, 1, 57), (22, 0, 2, 55), (22, 2, 1, 53), (22, 3, 1, 52), (23, 0, 4, 55),
         (24, 0, 2, 52), (24, 2, 2, 49)],
    ]
    for line in horn_lines:
        for bar, beat, dur, key in line:
            s.note("horns", bar + beat // 4, beat % 4, dur - 0.1, key, 75 + rng.randint(0, 10))
    s.note("riser", 29, 0, 4 * 4 - 0.2, 60, 100)
    s.automate(cut, [(1, 700), (9, 900), (17, 1500), (24.9, 2600), (25, 1100), (29, 900), (32.9, 700), (33, 700)])
    return s.write(), [s.cue_info()]


def roll(s: Song, track: str, bar: int, key: int, v0: float, v1: float, steps: int = 16, start: float = 0.0,
         length: float = 4.0) -> None:
    """A roll of `steps` even hits over `length` beats, crescendoing from v0 to v1."""
    for i in range(steps):
        s.note(track, bar, start + i * length / steps, length / steps, key, v0 + (v1 - v0) * i / max(1, steps - 1))


def tom_fill(s: Song, bar: int, keys=(52, 50, 47, 45, 43, 40), start: float = 2.0) -> None:
    for i, key in enumerate(keys):
        s.note("toms", bar, start + i * (4 - start) / len(keys), 0.4, key, 85 + 6 * i)


def sixteenths(s: Song, track: str, bar: int, tones: list[int], vel: float, accent_every: int = 4, figure=None,
               gate: float = 0.22) -> None:
    """A 16th-note ostinato cycling through `tones` (or following `figure`, indices into tones)."""
    figure = figure or list(range(len(tones)))
    for i in range(16):
        key = tones[figure[i % len(figure)] % len(tones)]
        s.note(track, bar, i * 0.25, gate, key, vel * (1.2 if i % accent_every == 0 else 1.0))


# --------------------------------------------------------------------------------------------------
# Combat2: 110 BPM, E minor with a Phrygian F. Acts III-IV: denser drums, distorted bass, spiccato.


def combat2() -> tuple:
    s = Song("music_combat2", "Music_Combat", "Combat2", 110, 32,
             "Combat2 - 110 BPM, 32 bars, E minor (with the Phrygian F). Acts III-IV. A (1-8) distorted bass gallop and "
             "16th spiccato over taiko; A2 (9-16) snare and hats join, horn swells, the F chord darkens it; B (17-24) the "
             "horns take the E-G-F#-E-B motif in octaves over a kick on every beat; breakdown (25-28) on F; build "
             "(29-32) a snare roll and a riser back into bar 1.",
             sections=[(1, "A"), (9, "A2"), (17, "B"), (25, "break"), (29, "build")])
    cut = Param(900.0)
    s.track("strings", strings_pad(cut, attack=0.4), db=-13)
    s.track("spiccato", spiccato(1000, 0.1), db=2)
    s.track("horns", brass(480, attack=0.06), db=-7)
    s.track("bass", bass(420, drive=6.0, decay=0.2), db=-3)
    s.track("taiko", taiko(150, 55, 420), db=-1)
    s.track("taiko skin", skin(900), db=0)
    s.track("kick", kick(), db=-6)
    s.track("snare", snare(), db=-6)
    s.track("hats", hat(0.025), db=-8)
    s.track("toms", tom(), db=-5)
    s.track("metal", metal_hit(1.4), db=-3)
    s.track("riser", riser(4 * 60 / 110 * 4 - 0.3), db=-8)
    s.track("boom", boom(), db=-6)
    prog = (["Em", "Em", "C", "C", "Am", "Am", "B7sus4", "B"] + ["Em", "F", "Em", "D", "C", "Am", "B", "B"]
            + ["C", "D", "Em", "Em", "C", "D", "B", "B"] + ["Em", "Em", "F", "F"] + ["C", "C", "B", "B"])
    gallop = "x.xxx.xxx.xxx.x."
    for bar in range(1, 33):
        c = prog[bar - 1]
        r = root(c, 24) if chord(c)[0] >= 4 else root(c, 36)  # E1..B1 or C2..D#2
        brk, bld = 25 <= bar <= 28, bar >= 29
        if brk:
            s.note("bass", bar, 0, 3.9, r, 85)
        else:
            for i, ch in enumerate(gallop):
                if ch == "x":
                    octave = 12 if i in (6, 14) and not bld else 0
                    s.note("bass", bar, i * 0.25, 0.22, r + octave, 100 if i % 4 == 0 else 80)
        if bar % 2 == 1 or brk:
            s.note("strings", bar, 0, (4 if brk else 8) - 0.1, close(c, 52, 4), 75 if bar < 17 else 88)
        tones = close(c, 52, 3)
        if not brk:
            sixteenths(s, "spiccato", bar, tones + [tones[0] + 12], 70 if bar < 17 else 82, figure=[0, 1, 2, 1, 0, 1, 3, 1])
        else:
            for i in range(8):
                s.note("spiccato", bar, i * 0.5, 0.2, close(c, 64, 2)[i % 2], 45)
        # drums
        if not brk and not bld:
            s.pattern("taiko", bar, "x.....x.x...x...", 60, vel=100)
            s.pattern("taiko skin", bar, "x.......x.......", 60, vel=80)
            if bar >= 9:
                s.pattern("snare", bar, "....x.......x...", 60, vel=95)
                s.pattern("hats", bar, "xxxxxxxxxxxxxxxx", 60, vel=55, accent=1.6)
            if bar >= 17:
                s.pattern("kick", bar, "x...x...x...x...", 60, vel=100)
            if bar in (8, 16, 24):
                tom_fill(s, bar)
        elif brk:
            s.pattern("kick", bar, "x.......x.......", 60, vel=80)
            s.pattern("hats", bar, "..x...x...x...x.", 60, vel=40)
        else:
            s.pattern("taiko", bar, "x...x...x...x...", 60, vel=80 + 6 * (bar - 29))
            roll(s, "snare", bar, 60, 40 + 20 * (bar - 29), 60 + 20 * (bar - 29), steps=8 if bar < 31 else 16)
            if bar == 32:
                tom_fill(s, bar, start=2.5)
        if bar in (1, 9, 17):
            s.note("metal", bar, 0, 2, 52, 95)
            s.note("boom", bar, 0, 4, 60, 85)
    # horn swells in A2: long tones on the root and fifth
    for bar in range(9, 17, 2):
        c = prog[bar - 1]
        s.note("horns", bar, 0, 7.8, [root(c, 48), root(c, 48) + 7], 70)
    # the motif in B: E G F# E | B . . . | (again, ending on D# - E)
    motif = [(0, 1.5, 64), (1.5, 0.5, 67), (2, 1, 66), (3, 1, 64), (4, 4, 59)]
    motif2 = [(0, 1.5, 64), (1.5, 0.5, 67), (2, 1, 69), (3, 1, 67), (4, 3, 66), (7, 1, 63)]
    for start, m in ((17, motif), (19, motif2), (21, motif), (23, motif2)):
        for beat, dur, key in m:
            s.note("horns", start + int(beat // 4), beat % 4, dur - 0.08, [key - 12, key], 90)
    s.note("riser", 29, 0, 16 - 0.2, 60, 100)
    s.automate(cut, [(1, 900), (9, 1300), (17, 2200), (24.9, 3000), (25, 800), (29, 800), (32.9, 900), (33, 900)])
    return s.write(), [s.cue_info()]


# --------------------------------------------------------------------------------------------------
# Combat3: 120 BPM, C minor. Act V: relentless, brass-like stabs.


def combat3() -> tuple:
    s = Song("music_combat3", "Music_Combat", "Combat3", 120, 32,
             "Combat3 - 120 BPM, 32 bars, C minor. Act V. Relentless eighth-note kicks and bass under syncopated brass "
             "stabs; A2 (9-16) string tremolo; B (17-24) the choir and a horn line over a Phrygian Db; breakdown "
             "(25-28) stabs and drums only; build (29-32) back into bar 1.",
             sections=[(1, "A"), (9, "A2"), (17, "B"), (25, "break"), (29, "build")])
    cut = Param(1200.0)
    s.track("strings", strings_pad(cut, attack=0.25), db=-14)
    s.track("tremolo", spiccato(1400, 0.08), db=-2)
    s.track("stabs", brass(700, attack=0.012, swell_amt=0.7, release=0.15), db=-6)
    s.track("horn line", brass(520, attack=0.05), db=-8)
    s.track("choir", choir(500), db=-4)
    s.track("bass", bass(480, drive=3.0, decay=0.18), db=-2)
    s.track("kick", kick(), db=-5)
    s.track("taiko", taiko(150, 55, 380), db=-3)
    s.track("snare", snare(), db=-5)
    s.track("hats", hat(0.02), db=-7)
    s.track("toms", tom(), db=-5)
    s.track("metal", metal_hit(1.2), db=-4)
    s.track("riser", riser(4 * 0.5 * 4 - 0.3), db=-8)
    s.track("boom", boom(), db=-6)
    a = ["Cm", "Ab", "Bb", "G", "Cm", "Ab", "Fm", "G"]
    prog = a + a + ["Ab", "Bb", "Cm", "Cm", "Db", "Db", "G", "G"] + ["Cm", "Cm", "Db", "G"] + ["Ab", "Ab", "G", "G"]
    stab_rhythm = "x..x..x...x.x..."
    for bar in range(1, 33):
        c = prog[bar - 1]
        r = root(c, 24) if chord(c)[0] >= 5 else root(c, 36)
        brk, bld = 25 <= bar <= 28, bar >= 29
        for i in range(8):  # bass: eighths, octave on the offbeats
            if brk and i % 4:
                continue
            s.note("bass", bar, i * 0.5, 0.42, r + (12 if i % 2 else 0), 100 if i % 2 == 0 else 78)
        for i, ch in enumerate(stab_rhythm):
            if ch == "x" and (bar >= 5 or i < 8):
                s.note("stabs", bar, i * 0.25, 0.3, close(c, 60, 3), 95 if i == 0 else 82)
        if not brk:
            s.pattern("kick", bar, "x.x.x.x.x.x.x.x.", 60, vel=95)
            s.pattern("snare", bar, "....x.......x...", 60, vel=100)
            s.pattern("taiko", bar, "x.......x.....x.", 60, vel=95)
            if bar >= 9:
                s.pattern("hats", bar, "xxxxxxxxxxxxxxxx", 60, vel=55, accent=1.6)
        else:
            s.pattern("kick", bar, "x...x...x...x...", 60, vel=90)
            s.pattern("taiko", bar, "x.....x.........", 60, vel=90)
        if bar in (8, 16, 24, 32):
            tom_fill(s, bar, keys=(55, 52, 50, 47, 45, 43, 40, 38), start=2.0)
        if bar % 4 == 1 and not brk:
            s.note("metal", bar, 0, 2, 55, 90)
        if bar in (1, 17):
            s.note("boom", bar, 0, 4, 60, 90)
        if bld:
            roll(s, "snare", bar, 60, 45 + 18 * (bar - 29), 65 + 18 * (bar - 29), steps=8 if bar < 31 else 16)
        if bar <= 8 and bar % 2 == 1:
            s.note("strings", bar, 0, 7.9, close(c, 55, 4), 80)
        if 9 <= bar <= 24:
            tones = close(c, 60, 3)
            sixteenths(s, "tremolo", bar, tones, 62, figure=[0, 0, 1, 1, 2, 2, 1, 1], gate=0.2)
        if 17 <= bar <= 24 and bar % 2 == 1:
            s.note("choir", bar, 0, 7.9, close(c, 57, 4), 95)
        if brk:
            s.note("strings", bar, 0, 3.9, close(c, 48, 3), 70)
    # over Ab-Bb-Cm-Cm, then a second line climbing through Db to the G major dominant
    lines = {17: [(0, 2, 72), (2, 1, 75), (3, 1, 74), (4, 3, 72), (7, 1, 67), (8, 2, 68), (10, 2, 70), (12, 4, 67)],
             21: [(0, 2, 72), (2, 1, 73), (3, 1, 75), (4, 3, 72), (7, 1, 68), (8, 2, 67), (10, 2, 71), (12, 4, 74)]}
    for start, line in lines.items():
        for beat, dur, key in line:
            s.note("horn line", start + int(beat // 4), beat % 4, dur - 0.1, [key - 12, key], 92)
    s.note("riser", 29, 0, 16 - 0.2, 60, 100)
    s.automate(cut, [(1, 1200), (9, 1800), (17, 2800), (25, 1400), (32.9, 1200), (33, 1200)])
    return s.write(), [s.cue_info()]


# --------------------------------------------------------------------------------------------------
# Boss: 128 BPM, F minor with Phrygian-dominant colour. Heavy, choir pads, big hits.


def boss() -> tuple:
    s = Song("music_boss", "Music_Combat", "Boss", 128, 32,
             "Boss - 128 BPM, 32 bars, F minor (bVI, bII and a major V). A half-time pulse under a choir; big hits on "
             "every chord change; A2 (9-16) the horn fanfare F-Gb-F-E-F; B (17-24) the choir rises to Bbm and the "
             "drums double; breakdown (25-28) choir and heartbeat; build (29-32) back to the hits.",
             sections=[(1, "A"), (9, "A2"), (17, "B"), (25, "break"), (29, "build")], hall=0.9)
    vowel = Param(500.0)
    s.track("choir", choir(vowel, attack=0.6), db=-2)
    s.track("low strings", spiccato(800, 0.14), db=2)
    s.track("strings", strings_pad(1500, attack=0.6), db=-14)
    s.track("horns", brass(500, attack=0.06), db=-6)
    s.track("bass", bass(360, drive=5.0, decay=0.5), db=-3)
    s.track("kick", kick(), db=-6)
    s.track("snare", snare(), db=-5)
    s.track("taiko", taiko(130, 45, 600), db=-2)
    s.track("taiko skin", skin(700), db=-3)
    s.track("hats", hat(0.03), db=-8)
    s.track("toms", tom(), db=-4)
    s.track("metal", metal_hit(1.8), db=-2)
    s.track("boom", boom(1600), db=-4)
    s.track("heartbeat", heartbeat(), db=0)
    s.track("riser", riser(4 * 60 / 128 * 4 - 0.3), db=-8)
    prog = (["Fm", "Fm", "Db", "Db", "Gb", "Gb", "C", "C"] + ["Fm", "Eb", "Db", "C", "Fm", "Eb", "Db", "C"]
            + ["Bbm", "Bbm", "Gb", "Gb", "Db", "Db", "C", "C"] + ["Fm", "Fm", "Gb", "C"] + ["Db", "Db", "C", "C"])
    for bar in range(1, 33):
        c = prog[bar - 1]
        prev = prog[bar - 2] if bar > 1 else prog[-1]
        r = root(c, 24) if chord(c)[0] >= 5 else root(c, 36)
        brk, bld = 25 <= bar <= 28, bar >= 29
        if c != prev or bar == 1:
            if not brk:
                s.note("boom", bar, 0, 4, 60, 95)
                s.note("metal", bar, 0, 2, 53, 90)
                s.note("taiko", bar, 0, 1, 60, 110)
            s.note("choir", bar, 0, 4 * sum(1 for x in prog[bar - 1 : bar + 3] if x == c and True) - 0.1, close(c, 53, 4),
                   90 if bar < 17 else 105)
        s.note("bass", bar, 0, 1.9 if not brk else 3.9, r, 100)
        if not brk:
            s.note("bass", bar, 2, 1.9, r + (12 if bar % 2 else 0), 85)
            for i in range(8):
                s.note("low strings", bar, i * 0.5, 0.4, root(c, 36) + (0 if i % 4 else 12) if i % 2 == 0 else root(c, 36) + 7, 78)
            s.pattern("kick", bar, "x.........x.....", 60, vel=100)
            s.pattern("snare", bar, "........x.......", 60, vel=110)
            s.pattern("taiko skin", bar, "x.......x.......", 60, vel=70)
            if bar >= 9 and not bld:
                s.pattern("hats", bar, "x.x.x.x.x.x.x.x.", 60, vel=55)
                s.pattern("taiko", bar, "......x.......x.", 60, vel=85)
            if bar >= 17 and not bld:
                s.pattern("kick", bar, "....x.......x...", 60, vel=85)
        else:
            s.pattern("heartbeat", bar, "x..x............" if bar % 2 else "x..x........x..x", 60, vel=100)
            s.note("strings", bar, 0, 3.9, close(c, 41, 3), 70)
        if bar in (8, 16, 24):
            tom_fill(s, bar, keys=(50, 47, 45, 43, 40, 38))
        if bld:
            roll(s, "toms", bar, 41, 60 + 12 * (bar - 29), 80 + 12 * (bar - 29), steps=8 if bar < 31 else 16)
    # the fanfare: root, flat ninth, root, leading tone, root - on F over Fm-Eb, on Db over Db-C (where
    # the held Db is the flat ninth of the C dominant)
    fanfare = [(0, 1, 0), (1, 0.5, 1), (1.5, 0.5, 0), (2, 1, -1), (3, 5, 0)]
    for start, tonic in ((9, 65), (11, 61), (13, 65), (15, 61)):
        for beat, dur, step in fanfare:
            key = tonic + step
            s.note("horns", start + int(beat // 4), beat % 4, dur - 0.08, [key - 12, key], 92)
    for bar in (17, 19, 21, 23):
        for beat in (0, 1.5, 3):
            s.note("horns", bar, beat, 0.4, close(prog[bar - 1], 60, 3), 95)
    s.note("riser", 29, 0, 16 - 0.2, 60, 100)
    s.automate(vowel, [(1, 500), (17, 900), (24.9, 1600), (25, 300), (32.9, 500), (33, 500)])
    return s.write(), [s.cue_info()]


# --------------------------------------------------------------------------------------------------
# Evac: 140 BPM, A minor lifting to C major. Urgent, rising, a hint of hope.


def evac() -> tuple:
    s = Song("music_evac", "Music_Combat", "Evac", 140, 32,
             "Evac - 140 BPM, 32 bars, A minor turning towards C major (vi-IV-I-V). A (1-8) a 16th pulse and four-on-"
             "the-floor drums; A2 (9-16) bass and strings, ending on E; B (17-24) the hopeful theme rises over F-G-Em-Am "
             "and lifts to A major; breakdown (25-28) the pulse alone over F and G with a riser; build (29-32) "
             "Am-F-G-E back into bar 1.",
             sections=[(1, "A"), (9, "A2"), (17, "B"), (25, "break"), (29, "build")])
    cut = Param(800.0)
    s.track("pulse", pulse_pluck(cut), db=-6)
    s.track("strings", strings_pad(1800, attack=0.3), db=-12)
    s.track("theme", brass(650, attack=0.04, swell_amt=0.5), db=-6)
    s.track("bass", bass(500, drive=2.5, decay=0.18), db=-2)
    s.track("kick", kick(), db=-7)
    s.track("snare", snare(), db=-6)
    s.track("hats", hat(0.02), db=-7)
    s.track("taiko", taiko(150, 55, 360), db=-4)
    s.track("toms", tom(), db=-5)
    s.track("metal", metal_hit(1.0), db=-6)
    s.track("riser", riser(4 * 60 / 140 * 8 - 0.3), db=-8)
    s.track("boom", boom(), db=-6)
    prog = (["Am", "Am", "F", "F", "C", "C", "G", "G"] + ["Am", "F", "C", "G", "Am", "F", "G", "E"]
            + ["F", "G", "Em", "Am", "F", "G", "Asus4", "A"] + ["F", "F", "G", "G"] + ["Am", "F", "G", "E"])
    for bar in range(1, 33):
        c = prog[bar - 1]
        r = root(c, 36) if chord(c)[0] < 5 else root(c, 24)
        brk, bld = 25 <= bar <= 28, bar >= 29
        tones = close(c, 64 if bar < 17 else 69, 3)
        sixteenths(s, "pulse", bar, tones + [tones[0] + 12], 70 if not brk else 60, figure=[0, 1, 2, 3, 2, 1, 2, 0])
        if not brk:
            if bar >= 9:
                for i in range(8):
                    s.note("bass", bar, i * 0.5, 0.42, r + (12 if i in (3, 7) else 0), 95 if i % 2 == 0 else 80)
            s.pattern("kick", bar, "x...x...x...x...", 60, vel=100)
            s.pattern("hats", bar, "..x...x...x...x." if bar < 9 else "xxxxxxxxxxxxxxxx", 60, vel=55, accent=1.5)
            if bar >= 9:
                s.pattern("snare", bar, "....x.......x...", 60, vel=100)
            if bar >= 17:
                s.pattern("taiko", bar, "x.....x...x.....", 60, vel=90)
        else:
            s.note("bass", bar, 0, 3.9, r, 70)
        if bar >= 9 and (bar % 2 == 1 or bar >= 17):
            s.note("strings", bar, 0, (8 if bar < 17 else 4) - 0.1, close(c, 57, 4), 85)
        if bar in (8, 16, 24):
            tom_fill(s, bar)
        if bar in (1, 17):
            s.note("metal", bar, 0, 2, 57, 85)
            s.note("boom", bar, 0, 4, 60, 80)
        if bld:
            s.pattern("kick", bar, "x...x...x...x...", 60, vel=100)
            roll(s, "snare", bar, 60, 40 + 18 * (bar - 29), 60 + 18 * (bar - 29), steps=8 if bar < 31 else 16)
            s.pattern("hats", bar, "xxxxxxxxxxxxxxxx", 60, vel=55)
    # the theme: a rising line that reaches higher each phrase (A C E | D C B | C D E | G . .)
    theme = [(0, 1, 69), (1, 1, 72), (2, 2, 76), (4, 1.5, 74), (5.5, 0.5, 72), (6, 2, 71), (8, 1, 72), (9, 1, 74),
             (10, 2, 76), (12, 4, 79)]
    lift = [(0, 1, 72), (1, 1, 76), (2, 2, 79), (4, 1.5, 77), (5.5, 0.5, 76), (6, 2, 74), (8, 2, 76), (10, 2, 78),
            (12, 4, 81)]
    for start, line in ((17, theme), (21, lift)):
        for beat, dur, key in line:
            s.note("theme", start + int(beat // 4), beat % 4, dur - 0.08, [key - 12, key], 92)
    s.note("riser", 25, 0, 32 - 0.2, 60, 100)
    s.automate(cut, [(1, 800), (9, 1100), (17, 1700), (24.9, 2300), (25, 900), (28.9, 2400), (29, 1100), (32.9, 800), (33, 800)])
    return s.write(), [s.cue_info()]


# --------------------------------------------------------------------------------------------------
# Music.ogg: the lobby, the quiet stretches and the stingers


def lobby() -> tuple:
    """70 BPM, 20 bars (68.6 s), B minor. Sparse and melancholic."""
    s = Song("music_lobby", "Music", "Lobby", 70, 20,
             "Lobby - 70 BPM, 20 bars, B minor. A cold pad (Bm - G - D - A, Em - G - F#sus4 - F#) under a soft "
             "vibraphone melody with space around it; a distant bell every four bars; bars 17-20 thin out and lead back "
             "to the first bar.", sections=[(1, "A"), (9, "B"), (17, "coda")], hall=0.92, hall_color=4500)
    cut = Param(700.0)
    s.track("pad", strings_pad(cut, attack=1.8, release=2.5), db=-14)
    s.track("vibes", mallet_keys(40), db=4)
    s.track("piano", felt_piano(), db=-6)
    s.track("bell", bell(4.0), db=-16)
    s.track("drone", drone(220), db=-16)
    prog = ["Bm", "Bm", "G", "G", "D", "D", "A", "A", "Em", "Em", "G", "G", "Bm", "Bm", "F#sus4", "F#", "Bm", "G", "Em",
            "F#sus4"]
    for bar in range(1, 21):
        c = prog[bar - 1]
        if bar == 1 or prog[bar - 2] != c:
            span = 2 if bar < 17 and bar < 20 and prog[bar] == c else 1
            s.note("pad", bar, 0, 4 * span - 0.1, close(c, 50, 4), 70)
        if bar % 4 == 1:
            s.note("drone", bar, 0, 16 - 0.1 if bar < 17 else 16 - 0.1, [35, 42], 70)
        if bar % 4 == 1:
            s.note("bell", bar, 0, 4, [71] if bar % 8 == 1 else [66], 70)
    # the melody: a falling, questioning figure; answered lower; then left hanging on the 2nd
    melody = [
        (1, 1.0, 74, 1.0), (1, 2.0, 73, 1.0), (1, 3.0, 71, 3.0), (3, 0.0, 74, 1.0), (3, 1.0, 76, 1.0), (3, 2.0, 74, 2.0),
        (4, 0.0, 71, 3.0), (5, 1.0, 73, 1.0), (5, 2.0, 69, 2.0), (6, 0.0, 66, 3.5), (7, 1.0, 69, 1.0), (7, 2.0, 73, 2.0),
        (8, 0.0, 76, 3.0), (9, 1.0, 71, 1.0), (9, 2.0, 67, 2.0), (10, 0.0, 66, 2.0), (10, 2.0, 64, 2.0),
        (11, 1.0, 71, 1.0), (11, 2.0, 74, 2.0), (12, 0.0, 71, 3.0), (13, 1.0, 74, 1.0), (13, 2.0, 73, 1.0),
        (13, 3.0, 71, 2.0), (14, 1.0, 66, 3.0), (15, 1.0, 71, 1.0), (15, 2.0, 73, 1.0), (15, 3.0, 70, 3.0),
        (17, 2.0, 74, 2.0), (18, 0.0, 71, 4.0), (19, 2.0, 67, 2.0), (20, 0.0, 73, 3.5),
    ]
    rng = random.Random(70)
    for bar, beat, key, dur in melody:
        s.note("vibes", bar, beat, dur, key, 70 + rng.randint(-8, 8))
        if bar in (5, 6, 13, 14):  # the piano doubles the melody an octave down in places
            s.note("piano", bar, beat, dur, key - 12, 55)
    s.automate(cut, [(1, 700), (9, 1000), (13, 1300), (17, 900), (20.9, 700), (21, 700)])
    return s.write(), [s.cue_info()]


def calm() -> tuple:
    """72 BPM, 14 bars (46.7 s): a low drone, a slow ticking pulse, unease."""
    s = Song("music_calm", "Music", "Calm", 72, 14,
             "Calm - 72 BPM, 14 bars, D. Travelling between beacons: a low D drone, a clock-like tick-tock, a minor "
             "second that swells and fades, a far bell, and a low breath of strings.",
             sections=[(1, "A"), (8, "B")], hall=0.9, hall_color=4000)
    cut = Param(240.0)
    s.track("drone", drone(cut, lfo_hz=0.05), db=-12)
    s.track("tick", tick_block(2400), db=-12)
    s.track("tock", tick_block(1700), db=-13)
    s.track("cluster", strings_pad(900, attack=3.0, release=3.0), db=-16)
    s.track("bell", bell(5.0), db=-18)
    s.track("low strings", strings_pad(500, attack=2.0, release=2.5), db=-12)
    s.track("pulse", heartbeat(), db=-14)
    s.note("drone", 1, 0, 14 * 4 - 0.1, [26, 38, 45], 80)
    for bar in range(1, 15):
        for beat in range(4):
            s.note("tick" if beat % 2 == 0 else "tock", bar, beat, 0.2, 84 if beat % 2 == 0 else 79, 70 if beat else 85)
        if bar % 2 == 1:
            s.note("pulse", bar, 0, 0.5, 60, 70)
    for bar, keys in ((2, [62, 63]), (6, [65, 66]), (10, [62, 63]), (12, [69, 70])):
        s.note("cluster", bar, 0, 8 - 0.5, keys, 75)
    s.note("bell", 4, 2, 4, 74, 70)
    s.note("bell", 11, 0, 4, 69, 60)
    for bar, keys in ((1, [38, 45]), (5, [37, 44]), (9, [38, 46]), (13, [38, 45])):
        s.note("low strings", bar, 0, 16 - 0.5 if bar < 13 else 8 - 0.5, keys, 70)
    s.automate(cut, [(1, 240), (5, 380), (8, 300), (11, 420), (14.9, 240), (15, 240)])
    return s.write(), [s.cue_info()]


def supply() -> tuple:
    """90 BPM, 16 bars (42.7 s): tense but calmer, a muted pulse."""
    s = Song("music_supply", "Music", "Supply", 90, 16,
             "Supply - 90 BPM, 16 bars, A minor. A muted kick on one and three, a plucked arpeggio with an echo, a "
             "suspended pad (Am - Fmaj7 - Dm - Esus4), the strings rising in bars 9-16.",
             sections=[(1, "A"), (9, "B")], hall=0.85)
    cut = Param(600.0)
    s.track("pulse", heartbeat(), db=-6)
    s.track("arp", pulse_pluck(cut, echo=60 / 90 * 0.75), db=-6)
    s.track("pad", strings_pad(1200, attack=1.0, release=1.5), db=-12)
    s.track("bass", bass(260, decay=0.6), db=-6)
    s.track("shaker", shaker(), db=-14)
    prog = ["Am", "Am", "Fmaj7", "Fmaj7", "Dm", "Dm", "Esus4", "E"] * 2
    for bar in range(1, 17):
        c = prog[bar - 1]
        tones = close(c, 57, 4)
        s.pattern("pulse", bar, "x.......x.......", 60, vel=90)
        if bar % 2 == 1:
            s.note("pad", bar, 0, 8 - 0.2, close(c, 52, 3), 70 if bar < 9 else 82)
            s.note("bass", bar, 0, 8 - 0.2, root(c, 36) if chord(c)[0] < 7 else root(c, 24), 80)
        for i in range(8):
            s.note("arp", bar, i * 0.5, 0.4, tones[[0, 1, 2, 3, 2, 1, 3, 1][i]] + (12 if bar >= 9 and i % 4 == 3 else 0), 75)
        if bar >= 9:
            s.pattern("shaker", bar, "..x...x...x...x.", 60, vel=60)
    s.automate(cut, [(1, 600), (9, 900), (15, 1300), (16.9, 600), (17, 600)])
    return s.write(), [s.cue_info()]


def stalker() -> tuple:
    """56 BPM, 6 bars (25.7 s): a dissonant low cluster and a slow heartbeat."""
    s = Song("music_stalker", "Music", "Stalker", 56, 6,
             "Stalker - 56 BPM, 6 bars. A low cluster (B, C, F) swelling under a slow heartbeat, with a high, thin "
             "minor-second shimmer coming and going.", sections=[(1, "A")], hall=0.9, hall_color=3500)
    cut = Param(200.0)
    s.track("cluster", drone(cut, lfo_hz=0.08), db=-6)
    s.track("heartbeat", heartbeat(), db=-2)
    s.track("shimmer", strings_pad(3000, attack=2.5, release=2.5), db=-22)
    s.track("sub", drone(120, lfo_hz=0.1), db=-14)
    s.note("cluster", 1, 0, 24 - 0.1, [23, 24, 29, 35], 85)
    for bar in range(1, 7):
        for beat in range(4):
            s.note("heartbeat", bar, beat, 0.3, 60, 95)
            s.note("heartbeat", bar, beat + 0.3, 0.3, 60, 70)
    s.note("shimmer", 2, 0, 6, [83, 84], 60)
    s.note("shimmer", 5, 0, 6, [82, 83], 60)
    s.note("sub", 3, 0, 8, [23, 24], 80)  # a sub swell under the middle bars
    s.automate(cut, [(1, 200), (3, 340), (4, 260), (6, 380), (6.9, 200), (7, 200)])
    return s.write(), [s.cue_info()]


def stinger(name: str, cue: str, bpm: float, bars: int, notes: str) -> Song:
    return Song(f"music_{name}", "Music", cue, bpm, bars, notes, hall=0.88, loop=False)


def act_start() -> tuple:
    """About 6 s: an impact, a riser, and a hit."""
    s = stinger("act_start", "ActStart", 120, 3, "ActStart - an impact, a four-second riser and a big hit (D minor).")
    s.track("boom", boom(1800), db=-2)
    s.track("metal", metal_hit(2.0), db=-2)
    s.track("riser", riser(4.2), db=-4)
    s.track("rise", brass(300, attack=3.5, swell_amt=0.9, release=0.2), db=-10)
    s.track("taiko", taiko(), db=-2)
    s.track("hit", brass(900, attack=0.01, swell_amt=0.7, release=1.2), db=-6)
    s.track("strings", strings_pad(2200, attack=0.01, release=1.5), db=-8)
    s.note("boom", 1, 0, 4, 60, 100)
    s.note("metal", 1, 0, 2, 50, 90)
    s.note("riser", 1, 0.5, 8.4, 60, 100)
    s.note("rise", 1, 0.6, 8.3, [38, 45], 80, bend=[(0, 0.0), (int(8.3 * TICKS_PER_BEAT), 12.0)])
    roll(s, "taiko", 2, 60, 40, 100, steps=16, start=1.0, length=3.0)
    s.note("boom", 3, 1, 4, 60, 110)
    s.note("taiko", 3, 1, 1, 60, 120)
    s.note("metal", 3, 1, 2, 53, 100)
    s.note("hit", 3, 1, 2.5, close("Dm", 50, 4) + [38], 110)
    s.note("strings", 3, 1, 2.5, close("Dm", 62, 3) + [50], 100)
    s.length_ticks = 5 * TICKS_PER_BAR
    c = s.cue_info()
    c.length = 6.5
    return s.write(), [c]


def act_clear() -> tuple:
    """About 4 s: a low swell resolving."""
    s = stinger("act_clear", "ActClear", 60, 1, "ActClear - a low swell on Dsus2 resolving to D minor, released.")
    s.track("pad", strings_pad(1200, attack=1.2, release=1.8), db=-6)
    s.track("low", drone(400), db=-8)
    s.track("bell", bell(3.0), db=-14)
    s.note("pad", 1, 0, 1.6, close("Dsus2", 50, 4), 85)
    s.note("pad", 1, 1.6, 1.2, close("Dm", 50, 4), 85)
    s.note("low", 1, 0, 2.8, [26, 38], 90)
    s.note("bell", 1, 1.6, 2, 74, 70)
    s.length_ticks = 2 * TICKS_PER_BAR
    c = s.cue_info()
    c.length = 4.6
    return s.write(), [c]


def victory() -> tuple:
    """About 10 s: weary triumph."""
    s = stinger("victory", "Victory", 76, 3, "Victory - a slow horn chorale (Bb - F/A - Gm - Eb - Bb), weary rather than "
                "bright, over strings and a soft timpani roll.")
    s.track("horns", brass(700, attack=0.25, swell_amt=0.5, release=1.0), db=-6)
    s.track("strings", strings_pad(2000, attack=0.6, release=2.0), db=-8)
    s.track("taiko", taiko(110, 48, 600), db=-8)
    s.track("bell", bell(4.0), db=-16)
    chords = [(1, 0, 2, "Bb", 46), (1, 2, 2, "F", 45), (2, 0, 2, "Gm", 43), (2, 2, 2, "Eb", 39), (3, 0, 4, "Bb", 46)]
    for bar, beat, dur, c, bass_note in chords:
        s.note("horns", bar, beat, dur - 0.05, close(c, 58, 3) + [bass_note], 90)
        s.note("strings", bar, beat, dur - 0.05, close(c, 65, 3), 80)
    roll(s, "taiko", 2, 60, 30, 80, steps=12, start=1.0, length=3.0)
    s.note("taiko", 3, 0, 1, 60, 100)
    s.note("bell", 3, 0, 4, 70, 70)
    s.length_ticks = 4 * TICKS_PER_BAR
    c = s.cue_info()
    c.length = 10.5
    return s.write(), [c]


def defeat() -> tuple:
    """About 8 s: falling, dark."""
    s = stinger("defeat", "Defeat", 60, 2, "Defeat - a chromatic line falling in the low strings and horns to a low "
                "cluster, a last metal hit and a drone dying away.")
    s.track("strings", strings_pad(900, attack=0.3, release=2.5), db=-6)
    s.track("horns", brass(380, attack=0.2, swell_amt=0.4, release=1.5), db=-10)
    s.track("boom", boom(2500), db=-6)
    s.track("metal", metal_hit(3.0), db=-6)
    s.track("drone", drone(180), db=-8)
    line = [(0, 62), (1, 61), (2, 60), (3, 59), (4, 58)]
    for beat, key in line:
        s.note("strings", 1, beat, 1.0, [key, key - 5], 90 - 5 * beat)
        s.note("horns", 1, beat, 1.0, key - 12, 80 - 5 * beat)
    s.note("strings", 2, 1, 3, [37, 38, 41], 85)
    s.note("drone", 2, 1, 3.5, [25, 26], 90)
    s.note("boom", 2, 1, 4, 60, 100)
    s.note("metal", 2, 1, 3, 41, 80)
    s.length_ticks = 3 * TICKS_PER_BAR
    c = s.cue_info()
    c.length = 8.5
    return s.write(), [c]


def build() -> list:
    # Music_Combat.ogg: the five 32-bar loops; Music.ogg: the rest (both under 6.5 minutes)
    return [combat1(), combat2(), combat3(), boss(), evac(), lobby(), calm(), supply(), stalker(), act_start(), act_clear(),
            victory(), defeat()]
