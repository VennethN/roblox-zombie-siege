"""Reusable LMMS building blocks for the sound designs: noise bursts, Kicker bodies, modal pings,
FM clangs and creature voices. Each returns a Layer (one instrument track) that a sheet or loop
project places in time with Layer.at(time, duration, key, velocity).

LMMS envelopes are linear segments. Percussive sounds use two of them to approximate an exponential
decay: a fast decay to a low sustain level, then, when the note ends, a slow release from there to
silence. perc() returns that envelope and the note length that goes with it.
"""

from __future__ import annotations

import random

from .mmp import (Effect, Env, Kicker, Mallets, Osc, Shaping, TripleOsc, Waveshaper, tanh_curve, vol_env)
from .sheet import Layer


def perc(fast: float, level: float, slow: float, attack: float = 0.0, hold: float = 0.0) -> tuple[Env, float]:
    """Two-slope decay: 1 -> level over `fast` seconds, then level -> 0 over `slow` seconds.
    Returns (volume envelope, note length)."""
    return vol_env(attack=attack, hold=hold, decay=fast, sustain=level, release=slow), attack + hold + fast


def swell(attack: float, release: float, level: float = 1.0) -> Env:
    """Sustained sound: rises over `attack`, holds while the note is on, fades over `release`."""
    return vol_env(attack=attack, decay=0.1, sustain=level, release=release)


def noise(name: str, cutoff: float, filt: str = "sv_bandpass", res: float = 0.6, env: Env | None = None,
          cut_env: Env | None = None, vol: float = 100.0, effects: list[Effect] | None = None,
          res_env: Env | None = None) -> Layer:
    """White noise (TripleOscillator) through one of LMMS's filters."""
    shaping = Shaping(vol=env or vol_env(0.0, 0.05, 0.0, 0.05), filter=filt, cutoff=cutoff, resonance=res,
                      cut_env=cut_env or Env(), res_env=res_env or Env())
    return Layer(name, TripleOsc([Osc("noise", 100)]), shaping, vol=vol, effects=list(effects or []))


def kick(name: str, start_hz: float, end_hz: float, decay_ms: float, dist: float = 0.0, dist_end: float = 0.0,
         noise_amt: float = 0.0, click: float = 0.3, env_slope: float = 0.2, slope: float = 0.06, gain: float = 1.0,
         vol: float = 100.0, effects: list[Effect] | None = None, filt: str | None = None, cutoff: float = 14000.0,
         res: float = 0.5) -> Layer:
    """Kicker: a sine sweeping start_hz -> end_hz over decay_ms with distortion, noise and click.
    Good for gun bodies, thumps, taiko drums, impacts and booms."""
    inst = Kicker(start_hz, end_hz, decay_ms, dist, dist_end, gain, env_slope, noise_amt, click, slope)
    shaping = Shaping(vol=vol_env(0.0, 0.5, 1.0, 0.02), filter=filt, cutoff=cutoff, resonance=res)
    return Layer(name, inst, shaping, vol=vol, effects=list(effects or []))


def tone(name: str, oscs: list[Osc], env: Env, filt: str | None = None, cutoff: float = 14000.0, res: float = 0.5,
         cut_env: Env | None = None, mod12: str = "mix", mod23: str = "mix", vol: float = 100.0,
         effects: list[Effect] | None = None, res_env: Env | None = None) -> Layer:
    shaping = Shaping(vol=env, filter=filt, cutoff=cutoff, resonance=res, cut_env=cut_env or Env(), res_env=res_env or Env())
    return Layer(name, TripleOsc(oscs, mod12, mod23), shaping, vol=vol, effects=list(effects or []))


def mallet(name: str, preset: str, env: Env | None = None, hardness: float = 90.0, position: float = 64.0,
           vol: float = 100.0, effects: list[Effect] | None = None, filt: str | None = None, cutoff: float = 14000.0,
           res: float = 0.5, **knobs) -> Layer:
    """STK modal/banded-waveguide percussion (metal bars, glass, bowls, wood, tubular bells)."""
    inst = Mallets(preset, hardness=hardness, position=position, **knobs)
    shaping = Shaping(vol=env or vol_env(0.0, 0.5, 1.0, 0.1), filter=filt, cutoff=cutoff, resonance=res)
    return Layer(name, inst, shaping, vol=vol, effects=list(effects or []))


def fm_clang(name: str, ratio_semis: int, fine: float, index: float, env: Env, vol: float = 100.0,
             filt: str | None = None, cutoff: float = 14000.0, effects: list[Effect] | None = None) -> Layer:
    """Metallic clang: a sine phase-modulated by another sine at an inharmonic ratio. `index` is the
    modulator volume (0..200): higher is brighter and harsher."""
    oscs = [Osc("sine", 100), Osc("sine", index, coarse=ratio_semis, fine_l=fine, fine_r=fine)]
    return tone(name, oscs, env, filt=filt, cutoff=cutoff, mod12="pm", vol=vol, effects=effects)


def grit(drive: float = 3.0) -> Effect:
    return Waveshaper(tanh_curve(drive))


def voice(name: str, attack: float, release: float, vowel: float, vowel_env: Env | None = None,
          rough: float = 0.4, rough_hz: float = 28.0, breath: float = 25.0, sub: float = 45.0, drive: float = 4.0,
          vol: float = 100.0, res: float = 1.0, effects: list[Effect] | None = None, sub_wave: str = "square",
          filt: str = "formant") -> Layer:
    """Non-verbal creature voice: a saw plus a sub-octave square and breath noise, through LMMS's vowel
    formant filter, then saturated. LMMS's formant filter morphs a -> e -> i -> o -> u as its cutoff
    goes 0 -> 3500 -> 7000 -> 10500 -> 14000 Hz, so `vowel` is a cutoff in that scale and `vowel_env`
    moves it. A random LFO on the volume (rough_hz, depth `rough`) gives the rasp of vocal fry; pitch
    contours and wobble come from note bends."""
    oscs = [Osc("saw", 100), Osc(sub_wave, sub, coarse=-12), Osc("noise", breath)]
    env = vol_env(attack=attack, decay=0.1, sustain=1.0, release=release, lfo_amount=rough, lfo_hz=rough_hz,
                  lfo_shape="random")
    layer = tone(name, oscs, env, filt=filt, cutoff=vowel, res=res, cut_env=vowel_env, vol=vol)
    layer.effects = [Waveshaper(tanh_curve(drive))] + list(effects or [])
    return layer


# --------------------------------------------------------------------------------------------------
# Small building blocks for mechanics, impacts and melee. Each returns one track (Layer); a sound
# places several notes on it with .at(time, duration, key, velocity).


# The helpers below include a calibration gain so each peaks near -6 dBFS at velocity 100; a design's
# .gain() calls are then relative to that.


def clicks(name: str, hz: float, q: float = 1.2, decay: float = 0.004, drive: float = 2.0) -> Layer:
    """Short noise ticks through a resonant band-pass: latches, catches, switches."""
    env, _ = perc(decay, 0.08, decay * 3)
    return noise(name, hz, "sv_bandpass", q, env, vol=200, effects=[grit(drive)]).gain(8)


def pings(name: str, decay: float = 0.03, index: float = 50, ratio: int = 7, fine: float = 37, lp: float = 9000) -> Layer:
    """Metallic pings: a sine phase-modulated at an inharmonic ratio; the note key sets the pitch."""
    env, _ = perc(decay * 0.4, 0.3, decay)
    return fm_clang(name, ratio, fine, index, env, filt="lowpass", cutoff=lp).gain(-5)


def thunks(name: str, start: float = 180, end: float = 80, ms: float = 60, dist: float = 10) -> Layer:
    """Short low thumps: a part seating, a heel of a hand, a body hit."""
    return kick(name, start, end, ms, dist=dist, noise_amt=0.15, click=0.2, env_slope=0.35).gain(-6)


def scrapes(name: str, hz: float, rise: bool, q: float = 0.9, length: float = 0.1) -> Layer:
    """Metal sliding on metal: band-passed noise whose band sweeps up (rise) or down over the note."""
    cut = Env(amount=0.25 if rise else 0.3, attack=length if rise else 0.0, decay=0.01 if rise else length,
              sustain=1.0 if rise else 0.0, release=0.02)
    env = swell(0.01, 0.03, 0.8)
    return noise(name, hz, "sv_bandpass", q, env, cut_env=cut, vol=200, effects=[grit(1.5)]).gain(10)


def whoosh(name: str, hz: float, length: float, width: float = 0.35, peak: float = 0.45) -> Layer:
    """Air moving: band-passed noise whose band opens and closes with the swing."""
    env = vol_env(attack=length * peak, decay=length * (1 - peak), sustain=0.0, release=0.05)
    cut = Env(amount=0.35, attack=length * peak, decay=length * (1 - peak), sustain=0.0, release=0.05)
    return noise(name, hz, "sv_bandpass", width, env, cut_env=cut, vol=200).gain(14)


def crackle(name: str, hz: float = 3000, decay: float = 0.002) -> Layer:
    """Grit and debris: tiny noise grains (place many notes)."""
    env, _ = perc(decay, 0.05, decay * 2)
    return noise(name, hz, "sv_bandpass", 0.5, env, vol=200).gain(16)


def grains(layer: Layer, rng: random.Random, start: float, end: float, count: int, vel: tuple = (40, 110),
           dur: float = 0.004, keys: tuple = (60, 60)) -> Layer:
    for _ in range(count):
        t = rng.uniform(start, end)
        layer.at(t, dur, rng.randint(*keys), rng.uniform(*vel))
    return layer


def contour(points: list[tuple[float, float]], rng: random.Random | None = None, jitter: float = 0.0,
            step: float = 0.035) -> list[tuple[float, float]]:
    """A pitch bend (time s, semitones) through `points`, with small random wobbles every `step`
    seconds (`jitter` semitones) so a voice never sits perfectly still."""
    out = []
    end = points[-1][0]
    t = 0.0
    while t <= end + 1e-9:
        for (t0, v0), (t1, v1) in zip(points, points[1:]):
            if t0 <= t <= t1:
                v = v0 + (v1 - v0) * (t - t0) / max(t1 - t0, 1e-9)
                break
        else:
            v = points[-1][1]
        if rng and jitter:
            v += rng.uniform(-jitter, jitter)
        out.append((round(t, 4), round(v, 3)))
        t += step
    return out
