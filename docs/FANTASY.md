# Zombie Siege: the fantasy turn (design brief)

The game moves from grounded zombie survival to **dark fantasy that is not horror and not childish**: think
a weathered heroic fantasy (Monster Hunter, Dragon's Dogma, Darkest Dungeon's art without its cruelty).
Warm firelight against cold dusk, worn steel and leather, runes that glow; danger and grit, no gore, no
jump-scare horror, no cartoon proportions or candy colours. Everything else about a run stays: the squad
kindles six lights across a campaign map, holds them against waves from the dark, drafts power cards,
fights a boss, escapes. This brief fixes the names and the vision so the work split across people stays
consistent. Internal ids in code stay where noted, so saved data, tests and maps keep working.

## Words players see

| Was | Now | Notes |
| --- | --- | --- |
| Beacon | **Wardfire** | A rune-cut standing stone with a brazier; kindled, it casts the circle of light. "KINDLE THE WARDFIRE". Code keeps "beacon". |
| Scrip | **Embers** | Gathered from slain Hollow; pooled to kindle wardfires and pay for the escape. Code keeps "scrip". |
| Infected | **the Hollow** | Living things emptied by the Blight. Code keeps "infected". |
| Upgrades / perks / draft | **Power cards** | Drafted between rounds as now; hero-specific cards plus a signature card. |
| Classes | **Heroes** | Each hero has a fixed weapon set and fixed skills (Q and F); power cards add to them. |
| Supply cache | **Wayfarer's cache** | A chest under a lantern. |
| Radio | **Speaking stone** | The contact talks through a rune stone; lines stay short. |
| Evac | **Escape** | A ship (Low Tide), an airship (Cold Iron, Green Silence). |
| The Dark | the Dark | Unchanged. "THE DARK IS RISING". |
| Meds | Bandage, Tonic, Splint, Healing draught | Same mechanics. |
| Throwables | Fire flask, Blast powder, Flash powder, Oil flask | Frag, pipe bomb, flashbang, molotov mechanics. |

## Heroes (fixed kits; new internal ids, old saves migrate)

| Hero (id) | Was | Weapons | Q | F | Innate |
| --- | --- | --- | --- | --- | --- |
| **Breaker** | Vanguard | **Buster sword**: a huge two-handed blade; wide cleaving light combo, overhead heavy that staggers | **Earthsplitter**: slam, a shockwave line ahead | **Unbreakable**: 6 s of half damage, no knockdown, nearby Hollow turn on you | Brawn: +40 health, heavies cleave through |
| **Ranger** | Scout | **Longbow**: hold to draw (full draw ~0.6 s, damage and speed scale with draw), arrows drop and pierce one; hunting knife | **Volley**: arrows rain on a marked area for 3 s | **Snare**: a trap that roots and wounds | Keen eye: headshots +30 %, steadier draw |
| **Knight** | Breacher | **Arming sword and kite shield**: sword combo; hold block to raise the shield (blocks most frontal harm, parry window); heavy is a shield bash | **Shield charge**: a short rush that knocks Hollow back | **Rally banner**: a planted banner; allies near it resist harm and regain stamina | Bulwark: blocking costs less, claws hurt less |
| **Arcanist** | Gunner | **Rune staff**: rapid arcane bolts from a mana pool that refills (no ammo); heavy is a charged bolt | **Fireball**: an exploding bolt that sets the ground burning | **Frost nova**: a ring of frost round you that slows and chills | Arcane well: faster mana and spell recovery |
| **Cleric** | Medic | **Hand crossbow** (single bolts, slow reload) and **mace** | **Mending light**: a thrown glow that heals an area | **Sanctuary**: a ward that heals and speeds revives | Devotion: revives twice as fast, revived allies get +25 health |
| **Gunslinger** | Rifleman | **Twin flintlocks**: fast pistol shots, reload by the pair | **Powder bomb**: a thrown explosive | **Quickdraw**: a burst of rapid fire and fast reloads | Steady hands: faster reloads, less recoil |

Every hero can fight while downed (a sidearm or the flintlock/crossbow). The level-3 alternative weapon and
the act-III signature weapon stay as ideas (for example the Breaker's signature *Cleaver of the Fallen*).

## The Hollow (display names; internal ids unchanged)

| Internal id | Name | Look |
| --- | --- | --- |
| Shambler | **Husk** | A hollowed villager or soldier; torn cloth, dull eyes. |
| Runner | **Ghoul** | Lean, crouched, fast. |
| Bloater | **Rotbelly** | Swollen with bile that bursts into acid. |
| Howler | **Banshee** | Gaunt, long jaw; its shriek calls others. |
| Spitter | **Wretch** | Spits bile from range. |
| Binder | **Wight** | Half-spectral, wrapped in chains that tether. (Not "Wraith": that name belongs to another game; tests/check_story.luau bans it.) |
| Ripper | **Ravager** | Bone claws, spined back, lunges. |
| Brute | **Troll** | Huge, stone-skinned, slams. |
| Leech | **Soulleech** | Glowing tendrils that link and shield others. |
| Stalker | **the Pale Knight** | An unkillable armoured rider-shape that hunts the slow. |

Bosses: **the Drowned Queen** (Low Tide, was the Matriarch), **the Frost Giant** (Cold Iron, was the Warden),
and **the dragon Cindermaw** (Green Silence, replaces the Bloom). The dragon flies: it circles the last
wardfire, breathes fire in a sweeping cone, rains fireballs, lands with a shockwave, tail-swipes on the
ground, and takes off again; its shroud phases become "it climbs out of reach" phases while its brood
(pustule-like egg sacs) are destroyed.

## Campaigns (internal ids unchanged)

- **Low Tide** (Harrowmouth): a harbour town drowning under the Blight's tide. Kindle six wardfires from the
  Customs House to the ferry slip, kill the Drowned Queen, escape on the *Patience*.
- **Cold Iron** (Stellhorn Pass): a frozen pass of iron mines and a mountain chapel. Up to the ridge, kill the
  Frost Giant, escape by airship.
- **Green Silence** (Tamarind Ridge): a jungle mine that broke into a dragon's sleeping place. Up the river to
  the mine mouth, kill Cindermaw, escape by airship.

## Look

Dusk and night in warm firelight and cold moonlight: golden key light at dusk, blue-violet moonlight later,
wardfires and lanterns warm orange, runes and spells cool cyan or gold. Readable silhouettes, saturated
just enough to feel fantastical, never neon-candy. No blood.
