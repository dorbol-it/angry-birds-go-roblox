# Additions to abgtool

[abgtool](https://github.com/omonkeyz/angry-birds-go-rust) by omonkeyz reads the file formats of the game. It is **not included here**, and it has no licence
at the time of writing. This folder only holds what we added:

- `abgtool-187.patch`: changes to five of its files, so that it reads the files of 1.8.7. The MIT licence of this repository does not cover the patch.
- `src/bin/*.rs`: programs that use it as a library, mostly to write `.glb` models and Luau modules for Roblox.

How to put it together: [docs/CONVERTING.md](../../docs/CONVERTING.md), step 2.
