# Game audio (made in LMMS)

Every sound in the game is made in [LMMS](https://lmms.io) 1.2 from its own synthesisers and effects:
oscillators, noise, Kicker, Mallets, filters, reverbs. There are no samples or recordings and no voices.
Python describes each sound and piece of music, writes it as an LMMS project, and LMMS renders it
headless. A Python step then cuts, levels, packs and checks the sounds. The contract (cue names,
levels, lengths) is [docs/AUDIO.md](../docs/AUDIO.md).

```bash
sudo apt install lmms ffmpeg                                  # LMMS 1.2.x; ffmpeg with libvorbis
pip install numpy scipy soundfile pyloudnorm matplotlib pillow
python3 audio/build_lmms.py                                   # about 5 minutes from scratch
```

`audio/build_audio.py` still works; it now runs `build_lmms.py`.

| Option | Effect |
| --- | --- |
| `--projects` | Only write the LMMS projects; render nothing. |
| `--only SFX_World Music` | Build only these output files. Use it to iterate quickly; regions.json is not written. |
| `--workers 4` | Number of LMMS renders to run at once. |

The build renders each project in a fresh LMMS process (`lmms --allowroot render … -f wav -a`, with
`QT_QPA_PLATFORM=offscreen`). Renders are cached in `audio/.cache/` by the project's contents, so a
rebuild only renders the projects that changed. A clean rebuild produces **byte-identical** files.
LMMS normally mixes on several threads, and its noise generators share one random number generator,
so the noise would differ from render to render. While rendering, a tiny preloaded library
(`lmms/onethread.c`, compiled with `cc` on first use) makes LMMS see a single CPU, so it mixes on one
thread and every render is the same.

## What is where

| Path | What |
| --- | --- |
| `lmms/mmp.py` | Writes LMMS project XML: instruments, envelopes and filters, effects (native and LADSPA), notes with pitch bends, automation, the FX mixer. |
| `lmms/sheet.py` | Sound-effect layout: a *sheet* is one project holding a family of sounds one after another, each a stack of layers with its own mixer channel; a *loop project* holds one loop. |
| `lmms/synths.py` | Building blocks: noise bursts, Kicker thumps, metallic pings (inharmonic phase modulation), scrapes, whooshes, grains, and the creature voice. |
| `lmms/weapons.py` | `SFX_Weapons`: gunshots, gun handling, melee, impacts, whizzes, explosions, fire. |
| `lmms/world.py` | `SFX_World`: footsteps, the body, the infected and bosses, beacon, supply, radio, UI, evac and weather. |
| `lmms/ambience.py` | `Ambience`: the five ambience loops. |
| `lmms/music.py` | `Music` and `Music_Combat`: patches, a small composition kit and the 13 pieces. |
| `lmms/projects/*.mmp` | The generated projects (53). Open any of them in LMMS to listen and look. |
| `build_lmms.py` | Render, cut, normalise, loop, pack, encode, check, regions, previews. |
| `quality_report.json` | The checks of the last build. |

The projects are written from the Python each time the build runs. To change a sound for good, change
its description in `lmms/*.py`. You can tweak a project in LMMS to try something, then copy the values
back. In LMMS, a sheet shows its sounds left to right in the song editor and has one mixer channel per
sound, named after the cue. Loop projects hold exactly one pass of the loop.

## Output (`assets/audio/`)

| File | Holds | Level |
| --- | --- | --- |
| `Music.ogg` | `Lobby` (70 BPM, 20 bars), `Calm` (72 BPM, 14 bars), `Supply` (90 BPM, 16 bars), `Stalker` (56 BPM, 6 bars), the stingers `ActStart`, `ActClear`, `Victory`, `Defeat`. 220 s. | -16 LUFS each |
| `Music_Combat.ogg` | `Combat1` (100 BPM), `Combat2` (110), `Combat3` (120), `Boss` (128), `Evac` (140), 32 bars each. 331 s. | -16 LUFS each |
| `Ambience.ogg` | `Amb_Harbor`, `Amb_Mountain`, `Amb_Jungle`, `Amb_Camp`, `Amb_Dark`, 46-60 s each. 268 s. | -22 LUFS each |
| `SFX_Weapons.ogg` | 75 cues, mono. 82 s. | peaks -1.5 (gunshots, explosions) to -16 dBFS (casings) |
| `SFX_World.ogg` | 124 cues, mono. 223 s. | peaks -1.5 (boss roars) to -20 dBFS (lamp hum, UI hover) |

The music is split over two files because all of it together runs about 9 minutes, and an upload
may be at most 6.5 minutes. `regions.json` lists every cue as `[start, end]` in seconds per file, and
which cues loop. `tools/gen_audio_regions.py` turns it into `src/shared/Generated/AudioRegions.luau`
(the build runs it). In Roblox:

```lua
sound.PlaybackRegionsEnabled = true
sound.PlaybackRegion = NumberRange.new(start, finish)
-- loops only:
sound.LoopRegion = NumberRange.new(start, finish)
sound.Looped = true
```

The region times are exact to the sample. Don't round them: a loop a few samples too long or short
will click.

## How loops are made

A loop project is rendered two passes in a row and the second pass is kept. Its start then carries the
reverb and release tails of the pass before it, exactly what is heard when the game loops it. The
last 0.12 s (0.6 s for ambience) of the loop is then cross-faded into the audio just before the
second pass. The cross-fade gains keep the power constant for the measured correlation of the two
signals. After that the loop's last sample leads into its first sample the way the render does.

Three more details keep the joins clean:

* **Held beds.** Beds, hums and drones are single notes held across all the rendered passes, so no
  oscillator restarts at the loop point.
* **Locked hums.** Hums are tuned so their period divides the loop. For example, the beacon hum is
  50 Hz, 120 cycles in 2.4 s.
* **Matched loop ends.** Loops that are not music may move their end by up to 12 ms (2 ms for
  rhythmic ones such as the heartbeat or the rotor) to where the waveform best matches what precedes
  the start. Music loops keep their exact bar length.

In the file, each loop has 0.3 s of its own end before it and 0.3 s of its own start after it. The
codec smears hard edges, and with this padding the smearing lands outside the loop region.

## Levels

* **Music** is normalised to -16 LUFS per cue. The mix runs through an EQ and a gentle compressor
  on the LMMS master. A look-ahead limiter (12 ms, no overshoot) then holds peaks at -1.5 dBFS
  before encoding. On the combat loops it takes 2-5 dB off the loudest drum hits.
* **Ambience** is normalised to -22 LUFS per loop.
* **Sound effects** are normalised by peak. Each cue has its own target, which sets the relative
  levels: gunshots, explosions and boss roars at -1.5 dBFS; hits and voices -3 to -8; gun handling
  -10 to -13; footsteps -14 to -16; UI -14 to -20.
* **Codec overshoot.** If the Vorbis encoder pushes a cue over -1 dBFS, the build turns that cue
  down and encodes again.

## Checks

The build decodes its own OGG files and writes `quality_report.json`. For every file it records the
size, length, peak, clipped samples and DC offset. For every cue it records:

* the length, the peak and the DC offset;
* the integrated loudness, and the loudest 400 ms (momentary loudness);
* for one-shots, the attack time (from -30 dB to the peak) and the spread of energy over six bands;
* for music, the BPM and the number of bars the region holds, which must come out a whole number;
* for loops, the join check, measured on the decoded file. It looks at the energy above 6 kHz in the
  4 ms across the join, where a click would show up. It compares that with the same point one bar
  or beat later (music and rhythmic loops), or with the neighbouring windows. A join is clean if it
  is within 3x of that reference or below -55 dBFS. The report also gives the sample step at the
  join next to the 99th-percentile step inside the loop.

The build also compares the cue names, variant counts and loop flags with the tables in
`docs/AUDIO.md`, and prints anything missing.

It renders previews to `assets/previews/`:

* `audio_<file>.png`: the whole file as a waveform and spectrogram, with the regions marked.
* `audio_<file>_cues.png`: one cell per sound effect. For music and ambience it is one wide row per
  cue: a log-frequency spectrogram, the short-term loudness, and a line every four bars.

## LMMS details worth knowing

These were found while building the pipeline, and `mmp.py` handles them:

* **Note values.** A note's `vol` and `pan` are read as integers: `vol="69.5"` reads as 0, which is
  silent.
* **Pattern length.** Melody patterns are sized from their last note, not from their `len`. A
  silent end marker note keeps the song running until the last tail has rung out. LMMS also renders
  one bar after the song's end.
* **Envelopes.** Envelope and LFO times are knob values: seconds = 5 × knob². Envelopes are linear
  segments, so percussive sounds use a fast decay to a low sustain, then a slow release
  (`synths.perc`).
* **Filter cutoff.** The envelope adds 6000 Hz × level² to the filter cutoff. The vowel formant
  filter moves through a → e → i → o → u as the cutoff goes from 0 to 14000.
* **Pitch bends.** A note's pitch bend is stored as `note > automationpattern > detuning`, in
  semitones.
* **Automation.** An automated parameter is written as a child element with an `id`; the
  automation pattern points at that id.
* **Stereo noise.** LMMS noise is independent in the left and right channels, so beds come out wide.
  Sound effects are mixed down to mono.
* **Timing.** The sound-effect sheets run at 525 BPM, so one tick is exactly 105 samples.
