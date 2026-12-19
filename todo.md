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

### 0.1 Fix specialization collision diagnostic
- [x] Replace the malformed specialization collision `string.format` expression in `Core.lua:2409`.
- [x] Verify it uses a valid Lua format string, quote style, and argument count.
- [x] Verify `Core.lua` parses with a Lua-compatible parser.
- [x] Verify `ClassData.lua` parses with a Lua-compatible parser.
- [ ] Run `/fam matrix` in-game and confirm it opens without a Lua error.

## Phase 1 - Blueprint Safety

### 1.1 Macro limits
- [x] Reject/report character macro names longer than 16 characters.
- [x] Reject/report macro bodies longer than 255 characters.
- [x] Reject/report invalid macro scope values at macro upsert and in `/fam matrix`.
- [x] Reject invalid explicit icon values; missing icons fall back to the question-mark icon.
- [x] Test rejection of overlong names/bodies and invalid scope/icon values.

### 1.2 Base blueprint validation
- [x] Detect duplicate keys in a class blueprint.
- [x] Detect duplicate roles in a class blueprint.
- [x] Detect duplicate spells in a class blueprint.
- [x] Detect missing core roles in each class's base blueprint via `/fam matrix`.
- [x] Detect invalid key and slot tokens.
- [x] Detect duplicate character-macro names with conflicting bodies across classes, duplicate base entries, and base/spec overrides.
- [x] Expose structured `/fam matrix` findings and summary independently of chat formatting.

### 1.3 Merged specialization validation
- [x] Merge and consume specialization blueprints when building the active pack.
- [x] Detect duplicate specialization overrides for the same key.
- [x] Detect invalid specialization references during manual spec selection.
- [x] Detect same-role and same-key conflicts in each merged specialization layout.
- [x] Report which duplicate specialization entry wins and explain the selection rule.
- [x] Abort apply/create before mutation when plan validation finds blocking physical-slot collisions.

### 1.4 Matrix diagnostics
- [x] Add explicit ERROR/WARNING severity and category labels to matrix findings.
- [x] Filter displayed matrix rows by role while keeping the audit cross-class.
- [x] Verify mock matrix output includes all nine classes.
- [x] Test valid and invalid manual specialization override commands.

## Phase 2 - Macro Ownership

### 2.1 Ownership model
- [ ] Define an ownership value for universal, character, class, and overflow macros.
- [x] Derive class identity for overflow macros from class-prefixed names.
- [x] Preserve legacy and class-prefixed names as lookup aliases.
- [x] Block conflicting account-wide macro updates; identical bodies may be shared.

### 2.2 Character overflow
- [x] Detect full character macro capacity before creating a macro.
- [x] Reserve capacity for required Autopilot macros.
- [x] Reuse existing matching overflow macros before creating new ones.
- [x] Refuse to overwrite a conflicting account-wide class macro body.
- [x] Report clearly when neither macro pool has capacity for an entry.

### 2.3 Spillover verification
- [x] Test a shared macro name with identical bodies on two classes.
- [x] Test a shared macro name with conflicting bodies on two classes.
- [x] Test character-pool-full overflow behavior.
- [x] Test account-pool-full behavior.
- [x] Test existing custom macro preservation.
- [x] Test conflicting account-wide body protection and class-prefixed overflow creation.

## Phase 3 - Transactional Execution

### 3.1 Plan phase
- [x] Collect the active class, specialization, learned spells, and macros.
- [x] Resolve key tokens and slot destinations during loading.
- [x] Resolve macro, spell, item, and fixed-slot entries.
- [x] Pre-resolve every layer's destination into a stable action plan before mutation.
- [x] Record resolution source and reason on each plan entry.

### 3.2 Validate phase
- [x] Check macro capacity before creating a macro.
- [x] Check resolved physical-slot collisions in the frozen action plan.
- [x] Check duplicate symbolic-key collisions in the formal plan phase.
- [ ] Check explicit macro ownership conflicts.
- [x] Check combat-lockdown requirements.
- [x] Check required WoW API availability before creating macros or placing actions.
- [x] Abort with a summary when blocking physical-slot or symbolic-key collisions exist.

### 3.3 Apply and verify
- [ ] Create or update only entries accepted by a formal validation phase.
- [x] Verify each updated macro after creation.
- [x] Verify each action-bar slot after placement.
- [x] Report partial failures explicitly and expose the aggregate loader result.
- [x] Set aggregate success false when a required operation errors or an entry is unbound.

### 3.4 Snapshot and rollback
- [ ] Capture macro and action-bar state before apply.
- [ ] Store snapshots per character.
- [ ] Add a `/fam rollback` command if the snapshot is usable.
- [ ] Limit rollback to actions previously managed by the addon.
- [ ] Test rollback after a simulated partial failure.

## Phase 4 - Key and Slot Resolution

### 4.1 Confidence model
- [x] Add exact, high, fallback, and unresolved resolution values.
- [x] Mark direct slot and fixed-slot resolution as exact.
- [x] Mark recognized Blizzard/addon button resolution as high.
- [x] Mark button-index/bar-page inference as fallback.
- [x] Report fallback use before applying; unresolved entries remain unplaced and are reported.

### 4.2 Collision detection
- [x] Detect duplicate claimed symbolic keys during loader execution.
- [x] Detect duplicate claimed physical slots during loader execution.
- [x] Validate resolved physical-slot and symbolic-key collisions in the formal plan phase.
- [x] Report both entries involved in each detected physical-slot collision.
- [x] Include both entries in symbolic-key plan collision reports.

### 4.3 Diagnostics
- [x] Print role in macro/spell dry-run resolution output.
- [x] Print blueprint token and matched WoW key candidate.
- [x] Print resolved action slot.
- [x] Print assigned macro, spell, or item in dry-run output.
- [x] Print resolution confidence and source in dry-run output.



## Phase 5 - API Compatibility

### 5.1 Spell and specialization APIs
- [x] Support modern and legacy learned-spell discovery implementations.
- [x] Support manual, talent, modern, and spell-signature specialization detection.
- [x] Support modern and legacy talent-point detection.
- [x] Use name fallback only when spell ID lookup is unavailable.
- [ ] Add a deliberate locale-aware public API.

### 5.2 Macro and action APIs
- [ ] Add a unified `ns.API` abstraction for macro lookup.
- [ ] Add a unified `ns.API` abstraction for macro creation and editing.
- [ ] Add a unified `ns.API` abstraction for action-slot lookup.
- [ ] Add unified placement abstractions for macros, spells, and items.

### 5.3 CVar and UI APIs
- [x] Add an `ns.API` abstraction for modern/legacy CVar get/set operations.
- [ ] Centralize feature detection for modern and legacy APIs.
- [x] Return explicit unsupported-feature errors for CVar access.
- [x] Mock the CVar abstraction in standalone tests.

## Phase 6 - Spec and Macro Rebuild Behavior

### 6.1 Spec support reporting
- [x] Report manual/automatic spec selection and custom-layer/base-only support in `/fam spec`.
- [x] Verify all nine class blueprints have specialization-tree maps.
- [x] Verify the 27 specialization entries are non-empty and unique within each class.

### 6.2 Spec swap
- [x] Cancel or supersede stale delayed rebuild callbacks.
- [x] Re-detect the active spec during the delayed rebuild by rebuilding from current character state.
- [x] Defer rebuild safely in combat.
- [ ] Skip rebuild when the resolved configuration fingerprint is unchanged.
- [ ] Runtime-test spec swap while in and outside combat.

### 6.3 Macro profiles
- [x] Reuse macro helper builders for mouseover, attack, stance, aura, cursor, and resurrection behavior.
- [x] Reuse `HelpMO` for friendly mouseover behavior.
- [x] Reuse `HarmMO` for hostile mouseover behavior.
- [x] Reuse `FocusHarmMO` for focus-first behavior.
- [x] Reuse `DualMO`/`HelpMO` for Alt-player targeting behavior.
- [x] Keep bespoke macros as custom entries in class blueprints.
- [x] Test generated profile macros for conditions and fallbacks.

## Phase 7 - Saved Data

### 7.1 Schema migration
- [x] Add `schemaVersion` to `ForeverAltsMacrosDB`.
- [x] Add a migration dispatch function.
- [x] Preserve legacy key overrides when adopting the pre-versioned schema.
- [x] Preserve legacy slot overrides when adopting the pre-versioned schema.
- [x] Preserve legacy spec overrides when adopting the pre-versioned schema.
- [x] Confirm tracked history has no removed/renamed settings needing migration.
- [x] Preserve existing character-realm keys; tracked history uses the same key format.

### 7.2 Configuration fingerprint
- [ ] Hash class and specialization.
- [ ] Include relevant learned abilities in the fingerprint.
- [ ] Include keybindings and slot overrides.
- [ ] Include protected keys.
- [ ] Include blueprint/schema version.
- [ ] Skip macro edits and slot placements when the fingerprint is unchanged.

## Phase 8 - Tests

### 8.1 Standalone test harness
- [x] Create a standalone Lua test runner in `tests/run.lua`.
- [x] Mock the minimum WoW API surface needed for blueprint and matrix checks.
- [x] Load `ClassData.lua` with a test namespace.
- [x] Load `Core.lua` with mocked WoW globals and run `/fam matrix`.
- [x] Run regression tests without a WoW client.

### 8.2 Core behavior tests
- [x] Test key normalization.
- [x] Test key override priority among binding candidates.
- [x] Test slot validation.
- [x] Test macro usability for known and unlearned spells.
- [x] Test Druid form remapping with live shapeshift form indices.
- [x] Test learned-spell pruning of unusable macro casts.
- [x] Test spec merge behavior and merged role/macro collision reporting.
- [x] Test macro capacity and safe class-prefixed overflow rules.

### 8.3 Character scenario tests
- [ ] Test Level 10 Paladin.
- [ ] Test Level 60 Paladin.
- [ ] Test Holy Paladin.
- [x] Test that Rogue layouts skip mana-only Autopilot macros.
- [x] Test full character macro pool.
- [x] Test full account macro pool.
- [x] Test two classes sharing a macro name and verify class-prefixed overflow isolation.
- [x] Test two tokens resolving to one physical slot.
- [x] Simulate spec-swap deferral in combat and resume after combat in the mock event harness.
- [x] Test custom macro preservation.

### 8.4 Release verification
- [x] Run tests automatically on pushes and pull requests with GitHub Actions.
- [x] Run Lua syntax checks on `Core.lua`, `ClassData.lua`, and `tests/run.lua`.
- [x] Run all current standalone tests locally before continuing.
- [x] Record known in-game verification items in the release checklist below.

### In-game release checklist
- [ ] Run `/fam matrix` and confirm it completes without Lua errors on WoW Forever.
- [ ] Run `/fam scan` on each supported class/spec and confirm key/slot resolutions and fallback warnings.
- [ ] Verify `/fam create` and `/loadmacros` preserve custom macros, protected keys, and macro-pool limits.
- [ ] Test spell learning/pruning and Druid form adaptation on representative characters.
- [ ] Test spec swaps in and out of combat, including automatic rebuild behavior.
- [ ] Confirm CVar status and toggling against the WoW Forever client APIs.

## Phase 9 - Optional in game UI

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
