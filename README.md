# ForeverAltsMacros (ForeverBarForge)

ForeverAltsMacros builds a consistent action-bar layout across your World of Warcraft Forever characters. It maps class and specialization abilities to stable, role-based keys, so a key keeps the same purpose even when the ability changes between characters.

For example, `N2` is the interrupt key across classes, while `N7` is reserved for a major defensive. Cross-class muscle-memory role slots (such as `|` for Taunt/Stealth/threat drops, `X` for mobility, `N4` for dispels, `N6` for external/burst cooldowns, and the offensive rotation cluster) are a strict priority across all 9 classes — slots without a matching class ability stay empty rather than being repurposed.

## Features

- Role-based action-bar blueprints for nine classes.
- Specialization-aware layouts, with learned-spell fallbacks for leveling characters.
- Creates and updates macros, then places macros, spells, and items on static action-bar slots.
- Key and slot overrides are account-wide; protected keys and manual specialization overrides are per character.
- Supports Blizzard bars and attempts to resolve buttons from several popular action-bar addons.
- Includes a dry run, role matrix, action-bar inspection, and cleanup commands.
- Can optionally enforce `autoPushSpellToActionBar` and rebuild after a specialization swap.

## Install

1. Download or clone this repository.
2. Create `Interface\AddOns\ForeverAltsMacros` in the WoW Forever client directory. The folder name must match the addon's TOC filename.
3. Copy the addon files from the repository root into that folder.
4. Confirm it directly contains `ForeverAltsMacros.toc`, `ClassData.lua`, `Core.lua`, `Diagnostics.lua`, `Rollback.lua`, `ServiceAPI.lua`, and `Slash.lua`.
5. Start the game or use `/reload`.
6. Run `/fam scan` to review the proposed layout before applying it.
7. Run `/fam` to create/update macros and apply the layout.

The addon's TOC declares interface `16001` and version `3.4.0` for WoW Forever.

## Commands

Commands can be entered as `/fam <command>` or `/loadmacros <command>`.

| Command | Purpose |
| --- | --- |
| `/fam` or `/fam run` | Create/update macros and build the action bars. |
| `/fam scan` | Dry run: show resolved keys, leveling adaptations, and likely replacements without applying the layout. |
| `/fam create` | Create/update learned macros without changing action bars. |
| `/fam matrix [filter]` | Show the cross-class role matrix and blueprint consistency checks. |
| `/fam bars` | Inspect detected action-bar buttons, slots, and bindings. |
| `/fam rollback` | Undo the latest managed macro/bar changes when the current state still matches the addon's snapshot. |
| `/fam adopt <macro name|all>` | Claim ownership metadata for exact pack-named macros in this class, the universal layer, or Autopilot; does not change macro bodies or claim unrelated names. |
| `/fam protect <token>` | Protect a key token on this character from being overwritten, e.g. `/fam protect F8`. |
| `/fam unprotect <token>` | Remove protection from a token. |
| `/fam protected` | List this character's protected tokens. |
| `/fam map <token> <WOW_KEY>` | Map a blueprint token to a key, e.g. `/fam map | §`. |
| `/fam slot <token> <slot>` | Pin a token to a static slot, e.g. `/fam slot SV 61`. Allowed slots: `1-72` and `145-180`. |
| `/fam spec` | Show detected specialization and whether a custom layer is defined. |
| `/fam spec <SPEC>` | Pin a specialization for this character. |
| `/fam spec auto` | Return to automatic specialization detection. |
| `/fam clean` | Remove unlearned pack macros from static bars; custom macros are not targeted. |
| `/fam reclaim` | Promote/remove this class's General overflow macros (e.g. `PAL_*`) into the Character tab when space is available. |
| `/fam autopush` | Show the current auto-push setting and enforcement status. |
| `/fam autopush off` | Enforce `autoPushSpellToActionBar = 0`. |
| `/fam autopush on` | Disable enforcement and set the CVar to `1`. |
| `/fam autoswap on` / `/fam autoswap off` | Toggle automatic action-bar rebuild after specialization swaps. |
| `/fam reset` | Clear key, slot, and specialization overrides; protected keys and auto-push settings are retained. |

## Safety and behavior

- **Preview first:** use `/fam scan` before the first apply or after changing bindings or overrides.
- **Combat lockdown:** macro creation and action placement are blocked during combat.
- **Preflight validation:** blocking key/slot collisions and missing required client APIs stop the loader before it changes macros or bars.
- **Macro ownership:** universal, character, class, and overflow ownership is tracked; conflicts block the run before mutations. If an older build left a pack-named macro untracked, use `/fam adopt <name>` or `/fam adopt all`, then rerun the loader.
- **Rollback:** the latest per-character snapshot restores only addon-managed changes that still match the recorded post-apply state. Unsupported or manually changed actions are left untouched.
- **Run status:** completed runs report success or partial failure; an unbound configured entry or failed operation makes the aggregate result unsuccessful.
- **Protected keys:** use `/fam protect <token>` for a slot that should remain under manual control.
- **Static slots only:** the loader targets slots `1-72` and `145-180`; bonus/unused slots `73-144` are excluded.
- **Spell availability:** learned-spell checks and fallback choices adapt layouts to the character's spellbook.
- **Saved settings:** key/slot overrides are account-wide; protected keys and specialization overrides are per character. Managed profiles and macro-ownership metadata are also stored in `ForeverAltsMacrosDB`. Built-in bar presets (`builtin:bars:3x12`, `builtin:bars:4x12`) are exposed via `ListProfiles("bars")`.
- **Fixed utility slots:** `25` (`Auto` macro), `26`/`27` (deduplicated `Find Herbs` / `Find Minerals`), `38` (Dwarf `Find Treasure`), and `39` (`Random Pet` macro). Slot `27` is only cleared if it currently holds a tracking spell.
- **Optional integrations:** Autopilot-related entries are part of the blueprint; the external consumable addon is not bundled here.

## Service API for UI integrations

`Core.lua` exposes `ns.API` as the addon's stateful service boundary and publishes the same table as the global `ForeverAltsMacrosAPI` for companion addons. A companion UI should read detached DTOs, send commands through this API, and subscribe to events; it should not write `ForeverAltsMacrosDB` or call macro/action-bar mutation functions directly. The current addon has no GUI frames.

- **Read state:** `GetCharacterContext()`, `ListProfiles(kind)`, `GetMergedBlueprint(classToken, specKey, opts)`, `GetMatrixReport()`, `GetBindingMap(opts)`, `GetActionBarState(opts)`, `GetRosterCapacity(classTokens, rows, columns)`, and `GetRollbackInfo(charKey)`.
- **Plan and apply:** `Plan(opts)`, `Validate(plan)`, `Apply(opts)`, `Scan(opts)`, `CleanUnlearned()`, and `Rollback()`. Command results carry structured success/error codes and details; callers do not need to parse slash-command chat output.
- **Overrides and profiles:** `SetSpecOverride`, `SetKeyOverride`, `SetSlotOverride`, `SetProtectedKey`, `AdoptMacros`, `SetAutoPush`, `SetAutoSwap`, `ResetOverrides`, `SaveLayoutOverride`, `SaveBarsProfile`, `SavePreset`, and `CopyProfile`. Layouts, bar grids, and presets are stored as managed profiles.
- **Notifications:** `Subscribe(event, callback)` and `Unsubscribe(id)` support `STATE_CHANGED`, `SPEC_CHANGED`, `PLAN_UPDATED`, `APPLY_COMPLETED`, `ROLLBACK_COMPLETED`, `LOCKDOWN_CHANGED`, and `API_READY`.
- **Load order:** a companion addon's TOC should depend on `ForeverAltsMacros`. Check `ForeverAltsMacrosAPI.IsReady()` before using the service and `ForeverAltsMacrosAPI.IsSavedVariablesReady()` before reading character/profile state. SavedVariables are initialized on `ADDON_LOADED`; UI frame creation should wait until the API is registered and SavedVariables are ready.

## Project layout

- `ClassData.lua` — roles, macro builders, class/spec blueprints, key candidates, and action-bar mappings.
- `Core.lua` — bootstrap, `ns.API` low-level WoW wrappers, `ns.Internal` shared helpers, DB/migrations, bindings, spell/macro compiler, macro manager, ownership/snapshots, spec/profiles, and loader.
- `Diagnostics.lua` — `/fam matrix`, `/fam bars`, `/fam reclaim`, `/fam clean`, `ns.API.ReclaimOverflow`, and help output.
- `Rollback.lua` — safe per-character macro, action-bar, and ownership snapshot rollback.
- `ServiceAPI.lua` — stateful `ns.API` / `ForeverAltsMacrosAPI` service boundary for companion UIs.
- `Slash.lua` — slash command dispatcher, delayed spec-swap rebuild, and addon event frame.
- `ForeverAltsMacros.toc` — WoW Forever addon metadata and file load order.

## Development

Run static analysis and the standalone Lua 5.1 regression suite from the addon directory:

```sh
luacheck . --config .luacheckrc
lua5.1 tests/run.lua
```

The same checks run on pushes and pull requests through GitHub Actions. The addon has no build step. In-game verification is still necessary for spellbook behavior, macro execution, and action-bar addon compatibility.

Repository: [github.com/nasroht/ForeverBarForge](https://github.com/nasroht/ForeverBarForge)
