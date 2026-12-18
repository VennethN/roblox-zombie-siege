# Audio contract for the grounded rebuild (LMMS → game)

Every sound is made in LMMS: Python writes LMMS project files (`.mmp`), `lmms render` renders them
headless, and a Python step trims, normalises, packs and checks them. Use LMMS's own synths and effects
(TripleOscillator, Kicker, LB302, Monstro, Organic, BitInvader, Watsyn, Mallets, Vibed, SFXR,
ZynAddSubFX, the built-in effects and the bundled LADSPA plugins). Don't use LMMS's bundled sample
files (their licences vary) or any recorded or downloaded audio; noise, oscillators and plugins only.
No voices or words: the radio narrator is shown as subtitles, with radio sounds under them.

Mood: grim, tense, grounded. Think distant artillery, rain on corrugated metal, failing power, a radio
in the dark. Music is dark ambient and industrial-orchestral hybrid (low strings and brass made from
synths, taiko-like low drums, metallic hits, detuned pads); it should not sound chiptune or retro.
Weapons should sound punchy and heavy: a sharp crack, a low-mid body and a short room or outdoor tail.

## Files

Roblox limits audio uploads, so sounds are packed into a few sprite files in `assets/audio/` (OGG
Vorbis, 44.1 kHz, stereo for music and ambience, at most 6.5 minutes and 19 MB each), with a
`assets/audio/regions.json` listing every cue as `[start, end]` seconds per file plus which ones loop,
and `src/shared/Generated/AudioRegions.luau` generated from it (keep the format of the existing file:
`File → { Region → { start, finish, loop } }`).

| File | Holds | Level |
| --- | --- | --- |
| `Music.ogg` | the calm music loops and stingers | -16 LUFS per loop |
| `Music_Combat.ogg` | the combat, boss and evac loops (too long to share `Music.ogg`) | -16 LUFS per loop |
| `Ambience.ogg` | the ambience loops | -22 LUFS per loop |
| `SFX_Weapons.ogg` | gunshots, gun mechanics, melee, impacts, explosions | peaks ≤ -1 dBFS |
| `SFX_World.ogg` | body, infected, run, story and UI sounds | peaks ≤ -1 dBFS |

Loops: give each loop 0.3 s of its own end before it and 0.3 s of its own start after it in the file
(as the existing pipeline does), loop region exact to the sample, and check the join (no click) the way
`audio/build_audio.py` does. In the sound-effect files, variants are numbered `Name1`, `Name2`, ... and
`src/shared/Sounds.luau` picks one at random. In the music and ambience files every region is its own cue,
so `Combat1`, `Combat2` and `Combat3` are three tracks, not variants.

## Music (`Music.ogg`)

| Cue | Length | Loop | Notes |
| --- | --- | --- | --- |
| `Lobby` | 60-90 s | yes | 70 BPM. Sparse and melancholic: soft mallet or piano-like notes, cold pads, distant metal. |
| `Calm` | 40-60 s | yes | Between acts, travelling to the next beacon: low drone, slow ticking pulse, unease. |
| `Combat1` | 32 bars | yes | 100 BPM. Acts I-II waves: low drums, bass ostinato, restrained. |
| `Combat2` | 32 bars | yes | 110 BPM. Acts III-IV: denser drums, distorted bass, staccato low strings. |
| `Combat3` | 32 bars | yes | 120 BPM. Act V: relentless, brass-like stabs. |
| `Boss` | 32 bars | yes | 128 BPM. Heavy, choir-like pads, big hits. |
| `Evac` | 32 bars | yes | 140 BPM. Urgent, rising, a hint of hope. |
| `Supply` | 30-45 s | yes | Supply round: tense but calmer, muted pulse. |
| `Stalker` | 20-30 s | yes | Dissonant low cluster and a slow heartbeat pulse. |
| `ActStart` | about 6 s | no | Impact plus riser into a hit. |
| `ActClear` | about 4 s | no | Release: a low swell resolving. |
| `Victory` | about 10 s | no | Weary triumph. |
| `Defeat` | about 8 s | no | Falling, dark. |

## Ambience (`Ambience.ogg`, all loops of 45-60 s)

| Cue | Notes |
| --- | --- |
| `Amb_Harbor` | Rain on metal and water, waves lapping, rope creaks, a distant foghorn-like low tone. |
| `Amb_Mountain` | Cold wind in gusts, snow hiss, wind whistling in cables, distant metal knocks. |
| `Amb_Jungle` | Night insects, frog-like croaks and chirps (synthesised), dripping, leaves. |
| `Amb_Camp` | Lobby: generator hum, fire crackle, wind, faint radio hiss. |
| `Amb_Dark` | Overlay outside the light: low rumble, breathy filtered noise, faint distant knocks. |

## Weapon sounds (`SFX_Weapons.ogg`)

| Cue | Variants | Notes |
| --- | --- | --- |
| `Shot_Pistol` | 3 | Sharp 9 mm crack. |
| `Shot_SMG` | 3 | Lighter, fast. |
| `Shot_Rifle` | 3 | 7.62: heavy, chesty. |
| `Shot_Carbine` | 3 | 5.56: snappier, higher crack. |
| `Shot_Shotgun` | 2 | Big boom, long tail. |
| `Shot_Bolt` | 2 | Huge crack, long echo. |
| `Shot_DMR` | 2 | Heavy and sharp. |
| `Shot_LMG` | 3 | Heavy, short, made to repeat fast. |
| `Shot_Distant` | 3 | Far-off gunfire for shots more than 200 studs away: low thump and echo, no crack. |
| `Mag_Out`, `Mag_In`, `Bolt_Back`, `Bolt_Forward`, `Slide_Rack`, `Bolt_Cycle`, `Pump_Back`, `Pump_Forward`, `Cover_Open`, `Cover_Close`, `Belt_Feed` | 1 each | Gun mechanics, clicky and metallic. |
| `Shell_Insert` | 2 | Shotgun shell pushed into the tube. |
| `Dry_Fire`, `Fire_Select`, `ADS_In`, `Equip_Gun`, `Equip_Pistol`, `Equip_Melee` | 1 each | Small and quiet. |
| `Casing` | 3 | Brass on hard ground. |
| `Swing_Light` | 2 | Whoosh. |
| `Swing_Heavy` | 1 | Big whoosh. |
| `Melee_Hit` | 3 | Dull meaty thud (no gore). |
| `Melee_Hit_Hard` | 1 | Blade on metal/wood. |
| `Parry` | 1 | Sharp clang with a whoosh. |
| `Impact_Concrete`, `Impact_Metal`, `Impact_Dirt` | 2 each | Bullet impacts. |
| `Impact_Wood` | 1 | |
| `Impact_Flesh` | 2 | Dull thump. |
| `Whiz` | 3 | A bullet passing close. |
| `Ricochet` | 2 | |
| `Explosion` | 2 | Frag grenade and pipe bomb. |
| `Flashbang` | 1 | Bang. |
| `Tinnitus` | 1 | 3 s ringing that fades. |
| `Molotov` | 1 | Glass break and whoomp. |
| `Fire_Loop` | loop | Burning. |
| `Mine_Click` | 1 | Tripwire triggered. |
| `Bow_Draw` | 1 | Limbs creaking as the string comes back, 0.6 s. |
| `Bow_Release` | 2 | String thrum, limb knock, the arrow leaving. |
| `Crossbow_Shot` | 2 | Trigger latch, a hard string snap, the bolt leaving. |
| `Crossbow_Reload` | 1 | The crank's ratchet, the string catching, a bolt laid in. |
| `Flintlock_Shot` | 2 | Flint strike and pan flash, then a round black-powder boom with smoke and echo. |
| `Flintlock_Reload` | 1 | Powder poured, the ramrod, the hammer cocked. |
| `Shield_Block` | 2 | Oak boards take the blow; the iron rim rings. |
| `Staff_Bolt` | 3 | An arcane bolt: a struck crystal, a rising shimmer, sparks, rushing air. |
| `Spell_Impact` | 2 | A bolt bursting: sparks and falling chimes. |
| `Fireball` | 1 | A fireball catching and roaring away. |
| `Frost_Nova` | 1 | A ring of frost: crystalline shatter, a deep whump, cold hiss. |
| `Spell_Heal` | 1 | Healing light: a soft bell chord over a warm swell. |
| `Hit_Tick` | 2 | Your hit landed: a crisp tick. |
| `Hit_Head`, `Hit_Kill` | 1 each | A headshot: a bright ding; a kill: a thunk and crunch. |
| `Essence_Burst` | 1 | A Hollow coming apart: a soft dark puff with embers. |

## World sounds (`SFX_World.ogg`)

| Cue | Variants | Notes |
| --- | --- | --- |
| `Step_Concrete`, `Step_Dirt`, `Step_Metal`, `Step_Wood`, `Step_Snow`, `Step_Water` | 4 each | Boot footsteps, quiet. |
| `Jump`, `Land_Soft`, `Land_Hard`, `Slide`, `Crouch` | 1 each | |
| `Heartbeat` | loop | Low health. |
| `Hurt` | 3 | A hit on you: body thump plus a sharp exhale of noise (no voice). |
| `Bandage`, `Syringe`, `Splint`, `Medkit` | 1 each | Rip and wrap; click and hiss; velcro and snap; zip and rummage. |
| `Downed` | 1 | Heavy thud and muffled ringing. |
| `Revive_Loop` | loop | Fabric and gear rustle. |
| `Revived` | 1 | Airy swell. |
| `GasMask_Loop` | loop | Filtered breathing through a mask. |
| `Gas_Loop` | loop | Gas hiss. |
| `Shambler_Groan` | 6 | |
| `Shambler_Attack` | 3 | |
| `Runner_Shriek` | 3 | |
| `Howler_Scream` | 2 | Long, piercing, 1.5-2 s. |
| `Bloater_Gurgle` | 2 | |
| `Bloater_Burst` | 1 | Wet pop and splash (no gore). |
| `Acid_Loop` | loop | Sizzle. |
| `Spitter_Spit` | 2 | |
| `Binder_Tether`, `Binder_Snap` | 1 each | Sinew stretching; it snapping. |
| `Ripper_Screech`, `Ripper_Lunge` | 1 each | |
| `Brute_Roar` | 2 | |
| `Brute_Windup` | 1 | Rising hum, 3.5 s. |
| `Brute_Slam` | 1 | Ground slam. |
| `Leech_Loop` | loop | Wet hum. |
| `Stalker_Loop` | loop | Low drone with breath. |
| `Stalker_Sting` | 1 | Scare chord. |
| `Infected_Death` | 4 | |
| `Infected_Hit` | 3 | |
| `Matriarch_Roar`, `Warden_Roar`, `Bloom_Roar` | 1 each | One per boss: wet and huge; icy and grinding; creaking wood and rustle. |
| `Boss_Spew` | 1 | 1.5 s cone. |
| `Boss_Stomp` | 1 | |
| `Geyser` | 1 | Burst from the ground. |
| `Trap_Arm`, `Trap_Burst` | 1 each | |
| `Homing` | 1 | Whooshing projectile. |
| `Shroud_Up`, `Shroud_Break` | 1 each | Boss turns invulnerable; it breaks. |
| `Beacon_Charge` | loop | The wardfire being kindled: crackling flame over a slow-beating rune drone. |
| `Beacon_On` | 1 | The wardfire takes: a whoomph of flame, a rune chord and the stone's deep note. |
| `Beacon_Off` | 1 | The wardfire gutters out with a hiss; the stone's note falls away. |
| `Dark_Warning` | 1 | Low pulsing warning tone, 2-3 s. |
| `Light_Hum` | loop | A lantern's flame, quiet. |
| `Supply_Arrive`, `Supply_Buy`, `Supply_Deny` | 1 each | The wayfarer's cache set down (chest, chain, lantern chime); bought; refused (two dull knocks). |
| `Radio_Open`, `Radio_Close`, `Radio_Beep` | 1 each | The speaking stone: a singing-bowl tone wakes; a low note and a knock; a glass chime. |
| `Radio_Static` | loop | The speaking stone held open: a hush, a slow-beating resonance, faint whispers. |
| `Note_Pickup` | 1 | Paper rustle. |
| `Codex_Unlock` | 1 | Soft chime. |
| `Perk_Reveal` | 1 | Card flip. |
| `Perk_Pick`, `Perk_Burn` | 1 each | |
| `Scrip` | 1 | Soft tick. |
| `UI_Click`, `UI_Hover`, `UI_Error`, `Countdown` | 1 each | |
| `Act_Banner` | 1 | Deep boom. |
| `Evac_Rotor` | loop | The escape airship: propeller beats, an engine chuff, rigging creaks, wind. |
| `Evac_Engine` | loop | The sloop *Patience* under sail: water, hull creaks, the sail working, waves. |
| `Evac_Horn` | 1 | |
| `Alarm` | loop | The final surge: a war horn sounded twice over a tolling bell. |
| `Thunder` | 2 | |
| `Wind_Gust` | 2 | |
| `Tremor` | 1 | Earth rumble. |
| `Power_Fail` | 1 | Every flame gutters at once: a great falling whoosh, sparks dying. |
| `Dragon_Roar` | 1 | Cindermaw: a huge rasping roar from deep in the chest. |
| `Dragon_Wing` | 2 | A wing beat: leather and a push of air. |

## Notes from building them

Added by the audio build (`audio/build_lmms.py`; see `audio/README.md`). All 217 cues of the tables
above exist with these names, variant counts and loop flags. The build checks them against this file.

- **Five files, not four.** The music asked for here runs about 9 minutes: the five 32-bar loops alone
  are 5.4 minutes. That is more than one 6.5-minute upload. So the music is in two files:
  - `Music_Combat.ogg`: `Combat1`, `Combat2`, `Combat3`, `Boss`, `Evac`. 331 s, 6.9 MB.
  - `Music.ogg`: `Lobby`, `Calm`, `Supply`, `Stalker`, `ActStart`, `ActClear`, `Victory`, `Defeat`.
    220 s, 2.8 MB.

  `src/shared/Sounds.luau` reads every file listed in `AudioRegions`, so the split needed no code
  change; `AssetIds.Audio` holds one id per file once `tools/upload_assets.py` has uploaded them.
  The other files are `Ambience.ogg` (268 s, 3.9 MB), `SFX_Weapons.ogg` (82 s, 0.6 MB, mono) and
  `SFX_World.ogg` (223 s, 1.9 MB, mono).
- **Lengths chosen.**
  - Music loops: `Lobby` 20 bars (68.6 s), `Calm` 14 bars at 72 BPM (46.7 s), `Supply` 16 bars at
    90 BPM (42.7 s), `Stalker` 6 bars at 56 BPM (25.7 s). Each combat loop is exactly 32 bars at its
    tempo.
  - Stingers: `ActStart` 6.5 s, `ActClear` 4.5 s, `Victory` 10.5 s, `Defeat` 8.5 s.
  - Ambience loops: 46-60 s.
- **Levels.**
  - Music: every cue at -16.0 LUFS (`Boss` -16.1, `Evac` -16.6), peaks at or below -1.2 dBFS after
    encoding. A limiter takes 2-5 dB off the loudest drum hits of the combat loops.
  - Ambience: -22.0 to -22.3 LUFS.
  - Sound effects: by peak, at or below -1.3 dBFS after encoding. Gunshots, explosions and boss
    roars are at -1.5 dBFS; footsteps are at -14 to -16 and UI at -14 to -20. Gunshots reach their
    peak within 2.1 ms.
  - No file clips, and the DC offset is below 0.0003 in every region.
- **Loops.** All 32 loop joins pass the join check of the old build, measured on the decoded files.
- **Old region names are gone.** `Ambience_Night.ogg` and `SFX.ogg` are deleted, and `Music.ogg` has
  new contents. Regions such as `SFX.RifleShot1`, `Music.Prep` and `Ambience_Night.Loop` no longer
  exist, and nothing in the game uses them. `tests/check_static.py` checks every cue the code plays
  against the built regions (reading names the way `Sounds.luau` does), `tests/validate.luau` checks
  `AudioRegions.luau` against `regions.json`, and `tests/smoke_audio.luau` checks on a real server that
  every uploaded file loads and is long enough for its regions.
- **Gunshots reworked after the first playtest ("sounds like plastic").** Measured on the first build: almost
  nothing above 5 kHz even in the first 30 ms, and after it the low end was one clean falling sine (the
  Kicker body), which rings like a toy. The layer stack is now: a millisecond-long saturated snap above
  6.5 kHz, a high-passed broadband crack (up to ~16 kHz), a blast that starts bright and closes down, a
  low-passed noise rumble for weight, a shorter and dirtier sine thump under it, and a longer tail; the
  action tick is 4 dB quieter. Rifle shot now: 5-16 kHz in the first 30 ms about 14 dB under the loudest
  band (was 24); after it no band rules (low, low-mid and mid within 1.5 dB); it holds 13 dB under its peak
  from 40 to 150 ms and fades over about a second. The offsets are `SNAP_DB` ... `MECH_DB` in
  `audio/lmms/weapons.py`.
