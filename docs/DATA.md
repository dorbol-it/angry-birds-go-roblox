# Data files and where they come from

`roblox/src/ABG/Data` and `roblox/src/ABG/Models` are **not in the repository**, because they are converted from the original game.
You make them from your own copy.

| File in `Data/` | Made by | From |
|---|---|---|
| `Karts`, `Surfaces`, `Tweakables` | `tools/gen_drive_data.js` | kart files, tuning values, tables in the native library |
| `Bodywork` | `tools/gen_bodywork.js` | strength of the parts |
| `Bosses` | `tools/gen_bosses.js` | set-ups of the champions |
| `Challenges` | `tools/gen_challenges.js` | list of challenges |
| `Progression` | `tools/gen_progress.js` | prices, episodes, events |
| `Scoring` | `tools/gen_scoring.js` | points and winnings |
| `Events/*` | `tools/gen_events.js` | what lies on the track in every event |
| `Text` | `tools/gen_text.js` | English texts |
| `Credits`, `Stories` | `tools/gen_credits.js`, `tools/gen_stories.js` | credits, slideshows |
| `Layouts` | `tools/gen_layouts.js` | places computed by the original's layout code |
| `Glyphs`, `Sprites` | `tools/sheets.js` | font and menu pictures |
| `Fx1` to `Fx3`, `TrackFx` | `tools/gen_fx.js` | effects and where they stand |
| `Look`, `Lights` | `tools/gen_look.js` | skies, fog, lamps |
| `Shadows` | `tools/gen_shadows.js` | flat shapes of the karts |
| `Sounds` | `tools/gen_sounds.js`, `tools/sound_sheets.js` | volumes, groups, pitch |
| `Clouds` | abgtool-extras `clouds` | far clouds |
| `Moving` | abgtool-extras `moving` | moving parts of the tracks |
| `Scenery1`, `Scenery2` | abgtool-extras `scenery` | paths of trains, wheels, cable cars |
| `JengaCannon`, `JengaPigs` | abgtool-extras `chars`, `rigid` | movements in the Jenga mode |
| `JengaTowers`, `MenuPoints`, `PhotoPoints`, `Shaking` | one-off scripts that were not kept | see below |
| `Images`, `FxTextures`, `LookTextures`, `Places`, `Store` | you | templates in `roblox/templates` |

`Models/*_model` come from abgtool-extras `export_kart`: the middle of every mesh, seats, hubs and hulls.

**Four files have no generator here.** What they hold:

- `JengaTowers`: the three towers of the Jenga track, a list of place and piece, from the track's `envobjects.xml`.
- `MenuPoints`: named points of the menu scenes (cameras, nests of the birds). `export_kart nodes` lists them.
- `PhotoPoints`: the points `photocam_pos*` and `phototrigger_pos*` of each track.
- `Shaking`: which materials of a track are water or cloth.

The modules that read them (`Jenga`, `MenuScene`, `Photos`, `Scenery`) show the shape they need.
