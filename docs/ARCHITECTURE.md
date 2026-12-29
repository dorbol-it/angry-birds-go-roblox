# How the code is built

## Rules that hold everywhere

- **The simulation uses the original's units and axes** (x right, y up, z forward). They become studs only when something is placed
  in the world (`KartView.Scale`, 3 studs per unit), so original values work unchanged.
- **60 fixed steps a second**, whatever the frame rate. What is drawn lies between two steps.
- **The race knows nothing about drawing.** `Race` and everything below it run without a screen, which is how whole races are tested
  (`roblox/studio/TrackTest.luau`). News for picture and sound come out as a list of events.
- **The server owns what a player owns.** The device only asks; `ProgressServer` checks and saves.
- Comments name the original class or function a rule was read from, for example `CRaceAI::CalcTargetSpeed`.
  "Ours" or "DERIVED" marks what is not from the original.

## The way through a race

```
Menu -> ProgressServer ("start") -> Drive.start
          Loader fetches what the race needs and draws it once
          TrackServer sends the track -> TrackPath (lines), TrackCollision (triangles)
          Race.new
frame:    PlayerInput -> Race:Update (steps) -> CarSim, RaceAI, Powers, Boss, Blocks, Damage, Score
          -> events -> RaceFx (effects), RaceSound, Hud
          -> KartView, ChaseCam
finish:   Results -> ProgressServer ("finish") -> Menu
```

## Modules (`roblox/src/ABG`)

**Simulation**

| Module | What it does |
|---|---|
| `CarSim` | one kart: springs, wheels, steering, brakes, walls, slingshot |
| `TrackCollision` | the track's triangles: rays, contacts, surfaces |
| `TrackPath` | racing lines: where a kart is along the track, widths, side roads |
| `Damage` | strength of parts, breaking off, wheels, breakdown |

**Race**

| Module | What it does |
|---|---|
| `Race` | rules, order, items, being put back, modes, end of the race |
| `RaceAI` | opponents: target speed, aiming, dodging, choice of road |
| `Powers`, `Boss` | what birds can do; what champions do on top |
| `Blocks` | things that can be pushed and broken |
| `Jenga`, `JengaSet` | the Jenga mode |
| `Score`, `Challenges` | points and tasks |

**Picture and sound**

| Module | What it does |
|---|---|
| `KartView`, `BirdView` | drawing karts and moving birds |
| `ChaseCam`, `AimDots`, `Photos` | cameras, the dots of the slingshot, photos of a race |
| `Effects`, `RaceFx`, `UiFx` | the original's effects on Roblox particles; when they play; the same on the screen |
| `Look`, `Scenery` | sky, light, fog, shadows, flares; trains, wheels, flags, water |
| `Sound`, `RaceSound` | playing, mixing, blending; what sounds when |
| `Loader` | fetches things, draws each once before it is needed and keeps it (see [PROBLEMS.md](PROBLEMS.md)) |

**Menus**

| Module | What it does |
|---|---|
| `Ui`, `Screen` | sprites, the original's font, screens from a table of places |
| `Menu`, `MenuScene`, `MenuWindows`, `Notes` | all menus, the scene behind them, windows, messages |
| `Hud`, `ModeBar`, `TaskList`, `PauseMenu`, `Results`, `Gift`, `Story` | during and after a race |
| `Progress` | rules for karts, upgrades, prices, unlocking. Only rules: no saving, no screens |
| `Matchmaker`, `Online` | multiplayer: rules without services; screens and the other players' karts |
| `DisconnectedFeatures` | what would leave the game and does nothing here |

**Scripts:** `Drive.client` ties it all together on the device. `ProgressServer`, `OnlineServer` and `TrackServer` run on the server.

## Multiplayer

Two places of one game hold the same code; `Data/Places` says which is which. The first has one player per server. Matchmaking
runs in a memory store, matched players are sent to a reserved server of the second place, and bots fill empty places. Each device
simulates its own kart; each bot is driven by one device and taken over by another when that one leaves.

## The menus are not placed by hand

`tools/armrun.js` is a small ARM interpreter. It runs the layout functions of the original's native library (from *your* copy), and
`tools/gen_layouts.js` writes down where every picture and text ended up, at two screen widths. `Screen` draws from that table.
