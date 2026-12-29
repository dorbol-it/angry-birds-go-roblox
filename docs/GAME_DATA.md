# What is in Angry Birds Go! 1.8.7

An overview of the original game's data, useful for anyone who works with it. Counted from the complete, unpacked files; `node tools/manifest.js` writes a longer list from your own copy.

## Tracks

A track is `environments/<theme>/tracks/<run>/track.stm`.

| Track | World | Triangles | Collision triangles | Splines | Events |
|---|---|---:|---:|---:|---:|
| `theme002/run000` | Seedway | 143,385 | 11,669 | 6 | 52 |
| `theme002/run001` | Seedway (intro) | 74,459 | 4,617 | 2 | 2 |
| `theme002/run002` | Seedway (Jenga) | 52,101 | 4,639 | 5 | 1 |
| `theme002/run003` | Seedway | 228,578 | 11,625 | 6 | 44 |
| `theme003/run000` | Rocky Road | 140,202 | 15,881 | 10 | 48 |
| `theme003/run003` | Rocky Road | 195,300 | 15,910 | 6 | 43 |
| `theme003/run006` | Rocky Road | 156,887 | 14,595 | 6 | 43 |
| `theme004/run000` | Air | 216,911 | 17,564 | 4 | 47 |
| `theme004/run003` | Air | 225,619 | 16,128 | 6 | 43 |
| `theme004/run006` | Air | 206,680 | 19,337 | 6 | 43 |
| `theme005/run000` | Stunt | 151,670 | 20,807 | 6 | 43 |
| `theme005/run003` | Stunt | 152,161 | 19,593 | 6 | 43 |
| `theme005/run006` | Stunt | 217,612 | 20,386 | 4 | 43 |
| `theme006/run001` | Sub Zero | 167,546 | 25,737 | 9 | 47 |
| `theme006/run002` | Sub Zero | 157,759 | 22,296 | 6 | 43 |
| `theme006/run003` | Sub Zero | 72,664 | 19,645 | 6 | 43 |

Two more Jenga events point at `theme002/run004` and `run005`. Those tracks are in neither 1.8.7 nor 2.9.2.

## Modes

633 event definitions (`gameplay/eventdef_*.xml`). The port uses 522 of them; the rest are tests, the daily event, online races and Telepods.

| Name in the files | In the game | Definitions |
|---|---|---:|
| `RACE` | Race | 206 |
| `TIME_ATTACK` | Time Boom | 160 |
| `SEED_RUSH` | Fruit Splat | 156 |
| `BOSS_BATTLE` | Champion Chase | 39 |
| `VERSUS` | Versus | 17 |
| `SLALOM` | Slalom | 9 |
| `JENGA` | Jenga | 3 |
| `INTRO` | first race | 1 |
| `LMR`, `QMR`, `TMR` | party mode and online races | 42 |

## Karts

88 specifications in `cars/carspec/`; 87 have a model in `cars/<theme>/cargeom/`. Most characters have a series of five (`kart_<name>_upgrade1` to `5`). Five are called `kart_target_*` and one `kart_base`; the port does not use them.

## Characters

| File | Character | Ability in the files |
|---|---|---|
| `char_001` | Red | `RedSpeedBoost` |
| `char_012` | Chuck (`Yellow`) | `SpeedBoost` |
| `char_002` | Bomb (`Black`) | `Bomb` |
| `char_003` | Stella (`Pink`) | `StellaDefence` |
| `char_004` | Terence (`Big_Red`) | `TerenceRage` |
| `char_005` | The Blues (`Blue`) | `BlueSpeedBoost` |
| `char_007` | Matilda (`White`) | `MatildaAbility` |
| `char_009` | Bubbles (`Orange`) | `BubblesInflateAbility` |
| `char_011` | Hal (`Green`) | `HalAbility` |
| `char_006` | King Pig | `KingPigAbility` |
| `char_008` | Moustache Pig | `MoustacheAbility` |
| `char_010` | Corporal Pig (`Helmet_Pig`) | `MinionDefence` |
| `char_013`, `char_014` | Senna, without and with helmet | `SpeedBoost` |
| `char_015`, `char_016` | minion pig, mechanic pig | scenery and menus |

`boss_001` to `boss_033` are the set-ups of the champions: kart, bird, when they use its power, and what only they can do.

## Where to find what

| Folder or file | What |
|---|---|
| `gameplay/misc/economy.xml` | prices, winnings, upgrades, energy, gift boxes |
| `gameplay/misc/episode_config.xml`, `karttype_*.xml` | worlds, order of the events, which karts belong to them |
| `gameplay/misc/challenges.xml` | all challenges and which event has which |
| `gameplay/misc/gameplaytweakables.xml` | general driving and race values |
| `gameplay/misc/playerscoresystem.xml` | points |
| `cars/carspec/` | mass, power, grip, drag, steering of every kart |
| `environments/*/tracks/*/track.xml` | fog, glow, depth of field, lamps, sun flares of a track |
| `environments/*/tracks/*/vfxlist.xml` | effects along a track |
| `effects/` | 355 effect definitions with textures and meshes |
| `audio/sound.xml` | every sound: volume, group, pitch, distance, variants |
| `slideshows/` | the 25 story slideshows |
| `localisation/locdb.xlc` | all texts in all languages |
| `shaders.xmat` | materials and shaders, also the fog of every scene |
| `libABK.so` | the code; most menu layouts exist only here |

## Good to know

- **Some textures are missing in the shipped game**, too: `abk_wood_shade`, `bubbles_baloon`, `block_wood01`, `greybox`, `wood_crate`, `ab_redbird_kart`, `check_point_dif`.
- **2.9.2 has the same paintings, not larger ones.** Every version stores each picture packed in several ways for different phones; averaging them removes much of the noise (`tools/gen_birdtex.js`).
- **1.8.7 has `.wav` and `.mp3`**, 2.9.2 stores its sounds as `.xopus`.
- **Challenges inherit.** An event can take the list of another event (`FromEvent`) and change it.
- **A name can stand for two functions.** Several functions share one address in `libABK.so`.
