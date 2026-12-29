# Uploading and assembling the place

This continues [CONVERTING.md](CONVERTING.md). At the end you have a private Roblox place with the whole game.

## 1. Upload

Upload the converted files to **your own** account, with the [Assets API](https://create.roblox.com/docs/cloud/guides/usage-assets) or with Studio's importer. They are still Rovio's: keep the assets and the game **private**.

| Kind | Files | Limits (December 2026) |
|---|---|---|
| Models | `.glb` of tracks, karts, birds, props, effects, skies | 20 MB each; above about 5 MB many fail |
| Images | `.png` of the menus, a few textures | smaller than 8000 x 8000 |
| Audio | 11 sound sheets, 14 pieces of music | 100 uploads a month with ID check, 10 without |

Things worth knowing:

- Write down name, number and checksum of every upload, so that nothing is uploaded twice.
- Upload pictures as `Image`, not as `Decal`: a decal has another number than its picture.
- Pictures of effects and skies are packed as small squares in a `.glb` (`fxtex.glb`, `look*.glb`). After inserting, read each number from the `TextureID` of its square.
- Roblox can reject a file. Leave it out then; the game runs without single sounds.

## 2. Your numbers

Copy the lists from `roblox/templates` to `roblox/src/ABG/Data` and fill them in:

| File | What |
|---|---|
| `Images` | sheets of the menus and the font |
| `FxTextures` | pictures of the effects |
| `LookTextures` | six sides of every sky, dark edges, speed lines, flares, tyre marks |
| `Places` | the two places, only for multiplayer |
| `Store` | game passes and products, only for a shop |

Three more places hold numbers: `MenuScene.luau` (sky and sea behind the menus), `ABGFirst/Splash.client.luau` (title picture), and `roblox/sound/ids.json`, from which `node tools/gen_sounds.js` writes `Data/Sounds`.

## 3. The place

| Where | What |
|---|---|
| `ReplicatedStorage.ABG` | the code, with `Data` and `Models` |
| `ReplicatedStorage.Props` | one model or folder each: every kart (`kart_*`), `birds`, `menu`, `items`, `blocks`, `pickups`, `extras`, `modes`, `champs`, `fx`, `slingshot`, `shadows`, `scenery`, `moving`, `jenga` |
| `ReplicatedStorage.Tracks` | one folder `<track>_data` per track, made by `tools/pack_data.js` |
| `ReplicatedStorage.BirdAnims` | animation modules of the birds |
| `ServerStorage.TrackModels` | the track models; the server hands out the one that is needed |

Rules for the models:

- **Tracks** have to stand exactly where the `.glb` says, otherwise picture and collision do not match. Studio may turn or shift an inserted model: compare a few pieces with the positions in the file.
  Set `Anchored`, no collision, no shadow, `DoubleSided`.
- **Everything else** can stand anywhere, the code places copies. Meshes are found by name, so keep the names.
- **Outlines** of karts are black and have no texture.
- Pieces in joined files are called `<model>__<mesh>` and go into the model of that name.

Lighting is flat, because the light of the original is painted into its models: `Ambient` and `OutdoorAmbient` white, `Brightness` 0, no `GlobalShadows`, both environment scales 0, `ExposureCompensation` 0.58, a `ColorGradingEffect` with the
tonemapper preset `Retro`. `Players.CharacterAutoLoads` is off, `Workspace.FallenPartsDestroyHeight` is -50000.

## 4. The code

```powershell
node tools/pack_src.js roblox/src roblox/build/source.rbxm
```

Insert the file as `ServerStorage.src`. The first time, move its folders by hand:

| From | To |
|---|---|
| `ABG` | `ReplicatedStorage` |
| the scripts in `ABGServer` | `ServerScriptService` |
| `ABGClient.Drive` | `StarterPlayer.StarterPlayerScripts` |
| `ABGFirst.Splash` | `ReplicatedFirst` |

Later, `roblox/studio/InstallSrc.luau` replaces the old code with the new.

## 5. Game settings

- Security: turn on **Allow Mesh / Image APIs**, otherwise water and flags stand still, and **Enable Studio Access to API Services**, otherwise nothing is saved in Studio.
- Multiplayer: a second place in the same game with the same content, up to 8 players per server; the first place gets 1 player per server. Put both numbers into `Data/Places`.

Continue with [TESTING.md](TESTING.md).
