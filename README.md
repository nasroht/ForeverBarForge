# ForeverBarForge

ForeverBarForge builds a consistent action-bar layout across your World of Warcraft Forever characters. It maps class and specialization abilities to stable, role-based keys, so a key keeps the same purpose even when the ability changes between characters.

For example, `N2` is the interrupt key across classes, while `N7` is reserved for a major defensive. Class and specialization blueprints determine which ability or macro fills each role.

## Features

- Role-based action-bar blueprints for nine classes.
- Specialization-aware layouts, with learned-spell fallbacks for leveling characters.
- Creates and updates macros, then places macros, spells, and items on static action-bar slots.
- Key and slot overrides, protected keys, and manual specialization overrides are saved per character.
- Supports Blizzard bars and attempts to resolve buttons from several popular action-bar addons.
- Includes a dry run, role matrix, action-bar inspection, and cleanup commands.
- Can optionally enforce `autoPushSpellToActionBar` and rebuild after a specialization swap.

## Install

1. Download or clone this repository.
2. Copy the `ForeverAltsMacros` addon folder into the `Interface\AddOns` directory used by your WoW Forever client.
3. Confirm the folder contains `ForeverAltsMacros.toc`, `ClassData.lua`, and `Core.lua`.
4. Start the game or use `/reload`.
5. Run `/fam scan` to review the proposed layout before applying it.
6. Run `/fam` to create/update macros and apply the layout.

The addon's TOC declares interface `16001` and version `3.2.4` for WoW Forever.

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
| `/fam protect <token>` | Protect a key token on this character from being overwritten, e.g. `/fam protect F8`. |
| `/fam unprotect <token>` | Remove protection from a token. |
| `/fam protected` | List this character's protected tokens. |
| `/fam map <token> <WOW_KEY>` | Map a blueprint token to a key, e.g. `/fam map | §`. |
| `/fam slot <token> <slot>` | Pin a token to a static slot, e.g. `/fam slot SV 61`. Allowed slots: `1-72` and `145-180`. |
| `/fam spec` | Show detected specialization and whether a custom layer is defined. |
| `/fam spec <SPEC>` | Pin a specialization for this character. |
| `/fam spec auto` | Return to automatic specialization detection. |
| `/fam clean` | Remove unlearned pack macros from static bars; custom macros are not targeted. |
| `/fam autopush` | Show the current auto-push setting and enforcement status. |
| `/fam autopush off` | Enforce `autoPushSpellToActionBar = 0`. |
| `/fam autopush on` | Disable enforcement and set the CVar to `1`. |
| `/fam autoswap on` / `/fam autoswap off` | Toggle automatic action-bar rebuild after specialization swaps. |
| `/fam reset` | Clear key, slot, and specialization overrides; protected keys and auto-push settings are retained. |

## Safety and behavior

- **Preview first:** use `/fam scan` before the first apply or after changing bindings or overrides.
- **Combat lockdown:** macro creation and action placement are blocked during combat.
- **Preflight validation:** blocking key/slot collisions and missing required client APIs stop the loader before it changes macros or bars.
- **Macro ownership:** universal, character, class, and overflow ownership is tracked; conflicting account-wide macros are not overwritten.
- **Rollback:** the latest per-character snapshot restores only addon-managed changes that still match the recorded post-apply state. Unsupported or manually changed actions are left untouched.
- **Run status:** completed runs report success or partial failure; an unbound configured entry or failed operation makes the aggregate result unsuccessful.
- **Protected keys:** use `/fam protect <token>` for a slot that should remain under manual control.
- **Static slots only:** the loader targets slots `1-72` and `145-180`; bonus/unused slots `73-144` are excluded.
- **Spell availability:** learned-spell checks and fallback choices adapt layouts to the character's spellbook.
- **Character settings:** key, slot, protection, and specialization overrides are stored per character in `ForeverAltsMacrosDB`.
- **Optional integrations:** Autopilot-related entries are part of the blueprint; the external consumable addon is not bundled here.

## Project layout

- `ClassData.lua` — roles, macro builders, class/spec blueprints, key candidates, and action-bar mappings.
- `Core.lua` — spell/spec detection, macro management, binding and slot resolution, loading, diagnostics, and slash commands.
- `ForeverAltsMacros.toc` — WoW Forever addon metadata and file load order.
- `todo.md` — project work checklist.

## Development

Run the standalone blueprint and `/fam matrix` regression checks from the repository root with Lua 5.4:

```sh
lua5.4 tests/run.lua
```

The same test command runs on pushes and pull requests through GitHub Actions. The addon has no build step. In-game verification is still necessary for spellbook behavior, macro execution, and action-bar addon compatibility.

Repository: [github.com/nasroht/ForeverBarForge](https://github.com/nasroht/ForeverBarForge)
