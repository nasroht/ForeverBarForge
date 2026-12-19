# ForeverAltsMacros - Work Checklist

Check `[x]` only when the item has been implemented and its verification step passes.

## Verified Project Baseline

- [x] The `16001` `.toc` interface and addon version `3.2.4` are correct for World of Warcraft Forever.
- [x] `ClassData.lua` loads before `Core.lua`.
- [x] The role-based key architecture is implemented in `ns.ROLES` and `ns.ROLE_ORDER`.
- [x] The four-layer loader is implemented: macros, Autopilot, learned spells, and items.
- [x] Nine class blueprints and the 27 traditional specialization tree mappings are declared.
- [x] Key, slot, protected-key, and spec overrides use per-character SavedVariables.
- [x] Character macro names and bodies are checked against the 16-character and 255-character limits.
- [x] Duplicate key, role, and spell detection exists in `/fam matrix`.
- [x] Unknown role/key tokens are rejected by `Slot()`.
- [x] Base and specialization slot merging is implemented.
- [x] Manual, talent, modern specialization, and signature-spell spec detection are implemented.
- [x] Combat lockdown prevents normal create/place operations.
- [x] Macro, spell, and item placements have verification helpers.
- [x] Spec rebuilds are debounced and stale callbacks are superseded.
- [x] Spec rebuilds defer while in combat and resume after combat.
- [x] `/fam scan`, `/fam matrix`, `/fam bars`, `/fam clean`, and `/fam protect` commands exist.

Static verification of in-game behavior is not enough to mark runtime-only addon features complete.

## Phase 0 - Restore Stability

### 0.1 Fix Lua syntax blocker
- [ ] Replace the malformed specialization collision `string.format` call in `Core.lua:2409`.
- [ ] Verify it uses a valid Lua quote style and argument count.
- [ ] Verify `Core.lua` parses with a Lua-compatible parser without this known malformed line.
- [ ] Verify `ClassData.lua` parses with a Lua-compatible parser.
- [ ] Run `/fam matrix` in-game and confirm it opens without a Lua error.

## Phase 1 - Blueprint Safety

### 1.1 Macro limits
- [x] Reject/report character macro names longer than 16 characters.
- [x] Reject/report macro bodies longer than 255 characters.
- [ ] Reject/report invalid macro scope values.
- [ ] Reject/report invalid macro icons or missing icons.
- [ ] Add one test per limit or validation rule.

### 1.2 Base blueprint validation
- [x] Detect duplicate keys in a class blueprint.
- [x] Detect duplicate roles in a class blueprint.
- [x] Detect duplicate spells in a class blueprint.
- [ ] Detect missing core roles.
- [x] Detect invalid key and slot tokens.
- [ ] Detect duplicate macro names with conflicting bodies.
- [ ] Make validation result output independent of chat formatting.

### 1.3 Merged specialization validation
- [x] Merge and consume specialization blueprints when building the active pack.
- [ ] Detect conflicting base and specialization overrides.
- [x] Detect invalid specialization references during manual spec selection.
- [ ] Detect same-role and same-key conflicts after merging.
- [ ] Report why each conflicting entry wins or loses.
- [ ] Prevent apply operations when a blocking validation error exists.

### 1.4 Matrix diagnostics
- [ ] Update `/fam matrix` to include complete structured severity labels.
- [ ] Include only the relevant class/spec result when a filter is supplied.
- [ ] Verify matrix output for every class.
- [ ] Verify matrix output for a valid and invalid specialization override.

## Phase 2 - Macro Ownership

### 2.1 Ownership model
- [ ] Define an ownership value for universal, character, class, and overflow macros.
- [ ] Store or derive class identity separately from display name.
- [ ] Preserve existing legacy and class-prefixed names as migration aliases.
- [ ] Reject update of an account-wide macro owned by a different class.

### 2.2 Character overflow
- [x] Detect full character macro capacity before creating a macro.
- [x] Reserve capacity for required Autopilot macros.
- [x] Reuse existing matching overflow macros before creating new ones.
- [ ] Add explicit ownership protection for cross-class account-wide macros.
- [ ] Add a clear error when neither macro pool can safely accept an entry.

### 2.3 Spillover verification
- [ ] Test a shared macro name with identical bodies on two classes.
- [ ] Test a shared macro name with conflicting bodies on two classes.
- [ ] Test character-pool-full overflow behavior.
- [ ] Test account-pool-full behavior.
- [ ] Test existing custom macro preservation.

## Phase 3 - Transactional Execution

### 3.1 Plan phase
- [x] Collect the active class, specialization, learned spells, and macros.
- [x] Resolve key tokens and slot destinations during loading.
- [x] Resolve macro, spell, item, and fixed-slot entries.
- [ ] Produce a stable plan before any mutation.
- [ ] Include source and reason for every resolved entry.

### 3.2 Validate phase
- [x] Check macro capacity before creating a macro.
- [ ] Check key and physical-slot collisions.
- [ ] Check explicit macro ownership conflicts.
- [x] Check combat-lockdown requirements.
- [ ] Check required WoW API availability.
- [ ] Abort with a summary if any blocking errors exist.

### 3.3 Apply and verify
- [ ] Create or update only entries accepted by a formal validation phase.
- [x] Verify each updated macro after creation.
- [x] Verify each action-bar slot after placement.
- [ ] Report partial failures as partial failures.
- [ ] Add an aggregate success gate for every required entry.

### 3.4 Snapshot and rollback
- [ ] Capture macro and action-bar state before apply.
- [ ] Store snapshots per character.
- [ ] Add a `/fam rollback` command if the snapshot is usable.
- [ ] Limit rollback to actions previously managed by the addon.
- [ ] Test rollback after a simulated partial failure.

## Phase 4 - Key and Slot Resolution

### 4.1 Confidence model
- [ ] Add exact, high, fallback, and unresolved resolution values.
- [ ] Mark direct slot and fixed-slot resolution as exact.
- [ ] Mark recognized Blizzard/addon button resolution as high.
- [ ] Mark button-index/bar-page inference as fallback.
- [ ] Never silently apply unresolved or fallback mappings.

### 4.2 Collision detection
- [x] Detect duplicate claimed symbolic keys during loader execution.
- [x] Detect duplicate claimed physical slots during loader execution.
- [ ] Move collision checks into the plan/validate phases.
- [ ] Report the two blueprint entries involved in every collision.

### 4.3 Diagnostics
- [ ] Print role in key resolution output.
- [ ] Print blueprint token and actual WoW key.
- [ ] Print resolved action slot.
- [ ] Print assigned macro, spell, or item.
- [ ] Print resolution confidence and source.

### 4.4 Addon compatibility
- [ ] Test resolution through Blizzard bars.
- [ ] Test resolution through EllesmereUI.
- [ ] Test resolution through Bartender4.
- [ ] Test resolution through ElvUI.
- [ ] Test resolution through Dominos.

## Phase 5 - API Compatibility

### 5.1 Spell and specialization APIs
- [x] Support modern and legacy learned-spell discovery implementations.
- [x] Support manual, talent, modern, and spell-signature specialization detection.
- [x] Support modern and legacy talent-point detection.
- [ ] Use name fallback only when spell ID lookup is unavailable.
- [ ] Add a deliberate locale-aware public API.

### 5.2 Macro and action APIs
- [ ] Add a unified `ns.API` abstraction for macro lookup.
- [ ] Add a unified `ns.API` abstraction for macro creation and editing.
- [ ] Add a unified `ns.API` abstraction for action-slot lookup.
- [ ] Add unified placement abstractions for macros, spells, and items.

### 5.3 CVar and UI APIs
- [ ] Add an abstraction for CVar get/set operations.
- [ ] Centralize feature detection for modern and legacy APIs.
- [ ] Return explicit unsupported-feature errors.
- [ ] Mock the abstractions in standalone tests.

## Phase 6 - Spec and Macro Rebuild Behavior

### 6.1 Spec support reporting
- [ ] Mark each specialization as fully customized, base-only, leveling-fallback, or manual.
- [ ] Include support type in `/fam spec` output.
- [ ] Verify all nine class spec maps.
- [ ] Verify 27 traditional talent-tree names are valid.

### 6.2 Spec swap
- [x] Cancel or supersede stale delayed rebuild callbacks.
- [ ] Verify the active spec again after the rebuild delay.
- [x] Defer rebuild safely in combat.
- [ ] Skip rebuild when the resolved configuration fingerprint is unchanged.
- [ ] Runtime-test spec swap while in and outside combat.

### 6.3 Macro profiles
- [x] Reuse macro helper builders for mouseover, attack, stance, aura, cursor, and resurrection behavior.
- [ ] Extract friendly mouseover behavior into a reusable profile.
- [ ] Extract hostile mouseover behavior into a reusable profile.
- [ ] Extract focus-first behavior into a reusable profile.
- [ ] Extract Alt-player targeting behavior into a reusable profile.
- [x] Keep bespoke macros as custom entries in class blueprints.
- [ ] Test generated profile macros for conditions and fallbacks.

## Phase 7 - Saved Data

### 7.1 Schema migration
- [ ] Add `schemaVersion` to `ForeverAltsMacrosDB`.
- [ ] Add a migration dispatch function.
- [ ] Migrate legacy key overrides.
- [ ] Migrate legacy slot overrides.
- [ ] Migrate legacy spec overrides.
- [ ] Migrate removed or renamed settings.
- [ ] Migrate character or realm key changes safely.

### 7.2 Configuration fingerprint
- [ ] Hash class and specialization.
- [ ] Include relevant learned abilities in the fingerprint.
- [ ] Include keybindings and slot overrides.
- [ ] Include protected keys.
- [ ] Include blueprint/schema version.
- [ ] Skip macro edits and slot placements when the fingerprint is unchanged.

## Phase 8 - Tests

### 8.1 Standalone test harness
- [ ] Create a standalone Lua test runner.
- [ ] Mock the minimum WoW API surface.
- [ ] Load `ClassData.lua` with mocked namespace globals.
- [ ] Load or isolate testable portions of `Core.lua`.
- [ ] Run tests without a WoW client.

### 8.2 Core behavior tests
- [ ] Test key normalization.
- [ ] Test binding candidates.
- [ ] Test slot validation.
- [ ] Test macro usability.
- [ ] Test Druid form remapping.
- [ ] Test learned-spell pruning.
- [ ] Test spec merge behavior.
- [ ] Test macro capacity rules.

### 8.3 Character scenario tests
- [ ] Test Level 10 Paladin.
- [ ] Test Level 60 Paladin.
- [ ] Test Holy Paladin.
- [ ] Test Rogue mana behavior.
- [ ] Test full character macro pool.
- [ ] Test full account macro pool.
- [ ] Test two classes sharing a macro name.
- [ ] Test two tokens resolving to one physical slot.
- [ ] Test spec swap during combat.
- [ ] Test custom macro preservation.

### 8.4 Release verification
- [ ] Add all tests to the normal development workflow.
- [ ] Run Lua syntax checks before release.
- [ ] Run all standalone tests before release.
- [ ] Record known in-game verification items in the release checklist.

## Phase 9 - Optional UI

### 9.1 Settings surface
- [ ] Add a settings panel entry point.
- [ ] Preview the current role/key layout.
- [ ] Add key override controls.
- [ ] Add slot override controls.
- [ ] Add protected-key controls.
- [ ] Add spec override controls.
- [ ] Add auto-swap controls.

### 9.2 Action diagnostics
- [ ] Display the planned changes in severity order.
- [ ] Display dry-run results in the panel.
- [ ] Display validation failures clearly.
- [ ] Display snapshot and rollback availability.
- [ ] Keep `/fam` chat commands as the automation interface.

## Project Decisions to Preserve

- [x] Preserve semantic role-based keys.
- [x] Preserve direct learned-spell placement.
- [x] Preserve leveling and learned-spell fallbacks.
- [x] Preserve declarative `ClassData.lua` and executable `Core.lua`.
- [x] Preserve per-character key protection.
- [x] Preserve slash-command compatibility.
