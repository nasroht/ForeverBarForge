local _, ns = ...
local I = ns.Internal

-- Safe per-character macro, action-bar, and ownership rollback.

local ActionStatesEqual = I.ActionStatesEqual
local CaptureActionState = I.CaptureActionState
local EnsureDB = I.EnsureDB
local Err = I.Err
local FindMacroIndexInScope = I.FindMacroIndexInScope
local GetSlotMacroName = I.GetSlotMacroName
local Print = I.Print
local SameMacroOwner = I.SameMacroOwner
local Warn = I.Warn
local function FindMacroMatchingState(scope, expected, preferredIndex)
    if type(expected) ~= "table" then
        return nil
    end
    local function matches(index)
        local name, icon, body = ns.API.GetMacroInfo(index)
        return name == expected.name and icon == expected.icon and body == expected.body
    end
    local maxGlobal = MAX_ACCOUNT_MACROS or 120
    local numGlobal, numChar = ns.API.GetMacroCount()
    local firstIndex, lastIndex
    if scope == "general" then
        firstIndex, lastIndex = 1, numGlobal
    else
        firstIndex, lastIndex = maxGlobal + 1, maxGlobal + numChar
    end
    if preferredIndex and preferredIndex >= firstIndex and preferredIndex <= lastIndex
        and matches(preferredIndex) then
        return preferredIndex
    end
    local matchIndex
    for index = firstIndex, lastIndex do
        if matches(index) then
            if matchIndex then
                return nil
            end
            matchIndex = index
        end
    end
    return matchIndex
end

local function IsMacroReferencedOnActionBar(name)
    if not ns.API.IsAvailable("GetActionInfo") then
        return false
    end
    local function inspect(firstSlot, lastSlot)
        for slot = firstSlot, lastSlot do
            local actionType, actionID = ns.API.GetActionInfo(slot)
            if actionType == "macro" and GetSlotMacroName(slot, actionID) == name then
                return true
            end
        end
        return false
    end
    return inspect(1, 180)
end

local function RestoreMacroChanges(changes)
    local restored, skipped = 0, 0
    for index = #changes, 1, -1 do
        local change = changes[index]
        if change.before ~= false and change.after ~= false then
            local currentIndex = FindMacroMatchingState(change.scope, change.after, change.index)
            if currentIndex then
                local previous = change.before
                ns.API.EditMacro(currentIndex, previous.name, previous.icon, previous.body)
                local name, icon, body = ns.API.GetMacroInfo(currentIndex)
                if name == previous.name and icon == previous.icon and body == previous.body then
                    restored = restored + 1
                else
                    skipped = skipped + 1
                end
            else
                skipped = skipped + 1
            end
        end
    end
    for index = #changes, 1, -1 do
        local change = changes[index]
        if change.before == false and change.after ~= false then
            local currentIndex
            if not IsMacroReferencedOnActionBar(change.after.name) then
                currentIndex = FindMacroMatchingState(change.scope, change.after, change.index)
            end
            if currentIndex then
                local previousGlobal, previousCharacter = ns.API.GetMacroCount()
                ns.API.DeleteMacro(currentIndex)
                local currentGlobal, currentCharacter = ns.API.GetMacroCount()
                local wasDeleted = change.scope == "general"
                    and currentGlobal == previousGlobal - 1 and currentCharacter == previousCharacter
                    or change.scope == "character"
                        and currentCharacter == previousCharacter - 1 and currentGlobal == previousGlobal
                if wasDeleted then
                    restored = restored + 1
                else
                    skipped = skipped + 1
                end
            else
                skipped = skipped + 1
            end
        end
    end
    return restored, skipped
end

local function FindMacroIndexForAction(action, macroChanges)
    if action.macroIndex and ns.API.GetMacroInfo(action.macroIndex) == action.name then
        return action.macroIndex
    end
    for _, change in ipairs(macroChanges or {}) do
        if change.before ~= false and change.before.name == action.name and change.scope == action.macroScope
            and ns.API.GetMacroInfo(change.index) then
            return change.index
        end
    end
    local idx = action.macroScope and FindMacroIndexInScope(action.name, action.macroScope)
    if idx then
        return idx
    end
    local generalIndex = FindMacroIndexInScope(action.name, "general")
    local characterIndex = FindMacroIndexInScope(action.name, "character")
    if generalIndex and characterIndex then
        return nil
    end
    return generalIndex or characterIndex
end

local function PickupPreviousAction(action, macroChanges)
    if action.type == "macro" then
        local macroIndex = FindMacroIndexForAction(action, macroChanges)
        if not macroIndex or type(PickupMacro) ~= "function" then
            return false
        end
        PickupMacro(macroIndex)
        return true
    elseif action.type == "spell" then
        if type(C_Spell) == "table" and type(C_Spell.PickupSpell) == "function" then
            C_Spell.PickupSpell(action.id)
            return true
        elseif type(PickupSpell) == "function" then
            PickupSpell(action.id)
            return true
        end
    elseif action.type == "item" then
        if type(C_Item) == "table" and type(C_Item.PickupItem) == "function" then
            C_Item.PickupItem(action.id)
            return true
        elseif type(PickupItem) == "function" then
            PickupItem(action.id)
            return true
        end
    end
    return false
end

local function RestoreActionChanges(changes, ready, macroChanges)
    local restored, skipped, failed = 0, 0, 0
    for index = #changes, 1, -1 do
        local change = changes[index]
        if ready[change.slot] then
            if change.before.type == "empty" then
                ClearCursor()
                PickupAction(change.slot)
                ClearCursor()
                if ActionStatesEqual(change.before, CaptureActionState(change.slot)) then
                    restored = restored + 1
                else
                    skipped = skipped + 1
                    failed = failed + 1
                end
            elseif PickupPreviousAction(change.before, macroChanges)
                and type(GetCursorInfo) == "function" and GetCursorInfo() then
                PlaceAction(change.slot)
                local restoredOk = ActionStatesEqual(change.before, CaptureActionState(change.slot))
                ClearCursor()
                if restoredOk then
                    restored = restored + 1
                else
                    skipped = skipped + 1
                    failed = failed + 1
                end
            else
                ClearCursor()
                skipped = skipped + 1
                failed = failed + 1
            end
        else
            skipped = skipped + 1
        end
    end
    return restored, skipped, failed
end

local function RestoreMacroOwnerMap(snapshot, allowRestore)
    local restored, skipped = 0, 0
    local keys = {}
    for key in pairs(snapshot.ownersBefore) do keys[key] = true end
    for key in pairs(snapshot.ownersAfter) do keys[key] = true end
    for key in pairs(keys) do
        local previous = snapshot.ownersBefore[key]
        local expected = snapshot.ownersAfter[key]
        if not ((previous == nil and expected == nil) or SameMacroOwner(previous, expected)) then
            local current = ForeverAltsMacrosDB.macroOwnerships[key]
            local isUnchanged = (expected == nil and current == nil) or SameMacroOwner(expected, current)
            if allowRestore and isUnchanged then
                if previous then
                    ForeverAltsMacrosDB.macroOwnerships[key] = {
                        kind = previous.kind,
                        classToken = previous.classToken,
                        characterKey = previous.characterKey,
                    }
                else
                    ForeverAltsMacrosDB.macroOwnerships[key] = nil
                end
                restored = restored + 1
            else
                skipped = skipped + 1
            end
        end
    end
    return restored, skipped
end

local function RunRollback()
    local charKey = EnsureDB()
    local snapshot = ForeverAltsMacrosDB.rollbackSnapshots[charKey]
    if type(snapshot) ~= "table" then
        Print("No rollback snapshot is available for " .. charKey .. ".")
        return { success = false, code = "SNAPSHOT_UNAVAILABLE", detail = "No rollback snapshot is available." }
    end
    if type(InCombatLockdown) ~= "function" or InCombatLockdown() then
        Err("Rollback requires the player to be out of combat.")
        return { success = false, code = "COMBAT_LOCKDOWN", detail = "Rollback requires leaving combat." }
    end
    local macroChanges = type(snapshot.macros) == "table" and snapshot.macros or {}
    local actionChanges = type(snapshot.actions) == "table" and snapshot.actions or {}
    local missing = {}
    local blockedReason
    local function requireFunction(name)
        if type(_G[name]) ~= "function" then
            missing[#missing + 1] = name
        end
    end
    if #macroChanges > 0 then
        requireFunction("GetNumMacros")
        requireFunction("GetMacroInfo")
        requireFunction("EditMacro")
        for _, change in ipairs(macroChanges) do
            if change.before == false then
                requireFunction("DeleteMacro")
                requireFunction("GetActionInfo")
                break
            end
        end
    end
    local readyActions = {}
    if #actionChanges > 0 then
        requireFunction("GetActionInfo")
        requireFunction("GetMacroInfo")
        requireFunction("ClearCursor")
        requireFunction("GetCursorInfo")
        requireFunction("PickupAction")
        requireFunction("PlaceAction")
        for _, change in ipairs(actionChanges) do
            local current = ns.API.IsAvailable("GetActionInfo") and CaptureActionState(change.slot) or nil
            if current and ActionStatesEqual(current, change.after) then
                local previousType = change.before.type
                if previousType == "empty" or previousType == "macro"
                    or previousType == "spell" or previousType == "item" then
                    if previousType == "macro" then
                        requireFunction("PickupMacro")
                        if ns.API.IsAvailable("GetMacroInfo")
                            and not FindMacroIndexForAction(change.before, macroChanges) then
                            blockedReason = "the previous macro for slot " .. change.slot .. " is no longer available"
                        elseif not ns.API.IsAvailable("GetMacroInfo") then
                            blockedReason = "macro lookup is unavailable"
                        end
                    elseif previousType == "spell"
                        and type(PickupSpell) ~= "function"
                        and not (type(C_Spell) == "table" and type(C_Spell.PickupSpell) == "function") then
                        missing[#missing + 1] = "spell pickup API"
                    elseif previousType == "item"
                        and type(PickupItem) ~= "function"
                        and not (type(C_Item) == "table" and type(C_Item.PickupItem) == "function") then
                        missing[#missing + 1] = "item pickup API"
                    end
                    readyActions[change.slot] = true
                else
                    blockedReason = "slot " .. change.slot .. " had an unsupported previous action type"
                end
            end
        end
    end
    if #missing > 0 then
        Err("Rollback unavailable; missing required API: " .. table.concat(missing, ", ") .. ".")
        return {
            success = false,
            code = "UNSUPPORTED_API",
            detail = "Rollback requires unavailable client APIs.",
            missingAPIs = missing,
        }
    end
    if blockedReason then
        Err("Rollback aborted without changes: " .. blockedReason .. ".")
        return { success = false, code = "ROLLBACK_UNSAFE", detail = blockedReason }
    end

    local actionRestored, actionSkipped, actionFailed =
        RestoreActionChanges(actionChanges, readyActions, macroChanges)
    if actionFailed > 0 then
        Warn(string.format(
            "Rollback paused: restored %d action slot(s), but %d could not be restored; macro changes were left untouched.",
            actionRestored, actionFailed))
        return {
            success = false,
            code = "ROLLBACK_PARTIAL",
            detail = "Action restoration failed; macro state was left untouched.",
            restoredActions = actionRestored,
            failedActions = actionFailed,
            snapshotAvailable = true,
        }
    end
    local macroRestored, macroSkipped = RestoreMacroChanges(macroChanges)
    local ownerRestored, ownerSkipped = RestoreMacroOwnerMap({
        ownersBefore = snapshot.ownersBefore or {},
        ownersAfter = snapshot.ownersAfter or {},
    }, macroSkipped == 0)
    ForeverAltsMacrosDB.rollbackSnapshots[charKey] = nil
    local skipped = macroSkipped + actionSkipped + ownerSkipped
    if skipped == 0 then
        Print(string.format("Rollback complete: restored %d macro(s), %d action slot(s), and %d ownership record(s).",
            macroRestored, actionRestored, ownerRestored))
    else
        Warn(string.format(
            "Rollback partially complete: restored %d macro(s), %d action slot(s), %d ownership record(s); skipped %d changed or unsupported item(s).",
            macroRestored, actionRestored, ownerRestored, skipped))
    end
    local result = {
        success = skipped == 0,
        restoredMacros = macroRestored,
        restoredActions = actionRestored,
        restoredOwnership = ownerRestored,
        skipped = skipped,
        snapshotAvailable = false,
    }
    if skipped > 0 then
        result.code = "ROLLBACK_PARTIAL"
    end
    return result
end

I.RunRollback = RunRollback
