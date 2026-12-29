<div align="center">

# Angry Birds Go! for Roblox

**An unofficial port of Angry Birds Go! 1.8.7 to Roblox, written in Luau**

[![Check](https://github.com/dorbol-it/angry-birds-go-roblox/actions/workflows/check.yml/badge.svg)](https://github.com/dorbol-it/angry-birds-go-roblox/actions/workflows/check.yml)
![Status](https://img.shields.io/badge/status-playable-brightgreen)
![Luau](https://img.shields.io/badge/game-Luau-00A2FF)
![Node.js and Rust](https://img.shields.io/badge/tools-Node.js%20%7C%20Rust-444)
[![Licence](https://img.shields.io/badge/licence-MIT%20(own%20code)-blue)](LICENSE)

[Features](#features) · [Status](#status) · [How it works](#how-it-works) · [Getting started](#getting-started) · [Documentation](#documentation) · [Legal](#legal)

</div>

---

This project brings **Angry Birds Go! 1.8.7** (Rovio, Exient XGS engine) to Roblox. The game code is newly written in Luau. Its rules and
numbers come from the original's data files and native library (`libABK.so`): how a kart grips, when an opponent brakes, what a champion does
and where a button sits.

> [!IMPORTANT]
> **No game files are included.** The repository holds the code, the converters, and tables of plain values and positions. Models, textures,
> sounds, tracks and texts belong to Rovio. To build the game you need your own copy of it.

## Features

| Part | What is there |
|---|---|
| **Tracks** | All 16 tracks of the 1.8.7 data in five worlds: Seedway, Rocky Road, Air, Stunt and Sub Zero |
| **Modes** | Race, Time Boom, Fruit Splat, Versus, Champion Chase, Slalom, Jenga and the three intro races |
| **Karts and birds** | 81 kart models with their own values, 12 birds with their powers, 33 champion set-ups |
| **Driving** | Own simulation at 60 fixed steps a second: suspension, grip per surface, slipstream, loops, gliding, walls, kart against kart |
| **Damage** | Parts come loose and break off, damaged wheels pull to one side, repair, breakdown |
| **Opponents** | Racing lines, target speeds, overtaking, side roads, use of powers |
| **Progress** | Garage, showroom, upgrades, coins, gems, challenges, stars, story slideshows, first steps for new players, saving |
| **Presentation** | Particle effects, moving scenery, skies, fog, sun flares, animated birds, music, engines, voices, photos taken during a race |
| **Multiplayer** | New for this port: matchmaking for up to 8 karts with bots, one against one, leaderboard |

### Controls

| Action | Keyboard and mouse | Touch |
|---|---|---|
| Slingshot | drag the kart and let go, or hold <kbd>Space</kbd> | drag and let go |
| Steer | <kbd>A</kbd> <kbd>D</kbd> or <kbd>←</kbd> <kbd>→</kbd> | hold the left or right side of the screen |
| Brake | <kbd>S</kbd> or <kbd>↓</kbd> | – |
| Power of the bird | <kbd>Q</kbd> | power button |
| Back on the track | <kbd>R</kbd> | – |
| Pause | <kbd>P</kbd> | pause button |

## Status

Playable from the start screen to the last world.

| Area | State | Notes |
|---|:---:|---|
| Driving, walls, damage | ✅ | damaged parts are simplified to one point on their springs |
| Single-player modes | ✅ | two of the three Jenga tracks are in neither version used here |
| Birds and champions | ✅ | |
| Opponents | ✅ | a little help in the air on the sky tracks is ours |
| Menus, progress, saving | ✅ | daily event, code entry and Telepod karts open, but do nothing |
| Effects, scenery, sound | ✅ | two trains and a few moving parts are missing |
| Multiplayer | 🟡 | works in Studio with several test players, not tested with a crowd |
| Energy ("cupcakes") | ⏸️ | built, switched off: racing is free |
| Ads, social networks, accounts, weekly tournament | ❌ | left out on purpose |

The full list of differences is in [PORT_STATUS.md](PORT_STATUS.md), the origin of every part in [docs/PROVENANCE.md](docs/PROVENANCE.md).

## How it works

```mermaid
flowchart TD
    A[Your copy of the game] --> B[abgtool + converters]
    B --> C[Models, pictures, sounds]
    B --> D[Data modules]
    C -->|upload to your account| E[Roblox place]
    D --> E
    F[Game code in this repository] --> E
```

Three ideas carry the project:

- **The simulation keeps the original's units.** Positions become studs only when something is drawn, so original values work unchanged.
- **The race does not know the screen.** `Race` and everything below it run without drawing, so whole races can be tested in seconds.
- **The menus are computed, not placed by hand.** A small ARM interpreter in [`tools/armrun.js`](tools/armrun.js) runs the layout functions from *your*
  copy of the native library, and the result is written down as a table. The game itself contains none of the original's code.

[docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) goes through the modules one by one.

## Repository layout

```
.
├── roblox/
│   ├── src/
│   │   ├── ABG/            shared modules: simulation, race, view, menus, rules
│   │   │   └── Data/       tables of values and positions read from the game
│   │   ├── ABGClient/      the script that ties everything together on the device
│   │   ├── ABGServer/      saving, shop, matchmaking, handing out tracks
│   │   └── ABGFirst/       title picture while the game loads
│   ├── studio/             helpers for Roblox Studio: installer, race tests
│   └── templates/          lists for the numbers of your own uploads
├── tools/                  converters and research tools (Node.js, no packages)
│   └── abgtool-extras/     our Rust programs on top of abgtool, and a patch for 1.8.7
├── docs/                   guides, see below
└── PORT_STATUS.md          what works, what differs, what is missing
```

About 12,600 lines of Luau, 2,100 of JavaScript and 1,200 of Rust, without the data tables.

## Getting started

**Just reading?** Start with [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md), then [`Race.luau`](roblox/src/ABG/Race.luau) and [`CarSim.luau`](roblox/src/ABG/CarSim.luau).

**Building the game** needs:

- Windows, [Node.js](https://nodejs.org) 20 or newer, [Rust](https://rustup.rs), [Git](https://git-scm.com) and Roblox Studio
- the complete data of Angry Birds Go! **1.8.7** and the data of **2.9.2** (for a few things 1.8.7 lacks), from your own copy
- a Roblox account to upload the converted files to

```sh
git clone https://github.com/dorbol-it/angry-birds-go-roblox.git
cd angry-birds-go-roblox
npm run check        # checks the tools, installs nothing
```

Then follow the guide:

1. [Unpack and convert](docs/CONVERTING.md) your game files. Every command is listed.
2. [Upload and assemble](docs/SETUP.md) the place in Roblox Studio.

> [!NOTE]
> This is a set of tools, not an installer. The conversion has been repeated from the original files with matching results; putting the place
> together in Studio is done by hand.

## Documentation

| Document | What is in it |
|---|---|
| [ARCHITECTURE.md](docs/ARCHITECTURE.md) | how the code is built, the way through a race, every module |
| [CONVERTING.md](docs/CONVERTING.md) | from the original files to models, pictures, sounds and data |
| [SETUP.md](docs/SETUP.md) | uploading, the structure of the place, installing the code |
| [DATA.md](docs/DATA.md) | every data module, who makes it and from what |
| [TOOLS.md](docs/TOOLS.md) | every tool in one line |
| [TESTING.md](docs/TESTING.md) | whole races without drawing, one kart with a log |
| [GAME_DATA.md](docs/GAME_DATA.md) | what is in 1.8.7: tracks, modes, karts, characters, files |
| [PROVENANCE.md](docs/PROVENANCE.md) | what is original, worked out or made by us |
| [PROBLEMS.md](docs/PROBLEMS.md) | what went wrong on the way and what helped |
| [FORMATS.md](https://github.com/omonkeyz/angry-birds-go-rust/blob/HEAD/FORMATS.md) (external) | the file formats of the engine, by omonkeyz |

## Contributing

Corrections, bug reports and better readings of the original are welcome. Please read [CONTRIBUTING.md](CONTRIBUTING.md) first: the most important rule is that
**no game files** ever go into an issue, a commit or a pull request.

## Credits

- **[angry-birds-go-rust](https://github.com/omonkeyz/angry-birds-go-rust) by omonkeyz**, used through [prezix's fork](https://github.com/prezix/angry-birds-go-rust),
  made this possible: its description of the file formats, its extractor `abgtool`, and its reading of the physics and the camera.
  `CarSim.luau`, `ChaseCam.luau` and `tools/kpx.js` are written from its code, and `tools/abgtool-extras/` builds on it.
- **Direction, decisions and play-testing:** [dorbol-it](https://github.com/dorbol-it)
- **Code:** written by Claude (Anthropic)
- **The original game:** Rovio Entertainment and Exient

## Legal

Angry Birds Go! and all its characters, names and artwork are © Rovio Entertainment. This is an unofficial fan project for learning and preservation. It is not
affiliated with or endorsed by Rovio, Exient or Roblox, and it contains no models, textures, sounds, tracks or texts of the game. Whatever the tools make
from your copy stays Rovio's: keep your uploads and your place private.

Our own code is under the [MIT licence](LICENSE). It does **not** cover `CarSim.luau`, `ChaseCam.luau`, `tools/kpx.js` and the patch for `abgtool`, because
angry-birds-go-rust has no licence at the time of writing (December 2026). We claim no rights in the values and positions in `roblox/src/ABG/Data`, which were read from the game.

If you hold rights in something here and want it changed or removed, please open an issue.
