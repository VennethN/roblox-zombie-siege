"""Weapon sounds (SFX_Weapons.ogg): gunshots, gun mechanics, melee, impacts and explosions.

Every gunshot is the same stack of layers with different settings, so the weapons sound like one
family and differ where they should:

* crack  - white noise through a high-pass, a few milliseconds long, saturated: the supersonic snap.
* blast  - white noise through a low-pass whose cutoff drops from bright to dark in ~40 ms: the
           muzzle blast, broadband and chesty.
* body   - Kicker: a sine sweeping down (e.g. 240 -> 60 Hz) with distortion: the low punch.
* mech   - a short metallic tick of the action (STK modal bar), a few ms after the shot.
* tail   - low-passed noise fading over 0.3-1.5 s: the shot rolling off the surroundings, sent to a
           reverb (and for the long guns an echo) on the sheet's room buses.

Variants change the crack and blast filters, the body sweep and the tail by a few per cent each.
"""

from __future__ import annotations

import random
from dataclasses import dataclass, replace

from .mmp import (Delay, DualFilter, Env, Eq, Osc, ReverbSC, Waveshaper, tanh_curve, vol_env)
from .sheet import Cue, Layer, LoopProject, Sheet
from .synths import (clicks, crackle, fm_clang, grains, grit, kick, mallet, noise, perc, pings, scrapes, swell,
                     thunks, tone, whoosh)

FILE = "SFX_Weapons"


@dataclass(frozen=True)
class Gun:
    crack_hz: float  # low edge of the crack band
    crack_ms: float  # fast decay of the crack
    crack_db: float  # layer gains in dB
    blast_hz: float  # low-pass the blast settles to
    blast_ms: float
    blast_db: float
    body_start: float  # Kicker sweep
    body_end: float
    body_ms: float
    body_dist: float
    body_db: float
    tail_hz: float
    tail_s: float  # release of the tail
    tail_db: float
    length: float  # seconds kept
    room: float = 0.25  # send to the reverb
    echo: float = 0.0  # send to the echo
    mech_db: float = -14.0  # level of the action tick (-99 = none)
    mech_key: int = 96
    mech_delay: float = 0.007  # seconds after the shot that the action ticks
    drive: float = 4.0


GUNS = {
    # 9 mm: sharp crack, moderate body, short tail
    "Pistol": Gun(1900, 7, 17, 2600, 30, 9, 230, 68, 140, 25, -13, 1300, 0.45, 10, 0.75, room=0.22, mech_db=-16, mech_key=86),
    # lighter and faster: brighter, little body, short tail (it repeats quickly)
    "SMG": Gun(2600, 5, 16, 3200, 20, 6, 260, 85, 90, 20, -15, 1600, 0.28, 6, 0.5, room=0.15, mech_db=-18, mech_key=90),
    # 7.62: heavy and chesty: strong low body, darker and longer blast, longer tail and a far echo
    "Rifle": Gun(1500, 8, 16, 2000, 45, 11, 190, 52, 210, 40, -13, 1000, 0.8, 12, 1.15, room=0.3, echo=0.22, mech_db=-18,
                 mech_key=84, drive=4.5),
    # 5.56: snappier, higher crack, medium body
    "Carbine": Gun(2400, 6, 18, 2900, 35, 9, 240, 66, 160, 30, -12, 1250, 0.65, 10, 0.95, room=0.26, echo=0.15, mech_db=-17,
                   mech_key=88),
    # big boom, long tail
    "Shotgun": Gun(1200, 9, 14, 1700, 70, 13, 150, 44, 300, 45, -12, 850, 1.25, 13, 1.6, room=0.38, echo=0.25, mech_db=-99,
                   drive=5.0),
    # bolt-action: huge crack, long echo
    "Bolt": Gun(1700, 10, 20, 2300, 55, 12, 200, 50, 240, 45, -10, 950, 1.3, 12, 2.2, room=0.35, echo=0.45, mech_db=-20,
                mech_key=82, drive=5.0),
    # designated marksman rifle: heavy and sharp
    "DMR": Gun(1800, 8, 19, 2200, 45, 11, 200, 55, 200, 40, -11, 1050, 0.95, 11, 1.4, room=0.32, echo=0.3, mech_db=-18,
               mech_key=84, drive=4.5),
    # LMG: heavy but short, made to repeat fast
    "LMG": Gun(1600, 7, 16, 2100, 32, 11, 200, 56, 150, 40, -13, 1100, 0.32, 8, 0.55, room=0.18, mech_db=-18, mech_key=83),
}

VARIANTS = {"Pistol": 3, "SMG": 3, "Rifle": 3, "Carbine": 3, "Shotgun": 2, "Bolt": 2, "DMR": 2, "LMG": 3}


# Level offsets (dB) of the reworked layer stack against each gun's settings above. Measured targets for a
# rifle shot: in the first 30 ms the 5-16 kHz band within ~12 dB of the loudest band (a sharp, wide crack);
# after it, no single band ruling (a noisy blast and rumble rather than a sine thump); about a second of tail.
SNAP_DB = 1.0
CRACK_DB = 0.0
BLAST_DB = 9.0
RUMBLE_DB = 23.0
BODY_DB = -5.0
TAIL_DB = 12.0
TAIL_STRETCH = 1.5
MECH_DB = -4.0
LENGTH_STRETCH = 1.25
ROOM_EXTRA = 0.06


def weapon_rooms() -> dict:
    return {
        # outdoor reverb: dark and fairly long
        "Room": [ReverbSC(0.8, 5000, wet=1.0), Eq(hp=160, lp=7000)],
        # distant echo off buildings/hills: a dark slapback with a few repeats
        "Echo": [Delay(0.23, 0.32, lfo_hz=0.1, lfo_amount=0.0, wet=1.0), DualFilter("lowpass", 1400, 0.5),
                 ReverbSC(0.7, 3000, wet=0.5)],
    }


def vary(g: Gun, i: int) -> Gun:
    """Variant i (0-based): each layer moves its own way (crack band +-20 %, body sweep +-12 %, decays
    +-15-25 %, tail +-18 %, the action a few semitones), so takes differ but stay one gun."""
    s = [0.0, 1.0, -1.0, 0.5][i]
    t = [0.0, -0.7, 0.8, 0.35][i]
    return replace(
        g,
        crack_hz=g.crack_hz * (1 + 0.2 * s),
        crack_ms=g.crack_ms * (1 + 0.25 * t),
        blast_hz=g.blast_hz * (1 - 0.15 * t),
        blast_ms=g.blast_ms * (1 + 0.2 * s),
        body_start=g.body_start * (1 - 0.12 * s),
        body_end=g.body_end * (1 + 0.1 * t),
        body_ms=g.body_ms * (1 + 0.15 * t),
        tail_hz=g.tail_hz * (1 + 0.18 * t),
        tail_s=g.tail_s * (1 + 0.12 * s),
        mech_key=g.mech_key + [0, 3, -3, 2][i],
        mech_delay=g.mech_delay + [0.0, 0.003, -0.002, 0.0015][i],
    )


def gunshot_layers(g: Gun) -> list[Layer]:
    # snap: the supersonic crack's leading edge, a millisecond of saturated high-passed noise
    env, n = perc(0.0015, 0.0, 0.004)
    snap = noise("snap", 6500, "highpass", 0.3, env, vol=200,
                 effects=[Waveshaper(tanh_curve(g.drive * 1.5)), Eq(lp=17000)]).at(0, n)
    snap.gain(g.crack_db + SNAP_DB)
    # crack: broadband noise above the crack band (up to ~16 kHz), a few ms long, driven into a soft clipper
    env, n = perc(g.crack_ms * 0.7 / 1000, 0.14, 0.035)
    crack = noise("crack", g.crack_hz, "highpass", 0.35, env, vol=200,
                  effects=[Waveshaper(tanh_curve(g.drive)), Eq(lp=16500, hp=g.crack_hz * 0.7)]).at(0, n)
    crack.gain(g.crack_db + CRACK_DB)
    # blast: low-passed noise that starts very bright and closes down to dark
    env, n = perc(g.blast_ms * 1.3 / 1000, 0.5, g.blast_ms / 1000 * 8)
    blast = noise("blast", g.blast_hz, "lowpass2x", 0.5, env,
                  cut_env=Env(amount=0.78, decay=0.07, sustain=0.0, release=0.05),
                  effects=[Waveshaper(tanh_curve(g.drive * 0.8))]).at(0, n)
    blast.gain(g.blast_db + BLAST_DB)
    # rumble: the weight of the shot, low noise rather than a tone
    env, n = perc(0.06, 0.5, g.body_ms / 1000 * 3, attack=0.002)
    rumble = noise("rumble", 240, "lowpass2x", 0.35, env, effects=[Waveshaper(tanh_curve(2.5))]).at(0, n)
    rumble.gain(g.blast_db + RUMBLE_DB)
    # body: a short falling thump under the rumble, dirtier and quieter than a drum so it doesn't ring
    body = kick("body", g.body_start, g.body_end, g.body_ms * 0.6, dist=g.body_dist * 1.5, dist_end=g.body_dist * 0.4,
                noise_amt=0.6, click=0.6, env_slope=0.35, slope=0.12).at(0, g.body_ms * 0.6 / 1000)
    body.gain(g.body_db + BODY_DB)
    # tail: the shot rolling off the surroundings
    env, n = perc(0.12, 0.4, g.tail_s * TAIL_STRETCH, attack=0.004)
    tail = noise("tail", g.tail_hz * 1.2, "lowpass", 0.5, env).at(0.002, n)
    tail.gain(g.tail_db + TAIL_DB)
    layers = [snap, crack, blast, rumble, body, tail]
    if g.mech_db > -60:
        # the action cycling: a metallic tick (two sines, phase-modulated at an inharmonic ratio) and a click
        env, n = perc(0.012, 0.15, 0.05)
        tick = fm_clang("mech", 7, 37, 45, env, filt="lowpass", cutoff=7000).at(g.mech_delay, n, g.mech_key)
        tick.gain(g.mech_db + MECH_DB)
        env, n = perc(0.002, 0.1, 0.01)
        click = noise("mech click", 4200, "sv_bandpass", 1.5, env).at(g.mech_delay, n)
        click.gain(g.mech_db + MECH_DB - 6)
        layers += [tick, click]
    return layers


def distant_layers(i: int) -> list[Layer]:
    """Far-off gunfire: no crack; a soft, muffled thump (the high end lost to distance) and the
    rolling echo off the terrain."""
    k = [0, 1, -1][i]
    env, n = perc(0.05, 0.3, 0.6, attack=0.004)
    thump = noise("thump", 650 + 80 * k, "lowpass2x", 0.7, env, effects=[grit(2.0)]).at(0, n)
    thump.gain(6)
    env, n = perc(0.04, 0.25, 0.4, attack=0.003)
    mid = noise("mid", 420 + 50 * k, "sv_bandpass", 0.5, env).at(0, n)
    mid.gain(14)
    body = kick("body", 110 - 8 * k, 42, 240, dist=8, noise_amt=0.1, click=0.0, env_slope=0.35).at(0, 0.24)
    body.gain(-20)
    env, n = perc(0.2, 0.4, 1.4, attack=0.03)
    roll = noise("roll", 380 + 40 * k, "lowpass2x", 0.5, env).at(0.06 + 0.02 * k, n)
    roll.gain(4)
    return [thump, mid, body, roll]


def build_guns() -> list:
    out = []
    for gun, count in VARIANTS.items():
        sheet = Sheet(f"weapons_shot_{gun.lower()}", FILE, rooms=weapon_rooms(),
                      notes=f"Shot_{gun}: {count} variants of the same layered gunshot (crack, blast, body, mech, tail).")
        for i in range(count):
            g = vary(GUNS[gun], i)
            sheet.sound(f"Shot_{gun}{i + 1}", g.length * LENGTH_STRETCH, gunshot_layers(g), peak_db=-1.5,
                        sends={"Room": g.room + ROOM_EXTRA, "Echo": g.echo})
        out.append((sheet.project, sheet.cues))
    sheet = Sheet("weapons_shot_distant", FILE, rooms=weapon_rooms(), notes="Far-off gunfire: thump and echo, no crack.")
    for i in range(3):
        sheet.sound(f"Shot_Distant{i + 1}", 2.4, distant_layers(i), peak_db=-8.0, sends={"Room": 0.45, "Echo": 0.6})
    out.append((sheet.project, sheet.cues))
    return out


def mech_sounds() -> list:
    sheet = Sheet("weapons_mechanics", FILE, rooms={"Room": [ReverbSC(0.45, 7000, wet=1.0), Eq(hp=300)]},
                  notes="Gun handling: magazines, bolts, slides, pumps, the LMG cover and belt. Each sound is a few "
                        "tracks: band-passed noise clicks, metallic pings (phase-modulated sines), short Kicker "
                        "thunks and scrapes (noise whose band sweeps).")
    send = {"Room": 0.12}

    def sound(name, length, layers, peak=-10.0):
        sheet.sound(name, length, layers, peak_db=peak, sends=send)

    # magazine release and pull: button click, a ping, the mag sliding out, a light rattle
    hi, lo, pg = clicks("click hi", 3600, 1.4), clicks("click lo", 1500, 1.0, 0.006), pings("ping", 0.05)
    sc = scrapes("slide", 1300, rise=True, length=0.12)
    hi.at(0.0, 0.004, vel=110); pg.at(0.002, 0.02, 93, 70)
    sc.at(0.03, 0.12, vel=80)
    lo.at(0.16, 0.006, vel=60); hi.at(0.19, 0.004, vel=45); pg.at(0.19, 0.02, 98, 35)
    sound("Mag_Out", 0.5, [hi, lo, pg, sc.gain(-4)])

    # magazine seated: a slide in, then a firm seat (thunk + click + ping) and a small rattle
    hi, lo, pg, th = clicks("click hi", 3000, 1.3), clicks("click lo", 1700, 1.0, 0.006), pings("ping", 0.06), thunks("seat", 200, 90, 70)
    sc = scrapes("slide", 1700, rise=False, length=0.08)
    sc.at(0.0, 0.08, vel=70)
    th.at(0.09, 0.07, vel=100); hi.at(0.09, 0.004, vel=120); lo.at(0.092, 0.006, vel=90); pg.at(0.09, 0.03, 90, 80)
    hi.at(0.13, 0.004, vel=40); pg.at(0.135, 0.02, 95, 30)
    sound("Mag_In", 0.55, [hi, lo, pg, th.gain(-6), sc.gain(-4)])

    # rifle bolt pulled back against its spring, then caught
    hi, pg, th = clicks("click hi", 3300, 1.2), pings("ping", 0.05, ratio=5, fine=12), thunks("stop", 220, 120, 40)
    sc = scrapes("scrape", 2600, rise=False, q=1.2, length=0.1)
    hi.at(0.0, 0.004, vel=80); sc.at(0.01, 0.1, vel=90)
    hi.at(0.12, 0.004, vel=120); pg.at(0.12, 0.03, 88, 90); th.at(0.12, 0.04, vel=70)
    sound("Bolt_Back", 0.4, [hi, pg, th.gain(-8), sc.gain(-3)])

    # bolt released forward: a short scrape and a hard slam
    hi, lo, pg, th = clicks("click hi", 2900, 1.3), clicks("click lo", 1300, 1.0, 0.008), pings("ping", 0.08, ratio=5, fine=12), thunks("slam", 240, 95, 70, 20)
    sc = scrapes("scrape", 1600, rise=True, q=1.0, length=0.06)
    sc.at(0.0, 0.06, vel=80)
    th.at(0.065, 0.07, vel=110); hi.at(0.065, 0.004, vel=127); lo.at(0.066, 0.008, vel=100); pg.at(0.065, 0.04, 86, 100)
    sound("Bolt_Forward", 0.45, [hi, lo, pg, th.gain(-5), sc.gain(-4)])

    # pistol slide racked: back (clack), released forward (slam)
    hi, lo, pg, th = clicks("click hi", 3500, 1.4), clicks("click lo", 1800, 1.0, 0.006), pings("ping", 0.05), thunks("slam", 260, 110, 50, 15)
    sc = scrapes("scrape", 2200, rise=False, q=1.0, length=0.06)
    sc.at(0.0, 0.07, vel=90); hi.at(0.075, 0.004, vel=110); pg.at(0.075, 0.03, 94, 70)
    th.at(0.17, 0.05, vel=110); hi.at(0.17, 0.004, vel=127); lo.at(0.171, 0.006, vel=100); pg.at(0.17, 0.04, 91, 90)
    sound("Slide_Rack", 0.5, [hi, lo, pg, th.gain(-6), sc.gain(-4)])

    # bolt-action cycle: lift, back, forward, lock, handle down
    hi, lo, pg, th = clicks("click hi", 3100, 1.3), clicks("click lo", 1400, 1.0, 0.006), pings("ping", 0.06, ratio=5, fine=12), thunks("lock", 220, 100, 60, 15)
    back = scrapes("back", 2400, rise=False, q=1.1, length=0.11)
    fwd = scrapes("forward", 1500, rise=True, q=1.0, length=0.1)
    hi.at(0.0, 0.004, vel=90); lo.at(0.005, 0.006, vel=60)
    back.at(0.05, 0.11, vel=90); hi.at(0.17, 0.004, vel=110); pg.at(0.17, 0.03, 88, 80)
    fwd.at(0.31, 0.1, vel=85); th.at(0.42, 0.06, vel=110); hi.at(0.42, 0.004, vel=120); pg.at(0.42, 0.04, 85, 90)
    lo.at(0.53, 0.006, vel=90); hi.at(0.535, 0.004, vel=70)
    sound("Bolt_Cycle", 0.75, [hi, lo, pg, th.gain(-6), back.gain(-4), fwd.gain(-4)])

    # shotgun pump: a wooden fore-end sliding on steel, a chunky stop
    lo, pg, th = clicks("click lo", 1200, 0.9, 0.008), pings("ping", 0.05, ratio=4, fine=20, lp=6000), thunks("stop", 160, 80, 80, 20)
    sc = scrapes("slide", 1100, rise=True, q=0.8, length=0.1)
    sc.at(0.0, 0.11, vel=90); th.at(0.12, 0.08, vel=110); lo.at(0.12, 0.008, vel=120); pg.at(0.12, 0.03, 80, 70)
    sound("Pump_Back", 0.4, [lo, pg, th.gain(-11), sc.gain(-3)])
    lo, hi, pg, th = clicks("click lo", 1300, 0.9, 0.008), clicks("click hi", 2800, 1.2), pings("ping", 0.06, ratio=4, fine=20, lp=6000), thunks("lock", 190, 85, 90, 25)
    sc = scrapes("slide", 1300, rise=False, q=0.8, length=0.09)
    sc.at(0.0, 0.09, vel=90); th.at(0.1, 0.09, vel=120); lo.at(0.1, 0.008, vel=127); hi.at(0.102, 0.004, vel=100); pg.at(0.1, 0.04, 78, 80)
    sound("Pump_Forward", 0.4, [lo, hi, pg, th.gain(-11), sc.gain(-3)])

    # LMG feed cover: latch, hinge, the cover hitting its stop / slammed shut and latched
    hi, pg, th = clicks("click hi", 3000, 1.3), pings("clank", 0.1, index=70, ratio=6, fine=-20, lp=7000), thunks("stop", 180, 90, 60)
    hinge = noise("hinge", 900, "sv_bandpass", 2.5, swell(0.02, 0.04, 0.7),
                  cut_env=Env(amount=0.15, attack=0.12, decay=0.05, sustain=1.0, release=0.04))
    hi.at(0.0, 0.004, vel=110); hinge.at(0.02, 0.12, vel=50); pg.at(0.16, 0.06, 79, 90); th.at(0.16, 0.06, vel=80)
    sound("Cover_Open", 0.55, [hi, pg, th.gain(-8), hinge.gain(-6)])
    hi, lo, pg, th = clicks("click hi", 3200, 1.3), clicks("click lo", 1300, 1.0, 0.008), pings("clank", 0.12, index=80, ratio=6, fine=-20, lp=7000), thunks("slam", 200, 85, 90, 25)
    whoo = whoosh("swing", 700, 0.08)
    whoo.at(0.0, 0.08, vel=60); th.at(0.08, 0.09, vel=120); lo.at(0.08, 0.008, vel=127); pg.at(0.08, 0.08, 77, 100)
    hi.at(0.13, 0.004, vel=110); hi.at(0.15, 0.004, vel=60)
    sound("Cover_Close", 0.5, [hi, lo, pg, th.gain(-11), whoo.gain(-8)])

    # ammunition belt laid into the feed tray: link rattles and a final seat
    rng = random.Random(41)
    hi, pg, lo = clicks("links", 3800, 1.5, 0.003), pings("ping", 0.025, index=40, ratio=7, fine=50), clicks("seat", 1600, 1.0, 0.006)
    t = 0.0
    for i in range(9):
        hi.at(t, 0.003, vel=rng.uniform(50, 100)); pg.at(t + 0.002, 0.015, rng.randint(94, 100), rng.uniform(30, 60))
        t += rng.uniform(0.03, 0.055)
    lo.at(t + 0.03, 0.006, vel=120); hi.at(t + 0.032, 0.003, vel=110)
    sound("Belt_Feed", 0.75, [hi, pg, lo])

    # shotgun shell pushed into the tube against the follower spring, two takes
    for i, (key, hz) in enumerate(((84, 1500), (86, 1650))):
        sc, cl, pg, th = scrapes("push", hz, rise=True, q=0.9, length=0.06), clicks("snap", 2600 + 200 * i, 1.2), pings("brass", 0.03, index=35, ratio=7, fine=50), thunks("seat", 170, 90, 50)
        sc.at(0.0, 0.06, vel=80); cl.at(0.065, 0.004, vel=120); pg.at(0.066, 0.02, key + 10, 50); th.at(0.065, 0.05, vel=90)
        cl.at(0.1 + 0.01 * i, 0.004, vel=50)
        sound(f"Shell_Insert{i + 1}", 0.35, [sc.gain(-4), cl, pg, th.gain(-8)], peak=-11.0)

    # small and quiet ones
    hi, pg = clicks("hammer", 3400, 1.5, 0.003), pings("ping", 0.03, index=35)
    hi.at(0.0, 0.003, vel=127); pg.at(0.001, 0.02, 92, 60); hi.at(0.012, 0.003, vel=50)
    sound("Dry_Fire", 0.2, [hi, pg], peak=-13.0)
    hi, lo = clicks("detent", 3000, 1.6, 0.003), clicks("lever", 1600, 1.2, 0.005)
    lo.at(0.0, 0.005, vel=80); hi.at(0.035, 0.003, vel=120); hi.at(0.045, 0.003, vel=50)
    sound("Fire_Select", 0.2, [hi, lo], peak=-15.0)
    cloth, grip = whoosh("cloth", 1400, 0.18, width=0.25), clicks("grip", 2200, 0.8, 0.008)
    cloth.at(0.0, 0.18, vel=80); grip.at(0.16, 0.008, vel=60)
    sound("ADS_In", 0.3, [cloth, grip], peak=-15.0)
    rng = random.Random(42)
    cloth, hi, pg, th = whoosh("cloth", 1100, 0.3, width=0.3), clicks("rattle", 3200, 1.3), pings("ping", 0.03, index=40), thunks("grip", 150, 90, 50)
    cloth.at(0.0, 0.3, vel=90)
    for t in (0.12, 0.17, 0.21, 0.24):
        hi.at(t, 0.003, vel=rng.uniform(50, 100)); pg.at(t, 0.02, rng.randint(90, 96), rng.uniform(25, 45))
    th.at(0.3, 0.05, vel=100); hi.at(0.3, 0.003, vel=110)
    sound("Equip_Gun", 0.6, [cloth, hi, pg, th.gain(-10)], peak=-13.0)
    cloth, hi, pg = whoosh("holster", 1600, 0.18, width=0.3), clicks("snap", 3000, 1.2), pings("ping", 0.025)
    cloth.at(0.0, 0.18, vel=90); hi.at(0.19, 0.003, vel=110); pg.at(0.19, 0.02, 92, 50)
    sound("Equip_Pistol", 0.45, [cloth, hi, pg], peak=-13.0)
    ring = pings("ring", 0.5, index=30, ratio=7, fine=50, lp=9000)
    blade = noise("blade", 3200, "sv_bandpass", 2.0, swell(0.03, 0.05, 0.8),
                  cut_env=Env(amount=0.12, attack=0.2, decay=0.05, sustain=1.0, release=0.05), effects=[grit(1.5)])
    cloth = whoosh("cloth", 900, 0.2)
    cloth.at(0.0, 0.2, vel=80); blade.at(0.05, 0.22, vel=80); ring.at(0.27, 0.3, 98, 70)
    sound("Equip_Melee", 0.65, [cloth.gain(-4), blade.gain(-2), ring], peak=-12.0)

    # spent brass bouncing on concrete: 2-4 bounces, quieter and closer together each time
    for i in range(3):
        rng = random.Random(50 + i)
        pg = pings("brass", 0.06, index=45, ratio=7, fine=50, lp=12000)
        hi = clicks("tick", 5200, 1.5, 0.002)
        t, gap, vel = 0.0, rng.uniform(0.11, 0.16), 120.0
        for b in range(3 + (i % 2)):
            key = 101 + rng.randint(-2, 2)
            pg.at(t, 0.04, key, vel); hi.at(t, 0.002, vel=vel)
            if rng.random() < 0.6:
                pg.at(t + 0.012, 0.03, key + 5, vel * 0.5)
            t += gap
            gap *= rng.uniform(0.55, 0.7)
            vel *= 0.62
        sound(f"Casing{i + 1}", 0.6, [pg, hi.gain(-6)], peak=-16.0)
    return [(sheet.project, sheet.cues)]


def melee_sounds() -> list:
    sheet = Sheet("weapons_melee", FILE, rooms={"Room": [ReverbSC(0.55, 6000, wet=1.0), Eq(hp=200)]},
                  notes="Swings (noise whooshes), hits (Kicker thuds with low noise), blade on metal and a parry clang.")
    for i, (hz, length) in enumerate(((800, 0.28), (950, 0.24))):
        w, lo = whoosh("air", hz, length), whoosh("weight", hz * 0.45, length * 1.1, width=0.5)
        w.at(0.0, length, vel=100); lo.at(0.0, length * 1.1, vel=70)
        sheet.sound(f"Swing_Light{i + 1}", length + 0.1, [w, lo.gain(-6)], peak_db=-6.0)
    w, lo, rum = whoosh("air", 600, 0.45, width=0.4, peak=0.5), whoosh("weight", 280, 0.5, width=0.6, peak=0.5), whoosh("rumble", 130, 0.5, width=0.8)
    w.at(0.0, 0.45, vel=100); lo.at(0.0, 0.5, vel=90); rum.at(0.0, 0.5, vel=80)
    sheet.sound("Swing_Heavy", 0.6, [w, lo.gain(-3), rum.gain(-4)], peak_db=-5.0)
    for i in range(3):
        k = [0, 1, -1][i]
        thud = kick("thud", 130 + 12 * k, 55, 140 + 15 * k, dist=20, noise_amt=0.3, click=0.2, env_slope=0.3)
        env, n = perc(0.03, 0.2, 0.12)
        flesh = noise("body", 700 + 120 * k, "lowpass2x", 0.7, env, effects=[grit(2.5)])
        env, n2 = perc(0.008, 0.1, 0.03)
        smack = noise("smack", 1300 + 150 * k, "sv_bandpass", 0.6, env)
        thud.at(0.0, 0.15); flesh.at(0.0, n); smack.at(0.0, n2)
        sheet.sound(f"Melee_Hit{i + 1}", 0.45, [thud.gain(-14), flesh.gain(20), smack.gain(14)], peak_db=-3.0, sends={"Room": 0.08})
    clang = pings("clang", 0.35, index=90, ratio=6, fine=-30, lp=10000)
    clang2 = pings("clang 2", 0.25, index=60, ratio=9, fine=15, lp=10000)
    env, n = perc(0.01, 0.15, 0.08)
    crunch = noise("crunch", 2200, "sv_bandpass", 0.5, env, effects=[grit(4)])
    thud = kick("thud", 160, 60, 110, dist=30, noise_amt=0.3)
    clang.at(0.0, 0.2, 81, 110); clang2.at(0.0, 0.15, 88, 80); crunch.at(0.0, n); thud.at(0.0, 0.11)
    sheet.sound("Melee_Hit_Hard", 0.8, [clang, clang2.gain(-4), crunch.gain(12), thud.gain(-16)], peak_db=-3.0, sends={"Room": 0.15})
    w = whoosh("air", 900, 0.16, peak=0.7)
    ring = pings("ring", 0.8, index=55, ratio=7, fine=50, lp=11000)
    ring2 = pings("ring 2", 0.6, index=40, ratio=5, fine=-25, lp=11000)
    env, n = perc(0.004, 0.1, 0.02)
    hit = noise("hit", 3500, "sv_bandpass", 0.7, env, effects=[grit(3)])
    w.at(0.0, 0.16, vel=80); ring.at(0.15, 0.4, 87, 110); ring2.at(0.15, 0.4, 94, 80); hit.at(0.15, n, vel=120)
    sheet.sound("Parry", 1.1, [w.gain(-4), ring, ring2.gain(-3), hit.gain(2)], peak_db=-3.0, sends={"Room": 0.2})
    return [(sheet.project, sheet.cues)]


def impact_sounds() -> list:
    sheet = Sheet("weapons_impacts", FILE, rooms={"Room": [ReverbSC(0.5, 6000, wet=1.0), Eq(hp=250)]},
                  notes="Bullet impacts, whizzes and ricochets.")
    send = {"Room": 0.1}
    for i in range(2):
        rng = random.Random(60 + i)
        env, n = perc(0.004, 0.15, 0.03)
        snap = noise("snap", 2600 + 400 * i, "sv_bandpass", 0.4, env, effects=[grit(4)])
        th = thunks("thud", 170, 70, 50)
        debris = grains(crackle("debris", 4200 + 300 * i), rng, 0.01, 0.22, 26, vel=(30, 90))
        env, n2 = perc(0.05, 0.2, 0.2, attack=0.005)
        dust = noise("dust", 5000, "sv_highpass", 0.4, env)
        snap.at(0, n); th.at(0, 0.05); dust.at(0.005, n2)
        sheet.sound(f"Impact_Concrete{i + 1}", 0.4, [snap.gain(20), th.gain(-6), debris.gain(-16), dust.gain(-4)], peak_db=-6.0, sends=send)
    for i in range(2):
        env, n = perc(0.003, 0.15, 0.02)
        snap = noise("snap", 3200, "sv_bandpass", 0.5, env, effects=[grit(3)])
        ping = pings("ping", 0.3 + 0.05 * i, index=80, ratio=6, fine=-30 + 25 * i, lp=12000)
        ping2 = pings("ring", 0.2, index=50, ratio=9, fine=20, lp=12000)
        snap.at(0, n); ping.at(0, 0.15, 90 + 3 * i, 110); ping2.at(0, 0.1, 97 + 2 * i, 70)
        sheet.sound(f"Impact_Metal{i + 1}", 0.6, [snap, ping, ping2.gain(-4)], peak_db=-6.0, sends=send)
    for i in range(2):
        rng = random.Random(70 + i)
        th = thunks("thud", 140 - 10 * i, 55, 70, 5)
        env, n = perc(0.03, 0.2, 0.12)
        dirt = noise("dirt", 900 + 200 * i, "lowpass2x", 0.5, env)
        spray = grains(crackle("spray", 2600, 0.003), rng, 0.01, 0.18, 18, vel=(20, 60))
        th.at(0, 0.07); dirt.at(0, n)
        sheet.sound(f"Impact_Dirt{i + 1}", 0.35, [th.gain(-6), dirt.gain(20), spray.gain(-12)], peak_db=-6.0, sends=send)
    rng = random.Random(80)
    knock = noise("knock", 750, "sv_bandpass", 3.0, perc(0.02, 0.2, 0.06)[0])
    th = thunks("thud", 200, 110, 40)
    splinter = grains(crackle("splinter", 3000, 0.003), rng, 0.0, 0.1, 12, vel=(40, 100))
    env, n = perc(0.003, 0.1, 0.02)
    snap = noise("snap", 2000, "sv_bandpass", 0.6, env, effects=[grit(3)])
    knock.at(0, 0.03, vel=120); th.at(0, 0.04); snap.at(0, n)
    sheet.sound("Impact_Wood", 0.35, [knock.gain(16), th.gain(-16), splinter.gain(-12), snap.gain(14)], peak_db=-6.0, sends=send)
    for i in range(2):
        th = kick("thump", 110 + 15 * i, 50, 90, dist=15, noise_amt=0.2, click=0.1, env_slope=0.35)
        env, n = perc(0.025, 0.15, 0.06)
        wet = noise("body", 650 + 150 * i, "lowpass2x", 0.9, env, effects=[grit(2.0)])
        th.at(0, 0.09); wet.at(0, n)
        sheet.sound(f"Impact_Flesh{i + 1}", 0.3, [th.gain(-14), wet.gain(20)], peak_db=-6.0)
    # a bullet passing close: a band of noise sweeping down fast, with a faint whistle
    for i in range(3):
        k = [0, 1, -1][i]
        length = 0.16 + 0.03 * k
        env = vol_env(attack=length * 0.35, decay=length * 0.65, sustain=0.0, release=0.03)
        air = noise("air", 1800 + 300 * k, "sv_bandpass", 1.0, env,
                    cut_env=Env(amount=0.6, attack=0.0, decay=length, sustain=0.0, release=0.03))
        snap = noise("snap", 4500, "sv_bandpass", 0.6, perc(0.003, 0.1, 0.01)[0], effects=[grit(3)])
        whistle = tone("whistle", [Osc("sine", 100)], vol_env(attack=length * 0.35, decay=length * 0.6, sustain=0.0, release=0.02))
        air.at(0.0, length); snap.at(length * 0.33, 0.004, vel=80)
        whistle.at(0.0, length, 100 + k, 50, bend=[(0.0, 2.0), (length, -5.0)])
        sheet.sound(f"Whiz{i + 1}", 0.3, [air.gain(6), snap.gain(-4), whistle.gain(-16)], peak_db=-8.0)
    # ricochet: a hit, then a pitched whine falling away
    for i in range(2):
        hit = noise("hit", 3000, "sv_bandpass", 0.6, perc(0.004, 0.1, 0.02)[0], effects=[grit(3)])
        whine = tone("whine", [Osc("triangle", 100), Osc("sine", 40, coarse=12)],
                     vol_env(attack=0.01, decay=0.5 + 0.1 * i, sustain=0.0, release=0.05, lfo_amount=0.35, lfo_hz=38, lfo_shape="sine"),
                     filt="sv_bandpass", cutoff=3000, res=0.4)
        hit.at(0.0, 0.004); whine.at(0.01, 0.55, 98 - 3 * i, 100, bend=[(0.0, 0.0), (0.12, -1.0), (0.55, -9.0)])
        sheet.sound(f"Ricochet{i + 1}", 0.8, [hit, whine.gain(-2)], peak_db=-6.0, sends={"Room": 0.2})
    return [(sheet.project, sheet.cues)]


def blast_sounds() -> list:
    sheet = Sheet("weapons_explosions", FILE, rooms={"Room": [ReverbSC(0.86, 3500, wet=1.0), Eq(hp=60, lp=6000)]},
                  notes="Explosions (frag, pipe bomb), flashbang, tinnitus and the Molotov.")
    for i, (sub_start, debris_n, metal) in enumerate(((95, 40, False), (80, 60, True))):
        rng = random.Random(90 + i)
        crack = noise("crack", 1500, "rc_highpass12", 0.5, perc(0.012, 0.2, 0.08)[0], vol=200, effects=[grit(5)])
        boom = kick("boom", sub_start, 28, 700, dist=35, dist_end=10, noise_amt=0.4, click=0.5, env_slope=0.45, slope=0.12)
        env, n = perc(0.12, 0.35, 1.2)
        body = noise("body", 400, "lowpass2x", 0.7, env, cut_env=Env(amount=0.6, decay=0.5, sustain=0.0, release=0.1),
                     effects=[grit(3)])
        env, n2 = perc(0.4, 0.4, 2.2, attack=0.05)
        rumble = noise("rumble", 220, "lowpass2x", 0.6, env)
        debris = grains(crackle("debris", 3500, 0.004), rng, 0.15, 1.6, debris_n, vel=(15, 70))
        layers = [crack.gain(6), boom.gain(-4), body.gain(20), rumble.gain(22), debris.gain(-8)]
        crack.at(0, 0.012); boom.at(0, 0.7); body.at(0, n); rumble.at(0.02, n2)
        if metal:
            shrap = pings("shrapnel", 0.15, index=70, ratio=6, fine=-30, lp=10000)
            for _ in range(10):
                shrap.at(rng.uniform(0.2, 1.2), 0.05, rng.randint(88, 100), rng.uniform(20, 60))
            layers.append(shrap.gain(-6))
        sheet.sound(f"Explosion{i + 1}", 3.2, layers, peak_db=-1.5, sends={"Room": 0.35})
    crack = noise("crack", 2500, "rc_highpass12", 0.5, perc(0.006, 0.2, 0.05)[0], vol=200, effects=[grit(6)])
    boom = kick("boom", 160, 45, 250, dist=40, noise_amt=0.4, click=0.7, env_slope=0.35)
    env, n = perc(0.05, 0.3, 0.6)
    body = noise("body", 1800, "lowpass2x", 0.6, env, effects=[grit(3)])
    ring = tone("ring", [Osc("sine", 100), Osc("sine", 60, fine_l=4, fine_r=-4)], vol_env(0.005, 0.3, 0.3, 1.2), filt=None)
    crack.at(0, 0.006); boom.at(0, 0.25); body.at(0, n); ring.at(0.01, 0.35, 107, 60)
    sheet.sound("Flashbang", 2.0, [crack.gain(6), boom.gain(-8), body.gain(16), ring.gain(-10)], peak_db=-1.5, sends={"Room": 0.3})
    ring = tone("ring", [Osc("sine", 100), Osc("sine", 70, fine_l=6, fine_r=-6), Osc("sine", 20, coarse=12)],
                vol_env(attack=0.08, decay=0.4, sustain=0.6, release=2.4))
    hiss = noise("hiss", 6000, "sv_bandpass", 0.5, vol_env(attack=0.1, decay=0.3, sustain=0.5, release=2.2))
    ring.at(0.0, 0.6, 106, 100); hiss.at(0.0, 0.6)
    sheet.sound("Tinnitus", 3.2, [ring, hiss.gain(-26)], peak_db=-14.0)
    rng = random.Random(95)
    glass = pings("glass", 0.12, index=45, ratio=9, fine=40, lp=14000)
    for _ in range(18):
        glass.at(rng.uniform(0.0, 0.25), 0.05, rng.randint(98, 108), rng.uniform(30, 110))
    shatter = noise("shatter", 6000, "sv_highpass", 0.5, perc(0.03, 0.15, 0.25)[0])
    env = vol_env(attack=0.15, decay=0.4, sustain=0.4, release=1.0)
    whoomp = noise("whoomp", 250, "lowpass2x", 0.8, env, cut_env=Env(amount=0.35, attack=0.12, decay=0.6, sustain=0.0, release=0.2))
    thump = kick("thump", 90, 35, 500, dist=10, noise_amt=0.3, click=0.0, env_slope=0.5)
    crackles = grains(crackle("fire", 2600, 0.003), rng, 0.35, 1.9, 40, vel=(20, 80))
    shatter.at(0.0, 0.03); whoomp.at(0.08, 0.6); thump.at(0.1, 0.5)
    sheet.sound("Molotov", 2.2, [glass, shatter.gain(10), whoomp.gain(24), thump.gain(-14), crackles.gain(-10)], peak_db=-3.0,
                sends={"Room": 0.25})
    rng = random.Random(96)
    click = clicks("click", 2600, 1.4, 0.004, drive=3)
    tink = pings("tink", 0.12, index=40, ratio=7, fine=50, lp=12000)
    click.at(0.0, 0.004, vel=127); tink.at(0.002, 0.05, 99, 70); click.at(0.05, 0.004, vel=50); tink.at(0.05, 0.04, 104, 35)
    sheet.sound("Mine_Click", 0.35, [click, tink], peak_db=-9.0)
    return [(sheet.project, sheet.cues)]


def fire_loop() -> list:
    """Burning: a low roar whose brightness wanders, a mid hiss and random crackles (5.12 s loop)."""
    lp = LoopProject("weapons_fire_loop", FILE, "Fire_Loop", seconds=5.12,
                     notes="Fire_Loop: the build renders it twice and keeps the second pass, so it loops seamlessly.")
    length = lp.seconds
    roar = noise("roar", 380, "lowpass2x", 0.8, swell(0.01, 0.01),
                 cut_env=Env(amount=0.0, lfo_amount=0.25, lfo_hz=0.8, lfo_shape="random"))
    roar.at(0.0, length)
    hiss = noise("hiss", 2200, "sv_bandpass", 0.4, vol_env(0.01, 0.1, 1.0, 0.01, lfo_amount=0.3, lfo_hz=3.0, lfo_shape="random"))
    hiss.at(0.0, length)
    rng = random.Random(97)
    pops = crackle("crackle", 3000, 0.003)
    for _ in range(70):
        pops.at(rng.uniform(0, length - 0.01), 0.003, rng.randint(55, 70), rng.uniform(20, 100))
    snaps = crackle("snaps", 1500, 0.008)
    for _ in range(10):
        snaps.at(rng.uniform(0, length - 0.02), 0.008, 60, rng.uniform(40, 110))
    lp.bed(roar.gain(6)); lp.bed(hiss.gain(-10))
    lp.layer(pops.gain(-2)); lp.layer(snaps.gain(-4))
    return [(lp.project, [lp.cue(peak_db=-9.0, cycles=2, note="burning loop")])]


def build() -> list:
    return build_guns() + mech_sounds() + melee_sounds() + impact_sounds() + blast_sounds() + fire_loop()
