# Solved problems

What went wrong while porting, why, and what helped. These are working notes. `insert_asset`, `screen_capture`, `video_capture` and the like are tools of the MCP server built into Roblox Studio.

## Looks wrong on the screen

**A model or part of it is black.**
Why: corners with the colour 0, 0, 0, 0 mean "not set", and the export made them black (Stella, two thirds of her).
Do: `export_kart` now makes them white. Check any `.glb` for dark corners before uploading it. The black outlines of the karts are meant to be black.

**A kart is covered by a black shell, or the outline is missing.**
Why: outline models are seen from the inside; their triangles must run the other way round. After inserting a new model their colour is grey again.
Do: export them reversed (`!flip`), and set every part named `...Outline` to black in Studio.

**All 3D pictures are dark or empty, only the buttons and text show.**
Why: Studio draws no 3D while its window is minimised. Not a bug in the game.
Do: open the window.

**A test model does not show up in a picture although it is there.**
Why: far away from the middle, or not downloaded yet.
Do: place it near the middle, use `PreloadAsync`, wait 3 seconds, take the picture again.

**A small picture stretched wide gets dark ends or shadows.**
Why: Roblox blends in the empty pixels beside it on the sheet.
Do: use only its inner columns (`ImageRectOffset` + 5, `ImageRectSize` - 10).

**Letters look like fat blobs.**
Why: in the original font sheet the colour channel holds the letter, and alpha holds the outline and shadow.
Do: see `font` in `tools/sheets.js`.

**A see-through ball looks like a dull grey disc.**
Do: use the material ForceField with a colour. It gives a clear ball with a bright rim (Stella's bubble).

**Models stand turned round or shifted after inserting.**
Why: the importer turns every mesh by 180 degrees, and `insert_asset` turns models towards the camera.
Do: place them by the `Centres` in the model file and `KartView.Offset`, never by the inserted position.

**A black shape stays on the kart where a part broke off.**
Why: some parts have no outline of their own (Red's milk carton and straw); it is part of the outline of the chassis.
Do: `export_kart` shares that outline out to the parts it lies closest to. Export the kart again.

## Behaves differently from the original

**Something sits, flies or pushes in the wrong direction after reading the game code.**
Why: directions of a body were mixed up. In `CXGSRigidBody`: 0x100 = up, 0x10c = FORWARD, 0x118 = right (proof: `ApplyBodyForce`). Position 0x0, turn 0xc, speed 0x1c, spin 0x28, mass 0x6c,
step time 0x78, half width 0x178, half length 0x180.
Do: check against that list. This put Bomb's bombs on the road instead of above his kart.

**An original number seems to make no sense (goes off at once, never happens).**
Why: almost always something else was read wrong, not the number.
Do: do not work around it. Read the code around it again until the original numbers work unchanged. The workaround for Bomb's bombs hid the real mistake.

**A game value cannot be found in the code.**
Do: look in `converted/187/xml/gameplay/misc/debugtweakables.xml` as well (one very long line, so search with a script). Names shown as `=?` by `tools/lst.js` are often there.

**Text for a name like `EVENT_WON_BOSS`.**
Do: `converted/187/string_names.txt` has the names, `strings_en.txt` the texts. The numbers can be one or two apart; compare with neighbours.

**The kart is put back on the main road again and again after using a shortcut.**
Why: direction and place to be put back came from the main line only.
Do: `Race:sideRoute`. A new route must be listed in the event's `Lines`.

**An event seems far too hard or far too easy.**
Why: events are made for a certain kart level, and there are no upgrades yet. The test driver is also better than most players.
Do: look at `LevelIndex` first, and at `upgrades()` in `Drive`. To see what opponents do in front of the player, let the test driver start late.

**Items or effects are never drawn although the race rules create them.**
Why: the list of news was cleared before anybody read it (bombs, `blocks.news`).
Do: clear such a list only after it was handed on.

## Uploading and Studio

**The old version appears after uploading a new one.**
Why: Roblox needs some seconds after the operation is done.
Do: wait about 14 seconds before `insert_asset`, then compare the length of a script or look for a new line before replacing anything.

**Steps in Studio run in the wrong order.**
Why: running Studio calls go on in the background and later ones overtake them.
Do: look at what is really there (`list_roblox_studios`, names in the folders) before going on, then repeat the missing steps one after the other.

**"Unknown Error" when uploading a model.**
Why: a server error, or the file is too big.
Do: try once more. Above about 10 MB split it (`tools/split_glb.js`). It is not moderation; that has its own result.

**`.rbxmx` is refused.**
Do: pack a binary `.rbxm` (`tools/pack_src.js`, `tools/pack_data.js`).

**"No asset content representation found" in the output.**
Why: Roblox is still preparing small versions of a new picture.
Do: nothing. It stops by itself. In the first minutes after the upload the model can be grey: wait and start the test again.

**A script stops working after a small text replacement.**
Why: a comment was put in front of code on the same line, so the code became part of the comment.
Do: put comments at the end of the line, and load the module once after the change ("Requested module experienced an error").

**Saving is refused.**
Why: a playtest is running.
Do: stop it.

**Small things far away are not drawn (Jenga's tower was missing behind the ship).**
Why: on low graphics quality Roblox leaves out small parts more than about 500 studs away.
Do: draw them nearer to the camera and smaller by the same share; it looks the same (`Jenga:Show`).

**Pieces of a track are black, and the console says "No asset content representation found".**
Why: a texture failed to load, mostly one that was uploaded recently. Whole tracks are black for a moment while they load; single pieces can stay black.
Do: `loadTextures` in `Drive` checks every texture before the race and loads failed ones again as pictures, which works.

**Black patches on karts (band around the milk carton, nose edge, seats).**
They come from the original outline models, which are coarser than the karts and stick out in front of them. Do: `node tools/gen_outlines.js` builds the outline from the kart itself; kart meshes need `DoubleSided`.

**Menu pictures or textures look blurry.**
Why: `tools/sheets.js` used to shrink some of them, and Roblox shrinks every picture above 1024x1024 without a word (its documentation says 4096; tested 2026-12-27).
Do: keep pictures at full size on sheets of at most 1024x1024 (`tools/sheets.js` does), and check for a larger copy in both versions. Menu and HUD pictures only.

**Opponents hug the edge of the road or crash at forks.**
Why: they dodged karts and blocks on the other road, which count as "at the edge" when only the place across the road is looked at.
Do: only look at what stands on the kart's own road (`RaceAI`, `kart.lane`).

**A kart is put back in the same place for ever.**
Why: it was put back on a side road that the event closes with a road block, right inside the block.
Do: `Race:Respawn` skips closed roads and steps back from road blocks.

## Tools on this computer

**`cargo` is not found or says no default version.**
Do: set `RUSTUP_HOME` to `tools\rust\rustup` and `CARGO_HOME` to `tools\rust\cargo`, then run `tools\rust\cargo\bin\cargo.exe`.

**A PowerShell helper does something else or changes nothing.**
Why: short names such as `R` are built-in commands, and `&&` does not exist in this version.
Do: write a small `.js` file and run it with `node`. Let it stop when a text to be replaced is not found exactly once.

**A node script that writes files does only half the work.**
Why: its output was cut off with `select -First`, which stops the script.
Do: never cut the output of scripts that write files.

## Studio and tools

**Studio draws nothing: screenshots fail, `ViewportSize` is 1 x 1, RenderStepped does not run.**
Why: its window is covered by others (it need not be minimised).
Do: `Drive` keeps running on Heartbeat in Studio; draw the interface from a dump (`ReplicatedStorage.GuiDump`, `tools/guishots.js`). 3D pictures need the window visible.

**Original code run by `tools/armrun.js` finds empty XML files.** Call `XGSXMLObfuscator_Initialize` first (`tools/world.js` does).

**A hook in `tools/layout.js` catches the wrong function.** Several functions share one address in `libABK.so`; a pattern must fit all names of an address.

**Game texts in `strings_en.txt` are shifted.** Texts contain line breaks. Use `tools/strings.js`, which reads `locdb.xlc` exactly.

**A model has one texture for everything.** XGM files list their materials in a sub-mesh table; `xgm.rs` reads it.

**A list from `challenges.xml` is too short.** Events can inherit another event's list (`FromEvent`) and change it.

**`node -e "..."` with quotes breaks in PowerShell 5.1.** Write a `.js` file instead.

## Added in phase 6

**Karts are put back again and again for no reason, or hit things that are not there.**
Why: some kart files hold a flat hull for the shadow before the hull named "collision", and the exporter took the first. Its missing sides let far away triangles count as touched.
Do: take the hull by its name (done in `export_kart`).

**Uploading several models ends in "Unknown Error".**
Why: a server error with big files or many at once, not moderation.
Do: parts of at most 5 MB (`tools/split_glb.js`), few at a time, and repeat the failed ones.

**A new model has to go into the place.**
Do: `game:GetService("InsertService"):LoadAsset(id)` in Studio's Edit mode works for our own uploads and is quicker than `insert_asset`. Set all parts named ...Outline to black afterwards.

**Loading always takes the full 25 seconds.**
Why: `PreloadAsync` never comes back while Studio's window is covered, because pictures are only fetched when something is drawn.
Do: count its callbacks and give up after some seconds without a new one (`preload` in the Drive script).

**A skinned mesh does not move although its bones do.**
Why: the mesh finds its bones by name, and they had been renamed after the import (`HasSkinnedMesh` still says true). In Edit mode `Bone.Transform` never shows.
Do: keep the names from the file; judge in a playtest.

**Studio draws nothing although its window is not minimised.**
Why: it stops when another window covers it, and stays frozen until it is clicked.
Do: with full screen control: a click on Studio's title bar, then `screen_capture` works, and the pictures stay up to date as long as nothing covers it.
In Edit mode set `CameraType` to Scriptable and `Focus` before `CFrame`, otherwise the camera turns back.

**A picture on a mesh should slide (water).** `Decal.UVOffset` does not help: a Decal on a MeshPart is thrown on flat from one side and ignores the texture coordinates. One EditableImage shared by all
parts (`TextureContent = Content.fromObject(img)`) whose content is shifted with `DrawImage` costs 0.002 ms. In a playtest it needs "Allow Mesh / Image APIs" in the experience's security settings, in edit mode it does not.

**Everything looks darker than the original.** The shaders multiply vertex colours by 1.2 and Roblox stops at 1: raise the exposure (1.2 ^ 2.2 in light = 0.58 stops) and lower the fog colour by 1.2.

**Too many sounds to upload.** An unverified account may upload 100 a month. Join them (`tools/sound_sheets.js`), and give every AudioPlayer its part with `PlaybackRegion`, `LoopRegion` and `TimePosition`.

**Video capture or screenshots hang.** Studio draws nothing (count RenderStepped for 1.5 s: 0), even with its window in front. Seen after an interrupted recording. What helped: nudge the mouse and stop and start the playtest, both done together. Measure before recording.

**Effects cover the screen in white or miss their glow.** Three causes: a particle of Size 1 is 2 studs wide, so Size is half the width; BaseParticleAdditive (ONE, ONE) ignores alpha and BP_preMultiAlpha (ONE, INV_SRC_ALPHA) adds the
colour and only covers by alpha, so alpha 0 is pure light, not invisible; and pictures drawn as light need a copy whose alpha is their brightness (`_g`). All of it in `tools/gen_fx.js`; new pictures only: `FXONLY=<regex>`.

**A see-through model looks like a solid ball.** With Transparency 0 a MeshPart ignores the alpha of its picture: give it 0.02. A MeshPart also takes no colour over its picture; a SpecialMesh does (`VertexColor`).

**Halves of a plate look chopped.** The second half is the first one mirrored: byte 0xc1 of a CSprite, 0x6d of a CABKUISprite (`tools/layout.js` reads both now). A dark line where they meet: cut two pixels off the picture's edge there.

**A number lies over its icon.** Texts in `Data/Layouts` are recorded with a short placeholder and centred. Where the original moves them by their width (UpdateWalletPosition) they need `align = 0`.

**A model's picture lies smeared over it (King Pig's balloons).** Materials with IBL in their name take the picture as a reflection: the place in it comes from the way a point faces the camera, not from the texture coordinates. Set the coordinates from the normals (`tools/gen_balloon.js`).

**The kart spins right after the start in a test.** Launching with `Test:Invoke("launch")` comes before "Go!" and counts as a false start. Hold Space 3.3 s and let go.

**A faint line down the middle of a bird.** The parts of its picture lie side by side, and smoothing mixes in the colour of the neighbour at the seam. `tools/gen_birdtex.js` gives every part its own border.

**Something fixed to a kart trembles.** It follows `car.pos` (steps of the simulation) while the kart is drawn in between (`car:View()`). Use `k.view`.

**A model is grey or blurred the first time it appears.** Its picture is only fetched then. Load it before (`PreloadAsync` at the start of the first race in `Drive`); right after an upload it takes some seconds longer.

**A mouse click of the Studio tools hits nothing.** Its y counts from below Roblox's top bar: take 58 off the y seen in the screenshot.

**The picture is one plain colour while the slingshot is pulled back.** The camera is under the ground: the slingshot camera has no ground check of its own (`ChaseCam:Update`, mode Sling, lifts it now).

**A power works, but without its effect, sound and animation, when it was bought during the race.** A use is added and spent between two frames, so `uses` never seems to change. Look at `k.fired` (counts every use, `Powers.Use`).

**Wide dark shades or hairlines at the edges of a pop-up window.** A small picture that is stretched mixes with the emptiness beside it on its sheet. `Ui.Inset(img, px)` leaves out the outermost pixels.

**A sound seems not to play in a test.** `require` in the Studio tools gives a second copy of a module: look at the `AudioPlayer`s in `SoundService.ABGSound` instead of `Sound.State()`.

**One side of a kart's wheels is black.** Wheel and outline do not have the same middle, and Roblox places a mesh by its middle. `KartView` adds the middles from the model module (`Centres`) now.

**The kart trembles while the slingshot is pulled.** The pull is measured from the camera, so a camera that moves because of the kart moves the kart again. Pull from `cam.Aim` (the plain slingshot camera), never from a corrected `Eye`.

**A glow, lamp or sun has rings of wrong colours or a jagged disc in the sky.** The picture is R5G5B5A1 (1.8.7 format byte 0x01), read as R5G6B5. Sign: black is stored as `01 00`. Corrected in `xgt.rs`; upload `look_flares.glb` made by `node tools\gen_look.js flares`.

**A piece of the menu scenery has the picture of another episode.** Several episodes have a texture of the same name, and the export took the first one. Compare with the theme's own `textures` folder and set the right picture.

**Parts of a kart's wheel are black from one side although the middles are right.** Its outline is inside out. `tools/gen_wheel_outlines.js` builds it again.

**Small steps at the corners of a pop-up window.** The four edges are separate pictures. Compare where the paper ends in the last row of one with the first row of the next, and move the side edges (`Screen.new`, below `FILL`).

**Karts fall through a loop, a corkscrew or a steep wall.** The road there faces sideways or down, and the code took it for the back of a triangle. Use the order of the corners from the file, never turn normals upwards.

**A kart hangs in the air or stops at an unseen thing.** Its wheels stand on a helper surface. Wheels may only touch surfaces with `Drivable`.

**A race never ends, or the place in the race stands still.** The kart is on a side road and the distance is taken from the main one (`Race:alongside`).

**A kart is put back at the same place again and again.** Look at the surface there: `PutBack` in `Data/Surfaces.luau` says where it may be put.

**Something in the driving feels wrong on one kind of track only.** Run `ServerStorage.TrackTest` (whole races, option `trace` for a look at every frame) or `ServerStorage.Solo` (one kart with a log) and compare with the original line and coins:
at the right speed a kart flies exactly along them. If it does, the physics is right and the speed or a rule is wrong.

**A model in a ViewportFrame stays grey although its picture is loaded.** Set `TextureID` to "" and back after the part has been drawn once (`Gift.luau`).

**Studio freezes for good during simulated races.** Three times, always in a test that makes a fresh copy of the race code for every race, with `--!native` on, after about 15 copies. The same races all finish with `--!native` taken out of
the copies (`ServerStorage.SafeTest` does that and also gives every loop a time limit). So probably Studio chokes on many copies of native code; not proven. The game loads its code once and never froze. Save first; use `SafeTest`, or
`TrackTest` with all races in one list (one copy). A frozen Studio (not responding, one processor core busy) does not come back: end it and open the place again; it is edited online and kept everything.

**A window shows black boxes where its buttons should be.** The shadow of a button came without its transparency (`a`) in `Data/Layouts.luau`; `Screen.new` now takes every black button picture for a shadow.

**A test window looks wrong although the game's does not.** A `ScreenGui` made by a script starts with `ZIndexBehavior.Global`; the game uses `Sibling`.

**In a test with several players one kart stands still and another one drives for its player.** The made-up players of Studio have the numbers -1, -2, -3; bots must not use the same ones (they start at -1000).

**A bar fades out at its ends and looks washed out.** `blank_background` is a picture of 2 x 2 pixels; stretched, its edges mix with the emptiness beside it. Use `fill = true` (one colour) or a strip of paper with `slice` in `Screen:Add`.

**The game shows its buttons but no 3D scene in a picture.** Studio's window is minimized: then only the interface is drawn.

**The computer gets slow or crashes after many simulated races.** Studio keeps memory of every race that was simulated in Edit (33 GB after about 60). Look: `(Get-Process RobloxStudioBeta).PrivateMemorySize64`. Do: save, close the
place and open it again (after half a minute it is back at 3 GB); at most a dozen races at a time; take `--!native` out of copies; do not run big scripts of our own at the same time.

**Karts or scenery appear a moment after the race is shown.** Fetched is not drawn: Roblox needs about a second more. `Loader.Drawn` waits behind the loading screen until nothing is on its way.
Better, for everything not in view yet: draw it once beforehand (`warm` in `Loader`: a copy close before the camera, 0.99 transparent, 0.5 s). It stays ready only as long as few other things come: with all 1,900 pieces of the game Roblox throws the first ones out again and each kart was missing for half a second. So the copies are kept in the world, tiny and far away (`workspace.Kept`); measured: no more memory, draws or frame time. A single screenshot is too late to see such a gap: record a video and look at its frames (`video_capture`, frames through a canvas in the browser). Drawn tiny, the shape is there but its picture is blurred at first, so each texture is drawn once large. A ViewportFrame does not help, it must be the real 3D world. A running game may not read `SurfaceAppearance.ColorMap`.

**Karts drive off the end although they brake before the end of the line.** The line can be longer than the road. Use `Race.roadEnd`.

**A wrong sound plays (a voice instead of wind).** Numbers in `sound.xml` are used twice (42 of them); blenders and switches mean the first one. To hear what plays: count `AudioPlayer.IsPlaying` with `PlaybackRegion.Min` in
`SoundService.ABGSound` and look the place up in `Data/Sounds.luau`.

**The view is covered while the slingshot is pulled.** Its camera stands still relative to the slingshot, not to the kart: `ChaseCam`, `sling`.

**A menu effect has a black square.** Its picture is added light with a black background; an `ImageLabel` cannot add. Make a version whose opacity is the brightness (`tools/menu_glow.js`) and enter it with `_g` in `FxTextures`; `UiFx` takes it by itself.

**A model of an effect is missing although it is put out** (the ball of Bubbles). An effect counts as finished (`gone`) once all its emitters are done; its pieces can live on. Move it until `dead` (`Effects`), otherwise they stay behind on the road.
