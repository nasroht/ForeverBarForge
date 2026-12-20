local _, ns = ...
local I = ns.Internal

-- Diagnostics, role matrix audit, overflow reclaim, and cleanup commands.

local BuildDruidFormMap = I.BuildDruidFormMap
local BuildLearnedSpellSet = I.BuildLearnedSpellSet
local BuildPackForCurrentCharacter = I.BuildPackForCurrentCharacter
local BuildSharedClassMacroSet = I.BuildSharedClassMacroSet
local CloneDTO = I.CloneDTO
local CompileMacroBodyForCharacter = I.CompileMacroBodyForCharacter
local CountAutopilotMacrosByTab = I.CountAutopilotMacrosByTab
local EmitAPIEvent = I.EmitAPIEvent
local EnsureDB = I.EnsureDB
local Err = I.Err
local FindMacroIndexInScope = I.FindMacroIndexInScope
local GetAutopilotReservedSlots = I.GetAutopilotReservedSlots
local GetCharKey = I.GetCharKey
local GetEffectiveClassCharCap = I.GetEffectiveClassCharCap
local GetSlotFromButton = I.GetSlotFromButton
local GetSlotMacroName = I.GetSlotMacroName
local IsMacroEntryUsable = I.IsMacroEntryUsable
local IsProtectedAutopilotMacro = I.IsProtectedAutopilotMacro
local IsValidMacroIcon = I.IsValidMacroIcon
local IsValidStaticSlot = I.IsValidStaticSlot
local MacroOwnershipKey = I.MacroOwnershipKey
local MakePrefixedName = I.MakePrefixedName
local MergeSlotsWithSpec = I.MergeSlotsWithSpec
local Print = I.Print
local RecordMacroOwnership = I.RecordMacroOwnership
local RemoveActionFromSlot = I.RemoveActionFromSlot
local Trim = I.Trim
local Warn = I.Warn
-- Cross-class role matrix & automated blueprint consistency audit (/fam matrix).
local function PrintRoleMatrix(filterRole)
    local classOrder = { "PALADIN", "ROGUE", "MAGE", "WARLOCK", "DRUID", "WARRIOR", "HUNTER", "PRIEST", "SHAMAN" }
    local shortClass = {
        PALADIN = "PAL",
        ROGUE = "ROG",
        MAGE = "MAG",
        WARLOCK = "WLK",
        DRUID = "DRU",
        WARRIOR = "WAR",
        HUNTER = "HUN",
        PRIEST = "PRI",
        SHAMAN = "SHA",
    }

    local keyCollisions = 0
    local missingCore = 0
    local dupSpells = 0
    local invalidMacroScopes = 0
    local invalidMacroIcons = 0
    local totalOverflow = 0
    local offRoleCount = 0
    local maxGlobal = MAX_ACCOUNT_MACROS or 120
    local maxChar = MAX_CHARACTER_MACROS or 18
    local roleMap = {}           -- role -> classToken -> label
    local globalMacroBodies = {} -- macroName -> { cls = cls, body = body }
    local coreRoles = { CC1 = true, INTERRUPT = true, DISPEL = true, DEF_PANIC = true, DEF_SHIELD = true }
    local findings = {}

    local function RecordFinding(severity, code, message, quiet)
        findings[#findings + 1] = {
            severity = severity,
            code = code,
            message = message,
        }
        if not quiet then
            Warn(message)
        end
    end

    local function DescribeSlotContent(slot)
        if slot.clear then
            return "clear"
        elseif slot.macro then
            return "macro \"" .. tostring(slot.macro.name) .. "\""
        elseif slot.spells and slot.spells[1] then
            return "spell \"" .. tostring(slot.spells[1]) .. "\""
        end
        return "empty action"
    end

    local function AuditMacroBody(macroName, body, classToken, specKey)
        local name = tostring(macroName or "<unnamed>")
        local existing = globalMacroBodies[name]
        local location = classToken .. (specKey and ("/" .. specKey) or "")
        if existing and existing.body ~= body then
            keyCollisions = keyCollisions + 1
            local existingLocation = existing.cls .. (existing.spec and ("/" .. existing.spec) or "")
            RecordFinding("ERROR", "MACRO_COLLISION",
                string.format('  [ERROR][MACRO_COLLISION] "%s" has different bodies for %s and %s!',
                    name, existingLocation, location))
        elseif not existing then
            globalMacroBodies[name] = { cls = classToken, spec = specKey, body = body }
        end
    end

    local function AuditMacroIcon(macro, classToken, specKey)
        local icon = macro.icon
        if icon ~= nil and not IsValidMacroIcon(icon) then
            invalidMacroIcons = invalidMacroIcons + 1
            RecordFinding("ERROR", "INVALID_MACRO_ICON" .. (specKey and (":" .. specKey) or ""),
                string.format("  [ERROR][INVALID_MACRO_ICON%s] %s macro \"%s\" has invalid icon value.",
                    specKey and (":" .. specKey) or "", classToken, tostring(macro.name)))
        end
    end

    for _, cls in ipairs(classOrder) do
        local bp = ns.CLASS_BLUEPRINTS and ns.CLASS_BLUEPRINTS[cls]
        if bp and bp.slots then
            local seenKeys = {}
            local seenRoles = {}
            local seenSpells = {} -- exact lowercase spell name -> first key
            local charMacroCount = 0

            for _, s in ipairs(bp.slots) do
                if seenKeys[s.key] then
                    keyCollisions = keyCollisions + 1
                    RecordFinding("ERROR", "KEY_COLLISION",
                        string.format("  [ERROR][KEY_COLLISION] %s defines key [%s] twice!", cls, s.key))
                end
                seenKeys[s.key] = true

                if s.macro then
                    local scope = s.macro.scope
                    if scope ~= nil and scope ~= "character" and scope ~= "general" then
                        invalidMacroScopes = invalidMacroScopes + 1
                        RecordFinding("ERROR", "INVALID_MACRO_SCOPE",
                            string.format("  [ERROR][INVALID_MACRO_SCOPE] %s macro \"%s\" has invalid scope \"%s\".",
                                cls, tostring(s.macro.name), tostring(scope)))
                    end
                    AuditMacroIcon(s.macro, cls)
                end

                if s.macro and (s.macro.scope or "character") == "character" then
                    charMacroCount = charMacroCount + 1
                    AuditMacroBody(s.macro.name, s.macro.body or "", cls)
                end

                if s.spells then
                    for _, spName in ipairs(s.spells) do
                        local exactKey = Trim(spName):lower()
                        if exactKey ~= "" then
                            if seenSpells[exactKey] and seenSpells[exactKey] ~= s.key then
                                dupSpells = dupSpells + 1
                                RecordFinding("WARNING", "DUPLICATE_SPELL",
                                    string.format("  [WARNING][DUPLICATE_SPELL] %s places \"%s\" on both [%s] and [%s]!",
                                        cls, spName, seenSpells[exactKey], s.key))
                            else
                                seenSpells[exactKey] = s.key
                            end
                        end
                    end
                end

                if s.role then
                    if seenRoles[s.role] then
                        keyCollisions = keyCollisions + 1
                        RecordFinding("ERROR", "ROLE_COLLISION",
                            string.format("  [ERROR][ROLE_COLLISION] %s defines role %s twice!", cls, s.role))
                    end
                    seenRoles[s.role] = true
                    roleMap[s.role] = roleMap[s.role] or {}
                    local label = s.macro and (s.macro.name .. "[M]") or (s.spells and (s.spells[1] .. "[S]")) or "-"
                    if s.offrole then
                        offRoleCount = offRoleCount + 1
                        label = label .. "*"
                    end
                    roleMap[s.role][cls] = label
                end
            end

            -- Audit all Dual Spec override tables for this class and count spec-only macros in General budget
            local specExtraMacros = 0
            if type(bp.specs) == "table" then
                local baseMacroNames = {}
                local baseSlotsByKey = {}
                for _, s in ipairs(bp.slots) do
                    if s.macro then baseMacroNames[s.macro.name] = true end
                    baseSlotsByKey[s.key] = s
                end
                for specKey, specDef in pairs(bp.specs) do
                    local specSlots = (type(specDef) == "table" and type(specDef.slots) == "table")
                        and specDef.slots or {}
                    local overrideByKey = {}
                    for _, override in ipairs(specSlots) do
                        local previous = overrideByKey[override.key]
                        if previous then
                            keyCollisions = keyCollisions + 1
                            RecordFinding("ERROR", "SPEC_OVERRIDE_COLLISION:" .. specKey,
                                string.format(
                                    "  [ERROR][SPEC_OVERRIDE_COLLISION:%s] %s key [%s] is assigned more than once: later %s wins over earlier %s.",
                                    specKey, cls, tostring(override.key), DescribeSlotContent(override),
                                    DescribeSlotContent(previous)))
                        end
                        overrideByKey[override.key] = override
                    end
                    for _, override in ipairs(specSlots) do
                        if overrideByKey[override.key] == override then
                            local baseSlot = baseSlotsByKey[override.key]
                            if baseSlot then
                                local resolution = override.clear
                                    and "the base entry is suppressed"
                                    or "the spec entry is tried first and the base entry remains as fallback"
                                RecordFinding("INFO", "SPEC_OVERRIDE:" .. specKey,
                                    string.format(
                                        "  [INFO][SPEC_OVERRIDE:%s] %s key [%s]: %s replaces %s; %s.",
                                        specKey, cls, tostring(override.key), DescribeSlotContent(override),
                                        DescribeSlotContent(baseSlot), resolution), true)
                            end
                        end
                    end
                    local mergedSpec = MergeSlotsWithSpec(bp, specKey, false)
                    local specSeenSpells = {}
                    local specSeenKeys = {}
                    local specSeenRoles = {}
                    for _, ms in ipairs(mergedSpec) do
                        if ms.key then
                            if specSeenKeys[ms.key] then
                                keyCollisions = keyCollisions + 1
                                RecordFinding("ERROR", "KEY_COLLISION:" .. specKey,
                                    string.format("  [ERROR][KEY_COLLISION:%s] %s defines key [%s] more than once after merge.",
                                        specKey, cls, ms.key))
                            else
                                specSeenKeys[ms.key] = true
                            end
                        end
                        if ms.role then
                            if specSeenRoles[ms.role] then
                                keyCollisions = keyCollisions + 1
                                RecordFinding("ERROR", "ROLE_COLLISION:" .. specKey,
                                    string.format("  [ERROR][ROLE_COLLISION:%s] %s defines role %s more than once after merge.",
                                        specKey, cls, ms.role))
                            else
                                specSeenRoles[ms.role] = true
                            end
                        end
                        if ms.macro and ms.specOverride and (ms.macro.scope or "character") == "character" then
                            AuditMacroBody(ms.macro.name, ms.macro.body or "", cls, specKey)
                        end
                        if ms.macro and ms.specOverride then
                            local scope = ms.macro.scope
                            if scope ~= nil and scope ~= "character" and scope ~= "general" then
                                invalidMacroScopes = invalidMacroScopes + 1
                                RecordFinding("ERROR", "INVALID_MACRO_SCOPE:" .. specKey,
                                    string.format("  [ERROR][INVALID_MACRO_SCOPE:%s] %s macro \"%s\" has invalid scope \"%s\".",
                                        specKey, cls, tostring(ms.macro.name), tostring(scope)))
                            end
                            AuditMacroIcon(ms.macro, cls, specKey)
                        end
                        if ms.macro and (ms.macro.scope or "character") == "character" and not baseMacroNames[ms.macro.name] then
                            baseMacroNames[ms.macro.name] = true
                            specExtraMacros = specExtraMacros + 1
                        end
                        if ms.spells then
                            for _, spName in ipairs(ms.spells) do
                                local exactKey = Trim(spName):lower()
                                if exactKey ~= "" then
                                    if specSeenSpells[exactKey] and specSeenSpells[exactKey] ~= ms.key then
                                        dupSpells = dupSpells + 1
                                        RecordFinding("WARNING", "DUPLICATE_SPELL:" .. specKey,
                                            string.format("  [WARNING][DUPLICATE_SPELL:%s] %s places \"%s\" on both [%s] and [%s]!",
                                                specKey, cls, spName, specSeenSpells[exactKey], ms.key))
                                    else
                                        specSeenSpells[exactKey] = ms.key
                                    end
                                end
                            end
                        end
                    end
                end
            end

            local classCharBudget = math.max(0, maxChar - GetAutopilotReservedSlots(cls))
            local totalClassMacros = charMacroCount + specExtraMacros
            if totalClassMacros > classCharBudget then
                totalOverflow = totalOverflow + (totalClassMacros - classCharBudget)
            end

            for roleName in pairs(coreRoles) do
                if not seenRoles[roleName] then
                    missingCore = missingCore + 1
                    RecordFinding("ERROR", "MISSING_CORE_ROLE",
                        string.format("  [ERROR][MISSING_CORE_ROLE] %s has no entry for core role %s (%s).", cls, roleName,
                            tostring(ns.ROLES[roleName])))
                end
            end
        end
    end

    local filterUpper = (type(filterRole) == "string" and filterRole ~= "") and filterRole:upper() or nil
    Print(string.format("Cross-Class Role Matrix%s (* = intentional off-role):",
        filterUpper and (" (filter: " .. filterUpper .. ")") or ""))

    for _, roleName in ipairs(ns.ROLE_ORDER or {}) do
        if not filterUpper or roleName:find(filterUpper, 1, true) then
            local parts = {}
            for _, cls in ipairs(classOrder) do
                local lbl = (roleMap[roleName] and roleMap[roleName][cls]) or "-"
                parts[#parts + 1] = shortClass[cls] .. ":" .. lbl
            end
            Print(string.format("  %-11s [%-2s] | %s", roleName, tostring(ns.ROLES[roleName] or "?"),
                table.concat(parts, " · ")))
        end
    end

    local baseGeneral = ns.GENERAL_MACROS and #ns.GENERAL_MACROS or 0
    local projectedGeneral = baseGeneral + totalOverflow
    if projectedGeneral > maxGlobal then
        RecordFinding("ERROR", "MACRO_CAPACITY",
            string.format("  [ERROR][MACRO_CAPACITY] Projected General macro usage (%d/%d) exceeds account limit!",
                projectedGeneral, maxGlobal))
    end

    local sharedSet = BuildSharedClassMacroSet()
    local sharedList = {}
    for name in pairs(sharedSet) do
        sharedList[#sharedList + 1] = name
    end
    table.sort(sharedList)
    local sharedNote = (#sharedList > 0) and (" | Char-pinned shared: " .. table.concat(sharedList, ", ")) or ""

    Print(string.format(
        "Matrix audit complete: %d collision(s), %d missing core role(s), %d duplicate spell(s), %d invalid scope(s), %d invalid icon(s), %d off-role slot(s) | Projected General: %d/%d (7 mana / 5 non-mana reserved)%s.",
        keyCollisions, missingCore, dupSpells, invalidMacroScopes, invalidMacroIcons, offRoleCount, projectedGeneral, maxGlobal, sharedNote
    ))
    local report = {
        findings = findings,
        summary = {
            collisions = keyCollisions,
            missingCoreRoles = missingCore,
            duplicateSpells = dupSpells,
            invalidMacroScopes = invalidMacroScopes,
            invalidMacroIcons = invalidMacroIcons,
            offRoleSlots = offRoleCount,
            projectedGeneralMacros = projectedGeneral,
            maxGeneralMacros = maxGlobal,
        },
    }
    ns.LAST_MATRIX_AUDIT = report
    return report
end

local function InspectActionBars()
    Print("Inspecting detected static action bars and keybindings (slots 1-72, 145-180)...")
    local getBindingKeyFn = type(GetBindingKey) == "function" and GetBindingKey or function() return nil end
    local found = 0

    for i = 1, 12 do
        local cmd = "ACTIONBUTTON" .. i
        local k1, k2 = getBindingKeyFn(cmd)
        if k1 or k2 then
            found = found + 1
            Print(string.format("  %s -> slot %d | keys: %s%s", cmd, i, tostring(k1 or "-"), k2 and (", " .. k2) or ""))
        end
    end

    for barIdx = 1, 7 do
        local info = ns.BLIZZARD_MULTIBAR_MAP[barIdx]
        if info then
            for i = 1, 12 do
                local cmd = string.format("MULTIACTIONBAR%dBUTTON%d", barIdx, i)
                local k1, k2 = getBindingKeyFn(cmd)
                local btn = _G[info.prefix .. i]
                local slot = GetSlotFromButton(btn) or (info.base + i)
                if IsValidStaticSlot(slot) and (k1 or k2) then
                    found = found + 1
                    Print(string.format("  %s -> slot %d | keys: %s%s", cmd, slot, tostring(k1 or "-"),
                        k2 and (", " .. k2) or ""))
                end
            end
        end
    end

    local prefixes = {
        "EllesmereUIActionBar",
        "EllesmereActionBar",
        "EAB_Button",
        "BT4Button",
        "ElvUI_Bar",
        "DominosActionButton",
    }
    local extraHits = {}
    for name, frame in pairs(_G) do
        if type(name) == "string" and type(frame) == "table" then
            local matchedPrefix = false
            for _, p in ipairs(prefixes) do
                if name:sub(1, #p) == p then
                    matchedPrefix = true
                    break
                end
            end
            if matchedPrefix then
                local slot = GetSlotFromButton(frame)
                if IsValidStaticSlot(slot) then
                    local cmd = "CLICK " .. name .. ":LeftButton"
                    local k1, k2 = getBindingKeyFn(cmd)
                    extraHits[#extraHits + 1] = {
                        name = name,
                        slot = slot,
                        keys = k1 and (k1 .. (k2 and (", " .. k2) or "")) or "(no CLICK keybind)",
                    }
                end
            end
        end
    end

    table.sort(extraHits, function(a, b)
        if a.slot ~= b.slot then
            return a.slot < b.slot
        end
        return a.name < b.name
    end)

    for _, hit in ipairs(extraHits) do
        found = found + 1
        Print(string.format("  %s -> slot %d | %s", hit.name, hit.slot, hit.keys))
    end

    if found == 0 then
        Warn("No bound action bar buttons found via standard Blizzard or common addon prefixes.")
    else
        Print(string.format("Found %d bound/addon action button entries.", found))
    end
end

-- Bugfix #2: Strictly cleans ONLY pack-owned unlearned macros (never removes custom user macros).
-- Audit and reclaim class-prefixed overflow macros (e.g. PAL_*, WLK_*) sitting in the General tab.
-- Reports why each entry stayed in General (untracked, unlearned, or cap full) and safely removes
-- verified General overflow copies when an unprefixed Character copy exists or room is available.
local function ReclaimOverflowMacros()
    if type(InCombatLockdown) ~= "function" then
        return { success = false, code = "UNSUPPORTED_API", detail = "InCombatLockdown is unavailable." }
    end
    if InCombatLockdown() then
        Err("Cannot reclaim macros while in combat. Leave combat and run /fam reclaim again.")
        return { success = false, code = "COMBAT_LOCKDOWN", detail = "Leave combat before reclaiming macros." }
    end
    if not ns.API.IsAvailable("GetNumMacros") or not ns.API.IsAvailable("GetMacroInfo") then
        return { success = false, code = "UNSUPPORTED_API", detail = "Macro lookup APIs are unavailable." }
    end

    local charKey = EnsureDB()
    local _, classToken = UnitClass("player")
    local prefix = (ns.CLASS_PREFIXES and ns.CLASS_PREFIXES[classToken]) or ""
    if prefix == "" then
        Print("No class prefix defined for " .. tostring(classToken) .. ".")
        return { success = true, reclaimed = 0, promoted = 0, skipped = 0 }
    end

    local learnedSpells, scannedAny = BuildLearnedSpellSet()
    local _, _, macroEntries = BuildPackForCurrentCharacter(learnedSpells)
    local druidForms = (classToken == "DRUID") and BuildDruidFormMap(learnedSpells) or nil

    -- Map prefixed overflow name -> pack entry metadata for the active character
    local packByPrefixed = {}
    for _, entry in ipairs(macroEntries) do
        if (entry.scope or "character") == "character" and not entry.preserveExisting then
            local pName = MakePrefixedName(classToken, entry.name)
            local compiledBody = CompileMacroBodyForCharacter(entry, classToken, learnedSpells, scannedAny, druidForms)
            local usable = IsMacroEntryUsable(entry, learnedSpells, scannedAny, compiledBody)
            packByPrefixed[pName] = {
                entry = entry,
                body = compiledBody,
                usable = usable,
            }
        end
    end

    local numGlobal, numChar = ns.API.GetMacroCount()
    local classCharCap = GetEffectiveClassCharCap(classToken)
    local inGeneralAP, inCharAP = CountAutopilotMacrosByTab()
    Print(string.format(
        "Reclaim audit for %s (prefix: %s | Char: %d/%d, cap: %d | Autopilot: %d Gen, %d Char)...",
        tostring(classToken), prefix, numChar, MAX_CHARACTER_MACROS or 18, classCharCap, inGeneralAP, inCharAP
    ))

    local toInspect = {}
    for i = 1, numGlobal do
        local name, icon, body = ns.API.GetMacroInfo(i)
        if type(name) == "string" and name:sub(1, #prefix) == prefix then
            toInspect[#toInspect + 1] = { index = i, name = name, icon = icon, body = body }
        end
    end

    if #toInspect == 0 then
        Print("No " .. prefix .. "* overflow macros found in the General tab.")
        return { success = true, reclaimed = 0, promoted = 0, skipped = 0 }
    end

    local reclaimed, promoted, skipped = 0, 0, 0
    -- Process from highest index down so DeleteMacro never shifts earlier indices.
    for idx = #toInspect, 1, -1 do
        local item = toInspect[idx]
        local ownerKey = MacroOwnershipKey("general", item.name, nil)
        local owner = ForeverAltsMacrosDB.macroOwnerships[ownerKey]
        local ownedByThisClass = owner
            and (owner.kind == "overflow" or owner.kind == "class")
            and owner.classToken == classToken
        local meta = packByPrefixed[item.name]

        if not ownedByThisClass then
            skipped = skipped + 1
            Warn(string.format("  [SKIP] %s — untracked or not owned by %s (run /fam adopt all first).",
                item.name, tostring(classToken)))
        elseif meta and FindMacroIndexInScope(meta.entry.name, "character") then
            if ns.API.IsAvailable("DeleteMacro") then
                ns.API.DeleteMacro(item.index)
                ForeverAltsMacrosDB.macroOwnerships[ownerKey] = nil
                reclaimed = reclaimed + 1
                Print(string.format('  [REMOVED] %s — unprefixed "%s" already exists in Character tab.',
                    item.name, meta.entry.name))
            end
        elseif not meta or not meta.usable then
            skipped = skipped + 1
            Print(string.format("  [KEEP] %s — unlearned spell or inactive spec macro (not in current usable pack).",
                item.name))
        else
            local _, curChar = ns.API.GetMacroCount()
            if curChar >= classCharCap then
                skipped = skipped + 1
                Warn(string.format("  [FULL] %s — Character cap reached (%d/%d).", item.name, curChar, classCharCap))
            else
                local icon = meta.entry.icon or item.icon or "INV_MISC_QUESTIONMARK"
                local newIdx = ns.API.CreateMacro(meta.entry.name, icon, meta.body, true)
                if newIdx then
                    RecordMacroOwnership(newIdx, "char", meta.entry, classToken, charKey)
                    if ns.API.IsAvailable("DeleteMacro") then
                        ns.API.DeleteMacro(item.index)
                        ForeverAltsMacrosDB.macroOwnerships[ownerKey] = nil
                    end
                    promoted = promoted + 1
                    reclaimed = reclaimed + 1
                    Print(string.format('  [PROMOTED] %s -> "%s" (Character tab; General copy removed).',
                        item.name, meta.entry.name))
                else
                    skipped = skipped + 1
                    Err(string.format('  [FAIL] Could not create Character macro "%s" for %s.',
                        meta.entry.name, item.name))
                end
            end
        end
    end

    Print(string.format("Reclaim complete: %d removed (%d promoted to Character), %d skipped.",
        reclaimed, promoted, skipped))
    return { success = true, reclaimed = reclaimed, promoted = promoted, skipped = skipped }
end

function ns.API.ReclaimOverflow(options)
    options = type(options) == "table" and options or {}
    local previousQuiet = I.apiQuietOutput
    I.apiQuietOutput = options.output ~= "chat"
    local ok, result = pcall(ReclaimOverflowMacros)
    I.apiQuietOutput = previousQuiet
    if not ok then
        error(result, 0)
    end
    if options.output == "chat" and result and not result.success
        and result.code ~= "COMBAT_LOCKDOWN" then
        Err(tostring(result.code) .. ": " .. tostring(result.detail))
    end
    if result and result.success and (result.reclaimed or 0) > 0 then
        EmitAPIEvent("STATE_CHANGED", {
            changeType = "overflow_reclaimed",
            detail = { reclaimed = result.reclaimed, promoted = result.promoted },
            characterKey = GetCharKey(),
        })
    end
    return CloneDTO(result)
end

local function CleanUnlearnedPackMacros()
    if type(InCombatLockdown) ~= "function" then
        return { success = false, code = "UNSUPPORTED_API", detail = "InCombatLockdown is unavailable." }
    end
    if InCombatLockdown() then
        Err("Cannot remove actions from bars while in combat. Leave combat and run /fam clean again.")
        return { success = false, code = "COMBAT_LOCKDOWN", detail = "Leave combat before cleaning actions." }
    end
    if not ns.API.IsAvailable("GetActionInfo") or type(PickupAction) ~= "function" then
        return { success = false, code = "UNSUPPORTED_API", detail = "Action lookup or removal API is unavailable." }
    end
    if type(ClearCursor) ~= "function" then
        return { success = false, code = "UNSUPPORTED_API", detail = "ClearCursor is unavailable." }
    end

    local learnedSpells, scannedAny = BuildLearnedSpellSet()
    local classToken, _, macroEntries = BuildPackForCurrentCharacter(learnedSpells)
    local druidForms = (classToken == "DRUID") and BuildDruidFormMap(learnedSpells) or nil
    local learnedMacroNames = {}
    local unlearnedMacroNames = {}

    for _, entry in ipairs(macroEntries) do
        if not entry.preserveExisting then
            local compiledBody = CompileMacroBodyForCharacter(entry, classToken, learnedSpells, scannedAny, druidForms)
            local usable = IsMacroEntryUsable(entry, learnedSpells, scannedAny, compiledBody)
            local targetSet = usable and learnedMacroNames or unlearnedMacroNames
            targetSet[entry.name] = true
            local prefixed = MakePrefixedName(classToken, entry.name)
            targetSet[prefixed] = true
            if type(entry.legacyNames) == "table" then
                for _, alias in ipairs(entry.legacyNames) do
                    targetSet[alias] = true
                end
            end
        end
    end

    local removed = 0
    for slot = 1, 180 do
        if IsValidStaticSlot(slot) and ns.API.IsAvailable("GetActionInfo") then
            local actionType, actionId = ns.API.GetActionInfo(slot)
            if actionType == "macro" then
                local macroName = GetSlotMacroName(slot, actionId)
                if not IsProtectedAutopilotMacro(macroName)
                    and not learnedMacroNames[macroName]
                    and unlearnedMacroNames[macroName] then
                    if RemoveActionFromSlot(slot) then
                        removed = removed + 1
                        Print(string.format("  Removed unlearned pack macro \"%s\" from slot %d.", tostring(macroName),
                            slot))
                    end
                end
            end
        end
    end

    Print(string.format("Clean complete: removed %d unlearned pack macro(s) from static bars (custom macros untouched).",
        removed))
    return { success = true, removed = removed }
end

local function PrintHelp()
    Print("Commands (/loadmacros or /fam):")
    Print("  /fam                     4-layer bar build: [M] Macros -> [A] Autopilot -> [S] Spells -> [I] Items")
    Print("  /fam scan                Dry-run: show resolved keys, leveling adaptations & 'would replace' diffs")
    Print("  /fam matrix [filter]     Print cross-class role matrix & check for key/role collisions")
    Print(
        "  /fam protect <token>     Protect a key on this character so /fam never overwrites it (e.g. /fam protect F8)")
    Print("  /fam unprotect <token>   Remove protection from a key on this character")
    Print("  /fam protected           List protected keys for this character")
    Print("  /fam clean               Remove unlearned pack macros from static bars (never touches custom macros)")
    Print("  /fam reclaim             Promote/remove this class's General overflow macros (e.g. PAL_*) into Character tab")
    Print("  /fam create              Create/update learned macros only (do not touch action bars)")
    Print("  /fam bars                Inspect detected Blizzard/Ellesmere/addon bar buttons & keybinds")
    Print("  /fam adopt <name|all>    Claim untracked macros with names used by this class's pack")
    Print("  /fam map <tok> <key>     Map blueprint token (e.g. |, \\, +) to a WoW key")
    Print("  /fam spec [auto|<SPEC>]  Show detected spec or override active spec (e.g. /fam spec HOLY)")
    Print("  /fam autopush [on|off]   Optionally enforce autoPushSpellToActionBar 0 on login & spec swaps")
    Print("  /fam autoswap [on|off]   Optionally auto-rebuild bars 2s after a Dual Spec swap")
    Print("  /fam rollback            Undo the most recent managed macro/bar changes when state still matches")
    Print("  /fam slot <tok> <slot>   Pin blueprint token directly to a static slot (1..72 or 145..180)")
    Print("  /fam reset               Clear all saved key/slot/spec overrides (keeps protected keys & autopush)")
end

I.PrintRoleMatrix = PrintRoleMatrix
I.InspectActionBars = InspectActionBars
I.ReclaimOverflowMacros = ReclaimOverflowMacros
I.CleanUnlearnedPackMacros = CleanUnlearnedPackMacros
I.PrintHelp = PrintHelp
