# Contributing

Thank you for looking into this. Bug reports, corrections and better readings of the original are all welcome.

## Rules

1. **No game files.** No models, textures, sounds, tracks, texts, screenshots of assets or decompiled code: not in commits, pull requests or issues. Please do not ask where to find the game either.
2. **The original decides.** Before changing how something behaves, look in the data and code of 1.8.7. Most of what feels wrong turns out to be a rule that was read wrongly or left out, not a value to be tuned.
3. **Say where it comes from.** Name the original function or file in a comment (`-- CRaceAI::CalcTargetSpeed`). Mark what is not original with `DERIVED`, `RECREATED` or "ours", and add it to [docs/PROVENANCE.md](docs/PROVENANCE.md).
4. **Do not edit generated files.** Everything in `roblox/src/ABG/Data` is made by a script. Change the script.
5. **No numbers of your own account.** Uploaded assets, places, passes and keys stay on your side; `roblox/templates` shows where they go.

## Reporting a bug

Say what you did, what happened and what the original does. For driving: the track (`theme004/run003`), the kart, and roughly where. Check [PORT_STATUS.md](PORT_STATUS.md) first, some differences are known or intended.

## Sending a change

- One subject per pull request, with a sentence about why.
- `npm run check` has to pass.
- If it touches driving or opponents, run a few races with `TrackTest` before and after ([docs/TESTING.md](docs/TESTING.md)) and add the result.

## Style

- **Luau:** tabs, short functions, a comment at the top of a module that says what it is for. The simulation uses the original's units and axes; studs only appear where something is drawn.
- **Tools:** plain Node.js without packages. The first lines say what the tool does and how it is called.
- **Words:** plain English. A comment explains why, not what.

By contributing you agree that your work is published under the [MIT licence](LICENSE).
