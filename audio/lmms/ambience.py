"""Ambience loops (Ambience.ogg): stereo, 45-60 s, mixed to -22 LUFS by the build.

Each ambience is a bed held for the whole loop (rain, wind, insects, hum: LMMS noise is independent
in the left and right channels, so beds are naturally wide) with events placed at seeded random times
and pans on top (drops on metal, waves, creaks, a foghorn, frogs, knocks). The projects run at 120 BPM
so one bar is two seconds. The build renders each loop twice and keeps the second pass, so tails and
reverb wrap around the loop point.
"""

from __future__ import annotations

import random

from .mmp import DualFilter, Env, Eq, Osc, ReverbSC, StereoEnhancer, vol_env
from .sheet import Layer, LoopProject
from .synths import clicks, crackle, fm_clang, grains, grit, kick, noise, perc, pings, swell, thunks, tone, whoosh

FILE = "Ambience"
BPM = 120.0


def loop_project(name: str, cue: str, seconds: float, notes: str) -> tuple[LoopProject, int, int]:
    lp = LoopProject(f"ambience_{name}", FILE, cue, bpm=BPM, seconds=seconds, notes=notes)
    near = lp.project.bus("Near", [ReverbSC(0.55, 6000, wet=1.0), Eq(hp=150)])
    far = lp.project.bus("Far", [ReverbSC(0.88, 3000, wet=1.0), Eq(hp=60, lp=5000)])
    return lp, near, far


def scatter(layer: Layer, rng: random.Random, length: float, count: int, dur: float, keys=(60, 60), vel=(40, 100),
            pan=(-80, 80), bend=None) -> Layer:
    for _ in range(count):
        layer.at(rng.uniform(0, length - dur), dur, rng.randint(*keys), rng.uniform(*vel), rng.uniform(*pan), bend)
    return layer


def harbor() -> tuple:
    seconds = 56.0
    lp, near, far = loop_project("harbor", "Amb_Harbor", seconds,
                                 "Amb_Harbor: rain on metal and water, waves lapping at the pilings, rope creaks and a "
                                 "distant foghorn.")
    rng = random.Random(1001)
    rain = noise("rain hiss", 4200, "sv_bandpass", 0.3, swell(0.01, 0.01), vol=200)
    rain.at(0, seconds)
    lp.bed(rain.gain(-2))
    water = noise("rain on water", 1800, "lowpass2x", 0.5, swell(0.01, 0.01), vol=200,
                  cut_env=Env(lfo_amount=0.12, lfo_hz=0.25, lfo_shape="sine"))
    water.at(0, seconds)
    lp.bed(water.gain(-4))
    fizz = scatter(crackle("drops on water", 6000, 0.002), rng, seconds, 1400, 0.002, vel=(15, 70))
    lp.layer(fizz.gain(-12))
    tin = pings("drops on tin", 0.05, index=40, ratio=7, fine=50, lp=9000)
    scatter(tin, rng, seconds, 700, 0.03, keys=(88, 100), vel=(10, 60), pan=(-90, 90))
    lp.layer(tin.gain(0), near)
    # gutter drips: two spouts dripping at their own uneven rate
    drip = tone("gutter drips", [Osc("sine", 100)], perc(0.03, 0.25, 0.05)[0], filt="lowpass", cutoff=3500)
    for spout, (pan, base) in enumerate(((-55, 0.9), (60, 1.3))):
        t = rng.uniform(0, 1)
        while t < seconds - 0.1:
            drip.at(t, 0.05, 79 + spout * 3 + rng.randint(-1, 1), rng.uniform(40, 80), pan, [(0.0, 0.0), (0.05, 6.0)])
            t += base * rng.uniform(0.7, 1.3)
    lp.layer(drip.gain(0), near)
    # waves against the pilings: slow swells of low-passed noise
    waves = noise("waves", 450, "lowpass2x", 0.6, vol_env(attack=1.2, decay=1.0, sustain=0.5, release=1.8), vol=200,
                  cut_env=Env(amount=0.3, attack=1.0, decay=1.4, sustain=0.2))
    t = 0.5
    while t < seconds - 3.5:
        waves.at(t, 2.0, 60, rng.uniform(60, 100), rng.uniform(-50, 50))
        t += rng.uniform(3.8, 6.5)
    lp.layer(waves.gain(10))
    slosh = noise("slosh", 700, "sv_bandpass", 0.8, vol_env(0.4, 0.6, 0.0, 0.5), vol=200)
    scatter(slosh, rng, seconds, 14, 0.8, vel=(40, 80), pan=(-70, 70))
    lp.layer(slosh.gain(8))
    # rope creaks: stick-slip clicks through a woody resonance, rate rising and falling
    creak = tone("rope creak", [Osc("square", 100)], swell(0.15, 0.25, 1.0), filt="sv_bandpass", cutoff=720, res=4.5)
    for t in (6.0, 19.5, 31.0, 44.5):
        t += rng.uniform(-1.5, 1.5)
        creak.at(t, 1.4, 22 + rng.randint(-1, 2), rng.uniform(60, 90), rng.uniform(-70, 70),
                 [(0.0, 0.0), (0.7, 10.0), (1.4, 3.0)])
    lp.layer(creak.gain(4), near)
    # the foghorn far out: a low, slightly detuned pair, swelling in and fading into the reverb
    horn = tone("foghorn", [Osc("saw", 100), Osc("square", 60, fine_l=-5, fine_r=5)], vol_env(1.5, 0.5, 0.9, 2.5),
                filt="lowpass2x", cutoff=380, res=0.9)
    for t in (11.0, 39.0):
        horn.at(t, 3.2, 38, 100)
        horn.at(t, 3.2, 45, 60)
    lp.layer(horn.gain(-16), far)
    return lp.project, [lp.cue(lufs=-22.0, cycles=2, mono=False, note="harbour in the rain")]


def mountain() -> tuple:
    seconds = 52.0
    lp, near, far = loop_project("mountain", "Amb_Mountain", seconds,
                                 "Amb_Mountain: cold wind in gusts, snow hiss, wind whistling in cables, distant metal "
                                 "knocks.")
    rng = random.Random(1002)
    bed = noise("wind bed", 420, "sv_bandpass", 0.5, swell(0.01, 0.01), vol=200,
                cut_env=Env(lfo_amount=0.12, lfo_hz=1 / 13.0, lfo_shape="sine"))
    bed.at(0, seconds)
    lp.bed(bed.gain(8))
    hiss = noise("snow hiss", 7000, "sv_highpass", 0.5, vol_env(0.01, 0.1, 1.0, 0.01, lfo_amount=0.2, lfo_hz=1 / 6.5),
                 vol=200)
    hiss.at(0, seconds)
    lp.bed(hiss.gain(-26))
    gust = noise("gusts", 650, "sv_bandpass", 0.6, vol_env(attack=2.2, decay=1.0, sustain=0.7, release=3.0), vol=200,
                 cut_env=Env(amount=0.35, attack=2.4, decay=2.0, sustain=0.4))
    whistle = noise("cable whistle", 1350, "sv_bandpass", 8.0, vol_env(attack=2.0, decay=1.0, sustain=0.6, release=2.5),
                    vol=200, cut_env=Env(amount=0.12, attack=2.2, decay=2.0, sustain=0.3, lfo_amount=0.03, lfo_hz=0.4))
    t = 1.0
    while t < seconds - 5:
        length = rng.uniform(2.5, 4.5)
        gust.at(t, length, 60, rng.uniform(70, 110), rng.uniform(-60, 60))
        if rng.random() < 0.7:
            whistle.at(t + 0.5, length * 0.8, 60, rng.uniform(40, 90), rng.uniform(-80, 80))
        t += rng.uniform(5.5, 9.0)
    lp.layer(gust.gain(12)); lp.layer(whistle.gain(-4))
    knock = pings("far metal", 0.6, index=45, ratio=6, fine=-30, lp=3500)
    thump = thunks("far thump", 120, 60, 90)
    for _ in range(6):
        t = rng.uniform(2, seconds - 3)
        key, pan = rng.randint(55, 64), rng.uniform(-80, 80)
        knock.at(t, 0.2, key, rng.uniform(50, 90), pan)
        thump.at(t, 0.09, 60, 70, pan)
        if rng.random() < 0.5:
            knock.at(t + rng.uniform(0.4, 0.9), 0.2, key + rng.choice((0, 2, -2)), rng.uniform(30, 60), pan)
    lp.layer(knock.gain(-6), far); lp.layer(thump.gain(-6), far)
    return lp.project, [lp.cue(lufs=-22.0, cycles=2, mono=False, note="mountain pass in the cold")]


def jungle() -> tuple:
    seconds = 48.0
    lp, near, far = loop_project("jungle", "Amb_Jungle", seconds,
                                 "Amb_Jungle: night insects, frog-like croaks and chirps (synthesised), dripping and "
                                 "leaves.")
    rng = random.Random(1003)
    # cicada-like bed: a narrow band of noise pulsing quickly
    cicada = noise("cicada bed", 5200, "sv_bandpass", 3.0, vol_env(0.01, 0.1, 1.0, 0.01, lfo_amount=0.4, lfo_hz=48), vol=200)
    cicada.at(0, seconds)
    lp.bed(cicada.gain(-6))
    air = noise("night air", 900, "sv_bandpass", 0.4, swell(0.01, 0.01), vol=200,
                cut_env=Env(lfo_amount=0.08, lfo_hz=1 / 12.0))
    air.at(0, seconds)
    lp.bed(air.gain(-10))
    # crickets: trains of short trilled chirps, each cricket with its own pitch, rhythm and place
    cricket = tone("crickets", [Osc("sine", 100), Osc("sine", 15, coarse=12)],
                   vol_env(0.004, 0.02, 0.8, 0.01, lfo_amount=0.9, lfo_hz=42, lfo_shape="square"))
    for c in range(4):
        key, pan = rng.randint(100, 106), rng.uniform(-90, 90)
        period, chirps = rng.uniform(0.55, 0.9), rng.randint(2, 4)
        t = rng.uniform(0, 1)
        while t < seconds - 1:
            if rng.random() < 0.85:
                for j in range(chirps):
                    cricket.at(t + j * 0.11, 0.07, key, rng.uniform(40, 80), pan)
            t += period * rng.uniform(0.9, 1.1)
    lp.layer(cricket.gain(-22))
    # frogs: buzzy croaks (a square through a band-pass, trilled by a fast LFO), in pairs and runs
    frog = tone("frogs", [Osc("square", 100), Osc("saw", 50, coarse=12)],
                vol_env(0.01, 0.05, 0.9, 0.05, lfo_amount=0.8, lfo_hz=26, lfo_shape="sine"),
                filt="sv_bandpass", cutoff=700, res=1.5)
    for _ in range(26):
        t, key, pan = rng.uniform(0, seconds - 2), rng.randint(45, 55), rng.uniform(-85, 85)
        for j in range(rng.randint(1, 3)):
            frog.at(t + j * 0.32, 0.18, key, rng.uniform(60, 100), pan, [(0.0, -1.0), (0.18, 1.5)])
    lp.layer(frog.gain(2), near)
    tree = tone("tree frogs", [Osc("sine", 100), Osc("triangle", 40, coarse=7)], perc(0.03, 0.2, 0.04)[0])
    for _ in range(60):
        t, key, pan = rng.uniform(0, seconds - 1), rng.randint(84, 90), rng.uniform(-80, 80)
        for j in range(rng.randint(1, 4)):
            tree.at(t + j * 0.09, 0.03, key, rng.uniform(30, 70), pan, [(0.0, -2.0), (0.03, 1.0)])
    lp.layer(tree.gain(-2), near)
    drops = tone("drips", [Osc("sine", 100)], perc(0.03, 0.25, 0.05)[0], filt="lowpass", cutoff=3000)
    scatter(drops, rng, seconds, 45, 0.05, keys=(76, 86), vel=(30, 80), pan=(-80, 80), bend=[(0.0, 0.0), (0.05, 6.0)])
    lp.layer(drops.gain(-2), near)
    leaves = whoosh("leaves", 3200, 1.2, width=0.3, peak=0.4)
    for _ in range(8):
        leaves.at(rng.uniform(0, seconds - 1.5), rng.uniform(0.8, 1.4), 60, rng.uniform(40, 80), rng.uniform(-80, 80))
    lp.layer(leaves.gain(-6))
    return lp.project, [lp.cue(lufs=-22.0, cycles=2, mono=False, note="jungle at night")]


def camp() -> tuple:
    seconds = 60.0
    lp, near, far = loop_project("camp", "Amb_Camp", seconds,
                                 "Amb_Camp: the lobby camp: generator hum and chug, fire crackle, wind and a faint radio.")
    rng = random.Random(1004)
    # the generator: 50 Hz hum (3000 whole cycles per loop) and a 25 Hz engine chug
    hum = tone("generator hum", [Osc("saw", 100), Osc("square", 25, coarse=12)], swell(0.01, 0.01), filt="lowpass2x",
               cutoff=500, res=0.8)
    hum.at(0, seconds, 31, 100, bend=[(0, 0.349)])
    lp.bed(hum.gain(-18))
    chug = noise("generator chug", 300, "lowpass2x", 0.8, vol_env(0.01, 0.1, 1.0, 0.01, lfo_amount=0.5, lfo_hz=25,
                 lfo_shape="square"), vol=200)
    chug.at(0, seconds)
    lp.bed(chug.gain(-2))
    roar = noise("fire roar", 420, "lowpass2x", 0.7, vol_env(0.01, 0.1, 1.0, 0.01, lfo_amount=0.2, lfo_hz=0.7), vol=200)
    roar.at(0, seconds, pan=-25)
    lp.bed(roar.gain(4))
    pops = scatter(crackle("fire crackle", 3000, 0.003), rng, seconds, 420, 0.003, vel=(20, 100), pan=(-45, -10))
    lp.layer(pops.gain(6), near)
    snaps = scatter(crackle("fire snaps", 1400, 0.008), rng, seconds, 40, 0.008, vel=(40, 110), pan=(-40, -15))
    lp.layer(snaps.gain(6), near)
    wind = noise("wind", 380, "sv_bandpass", 0.5, swell(0.01, 0.01), vol=200,
                 cut_env=Env(lfo_amount=0.1, lfo_hz=0.1, lfo_shape="sine"))
    wind.at(0, seconds)
    lp.bed(wind.gain(2))
    radio = noise("radio hiss", 1900, "sv_bandpass", 0.5, vol_env(0.01, 0.1, 1.0, 0.01, lfo_amount=0.2, lfo_hz=5,
                  lfo_shape="random"), vol=200, effects=[grit(2)])
    radio.at(0, seconds, pan=55)
    lp.bed(radio.gain(-16))
    squelch = noise("radio squelch", 1700, "sv_bandpass", 0.6, vol_env(0.003, 0.12, 0.2, 0.1), vol=200, effects=[grit(3)])
    for t in (14.0, 37.5, 51.0):
        squelch.at(t, 0.3, 60, 70, 55)
    lp.layer(squelch.gain(-2))
    return lp.project, [lp.cue(lufs=-22.0, cycles=2, mono=False, note="the camp")]


def dark() -> tuple:
    seconds = 46.0
    lp, near, far = loop_project("dark", "Amb_Dark", seconds,
                                 "Amb_Dark: the overlay outside the light: a low rumble, breathy filtered noise and faint "
                                 "distant knocks.")
    rng = random.Random(1005)
    rumble = noise("rumble", 110, "lowpass2x", 0.7, vol_env(0.01, 0.1, 1.0, 0.01, lfo_amount=0.25, lfo_hz=1 / 11.5), vol=200)
    rumble.at(0, seconds)
    lp.bed(rumble.gain(12))
    # a low, slightly beating sub cluster under the rumble
    drone = tone("sub drone", [Osc("saw", 100), Osc("saw", 100, fine_l=-7, fine_r=7)], swell(0.01, 0.01),
                 filt="lowpass2x", cutoff=150, res=1.2)
    drone.at(0, seconds, 26, 70)
    drone.at(0, seconds, 27, 55)
    lp.bed(drone.gain(-20))
    breath = noise("breath", 11000, "formant", 1.3, vol_env(attack=1.6, decay=0.6, sustain=0.4, release=2.0), vol=200,
                   cut_env=Env(amount=-0.4, attack=1.5, decay=1.5, sustain=0.5))
    t = 1.0
    while t < seconds - 4.5:
        breath.at(t, rng.uniform(1.8, 2.8), 60, rng.uniform(50, 90), rng.uniform(-80, 80))
        t += rng.uniform(4.5, 8.0)
    lp.layer(breath.gain(16), far)
    knock = thunks("distant knocks", 160, 70, 90, 10)
    wood = noise("knock wood", 600, "sv_bandpass", 2.5, perc(0.04, 0.2, 0.1)[0], vol=200)
    for _ in range(5):
        t, pan = rng.uniform(2, seconds - 3), rng.uniform(-90, 90)
        n = rng.choice((1, 2, 2, 3))
        for j in range(n):
            knock.at(t + j * 0.42, 0.09, 60, rng.uniform(60, 100), pan)
            wood.at(t + j * 0.42, 0.04, 60, rng.uniform(60, 100), pan)
    lp.layer(knock.gain(2), far); lp.layer(wood.gain(18), far)
    return lp.project, [lp.cue(lufs=-22.0, cycles=2, mono=False, note="outside the light")]


def build() -> list:
    return [harbor(), mountain(), jungle(), camp(), dark()]
