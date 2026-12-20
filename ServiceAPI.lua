local _, ns = ...
local I = ns.Internal

-- Stateful service API (ns.API / ForeverAltsMacrosAPI) for companion UIs.

local BUILTIN_BARS_PRESETS = I.BUILTIN_BARS_PRESETS
local BuildLearnedSpellSet = I.BuildLearnedSpellSet
local BuiltinLayoutProfileID = I.BuiltinLayoutProfileID
local CleanUnlearnedPackMacros = I.CleanUnlearnedPackMacros
local CloneDTO = I.CloneDTO
local CopyData = I.CopyData
local DetectActiveSpec = I.DetectActiveSpec
local EmitAPIEvent = I.EmitAPIEvent
local EnsureDB = I.EnsureDB
local Err = I.Err
local FindMacroIndexInScope = I.FindMacroIndexInScope
local GetAutopilotReservedSlots = I.GetAutopilotReservedSlots
local GetCharKey = I.GetCharKey
local GetItemNameByID = I.GetItemNameByID
local GetSlotMacroName = I.GetSlotMacroName
local GetSpellNameByID = I.GetSpellNameByID
local InspectActionBars = I.InspectActionBars
local IsManaClass = I.IsManaClass
local IsValidMacroIcon = I.IsValidMacroIcon
local IsValidStaticSlot = I.IsValidStaticSlot
local MacroOwnershipKey = I.MacroOwnershipKey
local MakePrefixedName = I.MakePrefixedName
local MergeSlotsWithSpec = I.MergeSlotsWithSpec
local NormalizeSpecToken = I.NormalizeSpecToken
local NormalizeWowKey = I.NormalizeWowKey
local PrintRoleMatrix = I.PrintRoleMatrix
local ResolveBarsProfile = I.ResolveBarsProfile
local ResolveKeyTokenToSlot = I.ResolveKeyTokenToSlot
local ResolveLayoutProfile = I.ResolveLayoutProfile
local ResolveMacroOwner = I.ResolveMacroOwner
local RunLoader = I.RunLoader
local RunRollback = I.RunRollback
local SameMacroOwner = I.SameMacroOwner
local SetAutoPushCVar = I.SetAutoPushCVar
local function RunWithAPIOutput(output, callback)
    local previousQuiet = I.apiQuietOutput
    I.apiQuietOutput = output ~= "chat"
    local ok, result = pcall(callback)
    I.apiQuietOutput = previousQuiet
    if not ok then
        error(result, 0)
    end
    return result
end

local function APIError(code, detail, extra)
    local result = { success = false, code = code, detail = detail }
    if type(extra) == "table" then
        for key, value in pairs(extra) do
            result[key] = value
        end
    end
    return result
end

local function IsNonEmptyString(value)
    return type(value) == "string" and value:match("%S") ~= nil
end

local function ProfileStorageKey(kind)
    if type(kind) ~= "string" then
        return nil
    end
    local normalized = kind:lower():gsub("[%s_%-]", "")
    if normalized == "layout" or normalized == "layouts" then return "layouts" end
    if normalized == "bar" or normalized == "bars" or normalized == "bargrid" or normalized == "bargrids" then
        return "bars"
    end
    if normalized == "preset" or normalized == "presets" then return "presets" end
    return nil
end

local function IsValidProfileID(profileId)
    return IsNonEmptyString(profileId)
        and #profileId <= 80
        and profileId:match("^[%w_%.%-]+$") ~= nil
        and profileId:sub(1, 8) ~= "builtin:"
end

local function ClassSupportsSpec(classToken, specKey)
    if not specKey then
        return true
    end
    for _, candidate in ipairs(ns.CLASS_SPEC_TREES and ns.CLASS_SPEC_TREES[classToken] or {}) do
        if candidate == specKey then
            return true
        end
    end
    return false
end

local function GetBlueprintSlots(classToken, specKey, options)
    options = type(options) == "table" and options or {}
    classToken = type(classToken) == "string" and classToken:upper() or nil
    local blueprint = classToken and ns.CLASS_BLUEPRINTS and ns.CLASS_BLUEPRINTS[classToken]
    if not blueprint then
        return nil, "UNKNOWN_CLASS"
    end
    specKey = specKey and NormalizeSpecToken(specKey) or nil
    if specKey == "BASE" then
        specKey = nil
    end
    if specKey and not ClassSupportsSpec(classToken, specKey) then
        return nil, "UNKNOWN_SPEC"
    end
    local slots, usedSpecLayer
    if options.profileId or options.layoutProfileId then
        local profile, errCode = ResolveLayoutProfile(options.profileId or options.layoutProfileId, classToken)
        if not profile then
            return nil, errCode
        end
        if profile.specKey and specKey and profile.specKey ~= specKey then
            return nil, "PROFILE_SPEC_MISMATCH"
        end
        slots = profile.slots
        usedSpecLayer = profile.specKey ~= nil
        specKey = profile.specKey
    else
        slots, usedSpecLayer = MergeSlotsWithSpec(blueprint, specKey, options.includeFallback)
    end
    local copied, copyError = CopyData(slots, {})
    if copyError then
        return nil, copyError
    end
    return copied, nil, classToken, specKey, usedSpecLayer
end

function ns.API.IsReady()
    return ns.API.ready == true and ns.API.version == 1
end

function ns.API.IsSavedVariablesReady()
    return ns.API.IsReady() and ns.API.savedVariablesLoaded == true
end

function ns.API.GetCharacterContext()
    local charKey = EnsureDB()
    local characterName = UnitName("player") or "Unknown"
    local realm = (type(GetRealmName) == "function" and GetRealmName()) or "Realm"
    local _, classToken = UnitClass("player")
    local learnedSpells = BuildLearnedSpellSet()
    local autoSpec, autoSource, activeGroup, treeSplit = DetectActiveSpec(classToken, learnedSpells, true)
    local manualSpec = ForeverAltsMacrosDB.specOverrides[charKey]
    local classBlueprint = ns.CLASS_BLUEPRINTS and ns.CLASS_BLUEPRINTS[classToken]
    return {
        characterKey = charKey,
        characterName = characterName,
        realm = realm,
        classToken = classToken,
        activeSpec = manualSpec or autoSpec,
        autoSpec = autoSpec,
        specSource = manualSpec and "manual override" or autoSource,
        autoSpecSource = autoSource,
        dualSpecGroup = activeGroup,
        talentSplit = treeSplit,
        isManualSpec = manualSpec ~= nil,
        hasMana = IsManaClass(classToken),
        autopilotReserve = GetAutopilotReservedSlots(classToken),
        hasSpecBlueprint = classBlueprint ~= nil and classBlueprint.specs ~= nil,
        inCombat = type(InCombatLockdown) == "function" and InCombatLockdown() or false,
        overrides = {
            key = CloneDTO(ForeverAltsMacrosDB.keyOverrides) or {},
            slot = CloneDTO(ForeverAltsMacrosDB.slotOverrides) or {},
            spec = manualSpec,
            protectedKeys = CloneDTO(ForeverAltsMacrosDB.protectedKeys[charKey]) or {},
        },
        settings = {
            autoPushEnabled = not ForeverAltsMacrosDB.disableAutoPush,
            autoSwapEnabled = ForeverAltsMacrosDB.autoApplyOnSpecSwap,
        },
    }
end

function ns.API.ListProfiles(kind)
    local storageKey = ProfileStorageKey(kind)
    if not storageKey then
        return nil, "INVALID_PROFILE_KIND", "Use layouts, bars, or presets."
    end
    EnsureDB()
    local profiles = {}
    if storageKey == "bars" then
        for _, presetId in ipairs({ "builtin:bars:3x12", "builtin:bars:4x12" }) do
            local preset = BUILTIN_BARS_PRESETS[presetId]
            local dto = CloneDTO(preset)
            if dto then
                profiles[#profiles + 1] = dto
            end
        end
    elseif storageKey == "layouts" then
        local classTokens = {}
        for classToken in pairs(ns.CLASS_BLUEPRINTS or {}) do
            classTokens[#classTokens + 1] = classToken
        end
        table.sort(classTokens)
        for _, classToken in ipairs(classTokens) do
            profiles[#profiles + 1] = {
                id = BuiltinLayoutProfileID(classToken, nil),
                name = classToken .. " Base",
                kind = "layout",
                classToken = classToken,
                specKey = nil,
                readonly = true,
            }
            for _, specKey in ipairs(ns.CLASS_SPEC_TREES[classToken] or {}) do
                profiles[#profiles + 1] = {
                    id = BuiltinLayoutProfileID(classToken, specKey),
                    name = classToken .. " " .. specKey,
                    kind = "layout",
                    classToken = classToken,
                    specKey = specKey,
                    readonly = true,
                }
            end
        end
    end
    for id, profile in pairs(ForeverAltsMacrosDB.profiles[storageKey]) do
        local dto = CloneDTO(profile)
        dto.id = id
        dto.name = profile.name or id
        dto.kind = storageKey == "layouts" and "layout" or (storageKey == "bars" and "bars" or "preset")
        dto.readonly = false
        profiles[#profiles + 1] = dto
    end
    table.sort(profiles, function(left, right) return left.id < right.id end)
    return profiles
end

function ns.API.GetMergedBlueprint(classToken, specKey, options)
    options = type(options) == "table" and options or {}
    local slots, errCode, normalizedClass, normalizedSpec, usedSpecLayer =
        GetBlueprintSlots(classToken, specKey, options)
    if not slots then
        return nil, errCode, "The requested class, spec, or layout profile is unavailable."
    end
    return {
        classToken = normalizedClass,
        specKey = normalizedSpec,
        usedSpecLayer = usedSpecLayer,
        slots = slots,
        includesFallbackFloor = options == nil or options.includeFallback ~= false,
    }
end

function ns.API.GetMatrixReport(options)
    options = type(options) == "table" and options or {}
    if options.output == "chat" or options.filterRole or not ns.LAST_MATRIX_AUDIT then
        RunWithAPIOutput(options.output, function()
            ns.LAST_MATRIX_AUDIT = PrintRoleMatrix(options.filterRole)
        end)
    end
    local report, err = CloneDTO(ns.LAST_MATRIX_AUDIT)
    if not report then
        return nil, err.code, err.detail
    end
    return report
end

function ns.API.GetBindingMap(options)
    options = type(options) == "table" and options or {}
    local context = ns.API.GetCharacterContext()
    local classToken = options.classToken or context.classToken
    local specKey = options.specKey
    if specKey == nil and options.classToken == nil then
        specKey = context.activeSpec
    end
    local slots, errCode, normalizedClass, normalizedSpec =
        GetBlueprintSlots(classToken, specKey, options)
    if not slots then
        return nil, errCode, "The requested binding-map class, spec, or profile is unavailable."
    end
    local profileSlots
    if options.barProfileId then
        local _, slotMapOrError = ResolveBarsProfile(options.barProfileId)
        if type(slotMapOrError) ~= "table" then
            return nil, slotMapOrError or "PROFILE_NOT_FOUND", "The requested bars profile does not exist."
        end
        profileSlots = slotMapOrError
    end
    local bindingMap = {}
    local function appendBinding(slotDef, layer, kind)
        local slot, command, matched, confidence = ResolveKeyTokenToSlot(
            slotDef.key, slotDef.slot, profileSlots)
        local source = "unresolved"
        if command == "SLOT_OVERRIDE" then
            source = "slot override"
        elseif command == "BAR_PROFILE" then
            source = "bars profile"
        elseif command == "FIXED_SLOT" then
            source = "fixed slot"
        elseif slot then
            source = "binding"
        end
        bindingMap[#bindingMap + 1] = {
            token = slotDef.key,
            role = slotDef.role,
            wowBinding = command ~= "BAR_PROFILE" and type(matched) == "string" and matched or nil,
            bindingCommand = command,
            slot = slot,
            confidence = confidence or "unresolved",
            source = source,
            layer = layer,
            kind = kind or (slotDef.macro and "macro" or (slotDef.spells and "spell" or "empty")),
            specOverride = slotDef.specOverride,
            isSpecFallback = slotDef.isSpecFallback == true,
        }
    end
    for _, slotDef in ipairs(slots) do
        appendBinding(slotDef, "class")
    end
    for _, entry in ipairs(ns.GENERAL_MACROS or {}) do
        appendBinding(entry, "universal", "macro")
    end
    for _, entry in ipairs(ns.AUTOPILOT_MACROS or {}) do
        appendBinding(entry, "autopilot", "macro")
    end
    for _, entry in ipairs(ns.UNIVERSAL_SPELLS or {}) do
        appendBinding(entry, "universal", "spell")
    end
    for _, entry in ipairs(ns.UNIVERSAL_ITEMS or {}) do
        appendBinding(entry, "universal", "item")
    end
    return {
        classToken = normalizedClass,
        specKey = normalizedSpec,
        bindings = bindingMap,
    }
end

function ns.API.GetActionBarState(options)
    options = type(options) == "table" and options or {}
    if not ns.API.IsAvailable("GetActionInfo") then
        if options.output == "chat" then
            Err("UNSUPPORTED_API: GetActionInfo is unavailable.")
        end
        return nil, "UNSUPPORTED_API", "GetActionInfo is unavailable."
    end
    local actions = {}
    for slot = 1, 180 do
        if IsValidStaticSlot(slot) then
            local actionType, actionID = ns.API.GetActionInfo(slot)
            if actionType then
                local action = { slot = slot, actionType = actionType, actionID = actionID }
                if actionType == "macro" then
                    action.name = GetSlotMacroName(slot, actionID)
                elseif actionType == "spell" then
                    action.name = GetSpellNameByID(actionID)
                elseif actionType == "item" then
                    action.name = GetItemNameByID(actionID)
                end
                actions[#actions + 1] = action
            end
        end
    end
    if options.output == "chat" then
        RunWithAPIOutput("chat", InspectActionBars)
    end
    return actions
end

function ns.API.GetRosterCapacity(rosterClassTokens, gridRows, gridCols)
    if type(rosterClassTokens) ~= "table" or #rosterClassTokens == 0 then
        return nil, "INVALID_ROSTER", "Provide at least one class token."
    end
    if type(gridRows) ~= "number" or gridRows < 1 or gridRows ~= math.floor(gridRows)
        or type(gridCols) ~= "number" or gridCols < 1 or gridCols ~= math.floor(gridCols) then
        return nil, "INVALID_GRID", "Grid rows and columns must be positive integers."
    end
    local perClassCapacity = gridRows * gridCols
    local totalDemand, totalCapacity = 0, 0
    local classes, overflowTray = {}, {}
    for _, classToken in ipairs(rosterClassTokens) do
        classToken = type(classToken) == "string" and classToken:upper() or nil
        local blueprint = classToken and ns.CLASS_BLUEPRINTS and ns.CLASS_BLUEPRINTS[classToken]
        if not blueprint then
            return nil, "UNKNOWN_CLASS", "Roster includes an unknown class token."
        end
        local demandSlots = MergeSlotsWithSpec(blueprint, nil)
        local demandEntries = {}
        for _, slotDef in ipairs(demandSlots) do
            demandEntries[#demandEntries + 1] = slotDef
        end
        for _, entry in ipairs(ns.GENERAL_MACROS or {}) do demandEntries[#demandEntries + 1] = entry end
        for _, entry in ipairs(ns.AUTOPILOT_MACROS or {}) do demandEntries[#demandEntries + 1] = entry end
        for _, entry in ipairs(ns.UNIVERSAL_SPELLS or {}) do demandEntries[#demandEntries + 1] = entry end
        for _, entry in ipairs(ns.UNIVERSAL_ITEMS or {}) do demandEntries[#demandEntries + 1] = entry end
        local demand = #demandEntries
        local overflow = math.max(0, demand - perClassCapacity)
        totalDemand = totalDemand + demand
        totalCapacity = totalCapacity + perClassCapacity
        classes[#classes + 1] = {
            classToken = classToken,
            demand = demand,
            capacity = perClassCapacity,
            overflow = overflow,
        }
        for index = perClassCapacity + 1, demand do
            local slotDef = demandEntries[index]
            overflowTray[#overflowTray + 1] = {
                classToken = classToken,
                token = slotDef.key,
                role = slotDef.role,
                index = index,
            }
        end
    end
    return {
        classes = classes,
        totalDemand = totalDemand,
        totalCapacity = totalCapacity,
        totalOverflow = math.max(0, totalDemand - totalCapacity),
        overflowTray = overflowTray,
        gridRows = gridRows,
        gridCols = gridCols,
    }
end

local function SnapshotFingerprint(snapshot)
    local function canonical(value)
        if type(value) ~= "table" then
            return type(value) .. ":" .. tostring(value)
        end
        local keys = {}
        for key in pairs(value) do
            keys[#keys + 1] = key
        end
        table.sort(keys, function(left, right) return tostring(left) < tostring(right) end)
        local parts = {}
        for _, key in ipairs(keys) do
            parts[#parts + 1] = canonical(key) .. "=" .. canonical(value[key])
        end
        return "{" .. table.concat(parts, ";") .. "}"
    end
    local hash = 5381
    local serialized = canonical(snapshot)
    for index = 1, #serialized do
        hash = (hash * 33 + serialized:byte(index)) % 4294967296
    end
    return string.format("%08x", hash)
end

function ns.API.GetRollbackInfo(charKey)
    EnsureDB()
    charKey = charKey or GetCharKey()
    local snapshot = ForeverAltsMacrosDB.rollbackSnapshots[charKey]
    local macroCount = type(snapshot) == "table" and type(snapshot.macros) == "table" and #snapshot.macros or 0
    local actionCount = type(snapshot) == "table" and type(snapshot.actions) == "table" and #snapshot.actions or 0
    local ownershipCount = 0
    if type(snapshot) == "table" then
        local keys = {}
        for key in pairs(snapshot.ownersBefore or {}) do keys[key] = true end
        for key in pairs(snapshot.ownersAfter or {}) do keys[key] = true end
        for key in pairs(keys) do
            if not SameMacroOwner(snapshot.ownersBefore[key], snapshot.ownersAfter[key]) then
                ownershipCount = ownershipCount + 1
            end
        end
    end
    local inCombat = type(InCombatLockdown) == "function" and InCombatLockdown() or false
    return {
        characterKey = charKey,
        available = type(snapshot) == "table" and (macroCount + actionCount + ownershipCount > 0),
        macroChanges = macroCount,
        actionChanges = actionCount,
        ownershipChanges = ownershipCount,
        fingerprint = type(snapshot) == "table" and SnapshotFingerprint(snapshot) or nil,
        inCombat = inCombat,
        canRollback = type(snapshot) == "table" and not inCombat,
    }
end

local function EmitStateChanged(changeType, detail)
    EmitAPIEvent("STATE_CHANGED", {
        changeType = changeType,
        detail = detail,
        characterKey = GetCharKey(),
    })
end

function ns.API.AdoptMacros(nameOrAll)
    if type(nameOrAll) ~= "string" then
        return APIError("INVALID_ARGUMENT", "Provide a pack macro name or 'all'.")
    end
    local requested = nameOrAll:match("^%s*(.-)%s*$")
    if requested == "" then
        return APIError("INVALID_ARGUMENT", "Provide a pack macro name or 'all'.")
    end
    if not ns.API.IsAvailable("GetNumMacros") or not ns.API.IsAvailable("GetMacroInfo") then
        return APIError("UNSUPPORTED_API", "Macro lookup APIs are unavailable.")
    end
    EnsureDB()
    local characterKey = GetCharKey()
    local _, classToken = UnitClass("player")
    local catalog = {}
    local function addCandidate(entry, scope, storageKind)
        if type(entry) ~= "table" or entry.preserveExisting or not IsNonEmptyString(entry.name) then
            return
        end
        local candidateScope = scope or entry.scope or "character"
        local owner, ownerError = ResolveMacroOwner(entry, classToken, characterKey, storageKind)
        if not owner then
            return ownerError
        end
        local ownerKey = MacroOwnershipKey(candidateScope, entry.name,
            candidateScope == "character" and characterKey or nil)
        local candidate = catalog[ownerKey]
        if candidate and not SameMacroOwner(candidate.owner, owner) then
            candidate.ambiguous = true
        else
            catalog[ownerKey] = {
                name = entry.name,
                scope = candidateScope,
                owner = owner,
            }
        end
    end

    for _, source in ipairs(ns.GENERAL_MACROS or {}) do
        local entry = {}
        for key, value in pairs(source) do entry[key] = value end
        entry.scope = entry.scope or "general"
        entry.ownership = entry.ownership or "universal"
        addCandidate(entry)
    end
    for _, entry in ipairs(ns.AUTOPILOT_MACROS or {}) do
        addCandidate(entry)
    end

    local blueprint = ns.CLASS_BLUEPRINTS and ns.CLASS_BLUEPRINTS[classToken]
    local function addBlueprintSlots(slots)
        for _, slotDef in ipairs(slots or {}) do
            local macro = slotDef.macro
            if type(macro) == "table" then
                local entry = {}
                for key, value in pairs(macro) do entry[key] = value end
                entry.scope = entry.scope or "character"
                entry.ownership = entry.ownership
                    or (entry.scope == "general" and "class" or "character")
                entry.ownerClass = entry.ownerClass or classToken
                addCandidate(entry)
                if entry.scope == "character" then
                    local overflowName = MakePrefixedName(classToken, entry.name)
                    if overflowName ~= entry.name then
                        addCandidate({
                            name = overflowName,
                            ownerClass = entry.ownerClass,
                        }, "general", "overflow")
                    end
                end
            end
        end
    end
    if blueprint then
        addBlueprintSlots(blueprint.slots)
        for _, spec in pairs(blueprint.specs or {}) do
            addBlueprintSlots(spec.slots)
        end
    end

    local candidates = {}
    local adoptAll = requested:lower() == "all"
    local knownName = adoptAll
    for ownerKey, candidate in pairs(catalog) do
        if adoptAll or candidate.name == requested then
            knownName = true
            candidates[#candidates + 1] = { key = ownerKey, value = candidate }
        end
    end
    if not knownName then
        return APIError("NOT_PACK_MACRO",
            "Only macro names used by this class's pack, universal layer, or Autopilot can be adopted.")
    end
    table.sort(candidates, function(left, right) return left.key < right.key end)

    local adopted, alreadyTracked, skippedOwned, notFound = 0, 0, 0, 0
    local adoptedNames = {}
    for _, item in ipairs(candidates) do
        local candidate = item.value
        local index = FindMacroIndexInScope(candidate.name, candidate.scope)
        if not index then
            notFound = notFound + 1
        elseif candidate.ambiguous then
            skippedOwned = skippedOwned + 1
        else
            local currentOwner = ForeverAltsMacrosDB.macroOwnerships[item.key]
            if currentOwner then
                if SameMacroOwner(currentOwner, candidate.owner) then
                    alreadyTracked = alreadyTracked + 1
                else
                    skippedOwned = skippedOwned + 1
                end
            else
                ForeverAltsMacrosDB.macroOwnerships[item.key] = {
                    kind = candidate.owner.kind,
                    classToken = candidate.owner.classToken,
                    characterKey = candidate.owner.characterKey,
                }
                adopted = adopted + 1
                adoptedNames[#adoptedNames + 1] = candidate.name
            end
        end
    end
    if not adoptAll and adopted + alreadyTracked + skippedOwned == 0 then
        return APIError("MACRO_NOT_FOUND",
            "No matching macro exists in the pack's expected macro scope.")
    end
    if adopted > 0 then
        EmitStateChanged("macros_adopted", { names = adoptedNames, count = adopted })
    end
    return {
        success = true,
        adopted = adopted,
        alreadyTracked = alreadyTracked,
        skippedOwned = skippedOwned,
        notFound = notFound,
        names = adoptedNames,
    }
end

local function ValidateLayoutSlots(slots)
    if type(slots) ~= "table" then
        return false, "INVALID_LAYOUT", "slots must be an array"
    end
    local seenKeys = {}
    for index, slotDef in ipairs(slots) do
        if type(slotDef) ~= "table" or not IsNonEmptyString(slotDef.key) then
            return false, "INVALID_LAYOUT", "slot " .. index .. " requires a key"
        end
        if seenKeys[slotDef.key] then
            return false, "INVALID_LAYOUT", "duplicate layout key: " .. slotDef.key
        end
        seenKeys[slotDef.key] = true
        if slotDef.slot ~= nil and not IsValidStaticSlot(slotDef.slot) then
            return false, "INVALID_LAYOUT", "slot " .. slotDef.key .. " has an invalid fixed slot"
        end
        if slotDef.macro ~= nil then
            local macro = slotDef.macro
            if type(macro) ~= "table" or not IsNonEmptyString(macro.name)
                or type(macro.body) ~= "string" or #macro.name > 16 or #macro.body > 255 then
                return false, "INVALID_LAYOUT", "slot " .. slotDef.key .. " has an invalid macro"
            end
            if macro.scope ~= nil and macro.scope ~= "character" and macro.scope ~= "general" then
                return false, "INVALID_LAYOUT", "slot " .. slotDef.key .. " has an invalid macro scope"
            end
            if macro.icon ~= nil and not IsValidMacroIcon(macro.icon) then
                return false, "INVALID_LAYOUT", "slot " .. slotDef.key .. " has an invalid macro icon"
            end
        end
        if slotDef.spells ~= nil then
            if type(slotDef.spells) ~= "table" or #slotDef.spells == 0 then
                return false, "INVALID_LAYOUT", "slot " .. slotDef.key .. " has no spell candidates"
            end
            for _, spellName in ipairs(slotDef.spells) do
                if not IsNonEmptyString(spellName) then
                    return false, "INVALID_LAYOUT", "slot " .. slotDef.key .. " has an invalid spell candidate"
                end
            end
        end
        if slotDef.macro == nil and slotDef.spells == nil then
            return false, "INVALID_LAYOUT", "slot " .. slotDef.key .. " has no action"
        end
    end
    return true
end

function ns.API.SetSpecOverride(charKey, specOrNil)
    EnsureDB()
    charKey = charKey or GetCharKey()
    if not IsNonEmptyString(charKey) then
        return false, "INVALID_CHARACTER", "A character key is required."
    end
    local classToken = ForeverAltsMacrosDB.characterClasses[charKey]
    if not classToken then
        return false, "UNKNOWN_CHARACTER", "No class identity is known for " .. tostring(charKey)
    end
    local normalized
    if specOrNil ~= nil then
        normalized = NormalizeSpecToken(specOrNil)
        if not normalized or not ClassSupportsSpec(classToken, normalized) then
            return false, "INVALID_SPEC", "The requested specialization is not valid for " .. classToken
        end
    end
    if ForeverAltsMacrosDB.specOverrides[charKey] == normalized then
        return true, nil, "Specialization override is unchanged."
    end
    ForeverAltsMacrosDB.specOverrides[charKey] = normalized
    EmitAPIEvent("SPEC_CHANGED", {
        characterKey = charKey,
        classToken = classToken,
        activeSpec = normalized,
        source = normalized and "manual" or "automatic",
        deferredByCombat = charKey == GetCharKey()
            and type(InCombatLockdown) == "function" and InCombatLockdown() or false,
    })
    EmitStateChanged("spec_override_saved", { spec = normalized })
    return true, nil, normalized and ("Specialization set to " .. normalized) or "Automatic spec detection restored."
end

function ns.API.SetKeyOverride(token, wowKeyOrNil)
    EnsureDB()
    if not IsNonEmptyString(token) then
        return false, "INVALID_TOKEN", "A symbolic key token is required."
    end
    local normalized
    if wowKeyOrNil ~= nil then
        normalized = NormalizeWowKey(wowKeyOrNil)
        if normalized == "" then
            return false, "INVALID_KEY", "A non-empty WoW binding is required."
        end
    end
    if ForeverAltsMacrosDB.keyOverrides[token] == normalized then
        return true, nil, "Key override is unchanged."
    end
    ForeverAltsMacrosDB.keyOverrides[token] = normalized
    EmitStateChanged("key_override_saved", { token = token, wowKey = normalized })
    return true, nil, normalized and ("Key mapped to " .. normalized) or "Key mapping removed."
end

function ns.API.SetSlotOverride(token, slotOrNil)
    EnsureDB()
    if not IsNonEmptyString(token) then
        return false, "INVALID_TOKEN", "A symbolic key token is required."
    end
    if slotOrNil ~= nil and not IsValidStaticSlot(slotOrNil) then
        return false, "INVALID_SLOT", "Slot must be within 1-72 or 145-180."
    end
    if ForeverAltsMacrosDB.slotOverrides[token] == slotOrNil then
        return true, nil, "Slot override is unchanged."
    end
    ForeverAltsMacrosDB.slotOverrides[token] = slotOrNil
    EmitStateChanged("slot_override_saved", { token = token, slot = slotOrNil })
    return true, nil, slotOrNil and ("Slot pinned to " .. slotOrNil) or "Slot override removed."
end

function ns.API.SetProtectedKey(charKey, token, isProtected)
    EnsureDB()
    charKey = charKey or GetCharKey()
    if not IsNonEmptyString(charKey) then
        return false, "INVALID_CHARACTER", "A character key is required."
    end
    if not IsNonEmptyString(token) then
        return false, "INVALID_TOKEN", "A symbolic key token is required."
    end
    if type(isProtected) ~= "boolean" then
        return false, "INVALID_ARGUMENT", "isProtected must be a boolean."
    end
    ForeverAltsMacrosDB.protectedKeys[charKey] = ForeverAltsMacrosDB.protectedKeys[charKey] or {}
    local existing = ForeverAltsMacrosDB.protectedKeys[charKey][token] == true
    if existing == isProtected then
        return true, nil, "Protection state is unchanged."
    end
    ForeverAltsMacrosDB.protectedKeys[charKey][token] = isProtected and true or nil
    EmitStateChanged(isProtected and "key_protected" or "key_unprotected",
        { characterKey = charKey, token = token })
    return true, nil, isProtected and "Key protected." or "Key protection removed."
end

function ns.API.SetAutoPush(enabled)
    if type(enabled) ~= "boolean" then
        return false, "INVALID_ARGUMENT", "enabled must be a boolean."
    end
    local success, err = SetAutoPushCVar(enabled and "1" or "0")
    if not success then
        return false, "UNSUPPORTED_API", err
    end
    EnsureDB()
    ForeverAltsMacrosDB.disableAutoPush = not enabled
    EmitStateChanged("auto_push_changed", { enabled = enabled })
    return true, nil, "Auto-push setting saved."
end

function ns.API.SetAutoSwap(enabled)
    if type(enabled) ~= "boolean" then
        return false, "INVALID_ARGUMENT", "enabled must be a boolean."
    end
    EnsureDB()
    if ForeverAltsMacrosDB.autoApplyOnSpecSwap == enabled then
        return true, nil, "Auto-swap setting is unchanged."
    end
    ForeverAltsMacrosDB.autoApplyOnSpecSwap = enabled
    EmitStateChanged("auto_swap_changed", { enabled = enabled })
    return true, nil, "Auto-swap setting saved."
end

function ns.API.ResetOverrides(charKey)
    EnsureDB()
    charKey = charKey or GetCharKey()
    if not IsNonEmptyString(charKey) then
        return false, "INVALID_CHARACTER", "A character key is required."
    end
    ForeverAltsMacrosDB.keyOverrides = {}
    ForeverAltsMacrosDB.slotOverrides = {}
    ForeverAltsMacrosDB.specOverrides[charKey] = nil
    EmitStateChanged("overrides_reset", { characterKey = charKey })
    return true, nil, "Key, slot, and spec overrides cleared."
end

function ns.API.SaveLayoutOverride(profileId, layoutData)
    if type(profileId) == "string" and profileId:sub(1, 8) == "builtin:" then
        return false, "READONLY_PRESET", "Built-in layouts must be copied before editing."
    end
    if not IsValidProfileID(profileId) then
        return false, "INVALID_PROFILE_ID", "Use a custom profile ID containing letters, digits, dot, dash, or underscore."
    end
    if type(layoutData) ~= "table" then
        return false, "INVALID_LAYOUT", "A layout profile DTO is required."
    end
    local classToken = type(layoutData.classToken) == "string" and layoutData.classToken:upper() or nil
    local blueprint = classToken and ns.CLASS_BLUEPRINTS and ns.CLASS_BLUEPRINTS[classToken]
    if not blueprint then
        return false, "UNKNOWN_CLASS", "The layout class token is unknown."
    end
    local specKey = layoutData.specKey and NormalizeSpecToken(layoutData.specKey) or nil
    if specKey == "BASE" then
        specKey = nil
    end
    if specKey and not ClassSupportsSpec(classToken, specKey) then
        return false, "INVALID_SPEC", "The layout specialization is invalid for " .. classToken
    end
    local valid, code, detail = ValidateLayoutSlots(layoutData.slots)
    if not valid then
        return false, code, detail
    end
    local slots, copyError = CopyData(layoutData.slots, {})
    if copyError then
        return false, copyError, "Layout data must contain only plain serializable values."
    end
    EnsureDB()
    local existing = ForeverAltsMacrosDB.profiles.layouts[profileId]
    if existing and existing.readonly then
        return false, "READONLY_PRESET", "Built-in layouts must be copied before editing."
    end
    local profile = {
        id = profileId,
        kind = "layout",
        name = IsNonEmptyString(layoutData.name) and layoutData.name or profileId,
        classToken = classToken,
        specKey = specKey,
        slots = slots,
        readonly = false,
        sourceId = layoutData.sourceId or (existing and existing.sourceId),
    }
    ForeverAltsMacrosDB.profiles.layouts[profileId] = profile
    EmitStateChanged("layout_override_saved", { profileId = profileId, classToken = classToken, specKey = specKey })
    return true, nil, "Layout profile saved."
end

function ns.API.SaveBarsProfile(profileId, profileData)
    if type(profileId) == "string" and profileId:sub(1, 8) == "builtin:" then
        return false, "READONLY_PRESET", "Built-in bars profiles must be copied before editing."
    end
    if not IsValidProfileID(profileId) then
        return false, "INVALID_PROFILE_ID", "Use a custom profile ID containing letters, digits, dot, dash, or underscore."
    end
    if type(profileData) ~= "table" then
        return false, "INVALID_PROFILE", "A bars profile DTO is required."
    end
    local rows, cols = profileData.gridRows, profileData.gridCols
    if type(rows) ~= "number" or rows < 1 or rows > 36 or rows ~= math.floor(rows)
        or type(cols) ~= "number" or cols < 1 or cols > 36 or cols ~= math.floor(cols) then
        return false, "INVALID_GRID", "Grid dimensions must be integers between 1 and 36."
    end
    if type(profileData.cells) ~= "table" then
        return false, "INVALID_GRID", "cells must be an array of token/slot assignments."
    end
    local cells, seenTokens, seenSlots, seenCells = {}, {}, {}, {}
    for index, cell in ipairs(profileData.cells) do
        if type(cell) ~= "table" or not IsNonEmptyString(cell.token)
            or type(cell.row) ~= "number" or cell.row < 1 or cell.row > rows
            or cell.row ~= math.floor(cell.row)
            or type(cell.col) ~= "number" or cell.col < 1 or cell.col > cols
            or cell.col ~= math.floor(cell.col)
            or not IsValidStaticSlot(cell.slot) then
            return false, "INVALID_GRID", "Cell " .. index .. " has invalid coordinates, token, or action slot."
        end
        local cellKey = cell.row .. ":" .. cell.col
        if seenTokens[cell.token] or seenSlots[cell.slot] or seenCells[cellKey] then
            return false, "DUPLICATE_GRID_ASSIGNMENT", "Tokens, action slots, and grid cells must be unique."
        end
        seenTokens[cell.token], seenSlots[cell.slot], seenCells[cellKey] = true, true, true
        cells[#cells + 1] = {
            token = cell.token,
            row = cell.row,
            col = cell.col,
            slot = cell.slot,
        }
    end
    EnsureDB()
    local existing = ForeverAltsMacrosDB.profiles.bars[profileId]
    if existing and existing.readonly then
        return false, "READONLY_PRESET", "Built-in bars profiles must be copied before editing."
    end
    ForeverAltsMacrosDB.profiles.bars[profileId] = {
        id = profileId,
        kind = "bars",
        name = IsNonEmptyString(profileData.name) and profileData.name or profileId,
        gridRows = rows,
        gridCols = cols,
        cells = cells,
        readonly = false,
        sourceId = profileData.sourceId or (existing and existing.sourceId),
    }
    EmitStateChanged("bars_profile_saved", { profileId = profileId })
    return true, nil, "Bars profile saved."
end

function ns.API.SavePreset(profileId, presetData)
    if type(profileId) == "string" and profileId:sub(1, 8) == "builtin:" then
        return false, "READONLY_PRESET", "Built-in presets must be copied before editing."
    end
    if not IsValidProfileID(profileId) or type(presetData) ~= "table" then
        return false, "INVALID_PRESET", "A valid custom profile ID and preset DTO are required."
    end
    EnsureDB()
    local classToken = type(presetData.classToken) == "string" and presetData.classToken:upper() or nil
    if not classToken or not (ns.CLASS_BLUEPRINTS and ns.CLASS_BLUEPRINTS[classToken]) then
        return false, "UNKNOWN_CLASS", "A valid classToken is required."
    end
    if presetData.layoutProfileId then
        local layout, errCode = ResolveLayoutProfile(presetData.layoutProfileId, classToken)
        if not layout then
            return false, errCode, "The referenced layout profile is unavailable for this class."
        end
    end
    if presetData.barProfileId and not ResolveBarsProfile(presetData.barProfileId) then
        return false, "PROFILE_NOT_FOUND", "The referenced bars profile does not exist."
    end
    local existing = ForeverAltsMacrosDB.profiles.presets[profileId]
    if existing and existing.readonly then
        return false, "READONLY_PRESET", "Built-in presets must be copied before editing."
    end
    ForeverAltsMacrosDB.profiles.presets[profileId] = {
        id = profileId,
        kind = "preset",
        name = IsNonEmptyString(presetData.name) and presetData.name or profileId,
        classToken = classToken,
        layoutProfileId = presetData.layoutProfileId,
        barProfileId = presetData.barProfileId,
        readonly = false,
        sourceId = presetData.sourceId or (existing and existing.sourceId),
    }
    EmitStateChanged("preset_saved", { profileId = profileId })
    return true, nil, "Preset saved."
end

function ns.API.CopyProfile(kind, srcId, dstId)
    local storageKey = ProfileStorageKey(kind)
    if not storageKey then
        return false, "INVALID_PROFILE_KIND", "Use layouts, bars, or presets."
    end
    if not IsValidProfileID(dstId) then
        return false, "INVALID_PROFILE_ID", "Destination ID is invalid or reserved."
    end
    if srcId == dstId then
        return false, "INVALID_PROFILE_ID", "Source and destination IDs must differ."
    end
    EnsureDB()
    if ForeverAltsMacrosDB.profiles[storageKey][dstId] then
        return false, "PROFILE_EXISTS", "Choose a new destination profile ID."
    end
    local source = ForeverAltsMacrosDB.profiles[storageKey][srcId]
    if not source and storageKey == "layouts" and type(srcId) == "string" then
        local classToken = srcId:match("^builtin:layout:([A-Z]+):")
        if classToken then
            source = ResolveLayoutProfile(srcId, classToken)
        end
    elseif not source and storageKey == "bars" and type(srcId) == "string" then
        source = BUILTIN_BARS_PRESETS[srcId]
    end
    if not source then
        return false, "PROFILE_NOT_FOUND", "The source profile does not exist."
    end
    local copy, copyError = CopyData(source, {})
    if copyError then
        return false, copyError, "The source profile could not be copied."
    end
    copy.id = dstId
    copy.name = dstId
    copy.readonly = false
    copy.sourceId = srcId
    ForeverAltsMacrosDB.profiles[storageKey][dstId] = copy
    EmitStateChanged("profile_copied", { kind = storageKey, sourceId = srcId, profileId = dstId })
    return true, nil, CloneDTO(copy)
end

function ns.API.Plan(options)
    options = type(options) == "table" and options or {}
    if options.mode ~= nil and options.mode ~= "run" and options.mode ~= "create" then
        return APIError("INVALID_MODE", "Plan mode must be run or create.")
    end
    local plan = RunWithAPIOutput(options.output, function()
        RunLoader("plan", options)
        return ns.LAST_PLAN
    end)
    return CloneDTO(plan)
end

function ns.API.Validate(plan)
    if type(plan) ~= "table" or type(plan.id) ~= "number" then
        return { valid = false, code = "INVALID_PLAN", detail = "A plan DTO is required." }
    end
    if not ns.LAST_PLAN or plan.id ~= ns.LAST_PLAN.id then
        return { valid = false, code = "STALE_PLAN", detail = "Create a fresh plan before applying." }
    end
    if not ns.LAST_PLAN.validated then
        local firstError = ns.LAST_PLAN.errors and ns.LAST_PLAN.errors[1]
        return {
            valid = false,
            code = firstError and firstError.code or "PLAN_VALIDATION_FAILED",
            errors = CloneDTO(ns.LAST_PLAN.errors) or {},
        }
    end
    if (plan.mode == "run" or plan.mode == "create") and type(InCombatLockdown) ~= "function" then
        return { valid = false, code = "UNSUPPORTED_API", detail = "InCombatLockdown is unavailable." }
    end
    if (plan.mode == "run" or plan.mode == "create") and InCombatLockdown() then
        return { valid = false, code = "COMBAT_LOCKDOWN", detail = "Leave combat before applying the plan." }
    end
    return { valid = true, planId = plan.id, mode = plan.mode }
end

function ns.API.Apply(options)
    options = type(options) == "table" and options or {}
    if options.mode ~= nil and options.mode ~= "run" and options.mode ~= "create" then
        local result = APIError("INVALID_MODE", "Apply mode must be run or create.")
        ns.LAST_LOADER_RESULT = result
        EmitAPIEvent("APPLY_COMPLETED", result)
        return result
    end
    local mode = options.mode == "create" and "create" or "run"
    local planOptions = CloneDTO(options) or {}
    planOptions.mode = mode
    planOptions.output = "quiet"
    local plan = ns.API.Plan(planOptions)
    local validation = ns.API.Validate(plan)
    if not validation.valid then
        local result
        if options.output == "chat" then
            result = RunWithAPIOutput("chat", function()
                return RunLoader(mode, options)
            end)
        end
        result = result or APIError(validation.code or "PLAN_VALIDATION_FAILED",
            validation.detail or "The validated plan is not safe to apply.", { errors = validation.errors })
        ns.LAST_LOADER_RESULT = result
        EmitAPIEvent("APPLY_COMPLETED", result)
        return result
    end
    local result = RunWithAPIOutput(options.output, function()
        return RunLoader(mode, options)
    end)
    result = result or ns.LAST_LOADER_RESULT
    EmitAPIEvent("APPLY_COMPLETED", result or APIError("APPLY_FAILED", "Loader returned no result."))
    if result and result.success then
        EmitStateChanged("layout_applied", { planId = result.planId })
    end
    return CloneDTO(result)
end

function ns.API.Scan(options)
    options = type(options) == "table" and options or {}
    local result = RunWithAPIOutput(options.output, function()
        return RunLoader("scan", options)
    end)
    local response = {
        success = result and result.success == true,
        plan = CloneDTO(ns.LAST_PLAN),
        result = CloneDTO(result),
    }
    return response
end

function ns.API.CleanUnlearned(options)
    options = type(options) == "table" and options or {}
    local result = RunWithAPIOutput(options.output, CleanUnlearnedPackMacros)
    if options.output == "chat" and result and not result.success
        and result.code ~= "COMBAT_LOCKDOWN" then
        Err(tostring(result.code) .. ": " .. tostring(result.detail))
    end
    if result and result.success and result.removed > 0 then
        EmitStateChanged("unlearned_actions_cleaned", { removed = result.removed })
    end
    return CloneDTO(result)
end

function ns.API.Rollback(options)
    options = type(options) == "table" and options or {}
    local result = RunWithAPIOutput(options.output, RunRollback)
    EmitAPIEvent("ROLLBACK_COMPLETED", result)
    if result and ((result.restoredMacros or 0) + (result.restoredActions or 0)
        + (result.restoredOwnership or 0) > 0) then
        EmitStateChanged("rollback_completed", { restoredMacros = result.restoredMacros or 0 })
    end
    return CloneDTO(result)
end
