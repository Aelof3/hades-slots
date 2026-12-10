You are an experienced Godot developer and game designer. Build a playable 2D roguelike slot-machine game in Godot 4 using typed GDScript.

Work directly in the existing project. Inspect its files and assets first, preserve useful work, and implement the game rather than only describing an architecture. Use the installed Godot version and compatible APIs.

Prioritize a complete, playable vertical slice, then expand it into the full game below. Make reasonable implementation decisions independently. Keep the project runnable throughout development.

GAME CONCEPT

The player is Hades, operating a supernatural slot machine that determines where souls go after death.

The goal is to save enough souls by sending them to Elysium. Souls enter the machine through an intake pipe, spin results determine their destinations, and upgrades gradually turn an unreliable machine into a powerful engine of salvation.

The central power fantasy:
Early spins save a few souls through simple matches. Later spins trigger combinations of Wilds, rerolls, tile conversions, refunds, and rescues that save large batches at once.

This is a finite-resource strategy roguelike, not a real-money gambling game.

VISUAL DIRECTION

Use the supplied concept images and sprite sheets when available.

Look for assets in:
- output/imagegen/slot-tiles.png
- output/imagegen/slot-tiles-extra-20.png
- Other existing project asset directories.

Inspect images before importing or slicing. The generated sheets may have imperfect spacing or dimensions, so verify each sprite region instead of blindly assuming perfect square cells. Use AtlasTexture regions or crop assets as appropriate. Prevent neighboring symbols from bleeding into each other.

Art direction:
- Gothic 2D pixel art.
- Midnight blue, deep purple, plum, and near-black.
- Restrained cyan spirit light, gold Elysium light, and crimson Tartarus light.
- Large readable silhouettes; avoid excessive decorative detail.
- Nearest-neighbor texture filtering and consistent pixel scaling.
- Giant Hades towers over the scene, crowned head above the machine, both arms outstretched with open hands on either side.
- A torrent of gaunt, eerie souls enters a heavy blackened-iron intake pipe on the left.
- Central three-reel slot machine.
- Three substantial output routes on the right, with visibly moving souls:
  - Elysium: luminous garden and distant temple.
  - Asphodel: misty violet fields.
  - Tartarus: crimson abyss and fire.
- Souls should look haunted and elongated, not cute cartoon ghosts.
- One SPIN button. No Nudge button.

If background art is unavailable, build a coherent temporary scene from layered sprites and simple shapes. Do not block functional implementation on missing artwork. Keep temporary assets replaceable.

CORE RUN STRUCTURE

A standard run has 10 rounds.

Each round:
1. Presents a batch of souls, salvation target, and round condition.
2. Lets the player choose how many souls to commit per spin.
3. Resolves spins and upgrade effects.
4. Awards temporary boon selections every three qualifying spins.
5. Ends in success if enough souls reach Elysium.
6. Leads to a between-round shop with persistent run upgrades.
7. Ends the run if the target is missed and no meaningful recovery remains.

Initial balancing values:

Round | Batch | Required saved
1     | 10    | 6
2     | 16    | 10
3     | 24    | 15
4     | 34    | 22
5     | 46    | 31
6     | 60    | 42
7     | 78    | 56
8     | 100   | 74
9     | 126   | 96
10    | 160   | 128

Keep these in editable data. They are starting values, not sacred balance targets.

SOUL ACCOUNTING

Track:
- Waiting souls.
- In-transit souls.
- Souls in Elysium.
- Souls in Asphodel.
- Souls in Tartarus.
- Released/unprocessed souls if the player ends a secured round early.

Only Elysium counts toward the salvation target.

Conserve souls. Refunds move souls back to the queue; they do not duplicate them. Rescues move souls between destinations.

Reward each soul only once for first reaching Elysium.

Prefer a clear accounting model with stable soul IDs or equivalent tracked cohorts, including:
- Whether a soul has been committed before.
- Whether its salvation reward has been paid.
- Which once-only recovery effects have affected it.

At any moment, the total across all locations must equal the original round batch.

Use deterministic remainder accumulation for fractional allocations so repeatedly committing one soul cannot exploit rounding.

COMMITTING SOULS

Use “Commit Souls” in the interface.

Before each spin, the player chooses an integer from 1 to the current legal maximum, bounded by waiting souls.

Provide:
- Minus and plus buttons.
- Slider or spin box.
- Presets for 1, half, and all.
- Clear commitment count.
- A preview of relevant bonuses and protection.
- Optional confirmation for a large commitment.

Small commitments provide more opportunities to adapt and trigger effects.
Large commitments make stronger use of charged protection and powerful outcomes.

Support both through explicit upgrades and conditions. Do not add hidden penalties.

Standard rounds have no timer. Faster animation is an accessibility setting, not a meaningful gameplay upgrade by itself.

Mechanically meaningful “speed” upgrades should reduce charge requirements, shorten spin-based cooldowns, or add effect activations.

BASE REEL SYSTEM

Start with three independently configured wheels containing discrete tile stops.

Each tile has:
- Stable identifier.
- Tile type.
- Icon.
- Landing weight.
- Optional tags and effect metadata.

Support adding, removing, replacing, copying, and repositioning tiles.

Select outcomes from actual wheel data using a seeded RNG. Animation must land on the outcome selected by the simulation. Do not let animation timing determine results.

Initial tile types:
- Elysium.
- Asphodel.
- Tartarus.
- Wild.
- Void.
- Obol.

Additional supplied icons can represent unlockable effect tiles or upgrades:
Skull, hourglass, scythe, bident, raven, serpent, Cerberus, pomegranate, key, chain, lantern, chalice, urn, tombstone, coffin, bat, thorn rose, grimoire, soul gem, and eclipse.

Do not make every icon a starting symbol.

BASE OUTCOME RULES

Implement one explicit, understandable payout table and expose it in the UI.

Suggested initial rules:
- Three Elysium symbols: all committed souls reach Elysium.
- Two Elysium symbols: half reach Elysium; the remainder reaches Asphodel.
- Three Asphodel symbols: all reach Asphodel.
- Three Tartarus symbols: all reach Tartarus.
- Other mixed results: use a documented deterministic rule based on destination symbols; if no destination is present, default to Asphodel.
- Wild substitutes to produce the best salvation outcome.
- Obol generates currency but never creates souls.
- Void makes no matching contribution.

Resolve ties consistently and explain them in the codex.

Tune the initial wheel composition so the first round is forgiving enough to teach the game while retaining meaningful decisions.

SPIN RESOLUTION ORDER

Separate simulation from visual presentation.

Use this explicit order:
1. Validate commitment and move souls into transit.
2. Apply pre-spin effects.
3. Sample initial reel outcomes.
4. Apply holds, rerolls, substitutions, and corrections.
5. Calculate base destination allocation.
6. Apply refunds, protection, redirection, and rescues.
7. Commit final soul-location changes.
8. Award Grace and update charges.
9. Advance boon progress.
10. Check round status.
11. Present queued animations and result breakdowns.

Represent the result as structured data and an event list that the UI can animate.

Prevent recursive infinite triggers:
- Give effects stable IDs and trigger limits.
- Distinguish original spins, rerolls, and bonus resolutions.
- A bonus activation cannot recursively trigger itself unless explicitly supported with a strict cap.
- Process effects in a deterministic order.

THREE-CARD BOONS

After every three qualifying spins, present a modal selection of exactly three cards.

A qualifying spin commits at least one previously uncommitted soul from the current round.
Repeatedly recycling the same refunded souls cannot farm unlimited boons.
Prefer consuming fresh souls first when assembling a commitment.

Boon progress carries between rounds.

Boons:
- Last for the current round.
- Show rarity, name, icon, exact effect, and duration.
- Use Common, Rare, Epic, and Legendary.
- Offer three distinct eligible choices.
- Support keyboard selection with 1, 2, and 3.
- Dim gameplay behind the modal.
- Pause gameplay input while open.
- Show wheel previews and targeting when needed.

If a boon becomes due on the final spin, defer that selection to the next round.

Temporary changes must not accidentally become permanent. Implement round modifiers or a round-local derived wheel state rather than trying to undo arbitrary edits manually.

UPGRADE DESIGN

Focus upgrades on stronger spins and build combinations.

Examples:
Common:
- Add 2 Elysium tiles to 1 wheel.
- Add 1 Elysium tile to each of 2 wheels.
- Replace 2 Tartarus tiles on 1 wheel with Asphodel.
- Remove 1 chosen non-Wild tile.
- Return 10% of souls from a bad spin.
- Increase Elysium landing weight on 1 wheel by 15%.

Rare:
- Add 3 Elysium tiles to each of 2 wheels.
- Add 1 Wild tile to 1 wheel.
- Replace all Void tiles on 1 wheel with Asphodel.
- Automatically reroll the first Void result once per spin.
- Return 25% of souls from a bad spin.
- Improve matching weight on later wheels after the first wheel stops.

Epic:
- Add 1 Wild tile to every wheel.
- Replace all Tartarus tiles on 1 wheel with Elysium.
- Hold Elysium results and reroll other wheels once.
- Return 50% of souls from a bad spin.
- Redirect 35% of Tartarus-bound souls to Asphodel.
- Redirect 25% of Asphodel-bound souls to Elysium.

Legendary:
- Replace all tiles on 1 wheel with Elysium.
- Replace all tiles on 1 wheel with Wild.
- Generate two outcomes and use the better salvation result.
- Guarantee an Elysium outcome after three consecutive bad spins.
- Return all souls from a bad spin.
- Treat Obol symbols as Wild while still awarding their currency.

A bad spin means its final resolution saved no souls to Elysium.

Also implement upgrades that reward:
- Large commitments.
- Repeated small commitments.
- Charged effects.
- Specific tile families.
- Redemption of Tartarus outcomes.
- Asphodel recovery.
- Currency generation.
- Tile conversions and adjacency.

Express probability bonuses as landing-weight multipliers, not ambiguous percentage-point increases.

Avoid undefined “free spins” or “reduced consumption” that create souls. Translate these into explicit protected, refunded, or additional-result mechanics with conserved soul accounting.

DATA-DRIVEN CONTENT

Define tile types, upgrades, relics, conditions, machines, and round configurations through custom Resources or another maintainable data format.

Upgrade definitions should include:
- ID.
- Name.
- Description.
- Rarity.
- Icon.
- Duration/scope.
- Eligibility rules.
- Targeting rules.
- Parameters.
- Effect implementation identifier.
- Stack behavior.
- Trigger limits.
- Shop cost where relevant.

Avoid one giant script with every upgrade hardcoded into the UI.

Implement at least 24 genuinely functional upgrades for the first complete version, covering every rarity and several distinct strategies. Expand toward 40 or more after the core is stable. Do not show unimplemented upgrades as usable content.

PROGRESSION LAYERS

Keep these separate:

1. Round boons:
Temporary, expire at round end.

2. Run upgrades:
Purchased between rounds; persist until the run ends.

3. Permanent unlocks:
Purchased or earned between runs; unlock new machines, tiles, relic pools, pacts, difficulties, and cosmetics.

Primary power growth should occur within the run. Permanent progression should mainly expand strategic options.

CURRENCIES

Grace:
- Spendable run currency.
- Baseline: 1 Grace per unique soul first saved.
- Optional objective bonuses.
- Obol-related income.
- Spent in between-round shops.

Salvation score:
- Cumulative performance.
- Does not decrease when Grace is spent.

Legacy:
- Awarded when a run ends.
- Used for permanent unlocks.
- Saved independently of the active run.

THE SHOP

After each cleared round except the final one, open the Forge of Judgment.

Offer:
- Two reel edits.
- Two relics or mechanisms.
- One premium offer.
- A limited paid reroll.
- The option to save currency and continue.

Show the next round’s condition before purchases.
Allow full wheel and build inspection.
Filter out offers with no valid targets.
Purchases and targeting must be atomic: do not deduct currency for an invalid or canceled purchase.

ROUND CONDITIONS

Implement at least 10 initially, with clear UI descriptions and compatibility rules.

Candidate conditions:
- Still Waters: no modifier.
- Elysian Alignment: one wheel gains Elysium weight.
- Crowded Ferry: minimum commitment of 3, or all remaining souls when fewer remain.
- Narrow Passage: maximum commitment of 3.
- Grand Procession: bonus Grace for saving at least 5 in one spin.
- Fading Blessing: favorable initial weight decreases after each spin.
- Gathering Light: Elysium weight rises as fresh souls are processed.
- Ferryman’s Market: stronger Obol rewards.
- Infernal Pressure: higher Tartarus weight, bonus rewards for rescues.
- Open Meadows: limited end-round rescue from Asphodel.
- Wandering Star: a temporary Wild moves between wheels.
- Three Knocks: every third spin has increased Elysium weight.
- Patient Judge: first bad spin refunds all committed souls.
- Broken Machinery: one wheel receives temporary Void tiles.
- Consecrated Metal: first tile conversion is copied to another wheel.

Do not generate incompatible or impossible combinations.
Make conditions seeded and reproducible.
Early rounds use mild conditions; later rounds can combine compatible ones.

OPTIONAL OBJECTIVES

Examples:
- Save 4 souls in one spin.
- Finish with no souls in Tartarus.
- Win using only small commitments.
- Save at least half the batch in one spin.
- Trigger two Wild-assisted matches.
- Rescue souls from both Asphodel and Tartarus.

Reward bonus Grace or other clearly defined benefits.
Avoid offering objectives that are impossible with the available mechanics.

ROUND SUCCESS AND FAILURE

Once saved souls meet the target, mark the round secured.

The player may:
- Continue processing remaining souls for rewards.
- End the round early, releasing unprocessed souls without rewards.

A secured round cannot later become a loss.

Fail when the target has not been reached and no waiting souls, pending effects, or eligible recoveries can change that.

Only declare early mathematical impossibility if the calculation accounts for all active rescue effects. Prefer a conservative check over a false loss.

SCREENS

Implement:
1. Skippable splash/title introduction.
2. Main menu:
   Continue, Begin Run, Underworld, Codex, Achievements, Settings, Credits, Quit.
3. Run setup:
   Machine, difficulty, starting pact when unlocked.
4. Round briefing.
5. Main gameplay.
6. Wheel inspection and payout reference.
7. Three-card boon selection.
8. Between-round shop.
9. Round victory.
10. Run defeat.
11. Final run victory.
12. Permanent unlock screen.
13. Achievement screen.
14. Pause/settings.

Use real navigation and connected functionality, not decorative menu buttons.

RESULT SCREENS

Round victory:
- Target and souls saved.
- Destination totals.
- Grace earned.
- Optional objective result.
- Best spin.
- Most useful effects.
- Expiring boons.

Defeat:
- Round reached.
- Saved versus target.
- Total run salvation.
- Legacy earned.
- Build summary.
- Restart, main menu, and optional same-seed practice.

Final victory:
- Total saved and salvation percentage.
- Biggest spin.
- Grace earned/spent.
- Build summary.
- Machine, difficulty, seed.
- Legacy and unlocks.
- Return to menu or new run.

ACHIEVEMENTS AND UNLOCKS

Implement a small functional set first:
- Save your first soul.
- Clear a round.
- Save all 10 souls in round one.
- Rescue a soul from Tartarus.
- Fill a wheel with Elysium.
- Save 25 souls in one spin.
- Trigger five different effects in one spin.
- Win a run.

Prevent repeated reward claims.
Track achievements through gameplay events.
Persist them in the player profile.

Start with one machine and unlock at least two alternative machine builds.

SETTINGS

Include:
- Master/music/effects volume.
- Window/fullscreen.
- UI scaling where practical.
- Reduced motion/flashes.
- Screen shake toggle.
- Animation speed and quick resolution.
- Remappable core controls.
- Text labels or tooltips for symbols.
- Confirmation for large commitments.

Keep game logic independent of animation speed.
Provide useful keyboard navigation and visible focus states.

SAVE SYSTEM

Use user:// with versioned save data.

Maintain:
- Settings.
- Permanent profile/unlocks.
- Active run.
- Achievements.
- Run history if practical.

Persist active runs at stable decision boundaries:
- After a resolved spin.
- Before and after boon selection.
- After purchases.
- At round transitions.

Persist RNG state and pending decisions so restarting does not reroll rewards.

If autosaving the resolved spin before animation playback, resume from the settled state or a summary rather than resolving it twice.

Handle missing or invalid saves gracefully and avoid overwriting a recoverable save unnecessarily.

TECHNICAL STRUCTURE

Use a clear separation between:
- Content definitions.
- Run and round state.
- Soul accounting.
- Reel sampling.
- Outcome evaluation.
- Effect resolution.
- Shop generation.
- Persistence.
- UI and animation.

Use typed GDScript, signals, and small focused components.
Avoid excessive global state and unnecessary abstraction.
Use a state machine or equivalent explicit phase model to prevent double spins and conflicting modals.

Possible phases:
MENU, BRIEFING, READY, RESOLVING, PRESENTING, BOON_SELECTION,
ROUND_COMPLETE, SHOP, RUN_DEFEAT, RUN_VICTORY.

Document the final structure, including how to add a tile, upgrade, and condition.

VALIDATION

Run the project and fix parser/runtime errors.

Add meaningful headless tests or a simulation harness for:
- Soul conservation.
- No duplicate salvation rewards.
- Fractional allocation behavior.
- Deterministic seeded outcomes.
- Wild resolution.
- Refund and rescue ordering.
- Effect recursion limits.
- Temporary boon expiration.
- Three-spin boon eligibility.
- Save/load consistency.
- Round victory and defeat.
- Shop eligibility and atomic purchases.

Run seeded balance simulations on the initial machine.
Report observed round-one outcomes and adjust obviously unfair starting values.
Do not claim balance is finished based only on simulations.

Check the UI at the intended base resolution and at common resized window sizes. Confirm cards, counters, and controls do not clip.

IMPLEMENTATION ORDER

1. Inspect the repository, Godot version, and assets.
2. Build the pure gameplay model and deterministic spin resolution.
3. Make round one fully playable.
4. Add commitment controls, wheel inspection, and result presentation.
5. Add functional three-card boons.
6. Add shops and persistent run upgrades.
7. Add all ten rounds and conditions.
8. Add saves, menus, defeat/victory, and permanent progression.
9. Apply the gothic presentation and soul-flow animation.
10. Validate, balance the opening, and document.

Do not spend the whole task producing a plan. Implement and verify.

At completion, provide:
- What was built.
- How to open and run it.
- Controls.
- Implemented content counts.
- Tests and checks performed.
- Any remaining limitations stated honestly.
