# Testing

## The tools

```sh
npm run check
```

checks the syntax of every tool and that no game files, account numbers or keys are in the repository. It needs nothing but Node.js. The same check runs on GitHub for every push and pull request.

## Races without a screen

The race knows nothing about drawing, so whole races run much faster than real time. The helpers in `roblox/studio` are ModuleScripts; put them into `ServerStorage` and call them from the command bar.

| Module | Use |
|---|---|
| `TrackTest` | whole races on any tracks, with a table of times, places and how often karts were put back |
| `SafeTest` | the same, but a race whose loops take too long is stopped, so Studio cannot hang |
| `Solo` | one kart alone, with a log of what happens between two points of the track |
| `InstallSrc` | not a test: puts newly inserted code in its place |

```lua
-- {episode, track, event}, counted from 1
require(game.ServerStorage.TrackTest:Clone())(game.ReplicatedStorage.ABG, {{1, 1, 1}, {3, 2, 1}}, {log = 20})
```

`Clone()` matters: Studio remembers a module once it has been loaded, and would run the old version.

Simulated races leave a lot of memory behind in Studio. Close the place and open it again after about a dozen.

## Races with a screen

While playing in Studio, the script `Drive` listens to attributes on itself: `Kart` (which kart), `Auto` (drives by itself), `Event` (starts the event with that name). Its BindableFunction `Test` takes commands,
for example `Test:Invoke("Go", "garage")`, `Test:Invoke("launch", 1)` or `Test:Invoke("get", "state")`.

## What has not been tested

- the whole game in one go as a new player
- multiplayer with many real people
- many different phones
