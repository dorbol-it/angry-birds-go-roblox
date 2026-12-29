# Converting the original files

From your copy of the game to models, pictures, sounds and data modules. Run everything from the root folder of the repository; the examples are for PowerShell.

**Checked in December 2026** by starting from the original files in an empty copy of this repository. Identical to the files the game was built with: all 16 tracks, all 81 karts,
13 characters, 70 menu pictures, 11 sound sheets, 14 pieces of music, the value tables and all 522 event files. The run ended before the outlines of the karts, the menu layouts, the effects and the skies, so those were not compared.

## 1. Folders

```
source_187/lib/armeabi-v7a/libABK.so     native library of 1.8.7
source_187/assets/data/                  data inside the 1.8.7 app
source_187_unlocked/files/data/          data the 1.8.7 app downloaded after the installation
source_292/assets/data/                  data inside the 2.9.2 app
```

An `.apk` is a ZIP file. The store version of 1.8.7 holds only a small part of the tracks and karts; it downloaded the rest. Without that second folder most of the game is missing.
This repository does not say where to find any of it.

All these folders, and everything made from them, are in `.gitignore`.

## 2. abgtool

[abgtool](https://github.com/prezix/angry-birds-go-rust) reads the file formats. It is not ours and not included. The patch fits exactly this version:

```powershell
git clone https://github.com/prezix/angry-birds-go-rust.git
git -C angry-birds-go-rust checkout a37b30ab8f01cea43f05efcefb5e8751c07f16d3
Copy-Item angry-birds-go-rust/abgtool abgtool -Recurse
git apply tools/abgtool-extras/abgtool-187.patch
Copy-Item tools/abgtool-extras/src/bin abgtool/src/ -Recurse
Move-Item abgtool tools/abgtool
cargo build --release --manifest-path tools/abgtool/Cargo.toml
$bin = "tools/abgtool/target/release"
```

## 3. Unpack and decode

```powershell
node tools/unpackall.js extracted/187 source_187/assets/data source_187_unlocked/files/data
node tools/unpackall.js extracted/292 source_292/assets/data
foreach ($v in "187", "292") {
  & $bin/abgtool xox-all     extracted/$v converted/$v/xml     # packed XML
  & $bin/abgtool convert-all extracted/$v converted/$v/tex     # textures
}
& $bin/helpers extracted/187 converted/helpers187.json          # named points of every track
```

`node tools/refcheck.js 187` lists files the data refers to but that do not exist.

## 4. Values, texts and events

```powershell
foreach ($n in "drive_data", "bodywork", "bosses", "challenges", "progress", "scoring", "text", "credits", "stories", "tables") { node tools/gen_$n.js }
```

Events: `node tools/gen_events.js <name> ...` for the names in `Data/Progression.luau` (`File = "..."`), with every stage. A name that ends in `stage` stands for all files that begin with it. Three more are used
at the first start: `eventdef_intro`, `eventdef_intro_race2_time`, `eventdef_intro_race3_race`.

## 5. Models

`<out>` gets a `.glb` file and a `<name>_model.luau` with the middle of every mesh. Copy the latter to `roblox/src/ABG/Models`.

| What | Command |
|---|---|
| a track | `& $bin/export extracted/187/environments/theme002/tracks/run000/track.stm converted/187/tex roblox/tracks/theme002_run000 theme002_run000`, then `node tools/pack_data.js roblox/tracks/theme002_run000 theme002_run000` |
| a kart | `& $bin/export_kart extracted/187 converted/187/tex theme002 kart_red_upgrade1 - - roblox/karts/kart_red_upgrade1` |
| objects | `& $bin/export_kart props converted/187/tex <name> <out> <mesh>=<file.xgm> ...` (see the table below) |
| the slingshot | `& $bin/export_kart prop extracted/187/envobjects/slingshot.xgm converted/187/tex envobjects slingshot roblox/props/slingshot` |
| a character | `& $bin/chars extracted/187 converted/187/xml/characters/animation converted/187/tex roblox/birds bird_red red=red=red` |
| moving pieces of a track | like a track, with `moving` as the last argument |
| trains, wheels, cable cars | `& $bin/scenery extracted/187 converted/helpers187.json roblox/src/ABG/Data` for the paths, `& $bin/export_kart parts ...` for the models |

Afterwards:

- `node tools/gen_outlines.js` and `node tools/gen_wheel_outlines.js` build better outlines from the finished karts.
- `node tools/split_glb.js <file.glb> <parts>` cuts big tracks. Models above about 5 MB often fail to upload.
- `node tools/merge_glb.js <prefix> <MB> <file.glb> ...` joins small models, so there are fewer uploads.
- `node tools/check_glb.js <file.glb>` checks the structure of a model.

<details>
<summary><b>Which files the objects come from</b></summary>

`smackables`, `envobjects` and `effects/fx_mesh` are folders in `extracted/187`; the menu models are in `environments/theme002/models`.

| Name | Meshes |
|---|---|
| `items` | `coin` = envobjects/coin, `boost_pad` = envobjects/boost_pad, `blocker` = smackables/smck_blocker_seedway2 |
| `blockers` | `blocker_sml` = smackables/smck_blocker_sml, `route_blocker` = smackables/smck_route_blocker |
| `blocks` | `glass2`, `glass6`, `glass4` = smackables/smck_block_glass_2x2, _2x6, _4x4, the same for `wood` and `stone`; `tnt` = smck_tnt_box_large; `fragglass`, `fragwood`, `fragstone` = smck_glass_frag, smck_wood_frag, smck_stone_frag; `banana`, `melon`, `strawberry` = envobjects/fruit_* |
| `modes` | `post_blue_left`, `post_blue_right`, `post_red_left`, `post_red_right` = smackables/smck_slalom_*; `j_stone_sq`, `j_stone_h`, `j_stone_w` = smck_block_stone_3m_sq, _3x6_h, _3x6_w, the same for `glass` and `wood`; `j_tnt` = smck_tnt_box_3m; `j_pig1`, `j_pig2` = smck_piratepig1_3m, smck_piratepig2_3m; `sling_jenga` = envobjects/slingshot_jenga |
| `champs` | `bomb` = smackables/bombs_bomb, `bubble` = smackables/stellashieldbubble_smack |
| `pickups` | `gem` = envobjects/diamond, `gift` = envobjects/giftbox, `king` = envobjects/slingshot_king |
| `menu` | `frontend`, `showroom`, `platform` = kart_platform, `board` = upgrade_board |

</details>

## 6. Menus and sound

```powershell
node tools/sheets.js              # menu pictures and font, Data/Sprites and Data/Glyphs
node tools/multiplayer_button.js  # the blue button without its old words
node tools/gen_layouts.js         # places of everything on every screen (needs sheets.js first)
node tools/sound_sheets.js        # short sounds joined into long ones, music copied
node tools/coin_tex.js            # a sharper coin
```

`gen_sounds.js` comes after the upload, because it needs the numbers of the sounds in `roblox/sound/ids.json`.

## 7. Effects

`fxmesh` is made with `export_kart props` from the models in `effects/fx_mesh` that the effects use.

```powershell
node tools/gen_fx.js                          # Data/Fx1-3, Data/TrackFx, pictures
node tools/gen_balloon.js                     # King Pig's balloon
powershell -File tools/ring_picture.ps1       # King Pig's ring: picture ...
node tools/gen_ring.js                        # ... and model
node tools/menu_glow.js
node tools/gen_birdtex.js                     # pictures of the birds with clean edges
```

## 8. Skies and light

```powershell
node tools/gen_look.js                        # skies, Data/Look, Data/Lights
node tools/gen_look.js extra                  # tyre marks
node tools/gen_look.js flares                 # sun flares
node tools/gen_shadows.js
node tools/menu_sky.js
node tools/sharpen.js theme002 skydome.png    # for every skydome*.png of every theme except skydome_ocean.png
node tools/gen_look.js sharp 002              # then per theme: 002 to 006
```

Next: [SETUP.md](SETUP.md).
