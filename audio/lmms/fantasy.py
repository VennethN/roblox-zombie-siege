"""Sounds of the fantasy turn (docs/FANTASY.md): the heroes' weapons and skills, the dragon, and the
world sounds that used to be machines and now are fire, stone, horns, a sailing ship and an airship.

SFX_Weapons: Bow_Draw, Bow_Release, Crossbow_Shot, Crossbow_Reload, Flintlock_Shot, Flintlock_Reload,
Shield_Block, Staff_Bolt, Spell_Impact, Fireball, Frost_Nova, Spell_Heal; the hit confirms Hit_Tick,
Hit_Head, Hit_Kill and Essence_Burst.
SFX_World: Dragon_Roar, Dragon_Wing; and, keeping their old cue names so no code has to change:
Beacon_On / Beacon_Off / Beacon_Charge (a wardfire taking, guttering out, being kindled), Light_Hum (a
lantern's flame), Radio_Open / Radio_Close / Radio_Beep / Radio_Static (a speaking stone), Supply_Arrive /
Supply_Deny (the wayfarer's cache), Power_Fail (every flame guttering at once), Alarm (a war horn and a
bell), Evac_Rotor (the airship's propellers and engine), Evac_Engine (the sloop's hull, water and sail).

Built from the same blocks as the other families (audio/lmms/synths.py); nothing here is sampled.
"""

from __future__ import annotations

import random

from .mmp import Env, Eq, Osc, ReverbSC, Waveshaper, tanh_curve, vol_env
from .sheet import Layer, LoopProject, Sheet
from .synths import (clicks, contour, crackle, fm_clang, grains, grit, kick, mallet, noise, perc, pings, scrapes, swell,
                     thunks, tone, voice, whoosh)
from .weapons import weapon_rooms

WEAPONS = "SFX_Weapons"
WORLD = "SFX_World"


def creak_run(layer: Layer, rng: random.Random, start: float, end: float, gap: float = 0.05, shrink: float = 0.9,
              vel: tuple = (40, 90)) -> Layer:
    """Stick-slip creaking: ticks that come faster and faster (wood bending, a rope taking strain)."""
    t = start
    while t < end:
        layer.at(t, 0.004, rng.randint(58, 62), rng.uniform(*vel))
        t += gap * rng.uniform(0.7, 1.3)
        gap = max(0.012, gap * shrink)
    return layer


# --------------------------------------------------------------------------------------------------
# Bows, crossbow, shield


def bow_sounds() -> list:
    sheet = Sheet("fantasy_bow", WEAPONS, rooms={"Room": [ReverbSC(0.6, 6000, wet=1.0), Eq(hp=200)]},
                  notes="Bow draw (creaking limbs, the string stretching), bow release (string thrum, limb knock, the arrow "
                        "leaving), crossbow shot and crank, shield blocks.")
    rng = random.Random(700)
    creak = creak_run(clicks("creak", 850, 2.8, 0.004, drive=1.5), rng, 0.03, 0.6)
    stretch = noise("stretch", 1400, "sv_bandpass", 1.5, vol_env(attack=0.5, decay=0.1, sustain=0.6, release=0.08),
                    cut_env=Env(amount=0.2, attack=0.55, decay=0.1, sustain=1.0), vol=200)
    stretch.at(0.0, 0.6, vel=60)
    groan = tone("groan", [Osc("saw", 100), Osc("square", 30, coarse=-12)], vol_env(0.4, 0.1, 0.7, 0.08),
                 filt="sv_bandpass", cutoff=500, res=2.0)
    groan.at(0.05, 0.55, 45, 40, bend=[(0.0, 0.0), (0.55, 5.0)])
    sheet.sound("Bow_Draw", 0.75, [creak.gain(-2), stretch.gain(-8), groan.gain(-22)], peak_db=-12.0, sends={"Room": 0.08})
    for i in range(2):
        # the string: a low pluck, bright at first, falling a little as it settles
        env, n = perc(0.05, 0.25, 0.25)
        thrum = tone("thrum", [Osc("triangle", 100), Osc("saw", 35, coarse=12, fine_l=6, fine_r=-6)], env, filt="lowpass",
                     cutoff=2400, cut_env=Env(amount=0.4, decay=0.08, sustain=0.0))
        thrum.at(0.0, n, 40 + 2 * i, 110, bend=[(0.0, 1.0), (0.05, 0.0), (0.3, -0.6)])
        env, n = perc(0.006, 0.12, 0.03)
        slap = noise("slap", 1500 + 200 * i, "sv_bandpass", 0.8, env, vol=200, effects=[grit(2)]).at(0.0, n, vel=120)
        env, n = perc(0.02, 0.2, 0.05)
        knock = noise("knock", 650 + 60 * i, "sv_bandpass", 3.0, env).at(0.004, n, vel=110)
        air = whoosh("arrow", 2400 + 300 * i, 0.22, width=0.45, peak=0.15).at(0.01, 0.22, vel=90)
        sheet.sound(f"Bow_Release{i + 1}", 0.6, [thrum.gain(-4), slap.gain(6), knock.gain(10), air.gain(-2)], peak_db=-4.0,
                    sends={"Room": 0.1})
    for i in range(2):
        latch = clicks("latch", 3000 + 300 * i, 1.3, 0.004, drive=3).at(0.0, 0.004, vel=120)
        tick = pings("trigger", 0.06, index=55, ratio=7, fine=40, lp=10000).at(0.0, 0.04, 92 + i, 80)
        env, n = perc(0.03, 0.2, 0.14)
        thrum = tone("thrum", [Osc("triangle", 100), Osc("saw", 45, coarse=12)], env, filt="lowpass", cutoff=3200,
                     cut_env=Env(amount=0.35, decay=0.05, sustain=0.0))
        thrum.at(0.012, n, 50 + 2 * i, 120, bend=[(0.0, 1.5), (0.03, 0.0), (0.2, -0.5)])
        env, n = perc(0.012, 0.15, 0.05)
        thwack = noise("thwack", 1800, "lowpass2x", 0.6, env, vol=200, effects=[grit(3)]).at(0.012, n, vel=120)
        stock = thunks("stock", 190, 85, 60, 12).at(0.012, 0.06, vel=100)
        air = whoosh("bolt", 2800 + 300 * i, 0.15, width=0.5, peak=0.12).at(0.02, 0.15, vel=90)
        sheet.sound(f"Crossbow_Shot{i + 1}", 0.55, [latch, tick.gain(-6), thrum.gain(-6), thwack.gain(10), stock.gain(-4),
                                                    air.gain(-4)], peak_db=-3.0, sends={"Room": 0.12})
    # crank: the ratchet clicking round, the string catching on the nut, a bolt laid in the groove
    rng = random.Random(710)
    ratchet = clicks("ratchet", 2600, 1.6, 0.004, drive=2.5)
    pawl = pings("pawl", 0.05, index=45, ratio=7, fine=30, lp=9000)
    t = 0.1
    for _ in range(12):
        ratchet.at(t, 0.004, vel=rng.uniform(80, 115))
        pawl.at(t, 0.03, 90 + rng.randint(-1, 1), rng.uniform(30, 60))
        t += 0.065
    gear = scrapes("gear", 700, True, 1.0, 0.8).at(0.08, 0.8, vel=50)
    catch = clicks("catch", 1800, 1.0, 0.006, drive=3).at(0.98, 0.006, vel=127)
    clunk = thunks("clunk", 170, 80, 70, 12).at(0.98, 0.07)
    slide = scrapes("bolt", 2200, False, 0.9, 0.12).at(1.12, 0.12, vel=80)
    seat = clicks("seat", 3200, 1.2, 0.004).at(1.25, 0.004, vel=100)
    sheet.sound("Crossbow_Reload", 1.6, [ratchet.gain(-4), pawl.gain(-10), gear.gain(-16), catch, clunk.gain(-4), slide.gain(-8),
                                         seat.gain(-4)], peak_db=-10.0, sends={"Room": 0.08})
    # shield: oak boards take the blow, the iron rim and boss ring
    for i in range(2):
        env, n = perc(0.03, 0.2, 0.09)
        boards = noise("boards", 520 + 60 * i, "sv_bandpass", 2.2, env, vol=200).at(0.0, n, vel=120)
        thud = thunks("thud", 170 - 10 * i, 70, 90, 14).at(0.0, 0.09)
        rim = pings("rim", 0.32 + 0.05 * i, index=75, ratio=6, fine=-30 + 20 * i, lp=9000).at(0.002, 0.2, 80 + 2 * i, 100)
        boss = pings("boss", 0.22, index=50, ratio=9, fine=18, lp=9000).at(0.002, 0.12, 87 + i, 60)
        env, n = perc(0.01, 0.12, 0.05)
        crunch = noise("crunch", 1900, "sv_bandpass", 0.6, env, effects=[grit(4)]).at(0.0, n)
        sheet.sound(f"Shield_Block{i + 1}", 0.8, [boards.gain(16), thud.gain(-6), rim.gain(-2), boss.gain(-8), crunch.gain(8)],
                    peak_db=-3.0, sends={"Room": 0.12})
    return [(sheet.project, sheet.cues)]


def flintlock_sounds() -> list:
    sheet = Sheet("fantasy_flintlock", WEAPONS, rooms=weapon_rooms(),
                  notes="Flintlock: the flint strikes, the pan flashes, then the black-powder charge goes: rounder and "
                        "smokier than a modern round, no supersonic snap. The reload: powder, ramrod, cock.")
    for i in range(2):
        rng = random.Random(720 + i)
        lock = 0.045 + 0.01 * i  # lock time: the pan flashes a moment before the charge
        flint = clicks("flint", 4200, 1.4, 0.003, drive=3).at(0.0, 0.003, vel=127)
        frizzen = pings("frizzen", 0.08, index=60, ratio=7, fine=45, lp=12000).at(0.0, 0.05, 95 + i, 90)
        sparks = grains(crackle("sparks", 6000, 0.0015), rng, 0.0, lock, 14, vel=(30, 100))
        fizz = noise("pan", 3800, "sv_highpass", 0.5, vol_env(attack=0.004, decay=lock, sustain=0.0, release=0.01),
                     vol=200).at(0.004, lock)
        env, n = perc(0.008, 0.2, 0.05)
        crack = noise("crack", 1300, "highpass", 0.35, env, vol=200,
                      effects=[Waveshaper(tanh_curve(3.0)), Eq(lp=9000)]).at(lock, n)
        env, n = perc(0.075, 0.5, 0.5)
        blast = noise("blast", 1700, "lowpass2x", 0.5, env, cut_env=Env(amount=0.75, decay=0.09, sustain=0.0, release=0.05),
                      effects=[Waveshaper(tanh_curve(3.5))]).at(lock, n)
        env, n = perc(0.08, 0.5, 0.7, attack=0.002)
        rumble = noise("rumble", 210, "lowpass2x", 0.35, env, effects=[Waveshaper(tanh_curve(2.5))]).at(lock, n)
        body = kick("body", 170 - 10 * i, 45, 220, dist=30, dist_end=8, noise_amt=0.6, click=0.4, env_slope=0.35,
                    slope=0.12).at(lock, 0.22)
        env, n = perc(0.15, 0.4, 1.3, attack=0.005)
        smoke = noise("smoke", 900, "lowpass", 0.5, env).at(lock + 0.003, n)
        layers = [flint.gain(-6), frizzen.gain(-12), sparks.gain(-14), fizz.gain(-10), crack.gain(14), blast.gain(18),
                  rumble.gain(32), body.gain(-16), smoke.gain(24)]
        sheet.sound(f"Flintlock_Shot{i + 1}", 1.9, layers, peak_db=-1.5, sends={"Room": 0.3, "Echo": 0.25})
    rng = random.Random(730)
    half = clicks("half-cock", 3000, 1.2, 0.004).at(0.05, 0.004, vel=110)
    pour = noise("powder", 5200, "sv_highpass", 0.5, vol_env(attack=0.05, decay=0.1, sustain=0.8, release=0.06),
                 vol=200).at(0.15, 0.3, vel=70)
    powder = grains(crackle("grains", 7000, 0.0012), rng, 0.15, 0.45, 40, vel=(15, 60))
    rod = scrapes("ramrod", 2600, False, 1.0, 0.1)
    clink = pings("rod", 0.06, index=55, ratio=6, fine=-20, lp=11000)
    for j, t in enumerate((0.6, 0.78, 0.92)):
        rod.at(t, 0.1, vel=90 - 10 * j)
        clink.at(t + 0.09, 0.04, 92 + j, 70)
    seat = thunks("seat", 200, 100, 40, 8).at(1.0, 0.04)
    cock = clicks("cock", 2600, 1.4, 0.005, drive=3)
    sear = pings("sear", 0.05, index=50, ratio=7, fine=35, lp=10000)
    cock.at(1.18, 0.005, vel=120); sear.at(1.18, 0.04, 94, 70); cock.at(1.24, 0.005, vel=110); sear.at(1.24, 0.04, 96, 60)
    sheet.sound("Flintlock_Reload", 1.45, [half, pour.gain(-18), powder.gain(-18), rod.gain(-6), clink.gain(-12), seat.gain(-4),
                                           cock, sear.gain(-8)], peak_db=-10.0, sends={"Room": 0.06})
    return [(sheet.project, sheet.cues)]


# --------------------------------------------------------------------------------------------------
# Spells


def spell_sounds() -> list:
    sheet = Sheet("fantasy_spells", WEAPONS,
                  rooms={"Room": [ReverbSC(0.75, 7000, wet=1.0), Eq(hp=180)],
                         "Hall": [ReverbSC(0.9, 5000, wet=1.0), Eq(hp=120, lp=9000)]},
                  notes="Arcane bolts (a struck crystal, a rising shimmer, sparks, rushing air) and their impacts, the "
                        "fireball, frost nova and healing light.")
    for i in range(3):
        k = [0, 1, -1][i]
        rng = random.Random(740 + i)
        env, n = perc(0.06, 0.25, 0.3)
        chime = fm_clang("chime", 7, 12 + 6 * k, 60, env, filt="lowpass", cutoff=11000).at(0.0, n, 86 + k, 110)
        rise = tone("rise", [Osc("saw", 100), Osc("sine", 60, coarse=7)], vol_env(attack=0.01, decay=0.18, sustain=0.0, release=0.05),
                    filt="sv_bandpass", cutoff=1800, res=1.5, cut_env=Env(amount=0.4, attack=0.06, decay=0.12, sustain=0.0))
        rise.at(0.0, 0.18, 67 + k, 90, bend=[(0.0, -5.0), (0.08, 4.0), (0.18, 2.0)])
        sparks = grains(crackle("sparks", 5200, 0.0015), rng, 0.0, 0.22, 24, vel=(30, 110))
        rush = whoosh("rush", 1500 + 200 * k, 0.3, width=0.5, peak=0.2).at(0.0, 0.3, vel=100)
        thump = kick("thump", 140, 60, 70, dist=10, noise_amt=0.2, click=0.1, env_slope=0.35).at(0.0, 0.07, vel=90)
        sheet.sound(f"Staff_Bolt{i + 1}", 0.6, [chime.gain(-6), rise.gain(-12), sparks.gain(-8), rush.gain(-2), thump.gain(-14)],
                    peak_db=-5.0, sends={"Room": 0.18})
    for i in range(2):
        rng = random.Random(750 + i)
        env, n = perc(0.03, 0.2, 0.2)
        burst = noise("burst", 2400, "lowpass2x", 0.5, env, cut_env=Env(amount=0.5, decay=0.12, sustain=0.0), vol=200,
                      effects=[grit(2)]).at(0.0, n)
        env, n = perc(0.05, 0.2, 0.35)
        shards = fm_clang("shards", 9, 30, 45, env, filt="lowpass", cutoff=12000)
        for j in range(5):
            shards.at(0.01 + j * 0.035, n, 96 - 3 * j + i, 100 - 12 * j)
        sparks = grains(crackle("sparks", 6000, 0.0015), rng, 0.0, 0.3, 30, vel=(20, 90))
        thud = thunks("thud", 150, 60, 90, 10).at(0.0, 0.09)
        sheet.sound(f"Spell_Impact{i + 1}", 0.8, [burst.gain(10), shards.gain(-8), sparks.gain(-10), thud.gain(-6)], peak_db=-4.0,
                    sends={"Room": 0.2})
    # fireball: the cast catches with a whoomph and roars away
    rng = random.Random(760)
    whoomph = noise("whoomph", 260, "lowpass2x", 0.8, vol_env(attack=0.12, decay=0.4, sustain=0.35, release=0.6),
                    cut_env=Env(amount=0.4, attack=0.1, decay=0.5, sustain=0.0, release=0.2)).at(0.0, 0.6)
    roar = noise("roar", 700, "lowpass2x", 0.7,
                 vol_env(attack=0.08, decay=0.2, sustain=0.7, release=0.5, lfo_amount=0.35, lfo_hz=9, lfo_shape="random"),
                 cut_env=Env(amount=0.25, attack=0.2, decay=0.6, sustain=0.2, lfo_amount=0.15, lfo_hz=4, lfo_shape="random"))
    roar.at(0.05, 0.9)
    thump = kick("thump", 95, 35, 400, dist=12, noise_amt=0.3, click=0.0, env_slope=0.5).at(0.02, 0.4)
    fire = grains(crackle("crackle", 2600, 0.003), rng, 0.05, 1.2, 45, vel=(20, 90))
    sheet.sound("Fireball", 1.8, [whoomph.gain(24), roar.gain(10), thump.gain(-12), fire.gain(-8)], peak_db=-3.0,
                sends={"Room": 0.25})
    # frost nova: a hard crystalline shatter spreading out, a deep whump and the hiss of cold air
    rng = random.Random(770)
    ice = pings("ice", 0.14, index=45, ratio=9, fine=40, lp=15000)
    for _ in range(30):
        t = abs(rng.gauss(0.0, 0.18))
        ice.at(t, 0.05, rng.randint(98, 112), max(20.0, 120 - t * 260))
    whump = kick("whump", 120, 38, 380, dist=14, noise_amt=0.35, click=0.2, env_slope=0.45).at(0.0, 0.38)
    env, n = perc(0.01, 0.2, 0.08)
    crack = noise("crack", 1700, "rc_highpass12", 0.5, env, vol=200, effects=[grit(5)]).at(0.0, n)
    cold = noise("cold", 5500, "sv_highpass", 0.4, vol_env(attack=0.04, decay=0.4, sustain=0.3, release=1.1)).at(0.0, 0.5)
    creak = grains(crackle("creak", 2200, 0.004), rng, 0.15, 1.2, 30, vel=(15, 60))
    sheet.sound("Frost_Nova", 2.2, [ice.gain(-4), whump.gain(-8), crack.gain(8), cold.gain(-4), creak.gain(-12)], peak_db=-3.0,
                sends={"Room": 0.3})
    # healing light: a warm swell under a soft bell chord, with a little sparkle
    bells = mallet("bells", "tubular", vol_env(0.0, 1.4, 0.0, 0.8), hardness=50, position=40)
    for t, key, vel in ((0.0, 72, 90), (0.07, 79, 80), (0.14, 84, 75), (0.21, 88, 60)):
        bells.at(t, 0.6, key, vel)
    warmth = tone("warmth", [Osc("triangle", 100), Osc("sine", 50, coarse=12), Osc("sine", 30, coarse=7)],
                  vol_env(attack=0.35, decay=0.3, sustain=0.7, release=0.9), filt="lowpass", cutoff=2200).at(0.0, 0.9, 60, 80)
    sparkle = noise("sparkle", 7000, "sv_highpass", 0.4,
                    vol_env(attack=0.25, decay=0.5, sustain=0.2, release=0.7, lfo_amount=0.5, lfo_hz=14, lfo_shape="random"))
    sparkle.at(0.05, 0.8)
    sheet.sound("Spell_Heal", 2.2, [bells.gain(-4), warmth.gain(-10), sparkle.gain(-18)], peak_db=-8.0, sends={"Hall": 0.35})
    return [(sheet.project, sheet.cues)]


# --------------------------------------------------------------------------------------------------
# Hit feedback: what your own hits sound like on your screen


def feedback_sounds() -> list:
    sheet = Sheet("fantasy_feedback", WEAPONS, rooms={"Room": [ReverbSC(0.5, 8000, wet=1.0), Eq(hp=300)]},
                  notes="Hit confirms: a crisp tick for a hit, a bright ding for a headshot, a thunk and crunch for a "
                        "kill, and the soft burst of a Hollow coming apart.")
    for i in range(2):
        env, n = perc(0.004, 0.1, 0.02)
        tick = noise("tick", 3200 + 400 * i, "sv_bandpass", 1.6, env, vol=200, effects=[grit(2)]).at(0.0, n, vel=120)
        env, n = perc(0.012, 0.2, 0.03)
        blip = tone("blip", [Osc("sine", 100), Osc("triangle", 30, coarse=12)], env).at(0.0, n, 96 + 2 * i, 90)
        sheet.sound(f"Hit_Tick{i + 1}", 0.12, [tick.gain(4), blip.gain(-10)], peak_db=-10.0)
    env, n = perc(0.004, 0.1, 0.02)
    tick = noise("tick", 3800, "sv_bandpass", 1.6, env, vol=200, effects=[grit(2)]).at(0.0, n, vel=120)
    ding = pings("ding", 0.32, index=40, ratio=12, fine=0, lp=14000).at(0.0, 0.12, 100, 115)
    ding2 = pings("ding 2", 0.24, index=30, ratio=7, fine=8, lp=14000).at(0.006, 0.1, 107, 80)
    sheet.sound("Hit_Head", 0.45, [tick.gain(2), ding, ding2.gain(-6)], peak_db=-8.0, sends={"Room": 0.08})
    # the weight sits in the low mids (a laptop speaker still hears it), the crunch and snap on top
    thunk = kick("thunk", 260, 95, 80, dist=30, noise_amt=0.35, click=0.6, env_slope=0.35).at(0.0, 0.08)
    env, n = perc(0.025, 0.15, 0.09)
    crunch = noise("crunch", 1500, "sv_bandpass", 0.6, env, vol=200, effects=[grit(6)]).at(0.0, n, vel=127)
    env, n = perc(0.008, 0.15, 0.03)
    snap = noise("snap", 800, "sv_bandpass", 1.2, env, vol=200, effects=[grit(3)]).at(0.0, n, vel=120)
    env, n = perc(0.004, 0.1, 0.02)
    tick = noise("tick", 3400, "sv_bandpass", 1.6, env, vol=200, effects=[grit(2)]).at(0.0, n, vel=110)
    sheet.sound("Hit_Kill", 0.45, [thunk.gain(-14), crunch.gain(16), snap.gain(10), tick.gain(-2)], peak_db=-6.0,
                sends={"Room": 0.06})
    rng = random.Random(790)
    puff = noise("puff", 650, "lowpass2x", 0.7, vol_env(attack=0.02, decay=0.35, sustain=0.0, release=0.15),
                 cut_env=Env(amount=0.35, attack=0.02, decay=0.3, sustain=0.0)).at(0.0, 0.4)
    drop = tone("drop", [Osc("sine", 100), Osc("triangle", 30, coarse=12)], vol_env(0.005, 0.3, 0.0, 0.1))
    drop.at(0.0, 0.3, 45, 90, bend=[(0.0, 0.0), (0.3, -7.0)])
    embers = grains(crackle("embers", 3200, 0.002), rng, 0.02, 0.45, 22, vel=(20, 80))
    sheet.sound("Essence_Burst", 0.8, [puff.gain(18), drop.gain(-12), embers.gain(-10)], peak_db=-9.0, sends={"Room": 0.1})
    return [(sheet.project, sheet.cues)]


# --------------------------------------------------------------------------------------------------
# The dragon


def dragon_sounds() -> list:
    sheet = Sheet("fantasy_dragon", WORLD, rooms={"Far": [ReverbSC(0.92, 3500, wet=1.0), Eq(hp=50, lp=7000)]},
                  notes="Cindermaw: a huge rasping roar from deep in the chest, and wing beats (leather and air).")
    rng = random.Random(780)
    length = 2.6
    pts = [(0.0, -3.0), (0.35, 2.0), (1.4, 1.0), (length, -6.0)]
    # the weight sits low, but the growl and rasp carry it in the mids so it still reads on small speakers
    throat = voice("throat", 0.12, 0.6, 1800, Env(amount=0.45, attack=0.5, decay=1.6, sustain=0.2), rough=0.55, rough_hz=24,
                   breath=35, sub=60, drive=6.0)
    throat.at(0.0, length, 38, 110, bend=contour(pts, rng, 0.5))
    snarl = voice("snarl", 0.1, 0.5, 3200, Env(amount=0.5, attack=0.4, decay=1.4, sustain=0.2), rough=0.5, rough_hz=31,
                  breath=45, sub=30, drive=6.0)
    snarl.at(0.03, length - 0.2, 50, 100, bend=contour(pts, rng, 0.8))
    rasp = voice("rasp", 0.15, 0.4, 5200, Env(amount=0.35, attack=0.5, decay=1.2, sustain=0.3), rough=0.6, rough_hz=38,
                 breath=70, sub=0, drive=7.0)
    rasp.at(0.08, length - 0.4, 57, 90, bend=contour(pts, rng, 1.0))
    breath = noise("breath", 1100, "lowpass2x", 0.6,
                   vol_env(attack=0.15, decay=0.6, sustain=0.6, release=0.8, lfo_amount=0.3, lfo_hz=17, lfo_shape="random"))
    breath.at(0.0, length)
    chest = kick("chest", 70, 30, 900, dist=8, noise_amt=0.1, click=0.0, env_slope=0.6).at(0.05, 0.9)
    sheet.sound("Dragon_Roar", 3.6, [throat.gain(-6), snarl.gain(-6), rasp.gain(-14), breath.gain(12), chest.gain(-18)],
                peak_db=-2.0, sends={"Far": 0.3})
    for i in range(2):
        beat = noise("membrane", 180 + 30 * i, "lowpass2x", 0.7, vol_env(attack=0.08, decay=0.25, sustain=0.0, release=0.15),
                     cut_env=Env(amount=0.3, attack=0.08, decay=0.2, sustain=0.0)).at(0.0, 0.33)
        env, n = perc(0.02, 0.2, 0.12, attack=0.06)
        leather = noise("leather", 900 + 100 * i, "sv_bandpass", 0.6, env, vol=200).at(0.0, n, vel=90)
        thump = kick("thump", 85, 32, 260, dist=6, noise_amt=0.3, click=0.0, env_slope=0.5).at(0.06, 0.26)
        sheet.sound(f"Dragon_Wing{i + 1}", 0.9, [beat.gain(24), leather.gain(2), thump.gain(-10)], peak_db=-4.0,
                    sends={"Far": 0.15})
    return [(sheet.project, sheet.cues)]


# --------------------------------------------------------------------------------------------------
# The world: fire and stone where there were lamps and radios


def fire_bed(name: str, cutoff: float = 420.0, flutter: float = 0.3) -> Layer:
    """A steady flame: low-passed noise whose level and brightness flutter at random."""
    return noise(name, cutoff, "lowpass2x", 0.7,
                 vol_env(attack=0.01, decay=0.1, sustain=1.0, release=0.01, lfo_amount=flutter, lfo_hz=7, lfo_shape="random"),
                 cut_env=Env(amount=0.0, lfo_amount=0.2, lfo_hz=2.5, lfo_shape="random"))


def world_sounds() -> list:
    sheet = Sheet("fantasy_world", WORLD,
                  rooms={"Room": [ReverbSC(0.8, 6000, wet=1.0), Eq(hp=120)],
                         "Far": [ReverbSC(0.92, 3500, wet=1.0), Eq(hp=60, lp=7000)]},
                  notes="The wardfire taking and guttering, the speaking stone, the wayfarer's cache, every flame "
                        "guttering at once.")
    # wardfire takes: a whoomph of flame, a rune chord ringing out of the stone, the fire settling in
    rng = random.Random(800)
    whoomph = noise("whoomph", 300, "lowpass2x", 0.8, vol_env(attack=0.1, decay=0.4, sustain=0.3, release=0.7),
                    cut_env=Env(amount=0.45, attack=0.12, decay=0.5, sustain=0.0, release=0.2)).at(0.0, 0.5)
    flare = noise("flare", 1600, "sv_bandpass", 0.5, perc(0.12, 0.3, 0.6, attack=0.04)[0], vol=200).at(0.02, 0.16)
    runes = mallet("runes", "tubular", vol_env(0.0, 1.6, 0.0, 0.9), hardness=60, position=45)
    for t, key, vel in ((0.22, 67, 100), (0.26, 74, 85), (0.3, 79, 75)):
        runes.at(t, 0.7, key, vel)
    stone = mallet("stone", "bowl", vol_env(0.0, 1.8, 0.0, 1.0), hardness=40, position=30).at(0.2, 1.0, 43, 110)
    fire = grains(crackle("crackle", 2600, 0.003), rng, 0.1, 2.0, 50, vel=(20, 90))
    sheet.sound("Beacon_On", 2.6, [whoomph.gain(24), flare.gain(-6), runes.gain(-8), stone.gain(-6), fire.gain(-10)], peak_db=-4.0,
                sends={"Room": 0.2})
    # wardfire gutters out: the flame sinks with a hiss and the stone's note falls away
    rng = random.Random(801)
    sink = noise("sink", 900, "lowpass2x", 0.7, vol_env(attack=0.02, decay=0.9, sustain=0.0, release=0.2),
                 cut_env=Env(amount=0.5, attack=0.0, decay=0.9, sustain=0.0)).at(0.0, 0.9)
    hiss = noise("hiss", 4200, "sv_highpass", 0.5, perc(0.3, 0.3, 0.6, attack=0.05)[0]).at(0.0, 0.35)
    fall = tone("fall", [Osc("sine", 100), Osc("sine", 40, coarse=12, fine_l=5, fine_r=-5)], vol_env(0.02, 0.9, 0.0, 0.2))
    fall.at(0.0, 0.9, 55, 70, bend=[(0.0, 0.0), (0.9, -12.0)])
    embers = grains(crackle("embers", 2400, 0.003), rng, 0.0, 0.8, 18, vel=(15, 60))
    sheet.sound("Beacon_Off", 1.6, [sink.gain(20), hiss.gain(-8), fall.gain(-14), embers.gain(-12)], peak_db=-6.0,
                sends={"Room": 0.2})
    # speaking stone: a singing-bowl tone wakes up with a breath of air; closes on a low note; a glass chime
    wake = mallet("bowl", "bowl", vol_env(0.0, 0.8, 0.0, 0.5), hardness=55, position=35).at(0.0, 0.3, 64, 110)
    air = noise("air", 1300, "sv_bandpass", 0.5, swell(0.12, 0.2, 0.7)).at(0.0, 0.25, vel=70)
    hum = tone("hum", [Osc("sine", 100), Osc("sine", 50, coarse=7, fine_l=4, fine_r=-4)], swell(0.15, 0.2, 0.8)).at(0.05, 0.3, 52, 60)
    sheet.sound("Radio_Open", 0.6, [wake.gain(-6), air.gain(-4), hum.gain(-18)], peak_db=-10.0, sends={"Room": 0.15})
    low = mallet("bowl", "bowl", vol_env(0.0, 0.5, 0.0, 0.3), hardness=35, position=30).at(0.0, 0.2, 57, 90)
    env, n = perc(0.02, 0.2, 0.06)
    knock = noise("stone", 500, "sv_bandpass", 2.5, env).at(0.0, n, vel=100)
    sheet.sound("Radio_Close", 0.45, [low.gain(-6), knock.gain(4)], peak_db=-10.0, sends={"Room": 0.12})
    glass = mallet("glass", "glass", vol_env(0.0, 0.35, 0.0, 0.2), hardness=70, position=50).at(0.0, 0.15, 88, 100)
    sheet.sound("Radio_Beep", 0.4, [glass.gain(-6)], peak_db=-12.0, sends={"Room": 0.1})
    # wayfarer's cache: the chest set down, its chain, the lantern's chime
    rng = random.Random(802)
    chest = kick("chest", 110, 45, 220, dist=20, noise_amt=0.4, click=0.5).at(0.0, 0.22)
    wood = noise("wood", 600, "sv_bandpass", 2.0, perc(0.04, 0.2, 0.1)[0], vol=200).at(0.0, 0.04)
    chain = pings("chain", 0.06, index=50, ratio=7, fine=50, lp=9000)
    for _ in range(12):
        chain.at(rng.uniform(0.05, 0.5), 0.03, rng.randint(86, 96), rng.uniform(25, 70))
    chime = mallet("lantern", "glass", vol_env(0.0, 0.6, 0.0, 0.3), hardness=60, position=50)
    chime.at(0.75, 0.2, 81, 80); chime.at(0.92, 0.25, 88, 75)
    sheet.sound("Supply_Arrive", 1.6, [chest.gain(-14), wood.gain(18), chain.gain(-2), chime.gain(-6)], peak_db=-6.0,
                sends={"Room": 0.2})
    knock = noise("knock", 480, "sv_bandpass", 3.0, perc(0.02, 0.2, 0.05)[0])
    knock.at(0.0, 0.02, vel=110); knock.at(0.14, 0.02, vel=100)
    dull = mallet("dull", "clump", vol_env(0.0, 0.25, 0.0, 0.1), hardness=40, position=50).at(0.0, 0.12, 50, 90)
    sheet.sound("Supply_Deny", 0.5, [knock.gain(14), dull.gain(-6)], peak_db=-10.0)
    # every flame gutters at once: a great falling whoosh, sparks dying out, a low drop
    rng = random.Random(803)
    gust = noise("gust", 1200, "lowpass2x", 0.7, vol_env(attack=0.05, decay=1.0, sustain=0.0, release=0.2),
                 cut_env=Env(amount=0.55, attack=0.0, decay=1.0, sustain=0.0)).at(0.0, 1.0)
    drop = tone("drop", [Osc("sine", 100), Osc("saw", 20)], vol_env(0.02, 1.0, 0.0, 0.2), filt="lowpass", cutoff=500)
    drop.at(0.0, 1.0, 40, 90, bend=[(0.0, 0.0), (1.0, -10.0)])
    dying = grains(crackle("sparks", 3000, 0.003), rng, 0.0, 0.7, 30, vel=(15, 80))
    sheet.sound("Power_Fail", 1.6, [gust.gain(20), drop.gain(-10), dying.gain(-10)], peak_db=-6.0, sends={"Far": 0.15})
    return [(sheet.project, sheet.cues)]


def world_loops() -> list:
    out = []
    # kindling: a fire catching and building, under a low rune drone that beats slowly
    lp = LoopProject("fantasy_kindling_loop", WORLD, "Beacon_Charge", seconds=2.4,
                     notes="Beacon_Charge: the wardfire being kindled: crackling flame and a beating rune drone.")
    flame = fire_bed("flame", 520, 0.35).at(0.0, 2.4)
    # two drones a whole number of cycles apart in the loop (352 and 353 cycles in 2.4 s: 146.67 and 147.08 Hz),
    # so they beat once per loop and the loop joins without a click; octaves only, which stay whole numbers
    drone = tone("drone", [Osc("sine", 100), Osc("triangle", 25, coarse=12)], swell(0.01, 0.01))
    drone.at(0.0, 2.4, 50, 80, bend=[(0.0, -0.0195)])
    drone2 = tone("drone 2", [Osc("sine", 100)], swell(0.01, 0.01))
    drone2.at(0.0, 2.4, 50, 70, bend=[(0.0, 0.0297)])
    rng = random.Random(810)
    sparks = grains(crackle("sparks", 3000, 0.003), rng, 0.0, 2.39, 34, vel=(20, 100))
    lp.bed(flame.gain(8)); lp.bed(drone.gain(-20)); lp.bed(drone2.gain(-22)); lp.layer(sparks.gain(-10))
    out.append((lp.project, [lp.cue(peak_db=-12.0, cycles=2, note="wardfire kindling")]))
    # a lantern's flame, quiet
    lp = LoopProject("fantasy_lantern_loop", WORLD, "Light_Hum", seconds=2.0, notes="Light_Hum: a lantern's flame.")
    flame = fire_bed("flame", 380, 0.25).at(0.0, 2.0)
    rng = random.Random(811)
    pops = grains(crackle("pops", 2200, 0.003), rng, 0.0, 1.99, 6, vel=(10, 40))
    lp.bed(flame.gain(2)); lp.layer(pops.gain(-12))
    out.append((lp.project, [lp.cue(peak_db=-22.0, cycles=2, period=None, note="lantern flame")]))
    # the speaking stone held open: a hush of air and two bowl tones beating against each other
    lp = LoopProject("fantasy_stone_loop", WORLD, "Radio_Static", seconds=3.0,
                     notes="Radio_Static: a speaking stone held open: a hush and a slow-beating resonance.")
    hush = noise("hush", 1200, "sv_bandpass", 0.4,
                 vol_env(0.01, 0.1, 1.0, 0.01, lfo_amount=0.3, lfo_hz=1.0, lfo_shape="sine")).at(0.0, 3.0)
    # 989 and 990 cycles in 3 s (329.67 and 330 Hz): one slow beat per loop and a click-free join
    ring = tone("ring", [Osc("sine", 100)], swell(0.01, 0.01)).at(0.0, 3.0, 64, 70, bend=[(0.0, 0.0020)])
    ring2 = tone("ring 2", [Osc("sine", 100)], swell(0.01, 0.01)).at(0.0, 3.0, 64, 60, bend=[(0.0, 0.0195)])
    rng = random.Random(812)
    whispers = noise("whispers", 3000, "formant", 1.0, perc(0.08, 0.3, 0.2, attack=0.05)[0], vol=200,
                     cut_env=Env(amount=0.3, attack=0.1, decay=0.2, sustain=0.0))
    for _ in range(5):
        whispers.at(rng.uniform(0.1, 2.7), 0.13, vel=rng.uniform(20, 50))
    lp.bed(hush.gain(-2)); lp.bed(ring.gain(-24)); lp.bed(ring2.gain(-26)); lp.layer(whispers.gain(-14))
    out.append((lp.project, [lp.cue(peak_db=-16.0, cycles=2, note="speaking stone")]))
    # the airship: big slow propeller beats, a steam engine's chuff, rigging creaks and wind on the envelope
    lp = LoopProject("fantasy_airship_loop", WORLD, "Evac_Rotor", seconds=2.0,
                     notes="Evac_Rotor: the airship: six propeller beats a second, an engine chuff, creaks, wind.")
    beat = noise("propeller", 320, "lowpass2x", 0.6, perc(0.08, 0.3, 0.06, attack=0.03)[0], vol=200)
    for b in range(12):
        beat.at(b / 6, 0.11, vel=105 if b % 3 == 0 else 90)
    chuff = noise("chuff", 900, "sv_bandpass", 0.5, perc(0.05, 0.2, 0.08, attack=0.01)[0], vol=200, effects=[grit(2)])
    for b in range(6):
        chuff.at(b / 3, 0.06, vel=80 if b % 2 == 0 else 65)
    # 49 Hz (G1): 98 whole cycles in the loop, and 49 of the sub-octave
    engine = tone("engine", [Osc("saw", 100), Osc("square", 40, coarse=-12)], swell(0.01, 0.01), filt="lowpass2x",
                  cutoff=160).at(0.0, 2.0, 31, 80, bend=[(0.0, 0.0007)])
    rng = random.Random(813)
    creaks = creak_run(clicks("rigging", 700, 3.0, 0.004, drive=1.5), rng, 0.6, 0.95, gap=0.04, vel=(20, 55))
    wind = noise("wind", 600, "sv_bandpass", 0.5,
                 vol_env(0.01, 0.1, 1.0, 0.01, lfo_amount=0.25, lfo_hz=0.5, lfo_shape="sine")).at(0.0, 2.0)
    lp.layer(beat.gain(14)); lp.layer(chuff.gain(-4)); lp.bed(engine.gain(-14)); lp.layer(creaks.gain(-8)); lp.bed(wind.gain(-6))
    out.append((lp.project, [lp.cue(peak_db=-6.0, cycles=2, period=1 / 6, note="airship propellers")]))
    # the sloop Patience: water along the hull, timbers creaking, the sail working, a wave slapping
    lp = LoopProject("fantasy_sloop_loop", WORLD, "Evac_Engine", seconds=4.0,
                     notes="Evac_Engine: the sloop Patience under sail: water, hull creaks, the sail, waves.")
    water = noise("water", 900, "sv_bandpass", 0.4,
                  vol_env(0.01, 0.1, 1.0, 0.01, lfo_amount=0.35, lfo_hz=0.5, lfo_shape="sine")).at(0.0, 4.0)
    rng = random.Random(814)
    hull = clicks("hull", 620, 3.0, 0.005, drive=1.5)
    creak_run(hull, rng, 0.7, 1.1, gap=0.05, vel=(25, 70)); creak_run(hull, rng, 2.8, 3.2, gap=0.05, vel=(25, 70))
    sail = noise("sail", 700, "lowpass2x", 0.6,
                 vol_env(attack=0.1, decay=0.3, sustain=0.6, release=0.3, lfo_amount=0.6, lfo_hz=11, lfo_shape="random"))
    sail.at(1.5, 0.5, vel=60)
    slap = kick("wave", 90, 40, 200, dist=6, noise_amt=0.4, click=0.0, env_slope=0.5)
    slap.at(0.95, 0.2, vel=80); slap.at(2.95, 0.2, vel=70)
    lp.bed(water.gain(4)); lp.layer(hull.gain(-6)); lp.layer(sail.gain(2)); lp.layer(slap.gain(-14))
    out.append((lp.project, [lp.cue(peak_db=-8.0, cycles=2, period=2.0, note="sloop under sail")]))
    # the final surge: a war horn sounded twice and a bell tolling under it
    lp = LoopProject("fantasy_horn_loop", WORLD, "Alarm", seconds=4.0,
                     notes="Alarm: a war horn, two calls, and a tolling bell.")
    horn = tone("horn", [Osc("saw", 100), Osc("square", 45, fine_l=-7, fine_r=7), Osc("saw", 30, coarse=-12)],
                vol_env(attack=0.18, decay=0.3, sustain=0.85, release=0.35, lfo_amount=0.04, lfo_hz=5.5, lfo_shape="sine"),
                filt="lowpass", cutoff=700, res=0.9, cut_env=Env(amount=0.25, attack=0.2, decay=0.6, sustain=0.5),
                effects=[grit(1.8)])
    horn.at(0.0, 1.5, 45, 110, bend=[(0.0, -1.5), (0.2, 0.0), (1.5, -0.3)])
    horn.at(2.0, 1.5, 45, 100, bend=[(0.0, -1.5), (0.2, 0.0), (0.9, 0.0), (1.0, 5.0), (1.5, 4.8)])
    bell = mallet("bell", "tubular", vol_env(0.0, 2.0, 0.0, 1.0), hardness=70, position=40)
    bell.at(0.0, 1.2, 50, 100); bell.at(2.0, 1.2, 50, 90)
    lp.layer(horn.gain(-12)); lp.layer(bell.gain(-6))
    out.append((lp.project, [lp.cue(peak_db=-10.0, cycles=2, period=2.0, note="war horn and bell")]))
    return out


def build() -> list:
    return (bow_sounds() + flintlock_sounds() + spell_sounds() + feedback_sounds() + dragon_sounds() + world_sounds()
            + world_loops())
