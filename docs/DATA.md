# Data modules and where they come from

The modules in `roblox/src/ABG/Data` and `roblox/src/ABG/Models` are generated from the original game. Except for `Store`, nobody edits them by hand: change the generator instead.

## In the repository

Tables of plain values and positions.

| Module | Made by | What it holds |
|---|---|---|
| `Karts`, `Surfaces`, `Tweakables` | `gen_drive_data.js` | mass, power, grip and drag of every kart; surfaces; general driving values |
| `Bodywork` | `gen_bodywork.js` | strength of body parts |
| `Bosses` | `gen_bosses.js` | set-ups of the 33 champions |
| `Challenges` | `gen_challenges.js` | conditions and order of the challenges, without their sentences |
| `Progression` | `gen_progress.js` | prices, upgrades, worlds, order of the events |
| `Scoring` | `gen_scoring.js` | points and winnings |
| `Sounds` | `gen_sounds.js` | volume, group, pitch and variants of every sound, with 0 instead of upload numbers |
| `Look`, `Lights` | `gen_look.js` | fog, glow and edges per track; lamps and sun flares |
| `Shadows` | `gen_shadows.js` | size of the karts' shadows |
| `Moving` | `abgtool-extras: export ... moving` | places and phases of crowds, ropes and signs |
| `Clouds`, `Shaking`, `MenuPoints`, `PhotoPoints`, `JengaTowers` | `gen_tables.js` | clouds; water and cloth; cameras of the menus; places for photos; the towers of Jenga |
| `Store` | by hand | what is in each thing of the shop; everything is free |
| `Glyphs`, `Sprites` | `sheets.js` | where each letter and picture lies on its sheet (the sheets themselves are not included) |

## Made from your own copy

They hold what was written or designed for the original, or shapes and movements. `.gitignore` keeps them out.

| Module | Made by | What it holds |
|---|---|---|
| `Text`, `Credits`, `Stories` | `gen_text.js`, `gen_credits.js`, `gen_stories.js` | English texts, credits, slideshows |
| `Events/*` (522 files) | `gen_events.js` | what lies on the track in every event, stars, opponents |
| `Layouts` | `gen_layouts.js` | where everything is on every screen |
| `Fx1` to `Fx3`, `TrackFx` | `gen_fx.js` | effects and where they stand |
| `Scenery1`, `Scenery2` | `abgtool-extras: scenery` | paths of trains, wheels and cable cars |
| `JengaCannon`, `JengaPigs` | `abgtool-extras: chars`, `rigid` | movements in the Jenga mode |
| `Models/*_model` | `abgtool-extras: export_kart` | middle of every mesh, seats, hubs, collision hulls |

## Filled in by you

Templates are in `roblox/templates`; [SETUP.md](SETUP.md) explains them.

| Module | What it holds |
|---|---|
| `Images`, `FxTextures`, `LookTextures` | numbers of your uploaded pictures |
| `Places` | your two places, for multiplayer |

## Units

Places are in the original's units and axes (x right, y up, z forward) unless a module says studs. One unit is 3 studs (`KartView.Scale`); in Roblox z points the other way.
