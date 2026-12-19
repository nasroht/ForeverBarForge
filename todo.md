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
- [x] Define explicit universal, character, class, and overflow ownership metadata.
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
- [x] Reject conflicting planned or existing macro ownership before apply.
- [x] Check combat-lockdown requirements.
- [x] Check required WoW API availability before creating macros or placing actions.
- [x] Abort with a summary when blocking physical-slot or symbolic-key collisions exist.

### 3.3 Apply and verify
- [x] Create or update only entries accepted by full entry-shape, macro, ownership, collision, API, and combat validation.
- [x] Verify each updated macro after creation.
- [x] Verify each action-bar slot after placement.
- [x] Report partial failures explicitly and expose the aggregate loader result.
- [x] Set aggregate success false when a required operation errors or an entry is unbound.

### 3.4 Snapshot and rollback
- [x] Capture macro and planned action-slot state before apply.
- [x] Store the latest usable snapshot per character.
- [x] Add `/fam rollback` with API, combat, and snapshot-usability checks.
- [x] Limit rollback to recorded addon changes whose post-apply state still matches.
- [x] Test rollback after a simulated partial failure and preserve manually changed actions.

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
- [x] Add a unified `ns.API` abstraction for macro lookup.
- [x] Add a unified `ns.API` abstraction for macro creation and editing.
- [x] Add a unified `ns.API` abstraction for action-slot lookup.
- [x] Add unified placement abstractions for macros, spells, and items.

### 5.3 CVar and UI APIs
- [x] Add an `ns.API` abstraction
