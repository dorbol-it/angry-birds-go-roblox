# Building it with your own game files

You need your own legitimate copy of the game. This repository does not say where to find one; please do not open issues asking for files.

**Be prepared:** these are the steps and tools that were used, in order. It is not one button, and nobody has repeated it from zero yet.
Run everything from the root folder of the repository.

## 1. What you need

- Windows, [Node.js](https://nodejs.org), [Rust](https://rustup.rs) with the C++ build tools, Roblox Studio
- the game data of **1.8.7**, complete and unpacked. The app as it was in the store does not hold all tracks and karts; the game downloaded the rest.
- the game data of **2.9.2** for the few things missing in 1.8.7
- `libABK.so` of 1.8.7, for the menu layouts and some tables

The folders the tools expect:

```
source_187/lib/armeabi-v7a/libABK.so
extracted/187/     unpacked data of 1.8.7
extracted/292/     unpacked data of 2.9.2
converted/187/     xml/ and tex/ made from it
converted/292/
```

All of them, and everything made from them, are in `.gitignore`. Please leave it that way.

## 2. abgtool

`abgtool` belongs to [angry-birds-go-rust](https://github.com/omonkeyz/angry-birds-go-rust) and is not included here.

1. Download that project and copy its `abgtool` folder into the root folder of this repository.
2. `git apply tools/abgtool-extras/abgtool-187.patch` teaches it what is different in 1.8.7. The patch fits the version of December 2026.
3. Copy `tools/abgtool-extras/src/bin` into `abgtool/src/`, then move `abgtool` to `tools/abgtool`.
4. Run `cargo build --release` in `tools/abgtool`.

## 3. Unpack and convert

- `node tools/unpackall.js` unpacks every archive into `extracted/<version>`.
- `abgtool xox-all` and `abgtool convert-all` turn the packed XML and the textures into `converted/<version>`.
- `node tools/check_xal.js` compares the files with the game's own list, so you see what is missing.
- `node tools/refcheck.js 187` lists files the data refers to but that do not exist.

The first lines of every tool say how it is called.

## 4. Make the data modules

Run the generators listed in [DATA.md](DATA.md). They write `roblox/src/ABG/Data`. The modules with plain values are already there. The export programs of step 5 write `Models`.

## 5. Models, pictures, sounds

- Tracks, karts, birds and props: the programs of `abgtool-extras` write `.glb` files and matching model modules.
- `sheets.js` (menu pictures and font), `gen_fx.js` (effects), `gen_look.js` (skies, lights), `sound_sheets.js` (short sounds joined into long ones),
  `gen_birdtex.js`, `gen_outlines.js` and `gen_shadows.js` do the rest.
- Upload the results to your own Roblox account. They are still Rovio's: keep the assets and the game **private**.
- Fill the lists in `roblox/templates` with your asset numbers and save them to `roblox/src/ABG/Data`.

`MenuScene.luau` (sky and sea) and `ABGFirst/Splash.client.luau` (title picture) need picture numbers too: they are 0 here.

## 6. The place in Studio

| Where | What |
|---|---|
| `ReplicatedStorage.Props` | karts (`kart_*`), `birds`, `menu`, `items`, `blocks`, `pickups`, `extras`, `modes`, `champs`, `fx`, `slingshot`, `shadows`, `scenery`, `moving`, `jenga` |
| `ReplicatedStorage.Tracks` | one folder `<track>_data` per track, packed with `tools/pack_data.js` |
| `ReplicatedStorage.BirdAnims` | animation modules of the birds |
| `ServerStorage.TrackModels` | the track models; the server sends the one that is needed |

The code: run `node tools/pack_src.js roblox/src roblox/build/source.rbxm` and insert the file as `ServerStorage.src`. Its folders belong here:
`ABG` in ReplicatedStorage, the scripts of `ABGServer` in ServerScriptService, `Drive` in StarterPlayerScripts, `Splash` in ReplicatedFirst.
Move them by hand the first time; later `roblox/studio/InstallSrc.luau` replaces the old ones.

Turn on "Allow Mesh / Image APIs" in the game's security settings, otherwise water and flags stand still.

## Testing without driving yourself

- `roblox/studio/TrackTest.luau`: whole races on any tracks, without drawing.
- `roblox/studio/SafeTest.luau`: the same, but no loop can hang Studio.
- `roblox/studio/Solo.luau`: one kart alone, with a log.

Simulated races leave a lot of memory behind in Studio. Close the place and open it again after about a dozen.
