"""World sounds (SFX_World.ogg): footsteps and movement, the body (hurt, healing, downed), the infected,
the bosses, the beacon and power, supply and radio, UI, the evacuation and the weather.

The infected are synthesised voices with no words: a saw with a sub-octave and breath noise through
LMMS's vowel formant filter, roughened by a random LFO on the volume and bent in pitch along a
contour (synths.voice and synths.contour), then distorted and given a room.
"""

from __future__ import annotations

import random

from .mmp import (Delay, DualFilter, Env, Eq, Flanger, Osc, ReverbSC, StereoEnhancer, Waveshaper, tanh_curve,
                  vol_env)
from .sheet import Layer, LoopProject, Sheet
from .synths import (clicks, contour, crackle, fm_clang, grains, grit, kick, noise, perc, pings, scrapes, swell,
                     thunks, tone, voice, whoosh)

FILE = "SFX_World"


def rooms(size: float = 0.6, color: float = 6000, hp: float = 200) -> dict:
    return {"Room": [ReverbSC(size, color, wet=1.0), Eq(hp=hp)]}


# --------------------------------------------------------------------------------------------------
# Footsteps and movement


def footstep(surface: str, i: int) -> list[Layer]:
    rng = random.Random(f"{surface}{i}")
    k = [0.0, 0.07, -0.06, 0.03][i]
    toe = 0.055 + 0.015 * rng.random()
    if surface == "Concrete":
        heel = thunks("heel", 150 * (1 + k), 70, 35)
        scuff = noise("scuff", 2300 * (1 + k), "sv_bandpass", 0.8, perc(0.012, 0.15, 0.04)[0], vol=200)
        grit_ = grains(crackle("grit", 4200), rng, 0.0, 0.05, 6, vel=(20, 60))
        heel.at(0, 0.035, vel=110); scuff.at(0, 0.012, vel=110); heel.at(toe, 0.03, vel=55); scuff.at(toe, 0.012, vel=60)
        return [heel.gain(-11), scuff.gain(16), grit_.gain(-10)]
    if surface == "Dirt":
        thud = noise("thud", 520 * (1 + k), "lowpass2x", 0.6, perc(0.03, 0.2, 0.06)[0], vol=200)
        crunch = grains(crackle("crunch", 2000 * (1 + k), 0.004), rng, 0.0, 0.09, 16, vel=(25, 80))
        thud.at(0, 0.03, vel=110); thud.at(toe, 0.03, vel=60)
        return [thud.gain(18), crunch.gain(-8)]
    if surface == "Metal":
        heel = thunks("heel", 170 * (1 + k), 90, 45, 15)
        ring = pings("grate", 0.18, index=60, ratio=6, fine=-25 + 10 * i, lp=6000)
        scuff = noise("scuff", 2600, "sv_bandpass", 0.8, perc(0.01, 0.15, 0.03)[0], vol=200)
        key = 74 + rng.randint(-2, 2)
        heel.at(0, 0.045, vel=110); ring.at(0, 0.06, key, 90); scuff.at(0, 0.01, vel=90)
        heel.at(toe, 0.04, vel=50); ring.at(toe, 0.05, key + 5, 45)
        return [heel.gain(-4), ring.gain(-4), scuff.gain(10)]
    if surface == "Wood":
        knock = noise("knock", 430 * (1 + k), "sv_bandpass", 3.0, perc(0.03, 0.2, 0.06)[0], vol=200)
        heel = thunks("heel", 130 * (1 + k), 70, 50)
        creak = noise("creak", 650 * (1 + k), "sv_bandpass", 6.0, swell(0.02, 0.04, 0.6),
                      cut_env=Env(amount=0.04, attack=0.09, decay=0.02, sustain=1.0, release=0.02))
        knock.at(0, 0.03, vel=110); heel.at(0, 0.05, vel=90); knock.at(toe, 0.03, vel=55)
        layers = [knock.gain(18), heel.gain(-8)]
        if i % 2 == 0:
            creak.at(0.03, 0.1, vel=60)
            layers.append(creak.gain(2))
        return layers
    if surface == "Snow":
        crunch = crackle("crunch", 1500 * (1 + k), 0.005)
        for _ in range(26):
            t = abs(rng.gauss(0.05, 0.035))
            crunch.at(t, 0.005, vel=rng.uniform(25, 90))
        thud = noise("thud", 300, "lowpass2x", 0.6, perc(0.04, 0.2, 0.08)[0], vol=200)
        hiss = noise("hiss", 5000, "sv_bandpass", 0.5, perc(0.05, 0.2, 0.08)[0])
        thud.at(0, 0.04, vel=100); hiss.at(0, 0.05, vel=80)
        return [crunch.gain(-6), thud.gain(16), hiss.gain(4)]
    if surface == "Water":
        splash = noise("splash", 2400 * (1 + k), "lowpass2x", 0.5, vol_env(0.008, 0.12, 0.0, 0.08), vol=200)
        slosh = noise("slosh", 600, "lowpass2x", 0.7, vol_env(0.03, 0.2, 0.0, 0.12), vol=200)
        drops = tone("drops", [Osc("sine", 100)], perc(0.02, 0.2, 0.03)[0])
        for _ in range(5):
            t = rng.uniform(0.04, 0.28)
            drops.at(t, 0.03, rng.randint(84, 96), rng.uniform(30, 80), bend=[(0.0, 0.0), (0.03, 5.0)])
        splash.at(0, 0.13, vel=110); slosh.at(0.02, 0.22, vel=100)
        return [splash.gain(14), slosh.gain(16), drops.gain(-14)]
    raise ValueError(surface)


def movement_sounds() -> list:
    sheet = Sheet("world_footsteps", FILE, rooms=rooms(0.4, 6000, 300),
                  notes="Boot footsteps on six surfaces, four takes each: a heel strike and a softer toe.")
    for surface in ("Concrete", "Dirt", "Metal", "Wood", "Snow", "Water"):
        for i in range(4):
            sheet.sound(f"Step_{surface}{i + 1}", 0.4, footstep(surface, i), peak_db=-16.0 if surface != "Water" else -14.0,
                        sends={"Room": 0.08})
    out = [(sheet.project, sheet.cues)]

    sheet = Sheet("world_movement", FILE, rooms=rooms(0.45, 6000, 300), notes="Jump, landings, slide and crouch.")
    rng = random.Random(5)
    cloth = whoosh("cloth", 1200, 0.25, width=0.3)
    gear = grains(clicks("gear", 3200, 1.3), rng, 0.05, 0.2, 4, vel=(40, 90))
    push = noise("push", 1800, "sv_bandpass", 0.7, perc(0.02, 0.15, 0.05)[0], vol=200)
    cloth.at(0, 0.25, vel=100); push.at(0, 0.02, vel=100)
    sheet.sound("Jump", 0.4, [cloth, gear.gain(-10), push.gain(12)], peak_db=-12.0)
    thud = noise("thud", 400, "lowpass2x", 0.6, perc(0.04, 0.2, 0.08)[0], vol=200)
    body = thunks("body", 110, 60, 60)
    cloth = whoosh("cloth", 1000, 0.15, width=0.3, peak=0.2)
    thud.at(0, 0.04, vel=110); body.at(0, 0.06, vel=90); cloth.at(0, 0.15, vel=80)
    sheet.sound("Land_Soft", 0.35, [thud.gain(16), body.gain(-6), cloth.gain(-4)], peak_db=-12.0)
    rng = random.Random(6)
    thud = noise("thud", 600, "lowpass2x", 0.6, perc(0.05, 0.25, 0.12)[0], vol=200, effects=[grit(2)])
    body = kick("body", 120, 45, 160, dist=20, noise_amt=0.3, click=0.3)
    gear = grains(clicks("gear", 3000, 1.2), rng, 0.01, 0.25, 7, vel=(40, 110))
    grit_ = grains(crackle("grit", 3500), rng, 0.0, 0.12, 12, vel=(20, 70))
    thud.at(0, 0.05, vel=120); body.at(0, 0.16)
    sheet.sound("Land_Hard", 0.55, [thud.gain(18), body.gain(-10), gear.gain(-10), grit_.gain(-12)], peak_db=-8.0,
                sends={"Room": 0.1})
    scrape = noise("scrape", 1600, "sv_bandpass", 0.5, swell(0.03, 0.15, 0.9), vol=200, effects=[grit(2)],
                   cut_env=Env(amount=0.0, lfo_amount=0.15, lfo_hz=9.0, lfo_shape="random"))
    gravel = grains(crackle("gravel", 2600, 0.003), random.Random(7), 0.02, 0.6, 40, vel=(20, 70))
    cloth = whoosh("cloth", 900, 0.6, width=0.4, peak=0.3)
    scrape.at(0, 0.55, vel=100); cloth.at(0, 0.6, vel=70)
    sheet.sound("Slide", 0.85, [scrape.gain(12), gravel.gain(-10), cloth.gain(-6)], peak_db=-10.0)
    rng = random.Random(8)
    cloth = whoosh("cloth", 900, 0.22, width=0.3)
    gear = grains(clicks("gear", 2800, 1.2), rng, 0.05, 0.2, 3, vel=(30, 70))
    knee = noise("knee", 350, "lowpass2x", 0.6, perc(0.03, 0.2, 0.06)[0], vol=200)
    cloth.at(0, 0.22, vel=90); knee.at(0.17, 0.03, vel=80)
    sheet.sound("Crouch", 0.35, [cloth, gear.gain(-12), knee.gain(12)], peak_db=-15.0)
    out.append((sheet.project, sheet.cues))
    return out


# --------------------------------------------------------------------------------------------------
# The body: hurt, healing, downed


def body_sounds() -> list:
    sheet = Sheet("world_body", FILE, rooms=rooms(0.5, 5000, 200),
                  notes="Hits on the player (a body thump and a sharp exhale of noise, no voice), healing items, "
                        "going down and being revived.")
    for i in range(3):
        k = [0, 1, -1][i]
        thump = kick("thump", 120 + 10 * k, 50, 110, dist=20, noise_amt=0.25, click=0.2)
        env = vol_env(attack=0.008, decay=0.22 + 0.04 * k, sustain=0.0, release=0.06)
        breath = noise("exhale", 1300 + 200 * k, "sv_bandpass", 0.5, env, vol=200,
                       cut_env=Env(amount=0.12, decay=0.2, sustain=0.0))
        flesh = noise("flesh", 700, "lowpass2x", 0.8, perc(0.025, 0.15, 0.05)[0], vol=200)
        thump.at(0, 0.11); breath.at(0.01, 0.26); flesh.at(0, 0.025)
        sheet.sound(f"Hurt{i + 1}", 0.45, [thump.gain(-10), breath.gain(14), flesh.gain(14)], peak_db=-6.0)
    rng = random.Random(20)
    rip = crackle("rip", 2400, 0.004)
    for j in range(60):
        t = 0.02 + 0.26 * j / 60 + rng.uniform(-0.003, 0.003)
        rip.at(t, 0.004, vel=rng.uniform(40, 110))
    tear = noise("tear", 2000, "sv_bandpass", 0.6, swell(0.02, 0.05, 0.8), vol=200,
                 cut_env=Env(amount=0.2, attack=0.25, decay=0.05, sustain=1.0))
    wrap = whoosh("wrap", 1100, 0.3, width=0.35)
    tear.at(0.02, 0.26, vel=80)
    for t in (0.42, 0.78, 1.1):
        wrap.at(t, 0.3, vel=rng.uniform(70, 100))
    sheet.sound("Bandage", 1.5, [rip.gain(-6), tear.gain(6), wrap.gain(-4)], peak_db=-11.0)
    cap = clicks("cap", 2600, 1.3, 0.005)
    hiss = noise("hiss", 6500, "sv_bandpass", 0.5, vol_env(0.02, 0.35, 0.0, 0.1), vol=200)
    plunger = scrapes("plunger", 1800, rise=True, q=1.5, length=0.3)
    cap.at(0, 0.005, vel=110); cap.at(0.08, 0.005, vel=70); plunger.at(0.18, 0.3, vel=50); hiss.at(0.2, 0.35, vel=90)
    sheet.sound("Syringe", 0.8, [cap, hiss.gain(6), plunger.gain(-14)], peak_db=-12.0)
    rng = random.Random(21)
    velcro = crackle("velcro", 3000, 0.003)
    for j in range(70):
        velcro.at(0.03 + 0.32 * j / 70 + rng.uniform(-0.002, 0.002), 0.003, vel=rng.uniform(30, 110))
    buckle = clicks("buckle", 2300, 1.2, 0.006)
    thunk = thunks("snap", 200, 100, 50)
    buckle.at(0.55, 0.006, vel=120); thunk.at(0.55, 0.05, vel=100); buckle.at(0.6, 0.006, vel=60)
    sheet.sound("Splint", 0.9, [velcro.gain(-4), buckle, thunk.gain(-8)], peak_db=-11.0)
    rng = random.Random(22)
    zip_ = clicks("zip", 2600, 1.0, 0.003)
    t = 0.0
    for j in range(28):
        zip_.at(t, 0.003, vel=rng.uniform(60, 100))
        t += 0.012 + 0.004 * rng.random()
    teeth = noise("zip band", 2200, "sv_bandpass", 0.9, swell(0.02, 0.04, 0.7), vol=200,
                  cut_env=Env(amount=0.12, attack=0.35, decay=0.05, sustain=1.0))
    teeth.at(0.0, t, vel=60)
    rummage = grains(clicks("rummage", 1800, 1.0, 0.008), rng, 0.55, 1.2, 9, vel=(30, 80))
    rustle = whoosh("rustle", 1500, 0.5, width=0.3)
    rustle.at(0.6, 0.5, vel=70)
    plastic = pings("plastic", 0.03, index=25, ratio=5, fine=10, lp=5000)
    for _ in range(4):
        plastic.at(rng.uniform(0.6, 1.15), 0.02, rng.randint(76, 84), rng.uniform(30, 60))
    sheet.sound("Medkit", 1.4, [zip_.gain(-4), teeth.gain(2), rummage.gain(-8), rustle.gain(-6), plastic.gain(-8)], peak_db=-11.0)
    # going down: a heavy body fall, then a muffled ringing as the hearing goes
    fall = kick("fall", 90, 38, 300, dist=25, noise_amt=0.4, click=0.3, env_slope=0.4)
    thud = noise("thud", 500, "lowpass2x", 0.6, perc(0.08, 0.25, 0.2)[0], vol=200, effects=[grit(2)])
    gear = grains(clicks("gear", 2600, 1.2), random.Random(23), 0.02, 0.2, 6, vel=(40, 100))
    ring = tone("ringing", [Osc("sine", 100), Osc("sine", 70, fine_l=5, fine_r=-5)], vol_env(0.3, 0.5, 0.6, 1.6),
                filt="lowpass", cutoff=2500)
    drone = tone("drone", [Osc("sine", 100), Osc("triangle", 40, coarse=-12)], vol_env(0.4, 0.5, 0.7, 1.4),
                 filt="lowpass", cutoff=300)
    fall.at(0, 0.3); thud.at(0, 0.08); ring.at(0.1, 1.1, 91, 60); drone.at(0.05, 1.1, 38, 80)
    sheet.sound("Downed", 2.8, [fall.gain(-8), thud.gain(16), gear.gain(-12), ring.gain(-5), drone.gain(-6)],
                peak_db=-4.0, sends={"Room": 0.15})
    # revived: an airy swell resolving to a soft major chord
    air = noise("air", 900, "sv_bandpass", 0.4, vol_env(0.6, 0.4, 0.5, 0.6), vol=200,
                cut_env=Env(amount=0.25, attack=0.7, decay=0.5, sustain=0.6))
    pad = tone("pad", [Osc("triangle", 60), Osc("sine", 50, coarse=12), Osc("saw", 15, fine_l=-8, fine_r=8)],
               vol_env(0.5, 0.4, 0.7, 0.7), filt="lowpass", cutoff=2400)
    air.at(0, 0.9, vel=100)
    for key in (64, 68, 71, 76):  # E major
        pad.at(0.25, 0.75, key, 70)
    sheet.sound("Revived", 1.9, [air.gain(10), pad.gain(-8)], peak_db=-10.0, sends={"Room": 0.3})
    return [(sheet.project, sheet.cues)]


def body_loops() -> list:
    out = []
    # low health: a slow lub-dub (four beats at 75 BPM)
    lp = LoopProject("world_heartbeat_loop", FILE, "Heartbeat", seconds=3.2,
                     notes="Heartbeat: lub-dub at 75 BPM, Kicker with a low-passed body.")
    lub = kick("lub", 62, 38, 140, dist=10, noise_amt=0.05, click=0.05, env_slope=0.35, filt="lowpass", cutoff=400)
    dub = kick("dub", 55, 36, 110, dist=8, noise_amt=0.05, click=0.02, env_slope=0.35, filt="lowpass", cutoff=350)
    for b in range(4):
        lub.at(b * 0.8, 0.14, vel=110); dub.at(b * 0.8 + 0.2, 0.11, vel=80)
    lp.layer(lub); lp.layer(dub.gain(-2))
    out.append((lp.project, [lp.cue(peak_db=-8.0, cycles=2, period=0.8, note="low-health heartbeat")]))
    # being revived: fabric and gear rustling
    lp = LoopProject("world_revive_loop", FILE, "Revive_Loop", seconds=3.2, notes="Revive_Loop: hands working on gear.")
    rng = random.Random(30)
    rustle = whoosh("rustle", 1300, 0.35, width=0.3)
    for t in (0.0, 0.45, 0.8, 1.35, 1.7, 2.2, 2.6):
        rustle.at(t, 0.35 + 0.1 * rng.random(), vel=rng.uniform(50, 100))
    gear = grains(clicks("gear", 2800, 1.2), rng, 0.0, 3.1, 10, vel=(25, 70))
    strap = noise("strap", 900, "sv_bandpass", 1.0, perc(0.05, 0.2, 0.1)[0], vol=200)
    for t in (0.6, 1.9, 2.9):
        strap.at(t, 0.05, vel=70)
    lp.layer(rustle); lp.layer(gear.gain(-10)); lp.layer(strap.gain(6))
    out.append((lp.project, [lp.cue(peak_db=-14.0, cycles=2, note="revive rustle")]))
    # breathing through a gas mask: muffled inhale through the filter, exhale with the valve clicking
    lp = LoopProject("world_gasmask_loop", FILE, "GasMask_Loop", seconds=4.0, notes="GasMask_Loop: one breath cycle.")
    inhale = noise("inhale", 850, "sv_bandpass", 2.5, vol_env(0.5, 0.6, 0.0, 0.2), vol=200,
                   cut_env=Env(amount=0.06, attack=0.8, decay=0.4, sustain=0.5))
    exhale = noise("exhale", 520, "sv_bandpass", 2.0, vol_env(0.15, 1.0, 0.0, 0.3), vol=200,
                   cut_env=Env(amount=0.05, decay=1.0, sustain=0.0), effects=[grit(1.5)])
    valve = clicks("valve", 1400, 1.5, 0.006)
    inhale.at(0.1, 1.2, vel=90); exhale.at(1.7, 1.3, vel=100); valve.at(1.7, 0.006, vel=80); valve.at(2.9, 0.006, vel=50)
    lp.layer(inhale.gain(10)); lp.layer(exhale.gain(12)); lp.layer(valve.gain(-10))
    out.append((lp.project, [lp.cue(peak_db=-14.0, cycles=2, note="breathing through a mask")]))
    # gas leaking
    lp = LoopProject("world_gas_loop", FILE, "Gas_Loop", seconds=3.0, notes="Gas_Loop: a steady hiss that wavers.")
    hiss = noise("hiss", 4800, "sv_bandpass", 0.4, vol_env(0.01, 0.1, 1.0, 0.01, lfo_amount=0.12, lfo_hz=5.0, lfo_shape="random"),
                 vol=200, cut_env=Env(amount=0.0, lfo_amount=0.05, lfo_hz=0.7, lfo_shape="sine"))
    low = noise("roar", 900, "lowpass2x", 0.5, swell(0.01, 0.01, 1.0), vol=200)
    hiss.at(0, 3.0); low.at(0, 3.0)
    lp.bed(hiss.gain(6)); lp.bed(low.gain(-2))
    out.append((lp.project, [lp.cue(peak_db=-14.0, cycles=2, note="gas hiss")]))
    return out


# --------------------------------------------------------------------------------------------------
# The infected


def bloops(name: str, rng: random.Random, start: float, end: float, count: int, keys=(60, 74), vel=(30, 90)) -> Layer:
    """Wet bubbles: short sines that bend up as they pop."""
    layer = tone(name, [Osc("sine", 100)], perc(0.02, 0.25, 0.03)[0], filt="lowpass", cutoff=3000)
    for _ in range(count):
        layer.at(rng.uniform(start, end), 0.04, rng.randint(*keys), rng.uniform(*vel), bend=[(0.0, 0.0), (0.04, 7.0)])
    return layer


def hall() -> dict:
    return {"Room": [ReverbSC(0.6, 5000, wet=1.0), Eq(hp=200)], "Hall": [ReverbSC(0.86, 4000, wet=1.0), Eq(hp=150)]}


def infected_sounds() -> list:
    out = []
    sheet = Sheet("world_infected_common", FILE, rooms=hall(),
                  notes="Shamblers, runners and their deaths: wordless synthesised voices (saw + sub + breath through "
                        "the vowel formant filter, random-LFO rasp, pitch contours as note bends).")
    groans = [  # key, length, vowel, vowel env amount, contour, rough, breath, drive
        (43, 1.5, 10600, 0.55, [(0, 0), (0.5, 2), (1.5, -4)], 0.45, 30, 5),
        (45, 1.3, 11500, -0.5, [(0, 1), (0.4, 3), (1.3, -3)], 0.5, 35, 6),
        (41, 1.9, 10800, 0.5, [(0, -1), (0.8, 2), (1.9, -5)], 0.4, 25, 4),
        (46, 1.1, 12000, -0.6, [(0, 2), (0.3, 4), (1.1, -2)], 0.55, 40, 6),
        (44, 1.6, 11000, 0.6, [(0, 0), (0.6, -1), (1.0, 2), (1.6, -4)], 0.45, 30, 5),
        (42, 1.3, 10500, 0.45, [(0, 3), (0.4, 1), (1.3, -5)], 0.6, 35, 5),
    ]
    for i, (key, length, vowel, amt, pts, rough, breath, drive) in enumerate(groans):
        rng = random.Random(100 + i)
        v = voice("voice", 0.2, 0.35, vowel, Env(amount=amt, attack=length * 0.5, decay=length * 0.5, sustain=0.2),
                  rough=rough, rough_hz=rng.uniform(20, 32), breath=breath, drive=drive)
        v.at(0, length, key, 100, bend=contour(pts, rng, 0.4))
        sheet.sound(f"Shambler_Groan{i + 1}", length + 0.6, [v.gain(-6)], peak_db=-6.0, sends={"Room": 0.15})
    for i in range(3):
        rng = random.Random(110 + i)
        key = [52, 55, 50][i]
        v = voice("snarl", 0.02, 0.15, 800 + 300 * i, Env(amount=0.35, attack=0.12, decay=0.3, sustain=0.3),
                  rough=0.5, rough_hz=35, breath=55, drive=9)
        v.at(0, 0.5, key, 100, bend=contour([(0, -2), (0.12, 3), (0.5, -4)], rng, 0.6))
        swipe = whoosh("swipe", 900, 0.22)
        swipe.at(0.28, 0.22, vel=100)
        sheet.sound(f"Shambler_Attack{i + 1}", 0.9, [v.gain(-6), swipe.gain(-2)], peak_db=-4.0, sends={"Room": 0.12})
    for i in range(3):
        rng = random.Random(120 + i)
        key, length = [74, 77, 72][i], [0.95, 1.1, 0.85][i]
        pts = [(0, -4), (0.3, 3), (length, -7)]
        v = voice("shriek", 0.04, 0.2, 3800, Env(amount=0.6, attack=0.3, decay=0.5, sustain=0.4), rough=0.25,
                  rough_hz=45, breath=60, drive=9, effects=[Eq(peaks=[(2800, 6, 1.5)], hp=300)])
        v2 = voice("shriek 2", 0.06, 0.2, 5200, Env(amount=0.4, attack=0.3, decay=0.5, sustain=0.4), rough=0.3,
                   rough_hz=52, breath=70, drive=9)
        v.at(0, length, key, 100, bend=contour(pts, rng, 0.7))
        v2.at(0.02, length, key + 7, 100, bend=contour(pts, rng, 0.9))
        sheet.sound(f"Runner_Shriek{i + 1}", length + 0.6, [v.gain(-8), v2.gain(-16)], peak_db=-3.0, sends={"Room": 0.2})
    for i in range(4):
        rng = random.Random(130 + i)
        key, length = [48, 50, 46, 52][i], [1.0, 1.2, 1.3, 0.9][i]
        v = voice("voice", 0.03, 0.3, 900 + 200 * i, Env(amount=0.8, attack=0.1, decay=length, sustain=0.0),
                  rough=0.55, rough_hz=rng.uniform(22, 34), breath=50, drive=7)
        v.at(0, length, key, 100, bend=contour([(0, 2), (0.15, 3), (length, -10)], rng, 0.5))
        fall = kick("fall", 95, 40, 220, dist=20, noise_amt=0.3, click=0.2)
        thud = noise("thud", 450, "lowpass2x", 0.6, perc(0.05, 0.25, 0.12)[0], vol=200)
        fall.at(length * 0.85, 0.22); thud.at(length * 0.85, 0.05)
        sheet.sound(f"Infected_Death{i + 1}", length + 0.8, [v.gain(-6), fall.gain(-10), thud.gain(14)], peak_db=-6.0,
                    sends={"Room": 0.15})
    for i in range(3):
        rng = random.Random(140 + i)
        v = voice("grunt", 0.01, 0.06, 700 + 250 * i, Env(amount=0.3, decay=0.15, sustain=0.0), rough=0.6, rough_hz=30,
                  breath=50, drive=8)
        v.at(0.01, 0.16, [49, 52, 47][i], 100, bend=contour([(0, 2), (0.16, -3)], rng, 0.4))
        thump = kick("thump", 120, 55, 90, dist=15, noise_amt=0.3, click=0.2)
        flesh = noise("flesh", 650, "lowpass2x", 0.8, perc(0.025, 0.15, 0.05)[0], vol=200)
        thump.at(0, 0.09); flesh.at(0, 0.025)
        sheet.sound(f"Infected_Hit{i + 1}", 0.45, [v.gain(-8), thump.gain(-14), flesh.gain(12)], peak_db=-8.0)
    out.append((sheet.project, sheet.cues))

    sheet = Sheet("world_infected_special", FILE, rooms=hall(),
                  notes="Howler, Bloater, Spitter, Binder, Ripper, Brute and Stalker sounds.")
    for i in range(2):
        rng = random.Random(150 + i)
        key, length = [80, 83][i], [1.7, 1.55][i]
        pts = [(0, -5), (0.25, 0)]
        t = 0.25
        while t < length:  # a wide, uneven vibrato
            pts.append((t + 0.08, 0.7 + 0.2 * rng.random()))
            pts.append((t + 0.16, -0.5))
            t += 0.16
        pts.append((length, -9))
        layers = []
        for j, (detune, vowel) in enumerate(((0.0, 6500), (0.35, 7200))):
            v = voice(f"scream {j + 1}", 0.08, 0.35, vowel, Env(amount=0.3, attack=0.5, decay=1.0, sustain=0.6),
                      rough=0.2, rough_hz=48, breath=70, drive=10, effects=[Eq(peaks=[(3200, 5, 1.2)], hp=400)])
            v.at(0, length, key, 100, bend=[(tt, vv + detune) for tt, vv in contour(pts, rng, 0.3, step=0.04)])
            layers.append(v.gain(-8 - 6 * j))
        sheet.sound(f"Howler_Scream{i + 1}", 2.0, layers, peak_db=-3.0, sends={"Room": 0.15, "Hall": 0.25})
    for i in range(2):
        rng = random.Random(160 + i)
        v = voice("gurgle", 0.2, 0.3, 12000, Env(amount=-0.4, attack=0.4, decay=0.8, sustain=0.4), rough=0.85,
                  rough_hz=13 + 3 * i, breath=55, drive=5)
        v.at(0, 1.2, [37, 39][i], 100, bend=contour([(0, 0), (0.6, 2), (1.2, -3)], rng, 0.8))
        b = bloops("bubbles", rng, 0.1, 1.2, 14, keys=(58, 72))
        sheet.sound(f"Bloater_Gurgle{i + 1}", 1.7, [v.gain(-6), b.gain(-8)], peak_db=-6.0, sends={"Room": 0.15})
    rng = random.Random(165)
    pop = kick("pop", 110, 38, 320, dist=30, noise_amt=0.5, click=0.6, env_slope=0.35)
    gush = noise("gush", 1400, "lowpass2x", 0.6, perc(0.1, 0.3, 0.5)[0], vol=200, effects=[grit(3)])
    splat = crackle("splatter", 1300, 0.006)
    for _ in range(45):
        splat.at(0.05 + abs(rng.gauss(0, 0.25)), 0.006, vel=rng.uniform(30, 100))
    b = bloops("bubbles", rng, 0.05, 0.9, 16, keys=(55, 70), vel=(40, 100))
    pop.at(0, 0.32); gush.at(0, 0.1)
    sheet.sound("Bloater_Burst", 1.6, [pop.gain(-6), gush.gain(18), splat.gain(-4), b.gain(-6)], peak_db=-3.0,
                sends={"Room": 0.2})
    for i in range(2):
        rng = random.Random(170 + i)
        hock = voice("hock", 0.02, 0.05, 900, Env(amount=0.3, decay=0.12, sustain=0.0), rough=0.8, rough_hz=28,
                     breath=80, drive=8)
        hock.at(0, 0.16, [52, 49][i], 100, bend=contour([(0, 0), (0.16, 3)], rng, 0.5))
        spit = noise("spit", 2600 + 300 * i, "sv_bandpass", 0.5, vol_env(0.005, 0.07, 0.0, 0.04), vol=200, effects=[grit(3)])
        spit.at(0.17, 0.08, vel=110)
        splat = crackle("splat", 1200, 0.006)
        for _ in range(14):
            splat.at(0.3 + abs(rng.gauss(0, 0.06)), 0.006, vel=rng.uniform(30, 90))
        sheet.sound(f"Spitter_Spit{i + 1}", 0.75, [hock.gain(-8), spit.gain(14), splat.gain(-6)], peak_db=-6.0)
    # sinew stretching: stick-slip creak whose rate rises, under a strained groan
    creak = tone("creak", [Osc("square", 100)], swell(0.1, 0.15, 1.0), filt="sv_bandpass", cutoff=850, res=4.0)
    creak.at(0, 1.3, 23, 100, bend=[(0.0, 0.0), (1.3, 15.0)])
    strain = voice("strain", 0.3, 0.2, 11000, Env(amount=-0.3, attack=1.2, sustain=1.0), rough=0.5, rough_hz=18, breath=30, drive=4)
    strain.at(0.1, 1.2, 40, 100, bend=[(0.0, 0.0), (1.2, 4.0)])
    wet = grains(crackle("wet", 900, 0.008), random.Random(175), 0.1, 1.2, 12, vel=(20, 60))
    sheet.sound("Binder_Tether", 1.6, [creak.gain(-4), strain.gain(-14), wet.gain(-10)], peak_db=-6.0, sends={"Room": 0.12})
    snap = noise("snap", 2500, "rc_highpass12", 0.5, perc(0.005, 0.15, 0.03)[0], vol=200, effects=[grit(6)])
    whip = whoosh("whip", 1200, 0.18, peak=0.2)
    slap = noise("slap", 900, "lowpass2x", 0.7, perc(0.03, 0.2, 0.08)[0], vol=200)
    thud = thunks("thud", 140, 60, 80)
    snap.at(0, 0.005); whip.at(0.0, 0.18, vel=100); slap.at(0.2, 0.03); thud.at(0.2, 0.08)
    sheet.sound("Binder_Snap", 0.7, [snap.gain(8), whip, slap.gain(14), thud.gain(-6)], peak_db=-4.0, sends={"Room": 0.12})
    rng = random.Random(180)
    scr = tone("screech", [Osc("saw", 100), Osc("sine", 100, coarse=5, fine_l=33, fine_r=33), Osc("noise", 30)],
               vol_env(0.03, 0.3, 0.7, 0.25, lfo_amount=0.3, lfo_hz=40, lfo_shape="random"), filt="formant",
               cutoff=6500, res=1.0, mod12="am", mod23="mix", effects=[grit(8), Eq(hp=500, peaks=[(3500, 4, 1.5)])])
    scr.at(0, 0.8, 79, 100, bend=contour([(0, -2), (0.2, 2), (0.8, -5)], rng, 0.8))
    sheet.sound("Ripper_Screech", 1.3, [scr.gain(-10)], peak_db=-4.0, sends={"Room": 0.15})
    w = whoosh("lunge", 700, 0.3, peak=0.6)
    snarl = voice("snarl", 0.02, 0.08, 1000, Env(amount=0.3, decay=0.2, sustain=0.0), rough=0.5, rough_hz=38, breath=60, drive=9)
    w.at(0, 0.3, vel=110); snarl.at(0.12, 0.25, 57, 100, bend=contour([(0, 3), (0.25, -4)], rng, 0.6))
    sheet.sound("Ripper_Lunge", 0.65, [w, snarl.gain(-10)], peak_db=-4.0)
    for i in range(2):
        rng = random.Random(190 + i)
        key, length = [34, 32][i], [2.2, 2.6][i]
        pts = [(0, -3), (0.35, 2), (length * 0.7, 0), (length, -6)]
        low = voice("roar", 0.15, 0.5, 700, Env(amount=0.45, attack=0.4, decay=length * 0.6, sustain=0.5), rough=0.6,
                    rough_hz=20, breath=70, sub=90, drive=10)
        high = voice("throat", 0.2, 0.5, 1400, Env(amount=0.35, attack=0.5, decay=length * 0.5, sustain=0.5), rough=0.5,
                     rough_hz=26, breath=80, drive=9)
        low.at(0, length, key, 100, bend=contour(pts, rng, 0.5))
        high.at(0.05, length, key + 12, 100, bend=contour(pts, rng, 0.6))
        sheet.sound(f"Brute_Roar{i + 1}", length + 1.0, [low.gain(-8), high.gain(-16)], peak_db=-2.0,
                    sends={"Room": 0.15, "Hall": 0.25})
    hum = tone("hum", [Osc("saw", 100), Osc("square", 60, coarse=-12), Osc("noise", 15)],
               vol_env(1.5, 0.5, 1.0, 0.2, lfo_amount=0.25, lfo_hz=7, lfo_shape="sine"), filt="lowpass2x", cutoff=200, res=1.2,
               cut_env=Env(amount=0.6, attack=3.4, sustain=1.0, release=0.2), effects=[grit(3)])
    hum.at(0, 3.3, 36, 100, bend=[(0.0, 0.0), (3.3, 12.0)])
    breath = noise("breath", 900, "sv_bandpass", 0.8, vol_env(2.5, 0.5, 1.0, 0.15), vol=200,
                   cut_env=Env(amount=0.3, attack=3.4, sustain=1.0))
    breath.at(0, 3.3, vel=80)
    sheet.sound("Brute_Windup", 3.55, [hum.gain(-6), breath.gain(6)], peak_db=-6.0, sends={"Room": 0.1})
    rng = random.Random(195)
    slam = kick("slam", 75, 28, 650, dist=40, dist_end=10, noise_amt=0.5, click=0.7, env_slope=0.45)
    crash = noise("crash", 1200, "lowpass2x", 0.7, perc(0.08, 0.3, 0.4)[0], vol=200, effects=[grit(4)])
    rumble = noise("rumble", 180, "lowpass2x", 0.6, perc(0.4, 0.4, 1.2, attack=0.03)[0], vol=200)
    debris = grains(crackle("debris", 3000, 0.004), rng, 0.05, 1.2, 50, vel=(15, 80))
    slam.at(0, 0.65); crash.at(0, 0.08); rumble.at(0.02, 0.43)
    sheet.sound("Brute_Slam", 2.0, [slam.gain(-4), crash.gain(18), rumble.gain(20), debris.gain(-8)], peak_db=-2.0,
                sends={"Room": 0.15, "Hall": 0.2})
    # the Stalker's scare chord: a dissonant string cluster hit with a screech on top
    cluster = tone("cluster", [Osc("saw", 100), Osc("saw", 100, fine_l=-12, fine_r=12)], vol_env(0.005, 1.0, 0.2, 0.9),
                   filt="lowpass", cutoff=3000, cut_env=Env(amount=0.5, decay=0.6, sustain=0.0))
    for key in (48, 49, 54, 55, 60, 61, 66):
        cluster.at(0, 1.2, key, 90)
    scr = voice("screech", 0.01, 0.6, 6500, Env(amount=0.3, decay=0.8, sustain=0.2), rough=0.3, rough_hz=50, breath=70, drive=10)
    scr.at(0, 0.9, 86, 100, bend=[(0.0, 2.0), (0.9, -6.0)])
    hit = kick("hit", 90, 30, 500, dist=30, noise_amt=0.4, click=0.8)
    hit.at(0, 0.5)
    sheet.sound("Stalker_Sting", 2.4, [cluster.gain(-14), scr.gain(-16), hit.gain(-6)], peak_db=-3.0,
                sends={"Room": 0.1, "Hall": 0.35})
    out.append((sheet.project, sheet.cues))

    sheet = Sheet("world_bosses", FILE, rooms=hall(),
                  notes="The three boss roars (the Matriarch: wet and huge; the Warden: icy and grinding; the Bloom: "
                        "creaking wood and rustle) and the boss attacks.")
    rng = random.Random(200)
    low = voice("roar", 0.2, 0.7, 10600, Env(amount=0.45, attack=0.6, decay=1.5, sustain=0.5), rough=0.8, rough_hz=14,
                breath=70, sub=95, drive=10)
    mid = voice("throat", 0.25, 0.6, 1200, Env(amount=0.4, attack=0.6, decay=1.5, sustain=0.4), rough=0.6, rough_hz=20,
                breath=80, drive=8)
    pts = [(0, -3), (0.5, 2), (2.0, 0), (2.8, -6)]
    low.at(0, 2.8, 31, 100, bend=contour(pts, rng, 0.5)); mid.at(0.05, 2.8, 43, 100, bend=contour(pts, rng, 0.6))
    wet = bloops("wet", rng, 0.2, 2.6, 26, keys=(50, 66), vel=(30, 90))
    sheet.sound("Matriarch_Roar", 4.0, [low.gain(-8), mid.gain(-14), wet.gain(-8)], peak_db=-1.5,
                sends={"Room": 0.1, "Hall": 0.35})
    rng = random.Random(201)
    low = voice("roar", 0.15, 0.7, 3500, Env(amount=0.3, attack=0.5, decay=1.5, sustain=0.5), rough=0.5, rough_hz=24,
                breath=60, sub=90, drive=10)
    grind = tone("grind", [Osc("saw", 100), Osc("sine", 100, coarse=6, fine_l=17, fine_r=17), Osc("noise", 20)],
                 vol_env(0.3, 1.5, 0.6, 0.6, lfo_amount=0.4, lfo_hz=17, lfo_shape="random"), filt="sv_bandpass", cutoff=1800,
                 res=0.8, mod12="am", effects=[grit(6)])
    ice = grains(crackle("ice", 6500, 0.002), rng, 0.1, 2.6, 60, vel=(20, 80))
    pts = [(0, -2), (0.4, 3), (2.0, 1), (2.8, -5)]
    low.at(0, 2.8, 33, 100, bend=contour(pts, rng, 0.5)); grind.at(0.1, 2.6, 45, 100, bend=contour(pts, rng, 0.3))
    sheet.sound("Warden_Roar", 4.0, [low.gain(-8), grind.gain(-12), ice.gain(-12)], peak_db=-1.5,
                sends={"Room": 0.1, "Hall": 0.3})
    rng = random.Random(202)
    low = voice("roar", 0.3, 0.8, 11200, Env(amount=-0.4, attack=0.8, decay=1.5, sustain=0.5), rough=0.5, rough_hz=17,
                breath=80, sub=80, drive=8)
    creak = tone("creak", [Osc("square", 100)], swell(0.2, 0.3, 1.0), filt="sv_bandpass", cutoff=620, res=5.0)
    creak.at(0.0, 1.2, 21, 100, bend=[(0.0, 0.0), (0.6, 9.0), (1.2, 4.0)])
    creak.at(1.4, 1.3, 23, 90, bend=[(0.0, 4.0), (1.3, 12.0)])
    rustle = crackle("rustle", 4200, 0.004)
    for _ in range(140):
        rustle.at(rng.uniform(0.2, 2.8), 0.004, vel=rng.uniform(15, 70))
    leaves = whoosh("leaves", 3000, 2.6, width=0.3, peak=0.4)
    leaves.at(0.2, 2.6, vel=80)
    low.at(0, 2.8, 35, 100, bend=contour([(0, -1), (0.6, 3), (2.8, -4)], rng, 0.4))
    sheet.sound("Bloom_Roar", 4.0, [low.gain(-10), creak.gain(-6), rustle.gain(-12), leaves.gain(-8)], peak_db=-1.5,
                sends={"Room": 0.1, "Hall": 0.3})
    rng = random.Random(203)
    gush = noise("gush", 1300, "lowpass2x", 0.6, vol_env(0.08, 0.5, 0.7, 0.3, lfo_amount=0.3, lfo_hz=9, lfo_shape="random"),
                 vol=200, effects=[grit(3)])
    throat = voice("throat", 0.05, 0.3, 11000, Env(amount=0.3, decay=1.2, sustain=0.3), rough=0.85, rough_hz=12, breath=70, drive=6)
    splash = grains(crackle("splash", 1500, 0.006), rng, 0.3, 1.35, 50, vel=(20, 80))
    gush.at(0, 1.25, vel=100); throat.at(0, 1.25, 38, 100, bend=contour([(0, 0), (1.25, -3)], rng, 0.6))
    sheet.sound("Boss_Spew", 1.55, [gush.gain(16), throat.gain(-12), splash.gain(-8)], peak_db=-4.0, sends={"Room": 0.15})
    rng = random.Random(204)
    stomp = kick("stomp", 70, 28, 500, dist=35, noise_amt=0.45, click=0.6, env_slope=0.45)
    crash = noise("crash", 900, "lowpass2x", 0.7, perc(0.06, 0.25, 0.3)[0], vol=200, effects=[grit(3)])
    rumble = noise("rumble", 160, "lowpass2x", 0.6, perc(0.3, 0.4, 0.9, attack=0.02)[0], vol=200)
    debris = grains(crackle("debris", 2800, 0.004), rng, 0.05, 0.8, 30, vel=(15, 70))
    stomp.at(0, 0.5); crash.at(0, 0.06); rumble.at(0.02, 0.32)
    sheet.sound("Boss_Stomp", 1.6, [stomp.gain(-4), crash.gain(16), rumble.gain(18), debris.gain(-10)], peak_db=-2.0,
                sends={"Hall": 0.2})
    rng = random.Random(205)
    rise = noise("rumble", 150, "lowpass2x", 0.7, vol_env(0.5, 0.3, 0.8, 0.6), vol=200,
                 cut_env=Env(amount=0.25, attack=0.55, decay=0.5, sustain=0.3))
    burst = whoosh("burst", 1100, 0.7, width=0.4, peak=0.15)
    hiss = noise("spray", 4500, "sv_bandpass", 0.4, perc(0.2, 0.4, 0.6, attack=0.02)[0], vol=200)
    pop = kick("pop", 90, 35, 300, dist=25, noise_amt=0.4, click=0.4)
    debris = grains(crackle("debris", 2200, 0.005), rng, 0.6, 1.6, 40, vel=(15, 80))
    rise.at(0, 0.7, vel=100); pop.at(0.55, 0.3); burst.at(0.55, 0.7, vel=110); hiss.at(0.57, 0.22, vel=100)
    sheet.sound("Geyser", 2.2, [rise.gain(18), pop.gain(-8), burst.gain(4), hiss.gain(6), debris.gain(-10)], peak_db=-4.0,
                sends={"Room": 0.2})
    clack, whine = clicks("clack", 2200, 1.2, 0.006), tone("charge", [Osc("sine", 100), Osc("triangle", 30, coarse=12)],
                                                            vol_env(0.05, 0.3, 0.8, 0.05))
    clack.at(0, 0.006, vel=120); clack.at(0.05, 0.006, vel=80); whine.at(0.08, 0.4, 76, 70, bend=[(0.0, 0.0), (0.4, 12.0)])
    sheet.sound("Trap_Arm", 0.7, [clack, whine.gain(-14)], peak_db=-6.0)
    rng = random.Random(206)
    pop = kick("pop", 140, 45, 200, dist=30, noise_amt=0.5, click=0.6)
    spray = noise("spray", 3500, "sv_bandpass", 0.4, perc(0.08, 0.25, 0.3)[0], vol=200, effects=[grit(3)])
    shrap = pings("shrapnel", 0.1, index=60, ratio=6, fine=-30, lp=10000)
    for _ in range(8):
        shrap.at(rng.uniform(0.02, 0.5), 0.04, rng.randint(90, 100), rng.uniform(20, 60))
    pop.at(0, 0.2); spray.at(0, 0.08)
    sheet.sound("Trap_Burst", 1.0, [pop.gain(-6), spray.gain(14), shrap.gain(-6)], peak_db=-4.0, sends={"Room": 0.15})
    rng = random.Random(207)
    flutter = noise("flutter", 1100, "sv_bandpass", 0.6, vol_env(0.6, 0.7, 0.0, 0.15, lfo_amount=0.5, lfo_hz=24, lfo_shape="random"),
                    vol=200, cut_env=Env(amount=0.25, attack=0.6, decay=0.7, sustain=0.0))
    drone = tone("drone", [Osc("saw", 100), Osc("square", 50, coarse=-12)], vol_env(0.6, 0.7, 0.0, 0.15), filt="lowpass",
                 cutoff=900)
    flutter.at(0, 1.3, vel=100); drone.at(0, 1.3, 50, 80, bend=[(0.0, 2.0), (0.6, 1.0), (1.3, -5.0)])
    sheet.sound("Homing", 1.6, [flutter.gain(12), drone.gain(-12)], peak_db=-6.0, sends={"Room": 0.1})
    shimmer = tone("shimmer", [Osc("saw", 100), Osc("saw", 100, fine_l=-10, fine_r=10), Osc("sine", 50, coarse=12)],
                   vol_env(1.0, 0.3, 0.8, 0.3), filt="lowpass", cutoff=400, res=1.5,
                   cut_env=Env(amount=0.7, attack=1.1, sustain=1.0, release=0.3), effects=[Flanger(0.003, 0.6, 0.002, 0.5, wet=0.5)])
    for key in (57, 64, 69, 70):
        shimmer.at(0, 1.2, key, 70)
    thump = kick("thump", 80, 32, 400, dist=20, noise_amt=0.3, click=0.3)
    thump.at(1.15, 0.4)
    sheet.sound("Shroud_Up", 2.0, [shimmer.gain(-14), thump.gain(-6)], peak_db=-6.0, sends={"Hall": 0.3})
    rng = random.Random(208)
    crack = noise("crack", 2000, "rc_highpass12", 0.5, perc(0.008, 0.2, 0.05)[0], vol=200, effects=[grit(6)])
    glass = pings("glass", 0.15, index=45, ratio=9, fine=40, lp=14000)
    for _ in range(22):
        glass.at(rng.uniform(0.0, 0.4), 0.06, rng.randint(96, 108), rng.uniform(30, 100))
    down = whoosh("whoosh", 1500, 0.8, peak=0.1)
    boom = kick("boom", 70, 30, 500, dist=25, noise_amt=0.3, click=0.5)
    crack.at(0, 0.008); down.at(0.02, 0.8, vel=100); boom.at(0, 0.5)
    sheet.sound("Shroud_Break", 1.8, [crack.gain(6), glass, down.gain(-2), boom.gain(-6)], peak_db=-4.0, sends={"Hall": 0.3})
    out.append((sheet.project, sheet.cues))
    return out


def infected_loops() -> list:
    out = []
    lp = LoopProject("world_acid_loop", FILE, "Acid_Loop", seconds=3.0, notes="Acid_Loop: sizzling.")
    rng = random.Random(210)
    sizzle = crackle("sizzle", 5500, 0.002)
    for _ in range(260):
        sizzle.at(rng.uniform(0, 2.99), 0.002, rng.randint(55, 70), rng.uniform(20, 100))
    hiss = noise("hiss", 6500, "sv_bandpass", 0.5, vol_env(0.01, 0.1, 1.0, 0.01, lfo_amount=0.2, lfo_hz=6, lfo_shape="random"), vol=200)
    hiss.at(0, 3.0)
    pops = bloops("pops", rng, 0.0, 2.9, 10, keys=(76, 88), vel=(20, 60))
    lp.layer(sizzle.gain(-4)); lp.bed(hiss.gain(-2)); lp.layer(pops.gain(-12))
    out.append((lp.project, [lp.cue(peak_db=-14.0, cycles=2, note="acid pool")]))
    lp = LoopProject("world_leech_loop", FILE, "Leech_Loop", seconds=3.0, notes="Leech_Loop: a wet hum.")
    rng = random.Random(211)
    hum = tone("hum", [Osc("saw", 100), Osc("sine", 70, coarse=-12)], vol_env(0.01, 0.1, 1.0, 0.01, lfo_amount=0.35, lfo_hz=9,
               lfo_shape="random"), filt="lowpass2x", cutoff=420, res=1.5, cut_env=Env(amount=0.0, lfo_amount=0.2, lfo_hz=3,
               lfo_shape="random"))
    hum.at(0, 3.0, 33, 100, bend=[(0, -0.1046)])  # 54.67 Hz: 164 cycles (and 82 of the sub) in the loop
    wet = bloops("bubbles", rng, 0.0, 2.9, 14, keys=(48, 62), vel=(20, 60))
    lp.bed(hum.gain(-6)); lp.layer(wet.gain(-10))
    out.append((lp.project, [lp.cue(peak_db=-12.0, cycles=2, note="leech drain")]))
    lp = LoopProject("world_stalker_loop", FILE, "Stalker_Loop", seconds=6.0, notes="Stalker_Loop: a low cluster drone and slow breathing.")
    drone = tone("drone", [Osc("saw", 100), Osc("saw", 100, fine_l=-9, fine_r=9)], swell(0.01, 0.01), filt="lowpass2x",
                 cutoff=260, res=1.0, cut_env=Env(amount=0.0, lfo_amount=0.08, lfo_hz=0.333, lfo_shape="sine"))
    for key, lock in ((31, 0.0), (32, 0.029), (38, -0.0196)):  # 294, 312 and 440 cycles in 6 s
        drone.at(0, 6.0, key, 80, bend=[(0, lock)])
    inhale = noise("inhale", 10500, "formant", 1.2, vol_env(1.2, 0.8, 0.0, 0.3), vol=200,
                   cut_env=Env(amount=-0.3, attack=1.5, sustain=1.0))
    exhale = noise("exhale", 11500, "formant", 1.2, vol_env(0.3, 1.8, 0.0, 0.4), vol=200)
    inhale.at(0.2, 1.8, vel=80); exhale.at(2.4, 2.2, vel=100)
    lp.bed(drone.gain(-10)); lp.layer(inhale.gain(4)); lp.layer(exhale.gain(4))
    out.append((lp.project, [lp.cue(peak_db=-12.0, cycles=2, note="stalker presence")]))
    return out


# --------------------------------------------------------------------------------------------------
# The beacon and the power, supply drops, the radio, notes and UI


def hum_layer(name: str, key: int = 31, cutoff: float = 700, buzz: float = 30.0) -> Layer:
    """Mains hum: a saw at 49 Hz (G1) and its harmonics, low-passed, with a little buzz on top."""
    return tone(name, [Osc("saw", 100), Osc("square", buzz, coarse=12), Osc("sine", 60, coarse=-12)],
                swell(0.01, 0.01), filt="lowpass2x", cutoff=cutoff, res=0.8)


def story_sounds() -> list:
    sheet = Sheet("world_story", FILE, rooms=hall(),
                  notes="The beacon (power surge, lamp clunk, power down), the dark warning, supply drops, radio, notes, "
                        "the codex, perk cards, scrip, UI and the act banner.")
    # beacon on: a rising surge, a relay clack and a heavy lamp clunk, then the hum settles in
    surge = tone("surge", [Osc("saw", 100), Osc("sine", 60, coarse=12)], vol_env(0.4, 0.2, 0.0, 0.1), filt="lowpass",
                 cutoff=600, cut_env=Env(amount=0.5, attack=0.45, decay=0.1, sustain=0.0))
    surge.at(0.0, 0.5, 43, 90, bend=[(0.0, -12.0), (0.5, 0.0)])
    relay, clunk = clicks("relay", 2400, 1.2, 0.006), thunks("clunk", 150, 70, 120, 20)
    ring = pings("lamp", 0.3, index=40, ratio=5, fine=-30, lp=6000)
    hum = hum_layer("hum", cutoff=900)
    relay.at(0.5, 0.006, vel=120); clunk.at(0.52, 0.12, vel=127); ring.at(0.52, 0.15, 72, 70); hum.at(0.53, 1.2, 31, 90)
    sheet.sound("Beacon_On", 2.3, [surge.gain(-6), relay, clunk.gain(-6), ring.gain(-2), hum.gain(-12)], peak_db=-4.0,
                sends={"Room": 0.15})
    hum = hum_layer("hum", cutoff=900)
    hum.at(0.0, 0.9, 31, 90, bend=[(0.0, 0.0), (0.9, -14.0)])
    clunk, relay = thunks("clunk", 130, 60, 140, 15), clicks("relay", 2000, 1.2, 0.006)
    whine = tone("whine", [Osc("sine", 100)], vol_env(0.01, 0.8, 0.0, 0.1))
    whine.at(0.0, 0.8, 86, 50, bend=[(0.0, 0.0), (0.8, -24.0)])
    relay.at(0.02, 0.006, vel=110); clunk.at(0.04, 0.14, vel=110)
    sheet.sound("Beacon_Off", 1.6, [hum.gain(-8), clunk.gain(-6), relay, whine.gain(-14)], peak_db=-6.0, sends={"Room": 0.15})
    # the light is about to fail: a low pulsing tone, three pulses a second for two and a half seconds
    warn = tone("pulse", [Osc("square", 100), Osc("saw", 60, fine_l=-7, fine_r=7)],
                vol_env(0.05, 0.1, 1.0, 0.3, lfo_amount=0.9, lfo_hz=3.0, lfo_shape="sine"), filt="lowpass", cutoff=700, res=1.2)
    sub = tone("sub", [Osc("sine", 100)], vol_env(0.05, 0.1, 1.0, 0.3, lfo_amount=0.9, lfo_hz=3.0, lfo_shape="sine"))
    warn.at(0, 2.4, 45, 100); sub.at(0, 2.4, 33, 100)
    sheet.sound("Dark_Warning", 2.9, [warn.gain(-10), sub.gain(-10)], peak_db=-6.0, sends={"Room": 0.2})
    # supply drop: a crate thumps down, chains rattle, a confirmation beep
    rng = random.Random(300)
    crate = kick("crate", 110, 45, 220, dist=20, noise_amt=0.4, click=0.5)
    wood = noise("wood", 600, "sv_bandpass", 2.0, perc(0.04, 0.2, 0.1)[0], vol=200)
    chain = pings("chain", 0.06, index=50, ratio=7, fine=50, lp=9000)
    for _ in range(12):
        chain.at(rng.uniform(0.05, 0.5), 0.03, rng.randint(86, 96), rng.uniform(25, 70))
    beep = tone("beep", [Osc("sine", 100), Osc("triangle", 30, coarse=12)], vol_env(0.005, 0.1, 0.8, 0.05))
    beep.at(0.75, 0.12, 81, 70); beep.at(0.92, 0.18, 88, 70)
    crate.at(0, 0.22); wood.at(0, 0.04)
    sheet.sound("Supply_Arrive", 1.5, [crate.gain(-14), wood.gain(18), chain.gain(-2), beep.gain(-8)], peak_db=-6.0,
                sends={"Room": 0.2})
    latch = clicks("latch", 2800, 1.2, 0.005)
    chime = tone("chime", [Osc("sine", 100), Osc("sine", 30, coarse=12)], perc(0.08, 0.3, 0.6)[0])
    latch.at(0, 0.005, vel=110); chime.at(0.04, 0.1, 76, 80); chime.at(0.12, 0.1, 83, 70)
    sheet.sound("Supply_Buy", 1.0, [latch, chime.gain(-12)], peak_db=-9.0, sends={"Room": 0.15})
    buzz = tone("buzz", [Osc("square", 100), Osc("saw", 60, fine_l=-15, fine_r=15)], vol_env(0.005, 0.1, 0.9, 0.04),
                filt="lowpass", cutoff=1600)
    buzz.at(0.0, 0.1, 47, 100); buzz.at(0.15, 0.14, 46, 100)
    sheet.sound("Supply_Deny", 0.5, [buzz.gain(-10)], peak_db=-10.0)
    # radio: squelch open (a noise burst with a carrier tone), a key click closing, a beep
    sq = noise("squelch", 1800, "sv_bandpass", 0.6, vol_env(0.003, 0.12, 0.25, 0.08), vol=200,
               effects=[DualFilter("highpass", 300, 0.5), grit(3)])
    carrier = tone("carrier", [Osc("sine", 100)], vol_env(0.003, 0.1, 0.3, 0.05))
    key = clicks("key", 2200, 1.2, 0.005)
    key.at(0, 0.005, vel=110); sq.at(0.01, 0.18, vel=100); carrier.at(0.01, 0.15, 89, 50)
    sheet.sound("Radio_Open", 0.45, [key, sq.gain(8), carrier.gain(-18)], peak_db=-10.0)
    key = clicks("key", 2000, 1.2, 0.005)
    tail = noise("tail", 2000, "sv_bandpass", 0.6, perc(0.04, 0.2, 0.05)[0], vol=200, effects=[grit(3)])
    key.at(0, 0.005, vel=120); tail.at(0.005, 0.04, vel=80); key.at(0.06, 0.005, vel=60)
    sheet.sound("Radio_Close", 0.3, [key, tail.gain(2)], peak_db=-10.0)
    beep = tone("beep", [Osc("sine", 100), Osc("square", 8)], vol_env(0.004, 0.1, 0.9, 0.02), filt="lowpass", cutoff=4000)
    beep.at(0, 0.16, 83, 100)
    sheet.sound("Radio_Beep", 0.3, [beep.gain(-10)], peak_db=-12.0)
    # paper: a sheet picked up and unfolded
    rng = random.Random(301)
    paper = crackle("paper", 3200, 0.004)
    for _ in range(45):
        paper.at(abs(rng.gauss(0.18, 0.12)), 0.004, vel=rng.uniform(20, 90))
    swish = whoosh("swish", 2200, 0.25, width=0.3)
    swish.at(0.05, 0.25, vel=80); swish.at(0.32, 0.2, vel=60)
    sheet.sound("Note_Pickup", 0.75, [paper.gain(-6), swish.gain(-6)], peak_db=-14.0)
    # codex: a soft two-note chime (bell-like FM) with a little air
    bell = fm_clang("bell", 12, 0, 22, perc(0.15, 0.3, 1.2)[0])
    bell2 = fm_clang("bell 2", 7, 0, 15, perc(0.15, 0.3, 1.0)[0])
    bell.at(0, 0.15, 79, 90); bell.at(0.16, 0.15, 86, 80); bell2.at(0.16, 0.15, 74, 60)
    sheet.sound("Codex_Unlock", 1.8, [bell.gain(-6), bell2.gain(-10)], peak_db=-10.0, sends={"Room": 0.3})
    flip = whoosh("flip", 2600, 0.12, width=0.4, peak=0.6)
    snap = clicks("snap", 3000, 1.0, 0.004)
    flip.at(0, 0.12, vel=100); snap.at(0.11, 0.004, vel=90)
    sheet.sound("Perk_Reveal", 0.4, [flip, snap.gain(-4)], peak_db=-10.0, sends={"Room": 0.1})
    thump = thunks("thump", 160, 80, 70)
    chime = fm_clang("chime", 12, 0, 18, perc(0.1, 0.3, 0.6)[0])
    thump.at(0, 0.07, vel=100); chime.at(0.01, 0.1, 72, 70); chime.at(0.01, 0.1, 79, 60)
    sheet.sound("Perk_Pick", 1.0, [thump.gain(-2), chime.gain(-10)], peak_db=-10.0, sends={"Room": 0.2})
    rng = random.Random(302)
    burn = whoosh("burn", 700, 0.6, width=0.5, peak=0.3)
    flare = grains(crackle("crackle", 2600, 0.003), rng, 0.05, 0.8, 30, vel=(20, 90))
    burn.at(0, 0.6, vel=110)
    sheet.sound("Perk_Burn", 1.1, [burn.gain(2), flare.gain(-6)], peak_db=-10.0, sends={"Room": 0.15})
    tick = fm_clang("tick", 19, 0, 25, perc(0.01, 0.2, 0.04)[0])
    tick.at(0, 0.01, 88, 100); tick.at(0.045, 0.01, 95, 60)
    sheet.sound("Scrip", 0.25, [tick.gain(-6)], peak_db=-16.0)
    click = clicks("click", 2600, 1.4, 0.003)
    body = tone("body", [Osc("sine", 100)], perc(0.008, 0.2, 0.02)[0])
    click.at(0, 0.003, vel=110); body.at(0, 0.008, 76, 60)
    sheet.sound("UI_Click", 0.12, [click, body.gain(-16)], peak_db=-14.0)
    hover = tone("hover", [Osc("sine", 100), Osc("triangle", 30, coarse=12)], perc(0.01, 0.2, 0.03)[0])
    hover.at(0, 0.01, 88, 80)
    sheet.sound("UI_Hover", 0.1, [hover.gain(-10)], peak_db=-20.0)
    err = tone("error", [Osc("square", 100), Osc("square", 80, fine_l=-30, fine_r=-30)], vol_env(0.004, 0.05, 0.8, 0.03),
               filt="lowpass", cutoff=1800)
    err.at(0, 0.08, 52, 100); err.at(0.11, 0.12, 51, 100)
    sheet.sound("UI_Error", 0.35, [err.gain(-12)], peak_db=-12.0)
    tick = tone("tick", [Osc("sine", 100), Osc("square", 12)], perc(0.02, 0.2, 0.06)[0], filt="lowpass", cutoff=5000)
    knock = thunks("knock", 220, 120, 40)
    tick.at(0, 0.02, 81, 100); knock.at(0, 0.04, vel=70)
    sheet.sound("Countdown", 0.35, [tick.gain(-6), knock.gain(-8)], peak_db=-10.0, sends={"Room": 0.1})
    boom = kick("boom", 60, 26, 900, dist=25, noise_amt=0.25, click=0.4, env_slope=0.5)
    air = noise("air", 300, "lowpass2x", 0.7, perc(0.3, 0.3, 1.5, attack=0.01)[0], vol=200)
    metal = pings("metal", 1.2, index=35, ratio=6, fine=-30, lp=4000)
    boom.at(0, 0.9); air.at(0, 0.31); metal.at(0, 0.3, 50, 70)
    sheet.sound("Act_Banner", 3.0, [boom.gain(-4), air.gain(16), metal.gain(-12)], peak_db=-3.0, sends={"Hall": 0.35})
    return [(sheet.project, sheet.cues)]


def weather_sounds() -> list:
    sheet = Sheet("world_weather", FILE, rooms={"Far": [ReverbSC(0.9, 2500, wet=1.0), Eq(hp=40)]},
                  notes="Evac horn, thunder, wind gusts, the tremor and the power failing.")
    horn = tone("horn", [Osc("saw", 100), Osc("square", 60, fine_l=-6, fine_r=6)], vol_env(0.25, 0.3, 0.9, 0.8),
                filt="lowpass", cutoff=900, res=1.0, cut_env=Env(amount=0.2, attack=0.3, decay=0.5, sustain=0.6),
                effects=[grit(2)])
    horn.at(0.0, 2.2, 45, 100); horn.at(0.0, 2.2, 52, 70)
    sheet.sound("Evac_Horn", 3.6, [horn.gain(-10)], peak_db=-6.0, sends={"Far": 0.35})
    for i in range(2):
        rng = random.Random(400 + i)
        close = i == 0
        crack = noise("crack", 1800, "lowpass2x", 0.5, perc(0.03, 0.3, 0.2)[0], vol=200, effects=[grit(4), Eq(hp=400)])
        rumble = noise("rumble", 260 if close else 160, "lowpass2x", 0.6,
                       vol_env(0.05 if close else 0.6, 1.0, 0.5, 3.0, lfo_amount=0.5, lfo_hz=3.0, lfo_shape="random"), vol=200)
        layers = [rumble.gain(22)]
        rumble.at(0.03, 1.5 if close else 2.0, vel=110)
        if close:
            for _ in range(5):
                crack.at(rng.uniform(0, 0.25), 0.03, vel=rng.uniform(60, 120))
            layers.append(crack.gain(6))
        boom = kick("boom", 70, 30, 900, dist=10, noise_amt=0.5, click=0.0, env_slope=0.5)
        boom.at(0.05 if close else 0.3, 0.9, vel=100)
        layers.append(boom.gain(-10))
        sheet.sound(f"Thunder{i + 1}", 6.0, layers, peak_db=-2.0 if close else -4.0, sends={"Far": 0.3})
    for i in range(2):
        gust = noise("gust", 600 + 250 * i, "sv_bandpass", 0.6, vol_env(0.7 + 0.2 * i, 0.4, 0.6, 1.0), vol=200,
                     cut_env=Env(amount=0.35, attack=0.8, decay=1.0, sustain=0.3, lfo_amount=0.1, lfo_hz=1.5, lfo_shape="random"))
        whistle = noise("whistle", 1500 + 300 * i, "sv_bandpass", 6.0, vol_env(0.9, 0.4, 0.5, 0.8), vol=200,
                        cut_env=Env(amount=0.12, attack=0.9, decay=0.8, sustain=0.4))
        gust.at(0, 1.5, vel=100); whistle.at(0.1, 1.3, vel=70)
        sheet.sound(f"Wind_Gust{i + 1}", 3.2, [gust.gain(14), whistle.gain(-4)], peak_db=-8.0)
    rng = random.Random(410)
    rumble = noise("rumble", 90, "lowpass2x", 0.7, vol_env(0.6, 0.6, 0.7, 1.4, lfo_amount=0.4, lfo_hz=6, lfo_shape="random"), vol=200)
    shake = grains(crackle("rattle", 2200, 0.005), rng, 0.3, 2.4, 60, vel=(15, 70))
    debris = grains(clicks("debris", 1500, 1.0, 0.008), rng, 0.4, 2.4, 14, vel=(20, 60))
    rumble.at(0, 2.2, vel=110)
    sheet.sound("Tremor", 4.0, [rumble.gain(26), shake.gain(-10), debris.gain(-12)], peak_db=-4.0, sends={"Far": 0.15})
    hum = hum_layer("hum", cutoff=800)
    hum.at(0.0, 0.7, 31, 90, bend=[(0.0, 0.0), (0.7, -9.0)])
    clunk, relay = thunks("clunk", 140, 60, 160, 20), clicks("relay", 2200, 1.2, 0.006)
    relay.at(0.0, 0.006, vel=120); clunk.at(0.01, 0.16, vel=120); relay.at(0.09, 0.006, vel=70)
    flick = noise("filament", 5000, "sv_bandpass", 0.5, perc(0.01, 0.2, 0.04)[0], vol=200)
    for t in (0.0, 0.03, 0.08):
        flick.at(t, 0.01, vel=80)
    sheet.sound("Power_Fail", 1.6, [hum.gain(-8), clunk.gain(-6), relay, flick.gain(2)], peak_db=-6.0, sends={"Far": 0.1})
    return [(sheet.project, sheet.cues)]


def world_loops() -> list:
    out = []
    lp = LoopProject("world_beacon_charge_loop", FILE, "Beacon_Charge", seconds=2.4,
                     notes="Beacon_Charge: an electric hum with crackle while the beacon charges.")
    hum = hum_layer("hum", cutoff=1200, buzz=45)
    hum.at(0, 2.4, 31, 100, bend=[(0, 0.349)])  # 50 Hz: 120 whole cycles in the loop
    zap = noise("arc", 3500, "sv_bandpass", 0.8, vol_env(0.01, 0.1, 1.0, 0.01, lfo_amount=0.6, lfo_hz=13, lfo_shape="random"), vol=200)
    zap.at(0, 2.4, vel=70)
    rng = random.Random(500)
    sparks = grains(crackle("sparks", 5000, 0.002), rng, 0.0, 2.39, 30, vel=(20, 80))
    lp.bed(hum.gain(-8)); lp.bed(zap.gain(-4)); lp.layer(sparks.gain(-12))
    out.append((lp.project, [lp.cue(peak_db=-12.0, cycles=2, note="beacon charging hum")]))
    lp = LoopProject("world_light_hum_loop", FILE, "Light_Hum", seconds=2.0, notes="Light_Hum: a quiet lamp buzz.")
    hum = tone("buzz", [Osc("saw", 100), Osc("square", 25, coarse=12)], swell(0.01, 0.01), filt="sv_bandpass", cutoff=420,
               res=0.7)
    hum.at(0, 2.0, 43, 100)  # 98 Hz: a little under the mains' 100 Hz buzz
    air = noise("air", 3000, "sv_bandpass", 0.4, swell(0.01, 0.01, 1.0), vol=200)
    air.at(0, 2.0, vel=40)
    lp.bed(hum.gain(-10)); lp.bed(air.gain(-12))
    out.append((lp.project, [lp.cue(peak_db=-20.0, cycles=2, period=None, note="lamp buzz")]))
    lp = LoopProject("world_radio_static_loop", FILE, "Radio_Static", seconds=3.0, notes="Radio_Static: band-limited hiss and crackle.")
    rng = random.Random(501)
    hiss = noise("hiss", 1800, "sv_bandpass", 0.35, vol_env(0.01, 0.1, 1.0, 0.01, lfo_amount=0.25, lfo_hz=7, lfo_shape="random"),
                 vol=200, effects=[DualFilter("highpass", 300, 0.5, kind2="lowpass", cut2=3500, mix=0.0), grit(2)])
    hiss.at(0, 3.0, vel=100)
    crack = grains(crackle("crackle", 2500, 0.003), rng, 0.0, 2.99, 40, vel=(30, 110))
    whistle = tone("whistle", [Osc("sine", 100)], swell(0.4, 0.4, 0.8))
    whistle.at(0.6, 1.6, 95, 25, bend=[(0.0, 0.0), (1.6, -3.0)])
    lp.bed(hiss.gain(6)); lp.layer(crack.gain(-6)); lp.layer(whistle.gain(-26))
    out.append((lp.project, [lp.cue(peak_db=-16.0, cycles=2, note="radio static")]))
    # helicopter: blade slaps five times a second, the turbine whine and the engine (2.0 s = 10 blade passes)
    lp = LoopProject("world_evac_rotor_loop", FILE, "Evac_Rotor", seconds=2.0,
                     notes="Evac_Rotor: ten blade passes, turbine whine and engine.")
    slap = noise("blade slap", 380, "lowpass2x", 0.8, perc(0.04, 0.3, 0.09, attack=0.003)[0], vol=200, effects=[grit(2)])
    thump = kick("blade thump", 70, 45, 120, dist=10, noise_amt=0.3, click=0.1)
    for b in range(10):
        slap.at(b * 0.2, 0.043, vel=110 if b % 2 == 0 else 100); thump.at(b * 0.2, 0.12, vel=90)
    whine = tone("turbine", [Osc("sine", 100), Osc("saw", 20, coarse=12)], swell(0.01, 0.01), filt="sv_bandpass", cutoff=2600, res=0.8)
    whine.at(0, 2.0, 94, 60)
    engine = noise("engine", 900, "sv_bandpass", 0.4, vol_env(0.01, 0.1, 1.0, 0.01, lfo_amount=0.3, lfo_hz=20, lfo_shape="square"), vol=200)
    engine.at(0, 2.0, vel=70)
    lp.layer(slap.gain(16)); lp.layer(thump.gain(-10)); lp.bed(whine.gain(-22)); lp.bed(engine.gain(-2))
    out.append((lp.project, [lp.cue(peak_db=-6.0, cycles=2, period=0.2, note="helicopter rotor")]))
    # boat diesel: a low chug twelve times a second, the exhaust and water wash
    lp = LoopProject("world_evac_engine_loop", FILE, "Evac_Engine", seconds=2.0, notes="Evac_Engine: a boat diesel.")
    chug = noise("chug", 260, "lowpass2x", 0.9, perc(0.025, 0.35, 0.03, attack=0.004)[0], vol=200, effects=[grit(3)])
    for b in range(24):
        chug.at(b / 12, 0.03, vel=105 if b % 4 == 0 else 85)
    drone = tone("block", [Osc("saw", 100), Osc("square", 50, coarse=-12)], swell(0.01, 0.01), filt="lowpass2x", cutoff=180)
    drone.at(0, 2.0, 30, 90, bend=[(0, -0.0934)])  # 46 Hz: 92 cycles (and 46 of the sub) in the loop
    wash = noise("wash", 1100, "sv_bandpass", 0.4, vol_env(0.01, 0.1, 1.0, 0.01, lfo_amount=0.25, lfo_hz=0.5, lfo_shape="sine"), vol=200)
    wash.at(0, 2.0, vel=60)
    lp.layer(chug.gain(20)); lp.bed(drone.gain(-12)); lp.bed(wash.gain(-4))
    out.append((lp.project, [lp.cue(peak_db=-8.0, cycles=2, period=1 / 12, note="boat diesel")]))
    # the siren for the final surge: up and down every two seconds
    lp = LoopProject("world_alarm_loop", FILE, "Alarm", seconds=4.0, notes="Alarm: a wailing siren, two cycles.")
    siren = tone("siren", [Osc("square", 100), Osc("saw", 50, fine_l=-8, fine_r=8)], swell(0.01, 0.01), filt="lowpass",
                 cutoff=3000, effects=[grit(2)])
    siren.at(0, 4.0, 66, 100, bend=[(0.0, -5.0), (1.0, 2.0), (2.0, -5.0), (3.0, 2.0), (4.0, -5.0)])
    lp.bed(siren.gain(-14))
    out.append((lp.project, [lp.cue(peak_db=-12.0, cycles=2, period=2.0, note="final-surge siren")]))
    return out


def build() -> list:
    return (movement_sounds() + body_sounds() + body_loops() + infected_sounds() + infected_loops() + story_sounds()
            + weather_sounds() + world_loops())
