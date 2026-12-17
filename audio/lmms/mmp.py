"""Write LMMS 1.2 project files (.mmp, plain XML) from Python objects.

The classes mirror what LMMS stores: a song head (tempo), instrument tracks (an instrument plugin, an
envelope/filter block, an insert effect chain and patterns of notes), automation tracks and the FX
mixer (channels with their own effect chains and sends). Every project written here opens in the LMMS
GUI, so a person can listen to it and tweak it there.

Times: LMMS counts 48 ticks per beat and 192 per bar of 4/4. Envelope and LFO times are knob values
in LMMS (seconds = 5 * knob^2); the helpers below take seconds and convert.
"""

from __future__ import annotations

import base64
import itertools
import math
import struct
from dataclasses import dataclass, field
from typing import Iterable
from xml.sax.saxutils import escape, quoteattr

TICKS_PER_BEAT = 48
TICKS_PER_BAR = 192


def fmt(value) -> str:
    """Compact number formatting that LMMS reads back exactly enough."""
    if isinstance(value, bool):
        return "1" if value else "0"
    if isinstance(value, int):
        return str(value)
    if isinstance(value, float):
        if math.isnan(value) or math.isinf(value):
            raise ValueError(f"bad number {value}")
        text = f"{value:.6g}"
        return "0" if text in ("-0", "0") else text
    return str(value)


_ids = itertools.count(1000)


class Param:
    """A value that can be automated. Plain numbers are written as XML attributes; a Param that is
    automated is written as a child element with an id, which an automation pattern points at."""

    def __init__(self, value: float):
        self.value = value
        self.id: int | None = None

    def ensure_id(self) -> int:
        if self.id is None:
            self.id = next(_ids)
        return self.id


def _split(attrs: dict) -> tuple[dict, dict]:
    plain, automated = {}, {}
    for key, value in attrs.items():
        if isinstance(value, Param):
            if value.id is None:
                plain[key] = value.value
            else:
                automated[key] = value
        else:
            plain[key] = value
    return plain, automated


def element(tag: str, attrs: dict, children: Iterable[str] = (), indent: str = "") -> str:
    plain, automated = _split(attrs)
    attr_text = "".join(f" {k}={quoteattr(fmt(v))}" for k, v in plain.items())
    kids = [f'{indent}  <{k} id="{p.id}" value={quoteattr(fmt(p.value))}/>' for k, p in automated.items()]
    kids += [c for c in children if c]
    if not kids:
        return f"{indent}<{tag}{attr_text}/>"
    return f"{indent}<{tag}{attr_text}>\n" + "\n".join(kids) + f"\n{indent}</{tag}>"


def env_time(seconds: float) -> float:
    """LMMS envelope knob value for a time in seconds (time = 5 s * knob^2, knob 0..2)."""
    return min(2.0, math.sqrt(max(0.0, seconds) / 5.0))


def lfo_speed(hz: float) -> tuple[float, int]:
    """(knob, x100) for an LFO rate in Hz (period = 20 s * knob, / 100 with x100)."""
    period = 1.0 / hz
    knob = period / 20.0
    if knob < 0.001:
        return min(1.0, period * 100 / 20.0), 1
    return min(1.0, knob), 0


def floats_b64(values: Iterable[float]) -> str:
    """Base64 of little-endian float32 values, the way LMMS stores drawn waveforms and graphs."""
    data = b"".join(struct.pack("<f", float(v)) for v in values)
    return base64.b64encode(data).decode("ascii")


# --------------------------------------------------------------------------------------------------
# Instrument envelope / LFO / filter block (<eldata>)

FILTERS = {
    "lowpass": 0, "highpass": 1, "bandpass_csg": 2, "bandpass_czpg": 3, "notch": 4, "allpass": 5,
    "moog": 6, "lowpass2x": 7, "rc_lowpass12": 8, "rc_bandpass12": 9, "rc_highpass12": 10,
    "rc_lowpass24": 11, "rc_bandpass24": 12, "rc_highpass24": 13, "formant": 14, "moog2x": 15,
    "sv_lowpass": 16, "sv_bandpass": 17, "sv_highpass": 18, "sv_notch": 19, "fast_formant": 20,
    "tripole": 21,
}

LFO_SHAPES = {"sine": 0, "triangle": 1, "saw": 2, "square": 3, "user": 4, "random": 5}


@dataclass
class Env:
    """One LMMS envelope + LFO (volume, cutoff or resonance target). Times in seconds."""

    amount: float = 0.0  # 0 = off; volume envelopes use 1
    attack: float = 0.0
    hold: float = 0.0
    decay: float = 0.5
    sustain: float = 1.0
    release: float = 0.05
    predelay: float = 0.0
    lfo_amount: float = 0.0
    lfo_hz: float = 2.0
    lfo_shape: str = "sine"
    lfo_attack: float = 0.0
    lfo_predelay: float = 0.0
    lfo_modulates_env: bool = False

    def xml(self, tag: str, indent: str) -> str:
        knob, x100 = lfo_speed(self.lfo_hz)
        attrs = {
            "pdel": env_time(self.predelay), "att": env_time(self.attack), "hold": env_time(self.hold),
            "dec": env_time(self.decay), "sustain": self.sustain, "rel": env_time(self.release),
            "amt": self.amount, "lpdel": env_time(self.lfo_predelay), "latt": env_time(self.lfo_attack),
            "lspd": knob, "lshp": LFO_SHAPES[self.lfo_shape], "lamt": self.lfo_amount, "x100": x100,
            "ctlenvamt": 1 if self.lfo_modulates_env else 0, "syncmode": 0, "userwavefile": "",
            "lspd_numerator": 4, "lspd_denominator": 4,
        }
        return element(tag, attrs, indent=indent)


def vol_env(attack=0.002, decay=0.3, sustain=0.0, release=0.05, hold=0.0, **lfo) -> Env:
    return Env(amount=1.0, attack=attack, hold=hold, decay=decay, sustain=sustain, release=release, **lfo)


@dataclass
class Shaping:
    """The <eldata> block: volume envelope, filter and its cutoff/resonance envelopes."""

    vol: Env = field(default_factory=lambda: vol_env(0.002, 0.5, 1.0, 0.05))
    filter: str | None = None
    cutoff: float | Param = 14000.0
    resonance: float | Param = 0.5
    cut_env: Env = field(default_factory=Env)
    res_env: Env = field(default_factory=Env)

    def xml(self, indent: str) -> str:
        attrs = {
            "fwet": 1 if self.filter else 0,
            "ftype": FILTERS[self.filter or "lowpass"],
            "fcut": self.cutoff,
            "fres": self.resonance,
        }
        kids = [self.vol.xml("elvol", indent + "  "), self.cut_env.xml("elcut", indent + "  "), self.res_env.xml("elres", indent + "  ")]
        return element("eldata", attrs, kids, indent)


# --------------------------------------------------------------------------------------------------
# Instruments

WAVES = {"sine": 0, "triangle": 1, "saw": 2, "square": 3, "moogsaw": 4, "exp": 5, "noise": 6}
MODS = {"pm": 0, "am": 1, "mix": 2, "sync": 3, "fm": 4}


@dataclass
class Osc:
    wave: str = "saw"
    vol: float = 33.0  # percent, 0..200
    coarse: int = 0  # semitones
    fine_l: float = 0.0  # cents
    fine_r: float = 0.0
    pan: float = 0.0
    phase: float = 0.0  # degrees
    stereo_phase: float = 0.0


class Instrument:
    plugin = ""

    def xml(self, indent: str) -> str:
        raise NotImplementedError


class TripleOsc(Instrument):
    """LMMS TripleOscillator. mod12/mod23: how oscillator 1 combines with 2 and 2 with 3
    ('mix', 'am', 'pm', 'fm', 'sync'); in the modulating modes the second one is the modulator."""

    plugin = "tripleoscillator"

    def __init__(self, oscs: list[Osc], mod12: str = "mix", mod23: str = "mix"):
        self.oscs = list(oscs) + [Osc(vol=0.0, wave="sine")] * (3 - len(oscs))
        self.mods = (mod12, mod23, "mix")

    def xml(self, indent: str) -> str:
        attrs = {}
        for i, o in enumerate(self.oscs):
            attrs.update({
                f"vol{i}": o.vol, f"pan{i}": o.pan, f"coarse{i}": o.coarse, f"finel{i}": o.fine_l,
                f"finer{i}": o.fine_r, f"phoffset{i}": o.phase, f"stphdetun{i}": o.stereo_phase,
                f"wavetype{i}": WAVES[o.wave], f"userwavefile{i}": "",
            })
            attrs[f"modalgo{i + 1}"] = MODS[self.mods[i]]
        inner = element("tripleoscillator", attrs, indent=indent + "  ")
        return f'{indent}<instrument name="tripleoscillator">\n{inner}\n{indent}</instrument>'


class Plugin(Instrument):
    """Any other instrument plugin, given its XML tag and attributes."""

    def __init__(self, plugin: str, tag: str, attrs: dict, children: Iterable[str] = ()):
        self.plugin, self.tag, self.attrs, self.children = plugin, tag, attrs, list(children)

    def xml(self, indent: str) -> str:
        inner = element(self.tag, self.attrs, self.children, indent=indent + "  ")
        return f'{indent}<instrument name="{self.plugin}">\n{inner}\n{indent}</instrument>'


def Kicker(start_hz=150.0, end_hz=40.0, decay_ms=300.0, dist=0.0, dist_end=0.0, gain=1.0, env_slope=0.16,
           noise=0.0, click=0.4, slope=0.06, start_note=False, end_note=False) -> Plugin:
    """Kicker: a sine sweeping from start_hz to end_hz over decay_ms, with distortion, noise and click."""
    return Plugin("kicker", "kicker", {
        "startfreq": start_hz, "endfreq": end_hz, "decay": decay_ms, "dist": dist, "distend": dist_end,
        "gain": gain, "env": env_slope, "noise": noise, "click": click, "slope": slope,
        "startnote": int(start_note), "endnote": int(end_note), "version": 1,
        "decay_numerator": 4, "decay_denominator": 4, "syncmode": 0,
    })


def LB302(cutoff=0.3, resonance=0.6, env_mod=0.3, decay=0.2, dist=0.0, shape=0, slide=False, slide_decay=0.6,
          accent=False, dead=False, db24=False) -> Plugin:
    """LB302 monosynth. shape: 0 saw, 1 triangle, 2 square, 3 rounded square, 4 moog, 5 sine,
    6 exponential, 7 white noise, 8 bl-saw, 9 bl-square, 10 bl-triangle, 11 bl-moog."""
    return Plugin("lb302", "lb302", {
        "vcf_cut": cutoff, "vcf_res": resonance, "vcf_mod": env_mod, "vcf_dec": decay, "dist": dist,
        "shape": shape, "slide": int(slide), "slide_dec": slide_decay, "accent": int(accent), "dead": int(dead),
        "db24": int(db24),
    })


ORGANIC_HARMONICS = [0.5, 0.75, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16]
ORGANIC_WAVES = {"sine": 0, "saw": 1, "square": 2, "triangle": 3, "moogsaw": 4, "exp": 5}


def Organic(partials: list[tuple[float, float]], wave: str = "sine", foldback: float = 0.0, volume: float = 100.0,
            detune_cents: list[float] | None = None, pans: list[float] | None = None) -> Plugin:
    """Organic additive synth. partials: (harmonic ratio from ORGANIC_HARMONICS, volume 0..100)."""
    attrs = {"num_osc": len(partials), "foldback": foldback, "vol": volume}
    for i, (ratio, vol) in enumerate(partials):
        attrs[f"newharmonic{i}"] = ORGANIC_HARMONICS.index(ratio)
        attrs[f"vol{i}"] = vol
        attrs[f"wavetype{i}"] = ORGANIC_WAVES[wave]
        attrs[f"pan{i}"] = (pans[i] if pans else 0)
        attrs[f"newdetune{i}"] = (detune_cents[i] if detune_cents else 0)
    return Plugin("organic", "organic", attrs)


MALLETS = {"marimba": 0, "vibraphone": 1, "agogo": 2, "wood1": 3, "reso": 4, "wood2": 5, "beats": 6,
           "twofixed": 7, "clump": 8, "tubular": 9, "uniformbar": 10, "tunedbar": 11, "glass": 12, "bowl": 13}


def Mallets(preset: str, hardness=64.0, position=64.0, vib_gain=0.0, vib_freq=0.0, stick_mix=64.0,
            modulator=0.0, crossfade=0.0, lfo_speed=0.0, lfo_depth=0.0, adsr=64.0, pressure=64.0,
            motion=64.0, velocity=64.0, strike=True, spread=0.0) -> Plugin:
    """STK Mallets: modal bars (marimba .. clump), tubular bells (FM) and banded waveguides
    (uniform bar, tuned bar, glass, Tibetan bowl). Knobs are 0..128."""
    return Plugin("malletsstk", "malletsstk", {
        "preset": MALLETS[preset], "hardness": hardness, "position": position, "vib_gain": vib_gain,
        "vib_freq": vib_freq, "stick_mix": stick_mix, "modulator": modulator, "crossfade": crossfade,
        "lfo_speed": lfo_speed, "lfo_depth": lfo_depth, "adsr": adsr, "pressure": pressure, "motion": motion,
        "velocity": velocity, "strike": int(strike), "spread": spread, "version": 1, "oldversion": 0,
    })


def BitInvader(wave: list[float], interpolation: bool = True, normalize: bool = True) -> Plugin:
    """BitInvader: plays a drawn single-cycle waveform (up to 256 points, -1..1)."""
    return Plugin("bitinvader", "bitinvader", {
        "sampleLength": len(wave), "sampleShape": floats_b64(wave), "interpolation": int(interpolation),
        "normalize": int(normalize), "version": "0.1",
    })


# --------------------------------------------------------------------------------------------------
# Effects


class Effect:
    name = ""

    def __init__(self, wet: float | Param = 1.0, on: bool = True, gate: float = 0.0, autoquit: float = 1.0):
        self.wet, self.on, self.gate, self.autoquit = wet, on, gate, autoquit

    def controls(self, indent: str) -> str:
        raise NotImplementedError

    def key(self, indent: str) -> str:
        return f"{indent}<key/>"

    def xml(self, indent: str) -> str:
        attrs = {"name": self.name, "on": int(self.on), "wet": self.wet, "gate": self.gate,
                 "autoquit": self.autoquit, "autoquit_numerator": 4, "autoquit_denominator": 4, "syncmode": 0}
        return element("effect", attrs, [self.controls(indent + "  "), self.key(indent + "  ")], indent)


class NativeEffect(Effect):
    def __init__(self, name: str, tag: str, attrs: dict, **kw):
        super().__init__(**kw)
        self.name, self.tag, self.attrs = name, tag, attrs

    def controls(self, indent: str) -> str:
        return element(self.tag, self.attrs, indent=indent)


def ReverbSC(size=0.85, color=10000.0, input_db=0.0, output_db=0.0, wet=1.0) -> NativeEffect:
    """Csound-style reverb (Sean Costello). size = feedback 0..1, color = damping cutoff in Hz.
    The output is the reverb only, so use wet < 1 to keep the dry signal."""
    return NativeEffect("reverbsc", "ReverbSCControls",
                        {"input_gain": input_db, "size": size, "color": color, "output_gain": output_db}, wet=wet)


def Delay(seconds=0.25, feedback=0.3, lfo_hz=0.1, lfo_amount=0.0, out_db=0.0, wet=0.3) -> NativeEffect:
    return NativeEffect("delay", "Delay", {"DelayTimeSamples": seconds, "FeebackAmount": feedback,
                                           "LfoFrequency": lfo_hz, "LfoAmount": lfo_amount, "OutGain": out_db}, wet=wet)


DUAL_FILTERS = ["lowpass", "highpass", "bandpass_csg", "bandpass_czpg", "notch", "allpass", "moog",
                "lowpass2x", "rc_lowpass12", "rc_bandpass12", "rc_highpass12", "rc_lowpass24", "rc_bandpass24",
                "rc_highpass24", "formant", "moog2x", "sv_lowpass", "sv_bandpass", "sv_highpass", "sv_notch",
                "fast_formant", "tripole"]


def DualFilter(kind1="lowpass", cut1=2000.0, res1=0.5, gain1=100.0, kind2=None, cut2=2000.0, res2=0.5, gain2=100.0,
               mix=-1.0, wet=1.0) -> NativeEffect:
    """Two filters; mix -1 = only filter 1, +1 = only filter 2 (cutoffs in Hz, gains in %)."""
    return NativeEffect("dualfilter", "DualFilterControls", {
        "enabled1": 1, "filter1": DUAL_FILTERS.index(kind1), "cut1": cut1, "res1": res1, "gain1": gain1,
        "mix": mix, "enabled2": 1 if kind2 else 0, "filter2": DUAL_FILTERS.index(kind2 or "lowpass"),
        "cut2": cut2, "res2": res2, "gain2": gain2}, wet=wet)


def Bitcrush(rate=44100.0, levels=256, in_gain_db=0.0, out_gain_db=0.0, noise=0.0, clip_db=0.0, stereo_diff=0.0,
             rate_on=True, depth_on=True, wet=1.0) -> NativeEffect:
    return NativeEffect("bitcrush", "bitcrushcontrols", {
        "ingain": in_gain_db, "innoise": noise, "outgain": out_gain_db, "outclip": clip_db, "rate": rate,
        "stereodiff": stereo_diff, "levels": levels, "rateon": int(rate_on), "depthon": int(depth_on)}, wet=wet)


def Waveshaper(curve, in_gain=1.0, out_gain=1.0, clip=False, wet=1.0) -> NativeEffect:
    """curve: function from input level 0..1 to output 0..1 (applied symmetrically), sampled at 200 points."""
    points = [max(0.0, min(1.0, float(curve((i + 1) / 200)))) for i in range(200)]
    return NativeEffect("waveshaper", "waveshapercontrols", {
        "inputGain": in_gain, "outputGain": out_gain, "clipInput": int(clip), "waveShape": floats_b64(points)}, wet=wet)


def tanh_curve(drive: float):
    return lambda x: math.tanh(drive * x) / math.tanh(drive)


def Amplifier(volume=100.0, pan=0.0, left=100.0, right=100.0) -> NativeEffect:
    return NativeEffect("amplifier", "AmplifierControls", {"volume": volume, "pan": pan, "left": left, "right": right})


def BassBooster(freq=100.0, gain=1.0, ratio=2.0) -> NativeEffect:
    return NativeEffect("bassbooster", "bassboostercontrols", {"freq": freq, "gain": gain, "ratio": ratio})


def StereoEnhancer(width=50.0) -> NativeEffect:
    return NativeEffect("stereoenhancer", "stereoenhancercontrols", {"width": width})


def Flanger(delay=0.002, lfo_hz=0.25, lfo_amount=0.002, feedback=0.3, noise=0.0, invert=False, wet=0.5) -> NativeEffect:
    return NativeEffect("flanger", "Flanger", {"DelayTimeSamples": delay, "LfoFrequency": lfo_hz,
                                               "LfoAmount": lfo_amount, "Feedback": feedback, "WhiteNoise": noise,
                                               "Invert": int(invert)}, wet=wet)


def Eq(hp: float | None = None, lp: float | None = None, low_shelf: tuple[float, float] | None = None,
       high_shelf: tuple[float, float] | None = None, peaks: list[tuple[float, float, float]] = (),
       in_db=0.0, out_db=0.0, hp_res=0.707, lp_res=0.707, hp_slope=12, lp_slope=12) -> NativeEffect:
    """LMMS parametric EQ. shelves: (Hz, dB); peaks: up to four (Hz, dB, bandwidth in octaves)."""
    attrs = {
        "Inputgain": in_db, "Outputgain": out_db,
        "HPactive": int(hp is not None), "HPfreq": hp or 30.0, "HPres": hp_res,
        "HP12": int(hp_slope == 12), "HP24": int(hp_slope == 24), "HP48": int(hp_slope == 48),
        "LPactive": int(lp is not None), "LPfreq": lp or 18000.0, "LPres": lp_res,
        "LP12": int(lp_slope == 12), "LP24": int(lp_slope == 24), "LP48": int(lp_slope == 48),
        "Lowshelfactive": int(low_shelf is not None), "LowShelffreq": (low_shelf or (80, 0))[0],
        "Lowshelfgain": (low_shelf or (80, 0))[1], "LowShelfres": 1.4,
        "Highshelfactive": int(high_shelf is not None), "Highshelffreq": (high_shelf or (12000, 0))[0],
        "HighShelfgain": (high_shelf or (12000, 0))[1], "HighShelfres": 1.4,
        "AnalyseIn": 0, "AnalyseOut": 0,
    }
    defaults = [(120, 0, 0.3), (250, 0, 0.3), (2000, 0, 0.3), (4000, 0, 0.3)]
    for i in range(4):
        active = i < len(peaks)
        hz, gain, bw = peaks[i] if active else defaults[i]
        attrs[f"Peak{i + 1}active"] = int(active)
        attrs[f"Peak{i + 1}freq"] = hz
        attrs[f"Peak{i + 1}gain"] = gain
        attrs[f"Peak{i + 1}bw"] = bw
    return NativeEffect("eq", "Eq", attrs)


def DynamicsProcessor(curve, in_gain=1.0, out_gain=1.0, attack_ms=10.0, release_ms=100.0, stereo_mode=0) -> NativeEffect:
    """curve: input level 0..1 -> output level 0..1 (200 points); stereo_mode 0 max, 1 average, 2 unlinked."""
    points = [max(0.0, min(1.0, float(curve((i + 1) / 200)))) for i in range(200)]
    return NativeEffect("dynamicsprocessor", "dynamicsprocessor_controls", {
        "inputGain": in_gain, "outputGain": out_gain, "attack": attack_ms, "release": release_ms,
        "stereoMode": stereo_mode, "waveShape": floats_b64(points)})


class Ladspa(Effect):
    """A LADSPA plugin. ports: {port index: value} for the input control ports (indices as in the
    plugin's port list). Mono plugins run as two instances (left/right) with linked controls."""

    name = "ladspaeffect"

    def __init__(self, file: str, plugin: str, ports: dict, mono: bool = False, **kw):
        super().__init__(**kw)
        self.file, self.plugin, self.ports, self.mono = file, plugin, ports, mono

    def controls(self, indent: str) -> str:
        kids = []
        procs = (0, 1) if self.mono else (0,)
        for proc in procs:
            for port, value in self.ports.items():
                name = f"port{proc}{port}"
                attrs = {"link": 1} if (self.mono and proc == 0) else {}
                if isinstance(value, Param) and value.id is not None and proc == 0:
                    kids.append(element(name, attrs, [f'{indent}    <data id="{value.id}" value={quoteattr(fmt(value.value))}/>'], indent + "  "))
                else:
                    v = value.value if isinstance(value, Param) else value
                    kids.append(element(name, {**attrs, "data": v}, indent=indent + "  "))
        attrs = {"ports": len(kids)}
        if self.mono:
            attrs["link"] = 1
        return element("ladspacontrols", attrs, kids, indent)

    def key(self, indent: str) -> str:
        return (f'{indent}<key>\n{indent}  <attribute name="file" value={quoteattr(self.file)}/>\n'
                f'{indent}  <attribute name="plugin" value={quoteattr(self.plugin)}/>\n{indent}</key>')


def CalfReverb(decay=1.5, hf_damp=5000.0, room=2, diffusion=0.5, wet=0.25, dry=1.0, predelay_ms=0.0,
               bass_cut=300.0, treble_cut=5000.0) -> Ladspa:
    """Calf Reverb (stereo). room: 0 small, 1 medium, 2 large, 3 tunnel-like, 4 large/smooth, 5 experimental."""
    return Ladspa("calf", "Reverb", {7: decay, 8: hf_damp, 9: room, 10: diffusion, 11: wet, 12: dry,
                                     13: predelay_ms, 14: bass_cut, 15: treble_cut})


def CalfCompressor(threshold=0.125, ratio=4.0, attack_ms=5.0, release_ms=100.0, makeup=1.0, knee=2.83,
                   rms=True) -> Ladspa:
    return Ladspa("calf", "Compressor", {4: 0, 5: 1.0, 10: threshold, 11: ratio, 12: attack_ms, 13: release_ms,
                                         14: makeup, 15: knee, 16: 0 if rms else 1, 17: 1})


def CalfSaturator(drive=5.0, blend=10.0, mix=1.0, master=1.0, lowpass=20000.0, highpass=10.0) -> Ladspa:
    return Ladspa("calf", "Saturator", {4: 0, 5: drive, 6: master, 7: mix, 12: 5.0, 13: blend, 15: lowpass,
                                        16: highpass, 17: 20000.0, 18: 10.0, 19: 2000.0, 20: 1.0, 21: 1.0})


def PlateReverb(bandwidth=0.75, tail=0.5, damping=0.25, blend=0.25) -> Ladspa:
    """C* Plate2x2: a dense plate; blend is the wet share."""
    return Ladspa("caps", "Plate2x2", {2: bandwidth, 3: tail, 4: damping, 5: blend})


# --------------------------------------------------------------------------------------------------
# Notes, patterns, tracks


@dataclass
class Note:
    key: int  # MIDI note number (LMMS keys are MIDI - 12)
    pos: int  # ticks from the pattern start
    length: int  # ticks
    vol: float = 100.0  # 0..200
    pan: float = 0.0  # -100..100
    bend: list[tuple[int, float]] | None = None  # (tick within the note, semitones)
    bend_curve: str = "linear"

    def xml(self, indent: str) -> str:
        # LMMS reads a note's volume and panning as integers ("69.5" would read as 0, i.e. silent)
        attrs = {"key": int(self.key) - 12, "pos": int(self.pos), "len": max(1, int(self.length)),
                 "vol": int(round(min(200.0, max(0.0, self.vol)))), "pan": int(round(min(100.0, max(-100.0, self.pan))))}
        if not self.bend:
            return element("note", attrs, indent=indent)
        # LMMS keeps a note's pitch bend as an inline automation pattern: note > automationpattern >
        # detuning (the pattern's attributes and points), values in semitones.
        prog = {"discrete": 0, "linear": 1, "cubic": 2}[self.bend_curve]
        points = "\n".join(f'{indent}      <time pos="{max(0, int(t))}" value="{fmt(float(v))}"/>' for t, v in self.bend)
        detuning = (f'{indent}    <detuning pos="0" len="{max(1, self.length)}" prog="{prog}" tens="1" mute="0" name="Note detuning">\n'
                    f"{points}\n{indent}    </detuning>")
        return element("note", attrs, [f"{indent}  <automationpattern>\n{detuning}\n{indent}  </automationpattern>"], indent)


@dataclass
class Pattern:
    pos: int
    length: int
    notes: list[Note] = field(default_factory=list)
    name: str = ""

    def xml(self, indent: str) -> str:
        attrs = {"type": 1, "muted": 0, "steps": 16, "name": self.name, "pos": self.pos, "len": self.length}
        return element("pattern", attrs, [n.xml(indent + "  ") for n in sorted(self.notes, key=lambda n: (n.pos, n.key))], indent)


class InstrumentTrack:
    def __init__(self, name: str, instrument: Instrument, shaping: Shaping | None = None, vol: float | Param = 100.0,
                 pan: float | Param = 0.0, fx_channel: int = 0, effects: list[Effect] | None = None,
                 patterns: list[Pattern] | None = None, pitch: float = 0.0, muted: bool = False):
        self.name, self.instrument = name, instrument
        self.shaping = shaping or Shaping()
        self.vol, self.pan, self.fx_channel, self.pitch, self.muted = vol, pan, fx_channel, pitch, muted
        self.effects = list(effects or [])
        self.patterns = list(patterns or [])
        # In a loop rendered several times over, notes of a continuous track that reach the end of the
        # loop are held on through all the passes instead of starting again (no restart at the loop
        # point: used for beds, drones and hums).
        self.continuous = False

    def add(self, pattern: Pattern) -> Pattern:
        self.patterns.append(pattern)
        return pattern

    def end_tick(self) -> int:
        return max((p.pos + p.length for p in self.patterns), default=0)

    def xml(self, indent: str) -> str:
        i2 = indent + "  "
        track_attrs = {"vol": self.vol, "pan": self.pan, "fxch": self.fx_channel, "pitch": self.pitch,
                       "basenote": 57, "usemasterpitch": 1, "pitchrange": 1}
        inner = [
            self.instrument.xml(i2 + "  "),
            self.shaping.xml(i2 + "  "),
            f'{i2}  <chordcreator chord="0" chordrange="1" chord-enabled="0"/>',
            f'{i2}  <arpeggiator arp="0" arprange="1" arptime="100" arpgate="100" arpdir="0" arpmode="0" arp-enabled="0" arptime_numerator="4" arptime_denominator="4" syncmode="0"/>',
            f'{i2}  <midiport inputchannel="0" outputchannel="1" inputcontroller="0" outputcontroller="0" fixedinputvelocity="-1" fixedoutputvelocity="-1" fixedoutputnote="-1" outputprogram="1" basevelocity="127" readable="0" writable="0"/>',
            element("fxchain", {"numofeffects": len(self.effects), "enabled": int(bool(self.effects))},
                    [e.xml(i2 + "    ") for e in self.effects], i2 + "  "),
        ]
        it = element("instrumenttrack", track_attrs, inner, i2)
        pats = [p.xml(i2) for p in sorted(self.patterns, key=lambda p: p.pos)]
        return element("track", {"type": 0, "name": self.name, "muted": int(self.muted), "solo": 0}, [it] + pats, indent)


@dataclass
class Automation:
    """A song-editor automation pattern moving one or more Params over time (ticks)."""

    targets: list[Param]
    points: list[tuple[int, float]]
    pos: int = 0
    length: int | None = None
    curve: str = "linear"
    name: str = ""

    def xml(self, indent: str) -> str:
        length = self.length if self.length is not None else max(1, max(t for t, _ in self.points))
        prog = {"discrete": 0, "linear": 1, "cubic": 2}[self.curve]
        kids = [f'{indent}  <time pos="{int(t)}" value="{fmt(float(v))}"/>' for t, v in self.points]
        kids += [f'{indent}  <object id="{p.ensure_id()}"/>' for p in self.targets]
        return element("automationpattern", {"name": self.name, "pos": self.pos, "len": length, "prog": prog,
                                             "tens": 1, "mute": 0}, kids, indent)


@dataclass
class FxChannel:
    num: int
    name: str
    effects: list[Effect] = field(default_factory=list)
    volume: float | Param = 1.0
    sends: list[tuple[int, float]] = field(default_factory=lambda: [(0, 1.0)])

    def xml(self, indent: str) -> str:
        fx = element("fxchain", {"numofeffects": len(self.effects), "enabled": int(bool(self.effects))},
                     [e.xml(indent + "    ") for e in self.effects], indent + "  ")
        sends = [f'{indent}  <send channel="{ch}" amount="{fmt(float(a))}"/>' for ch, a in (self.sends if self.num else [])]
        return element("fxchannel", {"num": self.num, "name": self.name, "volume": self.volume, "muted": 0, "soloed": 0},
                       [fx] + sends, indent)


def _repeat_bend(bend, period: int, repeat: int):
    """A held note's pitch bend repeated for every pass of the loop."""
    if not bend:
        return bend
    out = []
    for k in range(repeat):
        out += [(t + k * period, v) for t, v in bend if t <= period]
    return out


class Project:
    def __init__(self, name: str, bpm: float, notes: str = "", master_vol: float = 100.0):
        self.name, self.bpm, self.notes, self.master_vol = name, bpm, notes, master_vol
        self.tracks: list[InstrumentTrack] = []
        self.automations: list[Automation] = []
        self.fx: list[FxChannel] = [FxChannel(0, "Master")]
        self.length_ticks: int | None = None  # song end (LMMS renders one extra bar after it)

    # building -------------------------------------------------------------------------------------
    def track(self, *args, **kw) -> InstrumentTrack:
        t = InstrumentTrack(*args, **kw)
        self.tracks.append(t)
        return t

    def bus(self, name: str, effects: list[Effect], volume: float = 1.0, to: int = 0) -> int:
        num = len(self.fx)
        self.fx.append(FxChannel(num, name, effects, volume, [(to, 1.0)]))
        return num

    def send(self, from_channel: int, to_channel: int, amount: float) -> None:
        self.fx[from_channel].sends.append((to_channel, amount))

    def automate(self, targets, points, pos=0, length=None, curve="linear", name="") -> Automation:
        if isinstance(targets, Param):
            targets = [targets]
        for p in targets:
            p.ensure_id()
        a = Automation(list(targets), [(int(t), v) for t, v in points], pos, length, curve, name)
        self.automations.append(a)
        return a

    def end_tick(self) -> int:
        ends = [t.end_tick() for t in self.tracks] + [a.pos + (a.length or max(t for t, _ in a.points)) for a in self.automations]
        return max(ends + [self.length_ticks or 0])

    def seconds_per_tick(self) -> float:
        return 60.0 / self.bpm / TICKS_PER_BEAT

    # output ---------------------------------------------------------------------------------------
    def xml(self, repeat: int = 1, period: int | None = None) -> str:
        """The project as LMMS XML. repeat > 1 writes every pattern and automation `repeat` times,
        `period` ticks apart (used to render loops twice so reverb tails wrap around)."""
        period = period or self.end_tick()
        tracks = self.tracks
        autos = self.automations
        if repeat > 1:
            tracks = []
            for t in self.tracks:
                patterns = []
                for p in t.patterns:
                    if t.continuous:
                        held = [n for n in p.notes if p.pos + n.pos + n.length >= period]
                        rest = [n for n in p.notes if n not in held]
                        stretched = [Note(n.key, n.pos, n.length + (repeat - 1) * period, n.vol, n.pan,
                                          _repeat_bend(n.bend, period, repeat), n.bend_curve) for n in held]
                        patterns.append(Pattern(p.pos, p.length, rest + stretched, p.name))
                        patterns += [Pattern(p.pos + k * period, p.length, rest, p.name) for k in range(1, repeat) if rest]
                    else:
                        patterns += [Pattern(p.pos + k * period, p.length, p.notes, p.name) for k in range(repeat)]
                copy = InstrumentTrack(t.name, t.instrument, t.shaping, t.vol, t.pan, t.fx_channel, t.effects,
                                       patterns, t.pitch, t.muted)
                tracks.append(copy)
            autos = [Automation(a.targets, a.points, a.pos + k * period, a.length or max(tt for tt, _ in a.points),
                                a.curve, a.name) for k in range(repeat) for a in self.automations]
        lines = [
            '<?xml version="1.0"?>',
            "<!DOCTYPE lmms-project>",
            '<lmms-project type="song" version="1.0" creator="LMMS" creatorversion="1.2.2">',
            f'  <head timesig_numerator="4" timesig_denominator="4" bpm="{fmt(float(self.bpm))}" masterpitch="0" mastervol="{fmt(float(self.master_vol))}"/>',
            "  <song>",
            '    <trackcontainer type="song" visible="1" x="0" y="0" width="900" height="500" maximized="0" minimized="0">',
        ]
        lines += [t.xml("      ") for t in tracks]
        end = (self.length_ticks or 0) * (repeat if repeat > 1 else 1)
        if end:
            # LMMS sizes melody patterns from their notes, so the song would end at the last note. A
            # silent note at the end keeps the song (and the render) running through the last tail.
            marker = InstrumentTrack("(end of song)", TripleOsc([Osc("sine", 0.0)]), Shaping(vol=vol_env(0, 0, 0, 0)),
                                     vol=0.0, patterns=[Pattern(0, end, [Note(60, end - 1, 1, vol=0.0)], "end")])
            lines.append(marker.xml("      "))
        if autos:
            pats = "\n".join(a.xml("        ") for a in autos)
            lines.append(f'      <track type="5" name="Automation" muted="0" solo="0">\n        <automationtrack/>\n{pats}\n      </track>')
        lines.append("    </trackcontainer>")
        lines.append('    <track type="6" name="Automation track" muted="0" solo="0">\n      <automationtrack/>\n    </track>')
        lines.append('    <fxmixer visible="1" x="0" y="0" width="600" height="330" maximized="0" minimized="0">')
        lines += [c.xml("      ") for c in self.fx]
        lines.append("    </fxmixer>")
        lines.append('    <ControllerRackView visible="0" x="0" y="0" width="258" height="173" maximized="0" minimized="0"/>')
        lines.append('    <pianoroll visible="0" x="0" y="0" width="640" height="480" maximized="0" minimized="0"/>')
        lines.append('    <automationeditor visible="0" x="0" y="0" width="640" height="400" maximized="0" minimized="0"/>')
        if self.notes:
            lines.append(f'    <projectnotes visible="0" x="0" y="0" width="400" height="300" maximized="0" minimized="0"><![CDATA[{self.notes}]]></projectnotes>')
        lines.append(f'    <timeline lp0pos="0" lp1pos="{period}" lpstate="0"/>')
        lines.append("    <controllers/>")
        lines.append("  </song>")
        lines.append("</lmms-project>")
        return "\n".join(lines) + "\n"
