# Angry Birds Go! — Roblox port

An unofficial port of **Angry Birds Go! 1.8.7** (Rovio, Exient XGS engine) to Roblox, written in Luau. It is built from the original's
data files and native code (`libABK.so`) rather than made to look similar: how a kart grips, when an opponent brakes and where a button sits
were looked up, not guessed.

> **Status: playable from the first start to the last world.** All single-player modes, the garage, progress and saving work.
> What is missing or different is listed in [`PORT_STATUS.md`](PORT_STATUS.md).

This repository contains **code and plain values only** (weights, speeds, prices, limits, volumes). Models, textures, sounds, tracks, texts, effects, animations
and layouts are Rovio's and are not included (see [Getting the data](#getting-the-data)). Without them nothing here runs.

## What is playable

Start screen → map → garage (karts, upgrades, birds) → board with the events of a track → slingshot → race → results (stars, coins,
challenges) → back to the board. Karts, coins, gems and progress are saved. New in this port: multiplayer with matchmaking and one against one.

| Controls | |
|---|---|
| A / D or Left / Right | steer |
| S or Down | brake |
| Drag the kart and let go, or hold Space | slingshot |
| Q | power of the bird |
| R | back on the track |
| P | pause |
| Touch | drag the slingshot, press the left or right side to steer |

## How complete is it

| Area | State |
|---|---|
| Driving | done: own simulation at 60 steps a second (no Roblox vehicles) with suspension, grip, slipstream, loops, walls, damage |
| Modes | done: Race, Time Boom, Fruit Splat, Versus, Champion Chase, Slalom, Jenga (first track) and the three intro races |
| Birds and champions | done: twelve birds with their powers, 33 champion set-ups |
| Opponents | done: racing lines, overtaking, side roads, catching up; a little help in the air is ours |
| Menus | done: placed by the original's own layout code; daily event, codes and Telepods only open and do nothing |
| Progress and economy | done; energy (cupcakes) is switched off |
| Effects and scenery | done: particles, moving scenery, skies, fog, sun flares; two trains and a few moving parts are missing |
| Sound | done: music, engines, surfaces, voices, crowd |
| Multiplayer | made for Roblox: up to 8 karts with bots, one against one, leaderboard; hardly tested with real players |
| Accounts, social networks, ads | left out |

## Repository layout

| Path | What |
|---|---|
| `roblox/src/` | the game: `ABG` (shared modules), `ABGClient`, `ABGServer`, `ABGFirst` (title picture); `ABG/Data` holds the values |
| `roblox/templates/` | lists you fill with the numbers of your own uploads |
| `roblox/studio/` | helpers for Roblox Studio: installer, whole races without drawing |
| `tools/` | converters and research tools (Node.js, no packages needed) |
| `tools/abgtool-extras/` | our additions to `abgtool` (Rust); `abgtool` itself is not included |
| `PORT_STATUS.md` | what works, what differs, what is missing |
| `docs/ARCHITECTURE.md` | how the code is built |
| `docs/SETUP.md`, `docs/DATA.md` | building it with your own files; where every data module comes from |
| `docs/PROBLEMS.md` | what went wrong on the way and how it was solved |

The file formats are described in [`FORMATS.md`](https://github.com/omonkeyz/angry-birds-go-rust/blob/HEAD/FORMATS.md) of angry-birds-go-rust.

## Building

```
node tools/pack_src.js roblox/src roblox/build/source.rbxm     # the code as one Studio model
```

That is the last step. Before it, the data has to be converted and uploaded: see [`docs/SETUP.md`](docs/SETUP.md). It is a set of tools,
not an installer, and nobody has repeated it from zero yet. Expect to read code.

## Getting the data

You need your own legitimate copy of the game, unpacked next to the code (not distributed here):

- `extracted/187/`: the complete data of 1.8.7, the version this port follows
- `extracted/292/`: the data of 2.9.2, for the few things missing in 1.8.7
- `source_187/lib/armeabi-v7a/libABK.so`: for the menu layouts and some tables

Whatever you make from it stays Rovio's. Keep uploads and the finished game private.

## Method

- Look in the data and the code first; estimate only when they do not say.
- Generated data is never edited by hand. The scripts that make it are in `tools/`.
- Comments name the original function a rule was read from. What is not original is marked `DERIVED`, `RECREATED` or "ours".
- Game files and decompiled code are never committed. Of what is converted from them, only plain values are.

## Credits

- **[angry-birds-go-rust](https://github.com/omonkeyz/angry-birds-go-rust) by omonkeyz**, used through [prezix's fork](https://github.com/prezix/angry-birds-go-rust),
  made this possible: its description of the file formats, its extractor `abgtool`, and its reading of the physics and the camera.
  Three files here are written from its code: `roblox/src/ABG/CarSim.luau`, `roblox/src/ABG/ChaseCam.luau` and `tools/kpx.js`.
  `tools/abgtool-extras/` holds a patch for `abgtool` and programs that build on it.
- Written with the help of Claude (Anthropic).

## Legal

Angry Birds Go! is © Rovio Entertainment. This is an unofficial, non-commercial fan project for learning and preservation, not affiliated with
or endorsed by Rovio, Exient or Roblox. No game assets are included.

Our own code is under the [MIT licence](LICENSE). The licence does **not** cover the three files named above and the patch, because
angry-birds-go-rust has no licence at the time of writing (December 2026) and the rights in that part stay with its author. Nor does it cover anything of
Angry Birds Go! itself: we claim no rights in the values in `roblox/src/ABG/Data`, which were read from the game, or in whatever the tools make from your copy.

If you hold rights in something here and want it changed or removed, please open an issue.
