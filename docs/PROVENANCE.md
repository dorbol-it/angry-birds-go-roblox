# What is original and what is not

Everything follows the data and code of 1.8.7 unless it is listed here. Nothing we made ourselves is meant to pass as original.

| Mark | Meaning |
|---|---|
| **V18** | from Angry Birds Go! 1.8.7 |
| **V29** | from 2.9.2, because 1.8.7 lacks it |
| **RUST** | from the reading in angry-birds-go-rust |
| **DERIVED** | worked out from related data |
| **RECREATED** | made by us |

In the code, comments name the original class or function a rule was read from; `DERIVED`, `RECREATED` or "ours" marks the rest.

## Driving and racing

| Part | Mark | Note |
|---|---|---|
| Suspension, grip, thrust, drag, steering | V18 | written from the Rust port, then compared with the 1.8.7 code function by function and corrected |
| Loops, gliding, side walls, being put back | V18 | |
| Being put back after 6 s far above any road | RECREATED | a safety net |
| Contact points of kart and wall, kart and kart | DERIVED | cut from the original collision hulls; the response is V18 |
| Pattern of bumpy surfaces | DERIVED | the original makes it at random; size and spacing are V18 |
| Chase and slingshot camera | RUST | logic of version 2.9 with the numbers of 1.8.7 |
| Kart damage | V18 | strengths, limits, zones; springs are simplified, flying parts DERIVED |
| Opponents | V18 | all decisions; how soon one on the wrong road follows it is DERIVED |
| Help in the air on the sky tracks | RECREATED | on top of the original rules |
| Keyboard controls | RECREATED | |

## Modes, birds and champions

| Part | Mark | Note |
|---|---|---|
| Rules, times, targets, winnings, points of all modes | V18 | |
| Powers of the birds, weapons of the champions | V18 | how thrown things fly and bounce, and the reach of some blasts, are DERIVED |
| Loose blocks and falling TNT | DERIVED | |
| Jenga | V18 | towers, masses, cannons, pigs; falling uses Roblox physics |
| Champion only after the other events of a track | RECREATED | 1.8.7 asks for it on the first track only |

## Menus and progress

| Part | Mark | Note |
|---|---|---|
| Places, sizes and colours on every screen | V18 | computed by the original layout code |
| Sliding, growing and shrinking of windows and buttons | DERIVED | |
| Prices, upgrades, stages, unlocking, challenges, gift boxes | V18 | |
| What counts as a close miss, a push from a pad, "heavily damaged" | DERIVED | |
| Saving | RECREATED | Roblox data stores |
| Pictures of the power button | V29 | |
| Multiplayer | RECREATED | screens in the original's look; prizes follow the original formula for winnings |
| Shop | RECREATED | the offers are V18; the original sold them for real money, here everything is free |

## Picture and sound

| Part | Mark | Note |
|---|---|---|
| Models, textures, animations | V18 | bones cannot stretch in Roblox, so a few movements are a little stiffer |
| Three textures (`story_teller01_diff`, `grnd_wood`, `trkedg_stunt_e`) | V29 | |
| Pictures of the birds | V18 + V29 | mean of six packed copies, enlarged with clean edges: DERIVED, no detail invented |
| Skies | V18 + V29 | painted from the original domes, enlarged the same way |
| Outlines of the karts | DERIVED | built from the karts with the original method; wheels V18 |
| Effects | V18 | converted for Roblox particles: a box of speeds became a cone, stretched sprites use `Squash` |
| King Pig's ring | DERIVED, RECREATED | spokes and motor V18; the rim is rounder, its band redrawn after the original |
| Moving scenery | V18 | two trains whose recording is in neither version are left out |
| Sounds, volumes, pitch, groups | V18 | 48 sounds named in the data have no file in 1.8.7 and stay silent |
| Loudness at the greatest distance | DERIVED | |
| Loading screen: order and bar | RECREATED | the picture is V18 |
