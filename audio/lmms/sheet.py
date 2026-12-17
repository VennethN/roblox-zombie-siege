"""Cue descriptions and the 'sheet' layout used for sound effects.

A sheet is one LMMS project holding a family of sounds (for example the three pistol shots) one after
another, each in its own time slot. Each sound is a stack of layers; each layer is one instrument track
(an instrument, its envelope and filter, insert effects and the notes it plays). Each sound also gets its
own FX mixer channel, named after the cue, which can send to a shared room reverb. Opened in LMMS, the
song editor shows the sounds left to right and the mixer shows one fader per sound.

Loops get a project of their own: the build renders a loop twice (or more) in a row and keeps the last
pass, so effect tails wrap around the loop point the way they do when the game loops it.
"""

from __future__ import annotations

import math
from dataclasses import dataclass, field

from .mmp import (TICKS_PER_BAR, Amplifier, Effect, Instrument, InstrumentTrack, Note, Pattern, Project,
                  ReverbSC, Shaping)

SFX_BPM = 525  # 105 samples per tick at 44.1 kHz: slots and notes land on exact samples
SLOT_GAP = 0.6  # seconds of silence after each sound's declared length inside a sheet


@dataclass
class Cue:
    """One region of one output file."""

    name: str
    file: str  # Music, Music_Combat, Ambience, SFX_Weapons or SFX_World
    project: str  # project stem in audio/lmms/projects
    start: float  # seconds into the render where the sound starts
    length: float  # seconds: the longest the sound may be (one-shots) or the exact loop length (loops)
    loop: bool = False
    peak_db: float | None = None  # sound effects: target peak level
    lufs: float | None = None  # music and ambience: target integrated loudness
    cycles: int = 1  # loops: how many passes are rendered (the last one is kept)
    period: float | None = None  # loops: musical period (bar or beat) for the seam check
    bpm: float | None = None
    bars: int | None = None
    mono: bool = True
    trim: bool = True  # one-shots: trim the silent end (and any silence before the attack)
    note: str = ""


@dataclass
class Layer:
    """One instrument track of a sound. notes: (time s, duration s, MIDI key, velocity 0..200,
    pan -100..100, bend) where bend is None or a list of (time s from note start, semitones)."""

    name: str
    instrument: Instrument
    shaping: Shaping
    notes: list[tuple] = field(default_factory=list)
    vol: float = 100.0
    pan: float = 0.0
    effects: list[Effect] = field(default_factory=list)

    def at(self, t: float, dur: float, key: int = 60, vel: float = 100.0, pan: float = 0.0, bend=None) -> "Layer":
        self.notes.append((t, dur, key, vel, pan, bend))
        return self

    def gain(self, db: float) -> "Layer":
        """Turns the layer up or down by `db` after its effects, with Amplifier stages (up to +6 dB each)."""
        if db <= 0:
            self.effects.append(Amplifier(100 * 10 ** (db / 20)))
            return self
        while db > 0.01:
            step = min(db, 6.0)
            self.effects.append(Amplifier(100 * 10 ** (step / 20)))
            db -= step
        return self


class Sheet:
    """A project of one-shot sounds laid out one after another."""

    def __init__(self, name: str, file: str, notes: str = "", rooms: dict[str, list[Effect]] | None = None,
                 bpm: float = SFX_BPM):
        self.name, self.file = name, file
        self.project = Project(name, bpm, notes)
        self.cues: list[Cue] = []
        self.cursor = 0
        self.rooms: dict[str, int] = {}
        for room_name, effects in (rooms or {"Room": [ReverbSC(0.7, 6500, wet=1.0)]}).items():
            self.rooms[room_name] = self.project.bus(room_name, effects)

    @property
    def spt(self) -> float:
        return self.project.seconds_per_tick()

    def ticks(self, seconds: float) -> int:
        return int(round(seconds / self.spt))

    def sound(self, cue: str, length: float, layers: list[Layer], peak_db: float, sends: dict[str, float] | None = None,
              trim: bool = True, note: str = "") -> Cue:
        start = self.cursor
        slot = math.ceil(self.ticks(length + SLOT_GAP) / TICKS_PER_BAR) * TICKS_PER_BAR
        channel = self.project.bus(cue, [])
        for room, amount in (sends or {}).items():
            self.project.send(channel, self.rooms[room], amount)
        for layer in layers:
            self._add_layer(f"{cue} {layer.name}", layer, start, channel, slot)
        self.cursor += slot
        self.project.length_ticks = self.cursor
        c = Cue(cue, self.file, self.name, start * self.spt, length, peak_db=peak_db, trim=trim, note=note)
        self.cues.append(c)
        return c

    def _add_layer(self, track_name: str, layer: Layer, start: int, channel: int, slot: int) -> InstrumentTrack:
        notes = []
        for t, dur, key, vel, pan, bend in layer.notes:
            bend_ticks = [(self.ticks(bt), semis) for bt, semis in bend] if bend else None
            notes.append(Note(key, self.ticks(t), max(1, self.ticks(dur)), vel, pan, bend_ticks))
        # the pattern spans the whole slot, so the song (and the render) runs to the end of the last tail
        length = max([n.pos + n.length for n in notes] + [slot])
        length = math.ceil(length / TICKS_PER_BAR) * TICKS_PER_BAR
        return self.project.track(track_name, layer.instrument, layer.shaping, vol=layer.vol, pan=layer.pan,
                                  fx_channel=channel, effects=layer.effects, patterns=[Pattern(start, length, notes, track_name)])


class LoopProject:
    """A project holding one loop: the layers fill exactly `bars` bars (or `seconds` at the SFX tempo)."""

    def __init__(self, name: str, file: str, cue: str, notes: str = "", bpm: float = SFX_BPM, period_ticks: int | None = None,
                 seconds: float | None = None):
        self.project = Project(name, bpm, notes)
        self.name, self.file, self.cue_name = name, file, cue
        spt = self.project.seconds_per_tick()
        if period_ticks is None:
            period_ticks = int(round(seconds / spt))
        self.period_ticks = period_ticks
        self.project.length_ticks = period_ticks

    @property
    def spt(self) -> float:
        return self.project.seconds_per_tick()

    @property
    def seconds(self) -> float:
        return self.period_ticks * self.spt

    def ticks(self, seconds: float) -> int:
        return int(round(seconds / self.spt))

    def layer(self, layer: Layer, channel: int = 0, continuous: bool = False) -> InstrumentTrack:
        """Adds a layer. continuous: its notes that reach the loop end are held through the rendered
        passes rather than restarted (beds, hums, drones)."""
        notes = []
        for t, dur, key, vel, pan, bend in layer.notes:
            bend_ticks = [(self.ticks(bt), semis) for bt, semis in bend] if bend else None
            notes.append(Note(key, self.ticks(t), max(1, self.ticks(dur)), vel, pan, bend_ticks))
        track = self.project.track(layer.name, layer.instrument, layer.shaping, vol=layer.vol, pan=layer.pan,
                                   fx_channel=channel, effects=layer.effects,
                                   patterns=[Pattern(0, self.period_ticks, notes, layer.name)])
        track.continuous = continuous
        return track

    def bed(self, layer: Layer, channel: int = 0) -> InstrumentTrack:
        """A layer held for the whole loop (one note from 0 to the end, never restarted)."""
        return self.layer(layer, channel, continuous=True)

    def cue(self, peak_db: float | None = None, lufs: float | None = None, cycles: int = 2, period: float | None = None,
            mono: bool = True, note: str = "") -> Cue:
        return Cue(self.cue_name, self.file, self.name, 0.0, self.seconds, loop=True, peak_db=peak_db, lufs=lufs,
                   cycles=cycles, period=period, mono=mono, note=note)
