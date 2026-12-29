# The tools

All in `tools/`, plain Node.js without packages. The first lines of every file say how it is called. How they fit together: [CONVERTING.md](CONVERTING.md).

## Files of the game

| Tool | What it does |
|---|---|
| `kpx.js` | lists and unpacks KPX archives |
| `unpackall.js` | unpacks a whole data folder with all its archives |
| `check_xal.js` | compares files with the game's own list (name, size, checksum) |
| `refcheck.js` | lists files the data refers to but that do not exist |
| `manifest.js` | writes an overview of everything in your copy |
| `strings.js` | finds texts of the game by name |
| `atlas.js` | reads the original sprite sheets |
| `difftrees.js`, `obb_compare.js` | compare two folders; compare the 2.9.2 expansion file with the app |
| `probe.js`, `hex.js`, `stm_probe.js`, `hull_probe.js`, `xgm_skin_probe.js` | first look at unknown files |

## The native library

They read `libABK.so` from your copy. Nothing of it is ever run on the processor.

| Tool | What it does |
|---|---|
| `armdis.js` | small ARM disassembler that knows the function names |
| `lst.js` | a function as a compact listing, with the names of tuning values filled in |
| `strs.js`, `callers.js`, `elfsyms.js` | texts a function uses; who calls it; all names |
| `armrun.js` | small ARM interpreter that runs single functions |
| `world.js` | gives those functions the data they expect: karts, prices, events, player |
| `layout.js`, `layout_cases.js`, `layout_list.js` | run the layout code of a screen and list everything it draws |
| `dump_physmat.js`, `lib_check.js` | the table of surfaces; compare constants of two versions |
| `dex.js` | small reader for the Java part of an app |

## Data modules (`gen_*.js`)

`gen_drive_data`, `gen_bodywork`, `gen_bosses`, `gen_challenges`, `gen_progress`, `gen_scoring`, `gen_events`, `gen_text`, `gen_credits`, `gen_stories`, `gen_layouts`, `gen_sounds`, `gen_tables`. What each one makes: [DATA.md](DATA.md).

## Pictures, effects and models

| Tool | What it does |
|---|---|
| `sheets.js` | menu pictures and font as sheets Roblox accepts |
| `gen_fx.js` | effects for Roblox's `ParticleEmitter` and their pictures |
| `gen_look.js` | skies, edges, speed lines, flares, light |
| `sharpen.js`, `menu_sky.js`, `menu_glow.js` | enlarge painted skies with clean edges; the sky behind the menus; glow for flat menus |
| `gen_birdtex.js` | pictures of the birds without foreign colours at the seams |
| `gen_outlines.js`, `gen_wheel_outlines.js`, `gen_shadows.js` | outlines and shadows of the karts |
| `gen_balloon.js`, `gen_ring.js`, `ring_picture.ps1` | King Pig's balloon and ring |
| `coin_tex.js`, `multiplayer_button.js` | two single pictures |
| `merge_glb.js`, `split_glb.js`, `pick_glb.js` | join, cut and pick from models |
| `check_glb.js`, `glb_expect.js`, `fit_check.js` | check a model; where its pieces should be; whether collision, racing line and picture agree |
| `png.js`, `alpha.js` | read and write pictures; how see-through they are |
| `sound_sheets.js` | joins short sounds into long ones |

## Roblox

| Tool | What it does |
|---|---|
| `pack_src.js` | the code as one `.rbxm` file |
| `pack_data.js` | the data of a track as one `.rbxm` file |
| `guidump.luau`, `guishot.js`, `guishots.js` | write down the interface in Studio and draw it as a picture |
| `cams.js` | camera spots along a track, for comparing pictures |

## The repository

| Tool | What it does |
|---|---|
| `check_repo.js` | `npm run check`: syntax of the tools, no game files, numbers or keys |
| `export_repo.js` | how this repository is written from the private project |

## In Rust (`tools/abgtool-extras/src/bin`)

| Program | What it does |
|---|---|
| `export` | a track: model, collision, racing lines, named points |
| `export_kart` | karts, objects, single parts, named points of a model |
| `chars` | characters with bones and their movements |
| `rigid`, `scenery`, `moving`, `clouds` | movements of stiff things: Jenga pigs, trains and wheels, crowds and ropes, clouds |
| `helpers` | the named points of every track |
| `render` | draws tracks and models as pictures, to check them by eye |
| `outline_probe`, `xgm_gaps` | checks on models |
