<p align="center">
  <img src="docs/title-logo.png" alt="Gambling Below Rock Bottom: Testing the Fates" width="640">
</p>

<p align="center"><i>You are Hades. Judging the dead got boring, so you made it a game.</i></p>

**Gambling Below Rock Bottom: Testing the Fates** is a gothic roguelike slot machine built in Godot 4.6. Every spin judges a procession of souls. Elysium lines save them, Asphodel lines save a few, and Tartarus lines drag souls back out of your total. Fill each round's soul target before your spins run out. Grow the machine with more wheels, rows and paylines. Build a tileset, chase combos, and push your luck against the Fates.

![The main menu](docs/screenshots/menu.png)

## Gameplay

![A winning line slams home](docs/screenshots/big-win.png)

- **Spin, hold, nudge, wager.** Hold a wheel in place, nudge one a tile up or down after the spin, or wager the result double-or-nothing on a coin toss.
- **Paylines and Mult.** Three or more matching symbols in a row pay, anywhere along a payline. Every visible row is a payline, and extra line patterns (serpent, crown, chalice...) can be bought. Each extra winning line raises the Mult.
- **Boons and the Forge.** Every 20% of a round's target earns a boon card for that round. Between rounds, the Forge of Judgment sells relics, wheel edits and new structure for the rest of the run.
- **Families and combos.** Upgrades belong to five families (Laurel, Mercy, Ferry, Fate, Abyss). Collect enough of one family to awaken its tiers. Grid shapes such as pillars and blocks pay as combos.
- **Overtime and the Abyss.** Reach the target with spins to spare and choose: close the round and bank the spare spins, or keep spinning for an Overkill bonus. Win a run, then descend into the endless Abyss.

![A six-wheel machine tracing its paylines](docs/screenshots/paylines.png)

## Special tiles and hazards

Eight special tiles bend the rules: Charon's Lantern, the Fury, the Mirror of Lethe, the Pomegranate, the Head of Cerberus, the Hourglass, the Golden Bough and the Styx Ferry. Six hazards arrive with harsher rounds: Soul Bombs, Plague, Chains, Cursed Coins, Weeping Shades and Rot. Tiles can also be enchanted: gilded, haunted, cracked or sealed.

![Special tiles, a lit Soul Bomb and enchantments on the reels](docs/screenshots/special-tiles.png)

## Play the Odds

Try out builds between runs. A tileset is the 60 good tiles your wheels are dealt from, plus the machine base, the handle and the upgrade pool the Forge and boons may offer (once you have taken an upgrade in a run, you may leave it out). Every tile costs points from a budget and has a maximum, so no tileset is pure Elysium. Tartarus, Void and hazards are added by the game. You can keep as many tilesets as you like, across up to five Threads of Fate (separate save files).

![Building a tileset](docs/screenshots/tilesets.png)

There are 21 machine bases, each with its own power and drawback, and 10 handles that trigger effects when pulled.

![The Trident of Poseidon with the Scepter of Hades](docs/screenshots/machines.png)

## The Chronicle

Story mode: judge the dead of history's great catastrophes, from the Great Deluge to the influenza of 1918. Fourteen chapters, each with its own scenery, waves and narration. Clearing a chapter unlocks new special tiles, machines, handles, upgrades and a bigger tileset budget.

![The Chronicle of the Dead](docs/screenshots/chronicle.png)

Between runs, spend Legacy in the Underworld on permanent Dominion ranks, engines, pacts and difficulties, and work through 31 achievements.

## Running it

You need [Godot 4.6](https://godotengine.org/download).

```sh
godot --path .                                             # play
godot --headless --path . -s res://tests/test_runner.gd    # unit tests
godot --headless --path . -- --smoke                       # UI smoke tour through every screen
godot --headless --path . -s res://tests/balance_sim.gd -- 200   # balance simulation
```

You can also open the folder in the Godot editor and press Play. A guided practice run (**How to Play** on the main menu) teaches every control.

## Project layout

- `scripts/core/`: the pure, node-free simulation (spins, scoring, runs, tilesets, effects), unit-tested headless.
- `scripts/screens/`, `scripts/ui/`, `scripts/visual/`: presentation, all built in code.
- `data/*.json`: tiles, upgrades, conditions, machines, handles, chapters, achievements and rules.
- `assets/`: art, fonts and audio. `tools/`: the asset pipelines that slice and bake it.

`CLAUDE.md` documents the architecture in detail.

## Credits

Fonts: Cinzel and Crimson Pro (SIL Open Font License).
