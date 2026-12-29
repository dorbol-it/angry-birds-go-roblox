# Port status

State of December 2026, compared with Angry Birds Go! 1.8.7. "Tested" means seen in Roblox Studio, not on many devices or with many players.

## Works

- **Race:** all six event modes, Jenga and the intro races, from the slingshot to the results; challenges, stars, coins, gems and gift boxes found on the track.
- **Karts:** driving, upgrades, parts that come loose and break off, damaged and lost wheels, being put back.
- **Birds:** all twelve powers, buying another use, animations and voices. Champions with their own weapons.
- **Menus:** start screen, map, garage, bird tree, showroom, event board, results, options, credits, story slideshows, first steps for new players.
- **Saving:** karts, upgrades, coins, gems, birds, events, challenges.
- **Loading:** menus first, then everything else behind the title picture, with a button to skip that.

## Changed on purpose

- **Multiplayer** replaces Party Mode. It is made for Roblox: matchmaking for 3 to 8 players, bots, one against one, leaderboard.
- **No** advertising, social networks, Rovio account, weekly tournament or tilt steering.
- **Nothing costs real money.** Everything in the shop (karts, gems, the coin doubler) is free with one click.
- **Cupcakes** (energy) are switched off; racing is free. `Progress.Cupcakes = true` brings them back.
- Jenga is open to every player. The champion of a track can be raced after the other events of that track.
- Opponents on the sky tracks get a little help in the air, otherwise they fall far too often here.
- Pictures of the skies and birds are enlarged with clean edges. No detail is invented.
- The way between garage and showroom is a little shorter, because the original passes through empty space.

## Not connected

They open and look right, but say "Not available yet": karts from Telepod toys, the daily event, entering a code.

## Missing

- The second and third Jenga track, two trains and a few moving parts of the scenery: their files are in neither version used.
- The achievements screen, which 1.8.7 never opens.

## Different

- The camera moves back only half as far during most powers.
- A damaged part is one point on its springs, not a body of its own. Tyres do not wear down from driving.
- The barrel of the Jenga cannons does not bulge, and a cannonball only pushes the kart a little. Falling Jenga blocks use Roblox physics.
- The driving camera follows the logic of version 2.9 with the numbers of 1.8.7.
- Particles are converted for Roblox: a box of speeds became a cone, stretched sprites use `Squash`.

## Not tested

- The whole game in one go as a new player.
- Multiplayer with real people, and how the game runs on many different phones.
- Putting the place together in Studio from zero with only this repository. The conversion of the original files has been repeated with matching results ([docs/CONVERTING.md](docs/CONVERTING.md)).
