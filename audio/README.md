# Game audio

Every sound in Zombie Siege is synthesised by `build_audio.py`: noise, oscillators, filters and
reverb, with no recorded samples. The audio is therefore free of licence issues, and a rebuild produces
byte-identical files.

```bash
pip install numpy scipy soundfile pyloudnorm matplotlib   # plus ffmpeg with libvorbis
python3 audio/build_audio.py                              # about 40 seconds
```

## Output (`assets/audio/`)

Roblox limits audio uploads, so all the sounds are packed into three files.

| File | What | Play it with |
| --- | --- | --- |
| `Ambience_Night.ogg` | A 60 s loop of jungle night wind, rustling leaves, faint insects, a far low drone and distant creaks. Mixed at -22 LUFS. | `Loop` region, looped |
| `Music.ogg` | Three loops at -16 LUFS: `Prep` (80 BPM, sparse and tense), `Wave` (110 BPM, driving), `Boss` (140 BPM, heavy, with alarm stabs). | one region, looped |
| `SFX.ogg` | 41 one-shots plus the `ChopperLoop` rotor (see `regions.json`). | one region each |

`regions.json` lists every sound as `[start, end]` in seconds, and which ones loop. In Roblox:

```lua
sound.PlaybackRegionsEnabled = true
sound.PlaybackRegion = NumberRange.new(start, finish)
-- loops only:
sound.LoopRegion = NumberRange.new(start, finish)
sound.Looped = true
```

Each loop has 0.3 s of its own end before it in the file and 0.3 s of its own start after it. The
codec smears hard edges, and with this padding the smearing lands outside the loop region. The region
times are exact to the sample. Don't round them, because a loop that is a few samples too long or
short will click.

SFX names: `RifleShot1-3`, `RifleReload`, `EmptyClick`, `SwordSwing1-2`, `AxeSwing`, `MeleeHit1-2`,
`BulletImpact`, `HitMarker`, `ShieldHit`, `ShieldBreak`, `Explosion1-2`, `Thunder1-2`, `Siren`,
`BossRoar`, `ZombieGroan1-6`, `ZombieAttack1-2`, `TurretShot`, `Dodge`, `Footstep1-2`, `UIClick`,
`CardReveal`, `ChopperLoop`, `CoreAlarm`.

## Checks

The build decodes its own OGG files and writes `audio/quality_report.json`:

- the peak level of every file and region (target ≤ -1.5 dBFS before encoding), and the number of
  clipped samples;
- the DC offset;
- integrated loudness per region;
- the loop joins. For each loop it measures the energy above 6 kHz in the 4 ms across the join, where
  a click would show up, and compares it with the same point one bar (music) or one blade pass
  (chopper) away, or with the neighbouring windows (ambience). A join counts as clean if it is within
  3× of that reference, or below -55 dBFS.

It also renders waveform and spectrogram previews to `assets/previews/audio_*.png`.
