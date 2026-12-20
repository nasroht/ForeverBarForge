local _, ns = ...

local PREFIX        = "|cff33ff99[ForeverAltsMacros]|r "
local WARN_PREFIX   = "|cffffaa00[ForeverAltsMacros]|r "
local ERR_PREFIX    = "|cffff4444[ForeverAltsMacros]|r "

ns.API = type(ns.API) == "table" and ns.API or {}
ns.API.version = 1
ns.API.ready = false
ns.API.savedVariablesLoaded = false
if _G.ForeverAltsMacrosAPI ~= nil and _G.ForeverAltsMacrosAPI ~= ns.API then
    error("Global API name ForeverAltsMacrosAPI is already in use.")
end
_G.ForeverAltsMacrosAPI = ns.API

ns.Internal = type(ns.Internal) == "table" and ns.Internal or {}
ns.Internal.apiQuietOutput = false
local apiEventSubscribers = {}
local apiSubscriptionSequence = 0

local function RequireClientAPI(name)
    local api = _G[name]
    if type(api) ~= "function" then
        error("Required WoW API unavailable: " .. name, 3)
    end
    return api
end

function ns.API.IsAvailable(name)
    return type(_G[name]) == "function"
end

function ns.API.GetMacroCount()
    return RequireClientAPI("GetNumMacros")()
end

function ns.API.GetMacroInfo(index)
    return RequireClientAPI("GetMacroInfo")(index)
end

function ns.API.FindMacroIndex(name, scope)
    if type(name) ~= "string" or name == "" then
        return nil
    end
    if scope == nil and ns.API.IsAvailable("GetMacroIndexByName") then
        local index = GetMacroIndexByName(name)
        if index and index > 0 then
            return index
        end
    end

    local numGlobal, numCharacter = ns.API.GetMacroCount()
    local maxGlobal = MAX_ACCOUNT_MACROS or 120
    if scope ~= nil and scope ~= "character" and scope ~= "char" and scope ~= "general" then
        return nil, "invalid macro scope: " .. tostring(scope)
    end
    local function findInRange(firstIndex, lastIndex)
        for index = firstIndex, lastIndex do
            if ns.API.GetMacroInfo(index) == name then
                return index
            end
        end
    end
    if scope == "character" or scope == "char" then
        return findInRange(maxGlobal + 1, maxGlobal + numCharacter)
    elseif scope == "general" then
        return findInRange(1, numGlobal)
    end
    return findInRange(1, numGlobal) or findInRange(maxGlobal + 1, maxGlobal + numCharacter)
end

function ns.API.CreateMacro(name, icon, body, perCharacter)
    return RequireClientAPI("CreateMacro")(name, icon, body, perCharacter)
end

function ns.API.EditMacro(index, name, icon, body)
    return RequireClientAPI("EditMacro")(index, name, icon, body)
end

function ns.API.DeleteMacro(index)
    return RequireClientAPI("DeleteMacro")(index)
end

function ns.API.GetActionInfo(slot)
    return RequireClientAPI("GetActionInfo")(slot)
end

function ns.API.GetActionText(slot)
    if not ns.API.IsAvailable("GetActionText") then
        return nil
    end
    return GetActionText(slot)
end

local function Print(msg)
    if ns.Internal.apiQuietOutput then
        return
    end
    DEFAULT_CHAT_FRAME:AddMessage(PREFIX .. tostring(msg))
end

local function Warn(msg)
    if ns.Internal.apiQuietOutput then
        return
    end
    DEFAULT_CHAT_FRAME:AddMessage(WARN_PREFIX .. tostring(msg))
end

local function Err(msg)
    if ns.Internal.apiQuietOutput then
        return
    end
    DEFAULT_CHAT_FRAME:AddMessage(ERR_PREFIX .. tostring(msg))
end

local function CopyData(value, seen)
    if type(value) ~= "table" then
        if value == nil or type(value) == "string" or type(value) == "number" or type(value) == "boolean" then
            return value
        end
        return nil, "INVALID_DATA_VALUE"
    end
    if seen[value] then
        return nil, "CYCLIC_DATA"
    end
    seen[value] = true
    local copy = {}
    for key, child in pairs(value) do
        if type(key) ~= "string" and type(key) ~= "number" then
            seen[value] = nil
            return nil, "INVALID_DATA_KEY"
        end
        local childCopy, errCode = CopyData(child, seen)
        if errCode then
            seen[value] = nil
            return nil, errCode
        end
        copy[key] = childCopy
    end
    seen[value] = nil
    return copy
end

local function CloneDTO(value)
    local copy, errCode = CopyData(value, {})
    if errCode then
        return nil, { code = errCode, detail = "Data could not be copied safely." }
    end
    return copy
end

local function EmitAPIEvent(eventName, payload)
    local subscriptions = {}
    for id, subscription in pairs(apiEventSubscribers) do
        if subscription.event == eventName then
            subscriptions[#subscriptions + 1] = { id = id, callback = subscription.callback }
        end
    end
    for _, subscription in ipairs(subscriptions) do
        if apiEventSubscribers[subscription.id] then
            local ok, err = pcall(subscription.callback, eventName, CloneDTO(payload) or {})
            if not ok then
                local detail = string.format("API event subscriber %d failed for %s: %s",
                    subscription.id, eventName, tostring(err))
                ns.API.lastEventError = { event = eventName, subscriptionId = subscription.id, detail = detail }
                DEFAULT_CHAT_FRAME:AddMessage(ERR_PREFIX .. detail)
            end
        end
    end
end

function ns.API.Subscribe(eventName, callback)
    if type(eventName) ~= "string" or eventName == "" then
        return nil, "INVALID_ARGUMENT", "event name must be a non-empty string"
    end
    if type(callback) ~= "function" then
        return nil, "INVALID_ARGUMENT", "callback must be a function"
    end
    apiSubscriptionSequence = apiSubscriptionSequence + 1
    apiEventSubscribers[apiSubscriptionSequence] = {
        event = eventName,
        callback = callback,
    }
    return apiSubscriptionSequence
end

function ns.API.Unsubscribe(subscriptionId)
    if type(subscriptionId) ~= "number" or not apiEventSubscribers[subscriptionId] then
        return false, "NOT_SUBSCRIBED", "subscription ID is not active"
    end
    apiEventSubscribers[subscriptionId] = nil
    return true
end

local function GetCharKey()
    local name = UnitName("player") or "Unknown"
    local realm = (type(GetRealmName) == "function" and GetRealmName()) or "Realm"
    return name .. "-" .. realm
end

local CURRENT_DB_SCHEMA_VERSION = 3
local DB_MIGRATIONS = {
    [0] = function(db)
        db.keyOverrides = type(db.keyOverrides) == "table" and db.keyOverrides or {}
        db.slotOverrides = type(db.slotOverrides) == "table" and db.slotOverrides or {}
        db.protectedKeys = type(db.protectedKeys) == "table" and db.protectedKeys or {}
        db.specOverrides = type(db.specOverrides) == "table" and db.specOverrides or {}
        if type(db.disableAutoPush) ~= "boolean" then
            db.disableAutoPush = false
        end
        if type(db.autoApplyOnSpecSwap) ~= "boolean" then
            db.autoApplyOnSpecSwap = false
        end
    end,
    [1] = function(db)
        db.macroOwnerships = type(db.macroOwnerships) == "table" and db.macroOwnerships or {}
        db.rollbackSnapshots = type(db.rollbackSnapshots) == "table" and db.rollbackSnapshots or {}
    end,
    [2] = function(db)
        db.profiles = type(db.profiles) == "table" and db.profiles or {}
        db.profiles.layouts = type(db.profiles.layouts) == "table" and db.profiles.layouts or {}
        db.profiles.bars = type(db.profiles.bars) == "table" and db.profiles.bars or {}
        db.profiles.presets = type(db.profiles.presets) == "table" and db.profiles.presets or {}
        db.characterClasses = type(db.characterClasses) == "table" and db.characterClasses or {}
    end,
}

local function MigrateSavedVariables()
    if type(ForeverAltsMacrosDB) ~= "table" then
        ForeverAltsMacrosDB = {}
    end
    local version = tonumber(ForeverAltsMacrosDB.schemaVersion)
    if not version or version < 0 or version ~= math.floor(version) then
        version = 0
    end
    while version < CURRENT_DB_SCHEMA_VERSION do
        local migration = DB_MIGRATIONS[version]
        if not migration then
            Err(string.format("No SavedVariables migration exists from schema version %d.", version))
            return
        end
        migration(ForeverAltsMacrosDB)
        version = version + 1
        ForeverAltsMacrosDB.schemaVersion = version
    end
end

local function EnsureDB()
    MigrateSavedVariables()
    if type(ForeverAltsMacrosDB) ~= "table" then
        ForeverAltsMacrosDB = {}
    end
    if type(ForeverAltsMacrosDB.keyOverrides) ~= "table" then
        ForeverAltsMacrosDB.keyOverrides = {}
    end
    if type(ForeverAltsMacrosDB.slotOverrides) ~= "table" then
        ForeverAltsMacrosDB.slotOverrides = {}
    end
    if type(ForeverAltsMacrosDB.protectedKeys) ~= "table" then
        ForeverAltsMacrosDB.protectedKeys = {}
    end
    if type(ForeverAltsMacrosDB.specOverrides) ~= "table" then
        ForeverAltsMacrosDB.specOverrides = {}
    end
    if type(ForeverAltsMacrosDB.macroOwnerships) ~= "table" then
        ForeverAltsMacrosDB.macroOwnerships = {}
    end
    if type(ForeverAltsMacrosDB.rollbackSnapshots) ~= "table" then
        ForeverAltsMacrosDB.rollbackSnapshots = {}
    end
    if type(ForeverAltsMacrosDB.profiles) ~= "table" then
        ForeverAltsMacrosDB.profiles = { layouts = {}, bars = {}, presets = {} }
    end
    for _, profileKind in ipairs({ "layouts", "bars", "presets" }) do
        if type(ForeverAltsMacrosDB.profiles[profileKind]) ~= "table" then
            ForeverAltsMacrosDB.profiles[profileKind] = {}
        end
    end
    if type(ForeverAltsMacrosDB.characterClasses) ~= "table" then
        ForeverAltsMacrosDB.characterClasses = {}
    end
    if type(ForeverAltsMacrosDB.disableAutoPush) ~= "boolean" then
        ForeverAltsMacrosDB.disableAutoPush = false
    end
    if type(ForeverAltsMacrosDB.autoApplyOnSpecSwap) ~= "boolean" then
        ForeverAltsMacrosDB.autoApplyOnSpecSwap = false
    end
    local charKey = GetCharKey()
    if type(UnitClass) == "function" then
        local _, classToken = UnitClass("player")
        if type(classToken) == "string" and classToken ~= "" then
            ForeverAltsMacrosDB.characterClasses[charKey] = classToken
        end
    end
    if type(ForeverAltsMacrosDB.protectedKeys[charKey]) ~= "table" then
        ForeverAltsMacrosDB.protectedKeys[charKey] = {}
    end
    return charKey
end

-- Optional autoPushSpellToActionBar CVar enforcement (prevents spec swaps / training from cluttering free slots).
function ns.API.GetCVar(name)
    local lastError
    if type(C_CVar) == "table" and type(C_CVar.GetCVar) == "function" then
        local ok, val = pcall(C_CVar.GetCVar, name)
        if ok and val ~= nil then
            return tostring(val)
        elseif not ok then
            lastError = tostring(val)
        end
    end
    if type(GetCVar) == "function" then
        local ok, val = pcall(GetCVar, name)
        if ok and val ~= nil then
            return tostring(val)
        elseif not ok then
            lastError = tostring(val)
        end
    end
    if lastError then
        return nil, "CVar read failed: " .. lastError
    end
    return nil, "unsupported feature: no CVar read API is available"
end

function ns.API.SetCVar(name, value)
    local strValue = tostring(value)
    local lastError
    if type(C_CVar) == "table" and type(C_CVar.SetCVar) == "function" then
        local ok, err = pcall(C_CVar.SetCVar, name, strValue)
        if ok then
            return true
        end
        lastError = tostring(err)
    end
    if type(SetCVar) == "function" then
        local ok, err = pcall(SetCVar, name, strValue)
        if ok then
            return true
        end
        lastError = tostring(err)
    end
    if lastError then
        return false, "CVar write failed: " .. lastError
    end
    return false, "unsupported feature: no CVar write API is available"
end

local function GetAutoPushCVar()
    return ns.API.GetCVar("autoPushSpellToActionBar")
end

local function SetAutoPushCVar(value)
    return ns.API.SetCVar("autoPushSpellToActionBar", value)
end

local function EnforceAutoPushSetting(quiet)
    EnsureDB()
    if not ForeverAltsMacrosDB.disableAutoPush then
        return false
    end
    local cur, readError = GetAutoPushCVar()
    if cur == nil then
        if not quiet then
            Warn(readError)
        end
        return false, readError
    end
    if cur ~= "0" then
        local success, setError = SetAutoPushCVar("0")
        if success then
            if not quiet then
                Print("Enforced autoPushSpellToActionBar = 0 (free action bar slots protected).")
            end
            return true
        end
        if not quiet then
            Warn(setError)
        end
        return false, setError
    end
    return false
end

-- Valid static slots: Bars 1-6 (1..72) and MultiBars 5-7 (145..180).
-- Excludes Bonus Action Bars (73..120) and unused slots (121..144).
local function IsValidStaticSlot(slot)
    if type(slot) ~= "number" or slot ~= math.floor(slot) then
        return false
    end
    return (slot >= 1 and slot <= 72) or (slot >= 145 and slot <= 180)
end

local function IsProtectedKey(keyToken)
    local charKey = EnsureDB()
    return ForeverAltsMacrosDB.protectedKeys[charKey][keyToken] == true
end

local MACRO_OWNERSHIP_KINDS = {
    universal = true,
    character = true,
    class = true,
    overflow = true,
}

local function MacroOwnershipKey(scope, name, characterKey)
    if scope == "character" then
        return scope .. ":" .. tostring(characterKey or "") .. ":" .. name
    end
    return scope .. ":" .. name
end

local function ResolveMacroOwner(entry, classToken, characterKey, storageKind)
    local kind = storageKind or entry.ownership
        or (entry.scope == "general" and "universal" or "character")
    if not MACRO_OWNERSHIP_KINDS[kind] then
        return nil, "invalid ownership metadata"
    end
    local owner = { kind = kind }
    if kind == "class" or kind == "overflow" then
        owner.classToken = entry.ownerClass or classToken
        if type(owner.classToken) ~= "string" or owner.classToken == "" then
            return nil, "class ownership requires a class identity"
        end
    elseif kind == "character" then
        owner.characterKey = entry.ownerCharacter or characterKey
        owner.classToken = entry.ownerClass
        if type(owner.characterKey) ~= "string" or owner.characterKey == "" then
            return nil, "character ownership requires a character identity"
        end
    end
    return owner
end

local function SameMacroOwner(left, right)
    return type(left) == "table" and type(right) == "table"
        and left.kind == right.kind
        and left.classToken == right.classToken
        and left.characterKey == right.characterKey
end

-- Uppercase only ASCII letters so UTF-8 keys like "§" or "½" stay intact.
local function NormalizeWowKey(key)
    if type(key) ~= "string" then
        return ""
    end
    local trimmed = key:match("^%s*(.-)%s*$")
    return (trimmed:gsub("%l", string.upper))
end

local function GetPageFromButton(btn)
    if type(btn.GetAttribute) == "function" then
        local okPage, p = pcall(btn.GetAttribute, btn, "actionpage")
        if okPage and type(p) == "number" and p >= 1 then
            return p
        end
    end

    if type(btn.GetParent) == "function" then
        local parent = btn:GetParent()
        if type(parent) == "table" then
            if type(parent.GetAttribute) == "function" then
                local okParentPage, pp = pcall(parent.GetAttribute, parent, "actionpage")
                if okParentPage and type(pp) == "number" and pp >= 1 then
                    return pp
                end
            end
            if type(parent.actionPage) == "number" and parent.actionPage >= 1 then
                return parent.actionPage
            end
            if type(parent.barPage) == "number" and parent.barPage >= 1 then
                return parent.barPage
            end
        end
    end

    return nil
end

local function GetSlotFromButton(btn)
    if type(btn) ~= "table" then
        return nil
    end

    -- 1. Blizzard ActionBarButtonMixin / EllesmereUI / Dominos
    if type(btn.CalculateAction) == "function" then
        local ok, slot = pcall(btn.CalculateAction, btn)
        if ok and IsValidStaticSlot(slot) then
            return slot, "high"
        end
    end

    -- 2. Button ID + bar page (EllesmereUI clears explicit "action" attrs on Bars 1-8)
    if type(btn.GetID) == "function" then
        local okId, id = pcall(btn.GetID, btn)
        if okId and type(id) == "number" and id >= 1 and id <= 12 then
            local page = GetPageFromButton(btn)
            if page then
                local slot = id + (page - 1) * 12
                if IsValidStaticSlot(slot) then
                    return slot, "fallback"
                end
            end
        end
    end

    -- 3. LibActionButton-1.0 (Bartender4, ElvUI, etc.)
    if type(btn.GetAction) == "function" then
        local ok, actionType, actionId = pcall(btn.GetAction, btn)
        if ok and actionType == "action" and IsValidStaticSlot(actionId) then
            return actionId, "high"
        end
    end

    -- 4. LibActionButton-1.0 internal state
    if IsValidStaticSlot(btn._state_action) then
        return btn._state_action, "high"
    end

    -- 5. Blizzard ActionButton / EllesmereUIActionBars
    if IsValidStaticSlot(btn.action) then
        return btn.action, "high"
    end

    -- 6. Fallback: SecureActionButtonTemplate explicit "action" attribute
    if type(btn.GetAttribute) == "function" then
        local ok, attrAction = pcall(btn.GetAttribute, btn, "action")
        if ok and IsValidStaticSlot(attrAction) then
            return attrAction, "high"
        end
    end

    return nil
end

local function ResolveBindingCommandToSlot(cmd)
    if type(cmd) ~= "string" or cmd == "" then
        return nil
    end

    -- Static Main Action Bar 1 (permanently locked to slots 1..12)
    local bar1Idx = cmd:match("^ACTIONBUTTON(%d+)$")
    if bar1Idx then
        local n = tonumber(bar1Idx)
        if n and n >= 1 and n <= 12 then
            local btn = _G["ActionButton" .. n]
            local slot, confidence = GetSlotFromButton(btn)
            if slot and slot >= 1 and slot <= 12 then
                return slot, confidence or "high"
            end
            return n, "fallback"
        end
    end

    -- Blizzard MultiActionBars (MULTIACTIONBAR1BUTTON1 .. MULTIACTIONBAR7BUTTON12)
    local multiBarIdx, multiBtnIdx = cmd:match("^MULTIACTIONBAR(%d+)BUTTON(%d+)$")
    if multiBarIdx and multiBtnIdx then
        local bIdx = tonumber(multiBarIdx)
        local nIdx = tonumber(multiBtnIdx)
        local barInfo = ns.BLIZZARD_MULTIBAR_MAP and ns.BLIZZARD_MULTIBAR_MAP[bIdx]
        if barInfo and nIdx and nIdx >= 1 and nIdx <= 12 then
            local btn = _G[barInfo.prefix .. nIdx]
            local slot, confidence = GetSlotFromButton(btn)
            if not slot then
                slot, confidence = barInfo.base + nIdx, "fallback"
            end
            if IsValidStaticSlot(slot) then
                return slot, confidence or "high"
            end
        end
    end

    -- Custom button click bindings (EllesmereUIActionBars, Bartender4, ElvUI, Dominos, etc.)
    local frameName = cmd:match("^CLICK%s+([^:]+)")
    if frameName then
        local btn = _G[frameName]
        local slot, confidence = GetSlotFromButton(btn)
        if IsValidStaticSlot(slot) then
            return slot, confidence or "high"
        end

        local clickBar1Idx = frameName:match("^ActionButton(%d+)$")
        if clickBar1Idx then
            local n = tonumber(clickBar1Idx)
            if n and n >= 1 and n <= 12 then
                return n, "fallback"
            end
        end

        if ns.BLIZZARD_MULTIBAR_MAP then
            for _, barInfo in pairs(ns.BLIZZARD_MULTIBAR_MAP) do
                local btnIdxStr = frameName:match("^" .. barInfo.prefix .. "(%d+)$")
                if btnIdxStr then
                    local n = tonumber(btnIdxStr)
                    if n and n >= 1 and n <= 12 then
                        local fallbackSlot = barInfo.base + n
                        if IsValidStaticSlot(fallbackSlot) then
                            return fallbackSlot, "fallback"
                        end
                    end
                end
            end
        end
    end

    return nil
end

local function GetCandidateKeys(keyToken)
    EnsureDB()
    local candidates = {}
    local seen = {}

    local overrideKey = ForeverAltsMacrosDB.keyOverrides[keyToken]
    if type(overrideKey) == "string" and overrideKey ~= "" then
        local norm = NormalizeWowKey(overrideKey)
        candidates[#candidates + 1] = norm
        seen[norm] = true
    end

    local preset = ns.KEY_CANDIDATES and ns.KEY_CANDIDATES[keyToken]
    if preset then
        for _, k in ipairs(preset) do
            local norm = NormalizeWowKey(k)
            if not seen[norm] then
                candidates[#candidates + 1] = norm
                seen[norm] = true
            end
        end
    else
        local norm = NormalizeWowKey(keyToken)
        if not seen[norm] then
            candidates[#candidates + 1] = norm
            seen[norm] = true
        end
    end

    return candidates
end

local function LookupAnyBinding(wowKey)
    if type(wowKey) ~= "string" or wowKey == "" or type(GetBindingAction) ~= "function" then
        return nil
    end
    local cmd = GetBindingAction(wowKey, true)
    if not cmd or cmd == "" then
        cmd = GetBindingAction(wowKey)
    end
    if cmd and cmd ~= "" then
        return cmd
    end
    return nil
end

local function DetectMacroModifiers(body)
    local found = { shift = false, ctrl = false, alt = false }
    if type(body) ~= "string" then
        return found
    end
    local lower = body:lower()
    for bracket in lower:gmatch("%b[]") do
        if bracket:match("mod[^:]*:[^,%]]*shift") then
            found.shift = true
        end
        if bracket:match("mod[^:]*:[^,%]]*ctrl") then
            found.ctrl = true
        end
        if bracket:match("mod[^:]*:[^,%]]*alt") then
            found.alt = true
        end
    end
    return found
end

local function CheckMacroModifierConflicts(entry, wowKey, bodyOverride)
    local keyUpper = NormalizeWowKey(wowKey or entry.key)
    if keyUpper == "" then
        return 0
    end

    local body = bodyOverride or entry.body
    local mods = DetectMacroModifiers(body)
    local conflicts = 0

    -- 1. Modifiers inside a Shift-bound key
    if keyUpper:sub(1, 6) == "SHIFT-" then
        if mods.shift then
            conflicts = conflicts + 1
            Warn(string.format("[WARN] %s (%s) uses [mod:shift]/[nomod:shift], but %s already requires Shift.",
                entry.name, keyUpper, keyUpper))
        end
        if mods.ctrl then
            conflicts = conflicts + 1
            Warn(string.format(
                "[WARN] %s (%s) uses [mod:ctrl] on a Shift-bound key; Ctrl+Shift chords won't reliably fire the macro.",
                entry.name, keyUpper))
        end
        if mods.alt then
            if keyUpper == "SHIFT-G" and type(body) == "string" and body:find("[@player]", 1, true) then
                Print(string.format(
                    "[INFO] %s (%s) has [mod:alt,@player]; Alt+Shift is awkward, but the trailing [@player] fallback still self-casts when untargeted.",
                    entry.name, keyUpper))
            else
                conflicts = conflicts + 1
                Warn(string.format(
                    "[WARN] %s (%s) uses [mod:alt] on a Shift-bound key; Alt+Shift chords won't reliably fire the macro.",
                    entry.name, keyUpper))
            end
        end
        return conflicts
    end

    -- 2. [mod:shift] on any non-Shift key (NumPad NumLock risk or bound SHIFT-<key>)
    if mods.shift then
        if keyUpper:find("NUMPAD", 1, true) then
            conflicts = conflicts + 1
            Warn(string.format(
                "[WARN] %s (%s) uses [mod:shift] on a Numpad key (Shift+Numpad toggles NumLock in Windows).", entry.name,
                keyUpper))
        elseif not keyUpper:find("-", 1, true) then
            local shiftKey = "SHIFT-" .. keyUpper
            local conflict = LookupAnyBinding(shiftKey)
            if conflict then
                conflicts = conflicts + 1
                Warn(string.format(
                    "[WARN] %s (%s) uses [mod:shift], but %s is bound to \"%s\". Unbind it in Key Bindings.", entry.name,
                    keyUpper, shiftKey, conflict))
            end
        end
    end

    -- 3. Intercepted CTRL- / ALT- keybinds on unmodified keys
    if not keyUpper:find("-", 1, true) then
        local modPairs = {
            { flag = mods.ctrl, name = "ctrl", prefix = "CTRL-" },
            { flag = mods.alt,  name = "alt",  prefix = "ALT-" },
        }
        for _, m in ipairs(modPairs) do
            if m.flag then
                local conflict = LookupAnyBinding(m.prefix .. keyUpper)
                if conflict then
                    conflicts = conflicts + 1
                    Warn(string.format(
                        "[WARN] %s (%s) uses [mod:%s], but %s%s is bound to \"%s\". Unbind it in Key Bindings.",
                        entry.name, keyUpper, m.name, m.prefix, keyUpper, conflict
                    ))
                end
            end
        end
    end

    return conflicts
end

local function ResolveKeyTokenToSlot(keyToken, fixedSlot, profileSlots)
    EnsureDB()

    local profileSlot = type(profileSlots) == "table" and profileSlots[keyToken] or nil
    if IsValidStaticSlot(profileSlot) then
        return profileSlot, "BAR_PROFILE", keyToken, "exact"
    end
    local slotOverride = ForeverAltsMacrosDB.slotOverrides[keyToken]
    if IsValidStaticSlot(slotOverride) then
        return slotOverride, "SLOT_OVERRIDE", keyToken, "exact"
    end

    if IsValidStaticSlot(fixedSlot) then
        return fixedSlot, "FIXED_SLOT", keyToken or ("SLOT" .. tostring(fixedSlot)), "exact"
    end

    local candidates = GetCandidateKeys(keyToken)
    local lastCmd = nil

    for _, wowKey in ipairs(candidates) do
        local cmd = LookupAnyBinding(wowKey)
        if cmd then
            lastCmd = cmd
            local slot, confidence = ResolveBindingCommandToSlot(cmd)
            if IsValidStaticSlot(slot) then
                return slot, cmd, wowKey, confidence or "high"
            end
        end
    end

    return nil, lastCmd, candidates, "unresolved"
end

local function IsProtectedAutopilotMacro(name)
    if type(name) ~= "string" or name == "" then
        return false
    end
    if name:sub(-1) == "+" then
        return true
    end
    if ns.AUTOPILOT_MACROS then
        for _, ap in ipairs(ns.AUTOPILOT_MACROS) do
            if ap.name == name then
                return true
            end
            if type(ap.aliases) == "table" then
                for _, alias in ipairs(ap.aliases) do
                    if alias == name then
                        return true
                    end
                end
            end
        end
    end
    return false
end

local function IsManaClass(classToken)
    return classToken ~= "ROGUE" and classToken ~= "WARRIOR"
end

-- In modern WoW / 16001 clients, ns.API.GetActionInfo(slot) for a spell-casting macro returns
-- ("macro", resolvedSpellID, "spell") instead of a macro index. GetActionText(slot)
-- reliably returns the macro's actual name across all client versions.
local function GetSlotMacroName(slot, actionId)
    local text = ns.API.GetActionText(slot)
    if type(text) == "string" and text ~= "" then
        return text
    end
    if actionId and ns.API.IsAvailable("GetMacroInfo") then
        return (ns.API.GetMacroInfo(actionId))
    end
    return nil
end

local function Trim(s)
    if type(s) ~= "string" then
        return ""
    end
    return (s:match("^%s*(.-)%s*$"))
end

local function NormalizeSpellName(name)
    local s = Trim(name)
    s = s:gsub("^!", "")
    s = s:gsub("%s*%([Rr][Aa][Nn][Kk]%s+%d+%)$", "")
    return Trim(s):lower()
end

local function GetSpellNameByID(spellID)
    if not spellID then
        return nil
    end
    if type(C_Spell) == "table" and type(C_Spell.GetSpellInfo) == "function" then
        local info = C_Spell.GetSpellInfo(spellID)
        if info and info.name then
            return info.name
        end
    end
    if type(GetSpellInfo) == "function" then
        return (GetSpellInfo(spellID))
    end
    return nil
end

local function GetItemNameByID(itemID)
    if not itemID then
        return nil
    end
    if type(C_Item) == "table" and type(C_Item.GetItemInfo) == "function" then
        return (C_Item.GetItemInfo(itemID))
    end
    if type(GetItemInfo) == "function" then
        return (GetItemInfo(itemID))
    end
    return nil
end

-- Human-readable description of whatever currently sits in an action slot (for scan diffs).
local function DescribeSlotAction(slot)
    if not IsValidStaticSlot(slot) or not ns.API.IsAvailable("GetActionInfo") then
        return nil, nil, nil
    end
    local actionType, actionId = ns.API.GetActionInfo(slot)
    if not actionType then
        return nil, nil, nil
    end
    if actionType == "macro" then
        local name = GetSlotMacroName(slot, actionId) or ("#" .. tostring(actionId))
        return string.format("macro \"%s\"", tostring(name)), actionType, name
    elseif actionType == "spell" then
        local name = GetSpellNameByID(actionId) or ("#" .. tostring(actionId))
        return string.format("spell \"%s\"", tostring(name)), actionType, name
    elseif actionType == "item" then
        local name = GetItemNameByID(actionId) or ("item:" .. tostring(actionId))
        return string.format("item \"%s\"", tostring(name)), actionType, actionId
    end
    return string.format("%s (%s)", tostring(actionType), tostring(actionId)), actionType, actionId
end

local function ParseSpellRank(subName)
    if type(subName) == "string" then
        local r = subName:match("^[Rr][Aa][Nn][Kk]%s+(%d+)$")
        if r then
            return tonumber(r) or 0
        end
    end
    return 0
end

local function AddLearnedSpell(learned, name, subName, slot, bookType, spellBank, spellID, isModern)
    if type(name) ~= "string" or name == "" then
        return
    end
    local norm = NormalizeSpellName(name)
    if norm ~= "" then
        local rankNum = ParseSpellRank(subName)
        local rec = {
            slot      = slot,
            bookType  = bookType,
            spellBank = spellBank,
            spellID   = spellID,
            rank      = rankNum,
            name      = name,
            subName   = subName,
            isModern  = isModern,
        }
        local existing = learned[norm]
        if not existing or rankNum >= (existing.rank or 0) then
            learned[norm] = rec
        end
        if type(subName) == "string" and subName ~= "" then
            local subLower = Trim(subName):lower()
            if subLower ~= "passive" and not subLower:match("^rank%s+%d+$") then
                local qualifiedKey = norm .. " (" .. subLower .. ")"
                local existingQual = learned[qualifiedKey]
                if not existingQual or rankNum >= (existingQual.rank or 0) then
                    learned[qualifiedKey] = rec
                end
            end
        end
    end
end

local function BuildLearnedSpellSet()
    local learned = {}
    local scannedAny = false

    -- 1. Modern C_SpellBook API
    if type(C_SpellBook) == "table" and type(C_SpellBook.GetNumSpellBookSkillLines) == "function" then
        local playerBank = Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player or 0
        local spellEnum = Enum and Enum.SpellBookItemType and Enum.SpellBookItemType.Spell
        local numLines = C_SpellBook.GetNumSpellBookSkillLines() or 0
        for lineIdx = 1, numLines do
            local info = C_SpellBook.GetSpellBookSkillLineInfo(lineIdx)
            if info and (not info.offSpecID or info.offSpecID == 0) then
                local offset = info.itemIndexOffset or 0
                local numItems = info.numSpellBookItems or 0
                for slot = offset + 1, offset + numItems do
                    local itemInfo = C_SpellBook.GetSpellBookItemInfo(slot, playerBank)
                    if itemInfo then
                        scannedAny = true
                        local isLearnedSpell = (spellEnum and itemInfo.itemType == spellEnum) or
                            (itemInfo.itemType == "SPELL")
                        if isLearnedSpell and itemInfo.name then
                            local spellID = itemInfo.actionID or itemInfo.spellID
                            AddLearnedSpell(learned, itemInfo.name, itemInfo.subName, slot, nil, playerBank, spellID,
                                true)
                        end
                    end
                end
            end
        end
    end

    -- 2. Classic / Standard SpellBook API (BOOKTYPE_SPELL)
    if not scannedAny and type(GetNumSpellTabs) == "function" and type(GetSpellTabInfo) == "function" then
        local spellBook = BOOKTYPE_SPELL or "spell"
        local numTabs = GetNumSpellTabs() or 0
        for tabIdx = 1, numTabs do
            local _, _, offset, numSlots, isGuild, offspecId = GetSpellTabInfo(tabIdx)
            if not isGuild and (not offspecId or offspecId == 0) and offset and numSlots then
                for slot = offset + 1, offset + numSlots do
                    local spellType, spellID
                    if type(GetSpellBookItemInfo) == "function" then
                        spellType, spellID = GetSpellBookItemInfo(slot, spellBook)
                    end
                    local name, subName
                    if type(GetSpellBookItemName) == "function" then
                        name, subName = GetSpellBookItemName(slot, spellBook)
                    elseif type(GetSpellName) == "function" then
                        name, subName = GetSpellName(slot, spellBook)
                    end
                    if name then
                        scannedAny = true
                        if spellType == nil or spellType == "SPELL" then
                            if not spellID and type(GetSpellInfo) == "function" then
                                spellID = select(7, GetSpellInfo(name))
                            end
                            AddLearnedSpell(learned, name, subName, slot, spellBook, nil, spellID, false)
                        end
                    end
                end
            end
        end
    end

    return learned, scannedAny
end

-- Dynamic Druid shapeshift bar mapping via GetShapeshiftFormInfo (no hardcoded form:3 assumptions).
local function BuildDruidFormMap(learnedSpells)
    local forms = { bear = nil, cat = nil }
    if type(GetNumShapeshiftForms) == "function" and type(GetShapeshiftFormInfo) == "function" then
        local numForms = GetNumShapeshiftForms() or 0
        for i = 1, numForms do
            local _, _, _, spellID = GetShapeshiftFormInfo(i)
            local formName = GetSpellNameByID(spellID)
            if type(formName) == "string" then
                local norm = NormalizeSpellName(formName)
                if norm == "bear form" or norm == "dire bear form" then
                    forms.bear = i
                elseif norm == "cat form" then
                    forms.cat = i
                end
            end
        end
    end

    -- Safe fallback if GetNumShapeshiftForms returned 0 (e.g. early login edge case)
    if not forms.bear and (learnedSpells["bear form"] or learnedSpells["dire bear form"]) then
        forms.bear = 1
    end
    if not forms.cat and learnedSpells["cat form"] then
        forms.cat = learnedSpells["aquatic form"] and 3 or 2
    end
    return forms
end

local function AppendSpellCandidatesFromExpr(out, expr)
    if type(expr) ~= "string" then
        return
    end
    for segment in expr:gmatch("[^;]+") do
        local stripped = segment:gsub("%b[]", "")
        local norm = NormalizeSpellName(stripped)
        if norm ~= "" then
            out[#out + 1] = norm
        end
    end
end

local function ExtractRequiredSpells(body)
    local spells = {}
    if type(body) ~= "string" then
        return spells
    end

    for line in body:gmatch("[^\r\n]+") do
        local castExpr = line:match("^/cast%s+(.+)$")
        if castExpr then
            AppendSpellCandidatesFromExpr(spells, castExpr)
        else
            local seqExpr = line:match("^/castsequence%s+(.+)$")
            if seqExpr then
                for segment in seqExpr:gmatch("[^;]+") do
                    local stripped = segment:gsub("%b[]", "")
                    stripped = stripped:gsub("^%s*reset=%S+%s*", "")
                    for item in stripped:gmatch("[^,]+") do
                        local norm = NormalizeSpellName(item)
                        if norm ~= "" then
                            spells[#spells + 1] = norm
                        end
                    end
                end
            end
        end
    end

    return spells
end

local function HasCastCommands(body)
    if type(body) ~= "string" then
        return false
    end
    for line in body:gmatch("[^\r\n]+") do
        if line:match("^/cast%s+") or line:match("^/castsequence%s+") then
            return true
        end
    end
    return false
end

local function IsPureBranchGate(bracket)
    local b = Trim(bracket):lower()
    return b:match("^%[%s*mod[^%]]*%]$") ~= nil
        or b:match("^%[%s*btn:%d+%s*%]$") ~= nil
        or b:match("^%[%s*combat%s*%]$") ~= nil
        or b:match("^%[%s*nocombat%s*%]$") ~= nil
end

local function PruneCastExpr(expr, learnedSpells)
    local totalClauses = 0
    local kept = {}

    for rawClause in expr:gmatch("[^;]+") do
        totalClauses = totalClauses + 1
        local clause = Trim(rawClause)
        local stripped = clause:gsub("%b[]", "")
        local norm = NormalizeSpellName(stripped)
        if norm == "" or tonumber(norm) ~= nil or learnedSpells[norm] then
            kept[#kept + 1] = clause
        end
    end

    if #kept == 0 then
        return nil, totalClauses > 0
    end

    if totalClauses > 1 and #kept == 1 then
        local firstBracket, rest = kept[1]:match("^(%b[])%s*(.+)$")
        if firstBracket and rest and not rest:match("^%b[]") and IsPureBranchGate(firstBracket) then
            kept[1] = Trim(rest)
        end
    end

    local result = table.concat(kept, "; ")
    return result, (result ~= Trim(expr))
end

local function PruneCastSequenceExpr(expr, learnedSpells)
    local keptSegments = {}
    local changed = false

    for rawSeg in expr:gmatch("[^;]+") do
        local seg = Trim(rawSeg)
        local prefixParts = {}
        local rest = seg

        while true do
            local bracket, after = rest:match("^(%b[])%s*(.*)$")
            if not bracket then
                break
            end
            prefixParts[#prefixParts + 1] = bracket
            rest = after
        end

        local resetToken, afterReset = rest:match("^(reset=%S+)%s*(.*)$")
        if resetToken then
            prefixParts[#prefixParts + 1] = resetToken
            rest = afterReset
        end

        local keptSpells = {}
        local totalSpells = 0
        for rawSpell in rest:gmatch("[^,]+") do
            totalSpells = totalSpells + 1
            local sp = Trim(rawSpell)
            local norm = NormalizeSpellName(sp)
            if norm == "" or learnedSpells[norm] then
                keptSpells[#keptSpells + 1] = sp
            else
                changed = true
            end
        end

        if #keptSpells > 0 then
            local prefix = (#prefixParts > 0) and (table.concat(prefixParts, " ") .. " ") or ""
            keptSegments[#keptSegments + 1] = prefix .. table.concat(keptSpells, ", ")
        elseif totalSpells > 0 then
            changed = true
        end
    end

    if #keptSegments == 0 then
        return nil, true
    end
    local result = table.concat(keptSegments, "; ")
    return result, changed
end

local function CompileMacroBodyForCharacter(entry, classToken, learnedSpells, scannedAny, druidForms)
    local body = entry and entry.body or ""
    if not scannedAny or body == "" or not HasCastCommands(body) then
        return body, false
    end

    -- Pet macros gated by a summon spell (e.g. Summon Voidwalker / Summon Felhunter) stay intact once the demon is learned.
    if entry.requiresSpell then
        if learnedSpells[NormalizeSpellName(entry.requiresSpell)] then
            return body, false
        end
        return body, false
    end

    local adapted = false
    local working = body

    -- Druid dynamic form remapping via live GetShapeshiftFormInfo indices + leveling dispel fallbacks
    -- (Druid Abolish -> Cure Poison, Paladin Cleanse -> Purify, Priest Abolish -> Cure Disease).
    if classToken == "DRUID" then
        if druidForms then
            local bearIdx = druidForms.bear or 1
            local catIdx  = druidForms.cat or 3
            if bearIdx ~= 1 or catIdx ~= 3 then
                local replaced = working
                replaced = replaced:gsub("form:1/3", "form:__B__/__C__")
                replaced = replaced:gsub("noform:3", "noform:__C__")
                replaced = replaced:gsub("form:1", "form:__B__")
                replaced = replaced:gsub("form:3", "form:__C__")
                replaced = replaced:gsub("__B__", tostring(bearIdx)):gsub("__C__", tostring(catIdx))
                if replaced ~= working then
                    working = replaced
                    adapted = true
                end
            end
        end
        if working:find("Abolish Poison", 1, true) and not learnedSpells["abolish poison"] and learnedSpells["cure poison"] then
            working = working:gsub("Abolish Poison", "Cure Poison")
            adapted = true
        end
    elseif classToken == "PALADIN" then
        if working:find("Cleanse", 1, true) and not learnedSpells["cleanse"] and learnedSpells["purify"] then
            working = working:gsub("Cleanse", "Purify")
            adapted = true
        end
    elseif classToken == "PRIEST" then
        if working:find("Abolish Disease", 1, true) and not learnedSpells["abolish disease"] and learnedSpells["cure disease"] then
            working = working:gsub("Abolish Disease", "Cure Disease")
            adapted = true
        end
        if working:find("Dispel Magic", 1, true) and not learnedSpells["dispel magic"]
            and (learnedSpells["abolish disease"] or learnedSpells["cure disease"]) then
            working = working:gsub("mod:ctrl,", "")
            adapted = true
        end
        if working:find("Greater Heal", 1, true) and not learnedSpells["greater heal"] then
            if learnedSpells["heal"] then
                working = working:gsub("Greater Heal", "Heal")
                adapted = true
            elseif learnedSpells["lesser heal"] then
                working = working:gsub("Greater Heal", "Lesser Heal")
                adapted = true
            end
        end
    end

    local outLines = {}
    for line in working:gmatch("[^\r\n]+") do
        local showExpr = line:match("^#showtooltip%s+(.+)$")
        local castExpr = line:match("^/cast%s+(.+)$")
        local seqExpr  = line:match("^/castsequence%s+(.+)$")

        if showExpr and showExpr:find(";", 1, true) then
            local pruned, ch = PruneCastExpr(showExpr, learnedSpells)
            if pruned then
                outLines[#outLines + 1] = "#showtooltip " .. pruned
            else
                outLines[#outLines + 1] = "#showtooltip"
            end
            if ch then adapted = true end
        elseif castExpr then
            local pruned, ch = PruneCastExpr(castExpr, learnedSpells)
            if pruned then
                outLines[#outLines + 1] = "/cast " .. pruned
            end
            if ch then adapted = true end
        elseif seqExpr then
            local pruned, ch = PruneCastSequenceExpr(seqExpr, learnedSpells)
            if pruned then
                outLines[#outLines + 1] = "/castsequence " .. pruned
            end
            if ch then adapted = true end
        else
            outLines[#outLines + 1] = line
        end
    end

    if not adapted then
        return body, false
    end
    return table.concat(outLines, "\n"), true
end

local function IsMacroEntryUsable(entry, learnedSpells, scannedAny, compiledBody)
    if entry and entry.preserveExisting then
        local idx = ns.API.FindMacroIndex(entry.name) or 0
        if idx and idx > 0 then
            return true, "existing_custom_macro"
        end
        return false, "missing_custom_macro"
    end

    local body = compiledBody or (entry and entry.body) or ""
    local firstLine = body:match("^([^\r\n]+)") or ""
    local showArg = firstLine:match("^#showtooltip%s*(.*)$")

    -- Explicit gate for pet macros (e.g. Summon Voidwalker / Summon Felhunter).
    if entry and entry.requiresSpell then
        if not scannedAny then
            return true, "spellbook_unavailable"
        end
        if learnedSpells[NormalizeSpellName(entry.requiresSpell)] then
            return true, "pet_summon_learned"
        end
        return false, "unlearned_pet_summon"
    end

    -- Macros without #showtooltip (e.g. Pet Recall) use explicit icons.
    if not showArg then
        return true, "explicit_icon"
    end

    local trimmedShow = Trim(showArg)
    local equipSlot = tonumber(trimmedShow)
    if equipSlot then
        if type(GetInventoryItemID) == "function" and GetInventoryItemID("player", equipSlot) ~= nil then
            return true, "equipped_item"
        end
        return false, "empty_slot_" .. equipSlot
    end

    -- Pure /use item macros (e.g. Thistle Tea, Rage Potion) do not require a learned spell.
    if not HasCastCommands(body) and body:find("/use ", 1, true) then
        return true, "item_macro"
    end

    -- If original macro had /cast or /castsequence lines and leveling-pruning removed all of them, nothing is learned.
    if HasCastCommands(entry and entry.body) and not HasCastCommands(body) then
        return false, "unlearned"
    end

    if not scannedAny then
        return true, "spellbook_unavailable"
    end

    local candidates = {}
    if trimmedShow ~= "" then
        AppendSpellCandidatesFromExpr(candidates, trimmedShow)
    else
        candidates = ExtractRequiredSpells(body)
    end

    if #candidates == 0 then
        return true, "no_spell_requirement"
    end

    for _, spellName in ipairs(candidates) do
        if learnedSpells[spellName] then
            return true, "learned"
        end
    end

    return false, "unlearned"
end

local function RemoveActionFromSlot(slot)
    if not IsValidStaticSlot(slot) then
        return false
    end
    ClearCursor()
    PickupAction(slot)
    ClearCursor()
    return true
end

local function MatchesPackEntryMacro(macroName, entry, prefixedName)
    if type(macroName) ~= "string" then
        return false
    end
    if macroName == entry.name or macroName == prefixedName then
        return true
    end
    if type(entry.legacyNames) == "table" then
        for _, alias in ipairs(entry.legacyNames) do
            if macroName == alias then
                return true
            end
        end
    end
    return false
end

-- Strictly removes ONLY pack-owned macros (never touches user-written custom macros).
local function RemoveUnlearnedMacroOnSlot(slot, entry, prefixedName)
    if not IsValidStaticSlot(slot) or not ns.API.IsAvailable("GetActionInfo") then
        return false, nil
    end
    local actionType, actionId = ns.API.GetActionInfo(slot)
    if actionType ~= "macro" then
        return false, nil
    end
    local macroName = GetSlotMacroName(slot, actionId)
    if IsProtectedAutopilotMacro(macroName) then
        return false, nil
    end
    if MatchesPackEntryMacro(macroName, entry, prefixedName) then
        if RemoveActionFromSlot(slot) then
            return true, macroName
        end
    end
    return false, nil
end

local function MakePrefixedName(classToken, name)
    local prefix = (ns.CLASS_PREFIXES and ns.CLASS_PREFIXES[classToken]) or ""
    return (string.sub(prefix .. name, 1, 16):gsub("%s+$", ""))
end

local function FindGeneralMacroByName(name)
    return ns.API.FindMacroIndex(name, "general")
end

-- Auto-detect any class/spec macro name shared by 2+ classes (e.g. "Wand Shoot", "Pet Recall").
-- These are prioritized into Character-Specific slots so they never overlap in General.
local function BuildSharedClassMacroSet()
    local counts = {}
    local shared = {}
    if type(ns.CLASS_BLUEPRINTS) ~= "table" then
        return shared
    end

    for _, bp in pairs(ns.CLASS_BLUEPRINTS) do
        local seenInClass = {}
        local function scanList(slots)
            if type(slots) ~= "table" then
                return
            end
            for _, s in ipairs(slots) do
                if s.macro and (s.macro.scope or "character") == "character" and type(s.macro.name) == "string" then
                    local n = s.macro.name
                    if not seenInClass[n] then
                        seenInClass[n] = true
                        counts[n] = (counts[n] or 0) + 1
                        if counts[n] >= 2 then
                            shared[n] = true
                        end
                    end
                end
            end
        end

        scanList(bp.slots)
        if type(bp.specs) == "table" then
            for _, specDef in pairs(bp.specs) do
                scanList(specDef.slots)
            end
        end
    end

    return shared
end

local function FindClassOrOverflowMacro(entry, prefixedName, charOnly)
    local candidates = { entry.name, prefixedName }
    if type(entry.legacyNames) == "table" then
        for _, alias in ipairs(entry.legacyNames) do
            candidates[#candidates + 1] = alias
        end
    end

    local maxGlobal = MAX_ACCOUNT_MACROS or 120
    local numGlobal, numChar = ns.API.GetMacroCount()

    -- Always check Character-Specific tab first so Character copies beat General copies.
    for _, candidateName in ipairs(candidates) do
        for i = maxGlobal + 1, maxGlobal + numChar do
            if ns.API.GetMacroInfo(i) == candidateName then
                return i
            end
        end
    end

    if charOnly then
        return nil
    end

    for _, candidateName in ipairs(candidates) do
        for i = 1, numGlobal do
            if ns.API.GetMacroInfo(i) == candidateName then
                return i
            end
        end
    end

    return nil
end

-- Reserve Character-Specific macro slots for Consumable Autopilot:
-- 7 for mana classes (HP+..Band+), 5 for non-mana classes (Rogue/Warrior skip MP+ & Drink+).
-- Class macros overflow to General with class-prefixed names once remaining class capacity is reached.
local function CountAutopilotMacrosByTab()
    local maxGlobal = MAX_ACCOUNT_MACROS or 120
    local numGlobal, numChar = ns.API.GetMacroCount()
    local inGeneral, inChar = 0, 0
    for i = 1, numGlobal do
        local name = ns.API.GetMacroInfo(i)
        if IsProtectedAutopilotMacro(name) then
            inGeneral = inGeneral + 1
        end
    end
    for i = maxGlobal + 1, maxGlobal + numChar do
        local name = ns.API.GetMacroInfo(i)
        if IsProtectedAutopilotMacro(name) then
            inChar = inChar + 1
        end
    end
    return inGeneral, inChar
end

local function GetAutopilotReservedSlots(classToken)
    local inGeneral, inChar = CountAutopilotMacrosByTab()
    -- If Autopilot macros live in General and none are in Character, free all Character slots.
    if inGeneral > 0 and inChar == 0 then
        return 0
    end
    return IsManaClass(classToken) and 7 or 5
end

local function GetEffectiveClassCharCap(classToken)
    local maxChar = MAX_CHARACTER_MACROS or 18
    local inGeneral, inChar = CountAutopilotMacrosByTab()
    if inGeneral > 0 and inChar == 0 then
        return maxChar
    end
    local reserve = IsManaClass(classToken) and 7 or 5
    local remainingReserve = math.max(0, reserve - inChar)
    return math.max(0, maxChar - remainingReserve)
end

local function IsValidMacroIcon(icon)
    if type(icon) == "string" then
        return icon:match("^%s*$") == nil
    end
    return type(icon) == "number" and icon > 0 and icon < math.huge and icon == math.floor(icon)
end

local function FindMacroIndexInScope(name, scope)
    return ns.API.FindMacroIndex(name, scope)
end

local function CanUpdateMacroOwnership(entry, classToken, characterKey, scope, index, body, allowLegacy)
    if not index then
        return true
    end
    local name, _, existingBody = ns.API.GetMacroInfo(index)
    if existingBody == body then
        return true
    end
    local ownerKey = MacroOwnershipKey(scope, name, scope == "character" and characterKey or nil)
    local existingOwner = ForeverAltsMacrosDB.macroOwnerships[ownerKey]
    local requestedOwner = ResolveMacroOwner(entry, classToken, characterKey)
    if existingOwner and (
        SameMacroOwner(existingOwner, requestedOwner)
        or (existingOwner.kind == "overflow" and requestedOwner.kind == "class"
            and existingOwner.classToken == requestedOwner.classToken)
    ) then
        return true
    end
    if not existingOwner and allowLegacy then
        return true
    end
    return false, string.format("ownership_conflict:%s (%s owner)", name, existingOwner and existingOwner.kind or "untracked")
end

local function RecordMacroOwnership(index, tab, entry, classToken, characterKey)
    local name = ns.API.GetMacroInfo(index)
    if type(name) ~= "string" then
        return
    end
    local scope = (tab == "char" or tab == "character") and "character" or "general"
    local prefixedName = MakePrefixedName(classToken, entry.name or "")
    local storageKind = tab == "overflow" and name == prefixedName and "overflow" or nil
    local owner = ResolveMacroOwner(entry, classToken, characterKey, storageKind)
    if not owner then
        return
    end
    local ownerKey = MacroOwnershipKey(scope, name, scope == "character" and characterKey or nil)
    local previousOwner = ForeverAltsMacrosDB.macroOwnerships[ownerKey]
    local _, _, currentBody = ns.API.GetMacroInfo(index)
    if not previousOwner or SameMacroOwner(previousOwner, owner)
        or (previousOwner and previousOwner.kind == "overflow" and owner.kind == "class"
            and previousOwner.classToken == owner.classToken) then
        ForeverAltsMacrosDB.macroOwnerships[ownerKey] = owner
    elseif previousOwner and currentBody ~= nil then
        return
    end
end

local function ValidateMacroPlan(macroEntries, classToken, characterKey, learnedSpells, scannedAny, druidForms)
    local prepared, errors, plannedNames = {}, {}, {}
    for index, entry in ipairs(macroEntries) do
        local item = { accepted = true, entry = entry }
        prepared[index] = item
        local scope = entry.scope or "character"
        local owner, ownerError = ResolveMacroOwner(entry, classToken, characterKey)

        if scope ~= "character" and scope ~= "general" then
            errors[#errors + 1] = string.format("invalid_scope: entry [%s] has scope %s",
                tostring(entry.key), tostring(scope))
        end
        if type(entry.name) ~= "string" or entry.name == "" then
            errors[#errors + 1] = string.format("invalid_name: entry [%s] has no macro name",
                tostring(entry.key))
        elseif #entry.name > 16 then
            errors[#errors + 1] = string.format("name_too_long: entry [%s] macro name exceeds 16 characters",
                tostring(entry.key))
        end
        if ownerError then
            errors[#errors + 1] = string.format("entry [%s] has invalid ownership metadata: %s",
                tostring(entry.key), ownerError)
        end
        local compiledBody, wasAdapted = CompileMacroBodyForCharacter(
            entry, classToken, learnedSpells, scannedAny, druidForms)
        item.compiledBody = compiledBody
        item.wasAdapted = wasAdapted
        item.usable, item.usableReason = IsMacroEntryUsable(
            entry, learnedSpells, scannedAny, compiledBody)
        if not entry.preserveExisting then
            if type(entry.body) ~= "string" then
                errors[#errors + 1] = string.format("entry [%s] has no string macro body", tostring(entry.key))
            elseif entry.icon ~= nil and not IsValidMacroIcon(entry.icon) then
                errors[#errors + 1] = string.format("invalid_icon: entry [%s] has an invalid icon",
                    tostring(entry.key))
            else
                if #compiledBody > 255 then
                    errors[#errors + 1] = string.format("body_too_long: entry [%s] macro body exceeds 255 characters",
                        tostring(entry.key))
                end
                if owner and type(entry.name) == "string" and entry.name ~= "" then
                    item.owner = owner
                    local identityKey = scope .. ":" .. entry.name
                    local previous = plannedNames[identityKey]
                    if previous and previous.entry.key ~= entry.key
                        and previous.compiledBody ~= compiledBody then
                        errors[#errors + 1] = string.format(
                            "macro name %s has conflicting planned owners/bodies (%s and %s)",
                            entry.name, tostring(previous.entry.key), tostring(entry.key))
                    elseif not previous then
                        plannedNames[identityKey] = item
                    end

                    local targetScope = scope
                    local targetIndex = FindMacroIndexInScope(entry.name, targetScope)
                    local allowLegacy = targetScope == "character" and owner.kind ~= "universal"
                    if targetIndex then
                        local canUpdate, ownershipConflict = CanUpdateMacroOwnership(
                            entry, classToken, characterKey, targetScope, targetIndex, compiledBody, allowLegacy)
                        if not canUpdate then
                            errors[#errors + 1] = string.format("entry [%s] %s",
                                tostring(entry.key), ownershipConflict)
                        end
                    end

                    if owner.kind == "class" then
                        local prefixedName = MakePrefixedName(classToken, entry.name)
                        local overflowIndex = FindMacroIndexInScope(prefixedName, "general")
                        if overflowIndex then
                            local canUpdate, ownershipConflict = CanUpdateMacroOwnership(
                                entry, classToken, characterKey, "general", overflowIndex, compiledBody, true)
                            if not canUpdate then
                                errors[#errors + 1] = string.format("entry [%s] %s",
                                    tostring(entry.key), ownershipConflict)
                            end
                        end
                    end
                end
            end
        end
    end
    return prepared, errors
end

local function ValidateLoaderEntryShapes(macroEntries, spellEntries)
    local errors = {}
    local function validateEntries(entries, layer)
        if type(entries) ~= "table" then
            errors[#errors + 1] = layer .. " entries must be a table"
            return
        end
        for index, entry in ipairs(entries) do
            if type(entry) ~= "table" then
                errors[#errors + 1] = string.format("%s entry %d must be a table", layer, index)
            elseif type(entry.key) ~= "string" or not entry.key:match("%S") then
                errors[#errors + 1] = string.format("%s entry %d has no symbolic key", layer, index)
            elseif entry.slot ~= nil and not IsValidStaticSlot(entry.slot) then
                errors[#errors + 1] = string.format("%s entry [%s] has an invalid fixed slot",
                    layer, entry.key)
            elseif layer == "Autopilot" and (type(entry.name) ~= "string" or entry.name == "") then
                errors[#errors + 1] = string.format("Autopilot entry [%s] has no macro name", entry.key)
            elseif layer == "Spell" then
                if type(entry.spells) ~= "table" or #entry.spells == 0 then
                    errors[#errors + 1] = string.format("Spell entry [%s] has no spell candidates", entry.key)
                else
                    for _, spellName in ipairs(entry.spells) do
                        if type(spellName) ~= "string" or not spellName:match("%S") then
                            errors[#errors + 1] = string.format("Spell entry [%s] has an invalid spell candidate",
                                entry.key)
                            break
                        end
                    end
                end
            elseif layer == "Item" and (type(entry.name) ~= "string" or entry.name == "") then
                errors[#errors + 1] = string.format("Item entry [%s] has no display name", entry.key)
            elseif layer == "Item"
                and (type(entry.itemID) ~= "number" or entry.itemID <= 0
                    or entry.itemID ~= math.floor(entry.itemID)) then
                errors[#errors + 1] = string.format("Item entry [%s] has an invalid item ID", entry.key)
            end
        end
    end
    validateEntries(macroEntries, "Macro")
    validateEntries(ns.AUTOPILOT_MACROS or {}, "Autopilot")
    validateEntries(spellEntries, "Spell")
    validateEntries(ns.UNIVERSAL_ITEMS or {}, "Item")
    return errors
end

local function CopyMacroOwnerMap()
    local copy = {}
    for key, owner in pairs(ForeverAltsMacrosDB.macroOwnerships) do
        copy[key] = {
            kind = owner.kind,
            classToken = owner.classToken,
            characterKey = owner.characterKey,
        }
    end
    return copy
end

local function MacroStatesEqual(left, right)
    if not left or not right then
        return left == right
    end
    return left.scope == right.scope and left.name == right.name
        and left.icon == right.icon and left.body == right.body
end

local function CaptureMacroPoolState()
    local numGlobal, numChar = ns.API.GetMacroCount()
    local maxGlobal = MAX_ACCOUNT_MACROS or 120
    local state = {}
    local function capture(index, scope)
        local name, icon, body = ns.API.GetMacroInfo(index)
        if name then
            state[index] = {
                scope = scope,
                name = name,
                icon = icon,
                body = body,
            }
        end
    end
    for index = 1, numGlobal do
        capture(index, "general")
    end
    for offset = 1, numChar do
        capture(maxGlobal + offset, "character")
    end
    return state
end

local function CaptureActionState(slot)
    local actionType, actionID = ns.API.GetActionInfo(slot)
    if not actionType then
        return { type = "empty" }
    end
    local state = { type = actionType, id = actionID }
    if actionType == "macro" then
        state.name = GetSlotMacroName(slot, actionID)
        if actionID then
            local macroName, _, macroBody = ns.API.GetMacroInfo(actionID)
            if macroName == state.name then
                state.macroBody = macroBody
                state.macroIndex = actionID
                state.macroScope = actionID > (MAX_ACCOUNT_MACROS or 120) and "character" or "general"
            end
        end
    end
    return state
end

local function ActionStatesEqual(left, right)
    if not left or not right or left.type ~= right.type then
        return false
    end
    if left.type == "empty" then
        return true
    end
    if left.type == "macro" then
        return left.name == right.name
            and left.id == right.id
            and left.macroBody == right.macroBody
            and left.macroScope == right.macroScope
    end
    return left.id == right.id
end

local function BeginMutationSnapshot(mode, actionPlan)
    if mode == "scan" then
        return nil
    end
    local snapshot = {
        macros = CaptureMacroPoolState(),
        owners = CopyMacroOwnerMap(),
        actions = {},
    }
    if mode == "run" and ns.API.IsAvailable("GetActionInfo") then
        local plans = { actionPlan.macros, actionPlan.autopilot, actionPlan.spells, actionPlan.items }
        for _, layerPlan in ipairs(plans) do
            for _, planEntry in ipairs(layerPlan) do
                if planEntry.slot and not snapshot.actions[planEntry.slot] then
                    snapshot.actions[planEntry.slot] = CaptureActionState(planEntry.slot)
                end
            end
        end
    end
    return snapshot
end

local function OwnerMapsEqual(left, right)
    for key, owner in pairs(left) do
        if not SameMacroOwner(owner, right[key]) then
            return false
        end
    end
    for key, owner in pairs(right) do
        if not SameMacroOwner(owner, left[key]) then
            return false
        end
    end
    return true
end

local function CommitMutationSnapshot(characterKey, before)
    local afterMacros = CaptureMacroPoolState()
    local changes = { macros = {}, actions = {} }
    local indices = {}
    for index in pairs(before.macros) do indices[index] = true end
    for index in pairs(afterMacros) do indices[index] = true end
    for index in pairs(indices) do
        local previous, current = before.macros[index], afterMacros[index]
        if not MacroStatesEqual(previous, current) then
            changes.macros[#changes.macros + 1] = {
                index = index,
                scope = (current or previous).scope,
                before = previous or false,
                after = current or false,
            }
        end
    end
    table.sort(changes.macros, function(left, right) return left.index < right.index end)
    for slot, previous in pairs(before.actions) do
        local current = CaptureActionState(slot)
        if not ActionStatesEqual(previous, current) then
            changes.actions[#changes.actions + 1] = {
                slot = slot,
                before = previous,
                after = current,
            }
        end
    end
    table.sort(changes.actions, function(left, right) return left.slot < right.slot end)

    local ownersAfter = CopyMacroOwnerMap()
    if #changes.macros == 0 and #changes.actions == 0 and OwnerMapsEqual(before.owners, ownersAfter) then
        return false
    end
    ForeverAltsMacrosDB.rollbackSnapshots[characterKey] = {
        macros = changes.macros,
        actions = changes.actions,
        ownersBefore = before.owners,
        ownersAfter = ownersAfter,
    }
    return true, #changes.macros, #changes.actions
end

local function UpsertMacro(entry, classToken, compiledBody)
    local scope = entry and (entry.scope or "character")
    if scope ~= "character" and scope ~= "general" then
        return nil, "invalid_scope", nil
    end
    local charKey = EnsureDB()
    local owner, ownershipError = ResolveMacroOwner(entry, classToken, charKey)
    if not owner then
        return nil, ownershipError, nil
    end

    if entry and entry.preserveExisting then
        local maxGlobal = MAX_ACCOUNT_MACROS or 120
        local idx = ns.API.FindMacroIndex(entry.name) or 0
        if idx and idx > 0 then
            local tab = (idx > maxGlobal) and "char" or "general"
            return idx, "existing", tab
        end
        return nil, "missing_custom_macro", nil
    end

    local body = compiledBody or entry.body
    if IsProtectedAutopilotMacro(entry.name) then
        return nil, "protected_autopilot", nil
    end
    if #entry.name > 16 then
        return nil, "name_too_long", nil
    end
    if #body > 255 then
        return nil, "body_too_long", nil
    end
    local icon = entry.icon
    if icon ~= nil and not IsValidMacroIcon(icon) then
        return nil, "invalid_icon", nil
    end

    local maxGlobal = MAX_ACCOUNT_MACROS or 120
    icon = icon or "INV_MISC_QUESTIONMARK"

    if entry.scope == "general" then
        local existingIdx = FindGeneralMacroByName(entry.name)
        if existingIdx then
            local canUpdate, ownershipConflict = CanUpdateMacroOwnership(
                entry, classToken, charKey, "general", existingIdx, body, false)
            if not canUpdate then
                return nil, ownershipConflict, nil
            end
            local existingName = ns.API.GetMacroInfo(existingIdx)
            if IsProtectedAutopilotMacro(existingName) then
                return nil, "protected_autopilot", nil
            end
            ns.API.EditMacro(existingIdx, nil, icon, body)
            return existingIdx, "updated", "general"
        end

        local numGlobal = ns.API.GetMacroCount()
        if numGlobal >= maxGlobal then
            return nil, "global_cap_reached", nil
        end

        local newIdx = ns.API.CreateMacro(entry.name, icon, body, false)
        if not newIdx then
            return nil, "create_failed", nil
        end
        return newIdx, "created", "general"
    end

    local legacyPrefixedName = MakePrefixedName(classToken, entry.name)
    local preferChar = entry.preferChar == true
    local overflowName = legacyPrefixedName
    local existingIdx = FindClassOrOverflowMacro(entry, legacyPrefixedName, preferChar)
    if existingIdx then
        local existingName, _, existingBody = ns.API.GetMacroInfo(existingIdx)
        local existingScope = existingIdx > maxGlobal and "character" or "general"
        local isClassPrefixedEntry = existingName == legacyPrefixedName
        local canUpdate, ownershipConflict = CanUpdateMacroOwnership(
            entry, classToken, charKey, existingScope, existingIdx, body,
            existingScope == "character" or not isClassPrefixedEntry)
        if not canUpdate then
            return nil, ownershipConflict, nil
        end
        if IsProtectedAutopilotMacro(existingName) then
            return nil, "protected_autopilot", nil
        end
        if existingIdx <= maxGlobal and existingName ~= legacyPrefixedName and existingBody ~= body then
            existingIdx = FindGeneralMacroByName(legacyPrefixedName)
            if existingIdx then
                existingName, _, existingBody = ns.API.GetMacroInfo(existingIdx)
                if existingBody ~= body then
                    return nil, "cross_class_macro_conflict", nil
                end
            end
        end
        if existingIdx then
            -- If a class-owned overflow macro sits in General and this character now has room
            -- in the Character-Specific tab, promote it back to Character and remove the General copy.
            if existingIdx <= maxGlobal and isClassPrefixedEntry then
                local _, numCharNow = ns.API.GetMacroCount()
                local classCharCapNow = GetEffectiveClassCharCap(classToken)
                local overflowOwnerKey = MacroOwnershipKey("general", existingName, nil)
                local overflowOwner = ForeverAltsMacrosDB.macroOwnerships[overflowOwnerKey]
                local ownedByThisClass = overflowOwner
                    and (overflowOwner.kind == "overflow" or overflowOwner.kind == "class")
                    and overflowOwner.classToken == classToken
                if numCharNow < classCharCapNow and ownedByThisClass then
                    local promotedIdx = ns.API.CreateMacro(entry.name, icon, body, true)
                    if promotedIdx then
                        if ns.API.IsAvailable("DeleteMacro") then
                            ns.API.DeleteMacro(existingIdx)
                            ForeverAltsMacrosDB.macroOwnerships[overflowOwnerKey] = nil
                        end
                        return promotedIdx, "updated", "char"
                    end
                end
            end
            local renameTo = (existingIdx > maxGlobal and existingName == legacyPrefixedName
                and existingName ~= entry.name) and entry.name or nil
            ns.API.EditMacro(existingIdx, renameTo, icon, body)
            local tab = (existingIdx > maxGlobal) and "char" or "overflow"
            return existingIdx, "updated", tab
        end
    end

    local numGlobal, numChar = ns.API.GetMacroCount()
    local classCharCap = GetEffectiveClassCharCap(classToken)
    if numChar < classCharCap then
        local newIdx = ns.API.CreateMacro(entry.name, icon, body, true)
        if not newIdx then
            return nil, "create_failed", nil
        end
        return newIdx, "created", "char"
    end

    -- If Character tab is full, reuse this class's prefixed overflow macro before creating another.
    if preferChar then
        local fallbackIdx = FindGeneralMacroByName(legacyPrefixedName)
        if fallbackIdx then
            local existingName, _, existingBody = ns.API.GetMacroInfo(fallbackIdx)
            if IsProtectedAutopilotMacro(existingName) then
                return nil, "protected_autopilot", nil
            end
            if existingBody ~= body then
                return nil, "cross_class_macro_conflict", nil
            end
            ns.API.EditMacro(fallbackIdx, nil, icon, body)
            return fallbackIdx, "updated", "overflow"
        end
    end

    if numGlobal < maxGlobal then
        local newIdx = ns.API.CreateMacro(overflowName, icon, body, false)
        if not newIdx then
            return nil, "create_failed", nil
        end
        return newIdx, "created", "overflow"
    end

    return nil, "both_tabs_full", nil
end

-- Verified placement helpers (read back via GetActionInfo and retry once on silent failure).
local function VerifyMacroOnSlot(slot, expectedIdx, expectedName)
    if not ns.API.IsAvailable("GetActionInfo") then
        return true
    end
    local actionType, actionId = ns.API.GetActionInfo(slot)
    if actionType ~= "macro" then
        return false
    end
    local actualName = GetSlotMacroName(slot, actionId)
    if expectedName ~= nil and actualName == expectedName then
        return true
    end
    if actionId and actionId == expectedIdx then
        return true
    end
    return false
end

local function PlaceMacroOnSlot(macroIndex, slot)
    if not macroIndex or not IsValidStaticSlot(slot) then
        return false
    end
    local expectedName = ns.API.GetMacroInfo(macroIndex)
    if not expectedName then
        return false
    end
    for _ = 1, 2 do
        ClearCursor()
        PickupMacro(macroIndex)
        PlaceAction(slot)
        ClearCursor()
        if VerifyMacroOnSlot(slot, macroIndex, expectedName) then
            return true
        end
    end
    return false
end

-- Auto-detect whether this alt's Consumable Autopilot uses short (HP+) or long (HealthAuto) names.
-- Checks Character-Specific macros first so another alt's General macro never skews detection.
local function DetectAutopilotNamingStyle()
    if not ns.AUTOPILOT_MACROS then
        return "short"
    end

    local maxGlobal = MAX_ACCOUNT_MACROS or 120
    local charShort, charLong = 0, 0
    local anyShort, anyLong = 0, 0

    for _, ap in ipairs(ns.AUTOPILOT_MACROS) do
        local shortIdx = ns.API.FindMacroIndex(ap.name)
        if shortIdx and shortIdx > 0 then
            anyShort = anyShort + 1
            if shortIdx > maxGlobal then
                charShort = charShort + 1
            end
        end
        if type(ap.aliases) == "table" then
            for _, alias in ipairs(ap.aliases) do
                local longIdx = ns.API.FindMacroIndex(alias)
                if longIdx and longIdx > 0 then
                    anyLong = anyLong + 1
                    if longIdx > maxGlobal then
                        charLong = charLong + 1
                    end
                    break
                end
            end
        end
    end

    if charLong > 0 or charShort > 0 then
        return (charLong > charShort) and "long" or "short"
    end
    if anyLong > anyShort then
        return "long"
    end
    return "short"
end

local function FindOrCreateAutopilotMacro(ap, allowCreate, preferredStyle)
    local stubName = ap.name
    if preferredStyle == "long" and type(ap.aliases) == "table" and type(ap.aliases[1]) == "string" and ap.aliases[1] ~= "" then
        stubName = ap.aliases[1]
    end

    local candidates = { stubName }
    local seen = { [stubName] = true }
    if not seen[ap.name] then
        candidates[#candidates + 1] = ap.name
        seen[ap.name] = true
    end
    if type(ap.aliases) == "table" then
        for _, alias in ipairs(ap.aliases) do
            if not seen[alias] then
                candidates[#candidates + 1] = alias
                seen[alias] = true
            end
        end
    end

    for _, name in ipairs(candidates) do
        local idx = ns.API.FindMacroIndex(name)
        if idx and idx > 0 then
            return idx, name, false
        end
    end

    if not allowCreate then
        return nil, stubName, false
    end

    local maxGlobal = MAX_ACCOUNT_MACROS or 120
    local maxChar = MAX_CHARACTER_MACROS or 18
    local numGlobal, numChar = ns.API.GetMacroCount()
    if numChar < maxChar then
        local newIdx = ns.API.CreateMacro(stubName, "INV_MISC_QUESTIONMARK", "#showtooltip", true)
        if newIdx and newIdx > 0 then
            return newIdx, stubName, true
        end
    elseif numGlobal < maxGlobal then
        local newIdx = ns.API.CreateMacro(stubName, "INV_MISC_QUESTIONMARK", "#showtooltip", false)
        if newIdx and newIdx > 0 then
            return newIdx, stubName, true
        end
    end

    return nil, stubName, false
end

local function FindFirstLearnedSpell(spellList, learnedSpells)
    if type(spellList) ~= "table" or type(learnedSpells) ~= "table" then
        return nil, nil
    end
    for _, spellName in ipairs(spellList) do
        local rec = learnedSpells[NormalizeSpellName(spellName)]
        if rec then
            return rec, spellName
        end
    end
    return nil, nil
end

local function PickupLearnedSpell(rec)
    if type(rec) ~= "table" then
        return false
    end
    ClearCursor()

    if rec.isModern and rec.slot and rec.spellBank ~= nil and type(C_SpellBook) == "table" and type(C_SpellBook.PickupSpellBookItem) == "function" then
        pcall(C_SpellBook.PickupSpellBookItem, rec.slot, rec.spellBank)
    elseif rec.slot and rec.bookType and type(PickupSpellBookItem) == "function" then
        pcall(PickupSpellBookItem, rec.slot, rec.bookType)
    end

    if (type(GetCursorInfo) ~= "function" or not GetCursorInfo()) and rec.spellID then
        if type(C_Spell) == "table" and type(C_Spell.PickupSpell) == "function" then
            pcall(C_Spell.PickupSpell, rec.spellID)
        elseif type(PickupSpell) == "function" then
            pcall(PickupSpell, rec.spellID)
        end
    end

    if type(GetCursorInfo) == "function" and not GetCursorInfo() then
        ClearCursor()
        return false
    end
    return true
end

local function VerifySpellOnSlot(slot, rec)
    if not ns.API.IsAvailable("GetActionInfo") then
        return true
    end
    local actionType, actionId = ns.API.GetActionInfo(slot)
    if actionType ~= "spell" then
        return false
    end
    if rec.spellID then
        return actionId == rec.spellID
    end
    local placedName = GetSpellNameByID(actionId)
    if placedName and rec.name and NormalizeSpellName(placedName) == NormalizeSpellName(rec.name) then
        return true
    end
    return false
end

local function PlaceSpellOnSlot(rec, slot)
    if not rec or not IsValidStaticSlot(slot) then
        return false
    end
    for _ = 1, 2 do
        if PickupLearnedSpell(rec) then
            PlaceAction(slot)
            ClearCursor()
            if VerifySpellOnSlot(slot, rec) then
                return true
            end
        end
    end
    return false
end

local function GetBagItemCount(itemID)
    if type(C_Item) == "table" and type(C_Item.GetItemCount) == "function" then
        return C_Item.GetItemCount(itemID) or 0
    end
    if type(GetItemCount) == "function" then
        return GetItemCount(itemID) or 0
    end
    return 0
end

local function VerifyItemOnSlot(slot, itemID)
    if not ns.API.IsAvailable("GetActionInfo") then
        return true
    end
    local actionType, actionId = ns.API.GetActionInfo(slot)
    return actionType == "item" and actionId == itemID
end

local function PlaceItemOnSlot(itemID, slot)
    if not itemID or not IsValidStaticSlot(slot) then
        return false
    end
    if GetBagItemCount(itemID) <= 0 then
        return false
    end
    for _ = 1, 2 do
        ClearCursor()
        if type(C_Item) == "table" and type(C_Item.PickupItem) == "function" then
            pcall(C_Item.PickupItem, itemID)
        elseif type(PickupItem) == "function" then
            pcall(PickupItem, itemID)
        end
        if type(GetCursorInfo) ~= "function" or GetCursorInfo() then
            PlaceAction(slot)
            ClearCursor()
            if VerifyItemOnSlot(slot, itemID) then
                return true
            end
        else
            ClearCursor()
        end
    end
    return false
end

ns.API.PlaceMacro = PlaceMacroOnSlot
ns.API.PlaceSpell = PlaceSpellOnSlot
ns.API.PlaceItem = PlaceItemOnSlot

-- Friendly aliases for /fam spec <SPEC> manual overrides.
local SPEC_ALIASES = {
    PROT   = "PROTECTION",
    RET    = "RETRIBUTION",
    RETRI  = "RETRIBUTION",
    RESTO  = "RESTORATION",
    DISC   = "DISCIPLINE",
    SUB    = "SUBTLETY",
    ASSA   = "ASSASSINATION",
    MUT    = "ASSASSINATION",
    BM     = "BEAST_MASTERY",
    MM     = "MARKSMANSHIP",
    SV     = "SURVIVAL",
    SURV   = "SURVIVAL",
    ELE    = "ELEMENTAL",
    ENH    = "ENHANCEMENT",
    DESTRO = "DESTRUCTION",
    DEMO   = "DEMONOLOGY",
    AFF    = "AFFLICTION",
    AFFLI  = "AFFLICTION",
    BAL    = "BALANCE",
    BOOM   = "BALANCE",
}

local function NormalizeSpecToken(token)
    if type(token) ~= "string" then
        return nil
    end
    local clean = Trim(token):upper():gsub("[%s%-]+", "_")
    if clean == "" then
        return nil
    end
    return SPEC_ALIASES[clean] or clean
end

local function ReadTalentTabPoints(tabIndex, activeGroup)
    if type(GetTalentTabInfo) ~= "function" then
        return nil, nil
    end
    local ok, r1, r2, r3, _, r5 = pcall(GetTalentTabInfo, tabIndex, false, false, activeGroup)
    if not ok then
        ok, r1, r2, r3, _, r5 = pcall(GetTalentTabInfo, tabIndex)
    end
    if not ok then
        return nil, nil
    end
    -- Classic / TBC / Forever signature: name, iconTexture, pointsSpent, fileName
    if type(r1) == "string" and type(r3) == "number" then
        return r1, r3
    end
    -- WotLK / Cata signature: id, name, description, iconTexture, pointsSpent
    if type(r2) == "string" and type(r5) == "number" then
        return r2, r5
    end
    return nil, nil
end

local function DetectActiveSpec(classToken, learnedSpells, ignoreManualOverride)
    local charKey = EnsureDB()
    local trees = ns.CLASS_SPEC_TREES and ns.CLASS_SPEC_TREES[classToken]
    local blueprint = ns.CLASS_BLUEPRINTS and ns.CLASS_BLUEPRINTS[classToken]
    local activeGroup = (type(GetActiveTalentGroup) == "function") and GetActiveTalentGroup() or nil

    -- 1. Explicit manual per-character override (/fam spec <SPEC>)
    local manual = ForeverAltsMacrosDB.specOverrides[charKey]
    if not ignoreManualOverride and type(manual) == "string" and manual ~= "" then
        return manual, "manual override", activeGroup, nil
    end

    -- 2. Dominant talent tree via GetTalentTabInfo (Dual Spec aware via activeGroup)
    if trees and type(GetNumTalentTabs) == "function" and type(GetTalentTabInfo) == "function" then
        local numTabs = GetNumTalentTabs() or 0
        if numTabs >= 3 then
            local pts = { 0, 0, 0 }
            local total = 0
            local bestIdx, bestPts = nil, -1
            for i = 1, 3 do
                local _, spent = ReadTalentTabPoints(i, activeGroup)
                if type(spent) == "number" then
                    pts[i] = spent
                    total = total + spent
                    if spent > bestPts then
                        bestPts = spent
                        bestIdx = i
                    end
                end
            end
            local splitStr = string.format("%d/%d/%d", pts[1], pts[2], pts[3])
            if total > 0 and bestIdx and trees[bestIdx] then
                return trees[bestIdx], "talents " .. splitStr, activeGroup, splitStr
            end
        end
    end

    -- 3. Modern retail-style fallback (if client exposes GetSpecialization)
    if trees and type(GetSpecialization) == "function" then
        local ok, specIdx = pcall(GetSpecialization)
        if ok and type(specIdx) == "number" and trees[specIdx] then
            return trees[specIdx], "specialization #" .. tostring(specIdx), activeGroup, nil
        end
    end

    -- 4. Deterministic signature talent-spell fallback (iterates CLASS_SPEC_TREES in order; requires exactly 1 match)
    if trees and blueprint and type(blueprint.specs) == "table" and type(learnedSpells) == "table" then
        local matches = {}
        for _, specKey in ipairs(trees) do
            local specDef = blueprint.specs[specKey]
            if specDef and type(specDef.detectSpells) == "table" then
                for _, spName in ipairs(specDef.detectSpells) do
                    if learnedSpells[NormalizeSpellName(spName)] then
                        matches[#matches + 1] = { specKey = specKey, spell = spName }
                        break
                    end
                end
            end
        end
        if #matches == 1 then
            return matches[1].specKey, "spell (" .. matches[1].spell .. ")", activeGroup, nil
        elseif #matches > 1 then
            return nil, "base (ambiguous spec spells)", activeGroup, nil
        end
    end

    return nil, "base (no talents)", activeGroup, "0/0/0"
end

-- Merge base class slots with any active spec override table (preserving slot order).
-- When includeFallback is true (default), emits the spec entry first as preference and
-- the base entry right after it as the leveling fallback floor (first usable entry wins).
local function MergeSlotsWithSpec(blueprint, specKey, includeFallback)
    local merged = {}
    if not blueprint or not blueprint.slots then
        return merged, false
    end

    local specDef = specKey and blueprint.specs and blueprint.specs[specKey]
    if not specDef or type(specDef.slots) ~= "table" then
        for _, s in ipairs(blueprint.slots) do
            merged[#merged + 1] = s
        end
        return merged, false
    end

    local emitFallback = (includeFallback ~= false)
    local overrideByKey = {}
    local overrideOrder = {}
    for _, ov in ipairs(specDef.slots) do
        overrideByKey[ov.key] = ov
        overrideOrder[#overrideOrder + 1] = ov.key
    end

    local applied = {}
    for _, baseSlot in ipairs(blueprint.slots) do
        local ov = overrideByKey[baseSlot.key]
        if ov then
            applied[baseSlot.key] = true
            if not ov.clear then
                merged[#merged + 1] = {
                    role         = ov.role or baseSlot.role,
                    key          = ov.key,
                    slot         = ov.slot or baseSlot.slot,
                    macro        = ov.macro,
                    spells       = ov.spells,
                    onlyIfEmpty  = ov.onlyIfEmpty,
                    offrole      = ov.offrole,
                    specOverride = specKey,
                }
                if emitFallback then
                    merged[#merged + 1] = {
                        role           = baseSlot.role,
                        key            = baseSlot.key,
                        slot           = baseSlot.slot,
                        macro          = baseSlot.macro,
                        spells         = baseSlot.spells,
                        onlyIfEmpty    = baseSlot.onlyIfEmpty,
                        offrole        = baseSlot.offrole,
                        isSpecFallback = true,
                    }
                end
            end
        else
            merged[#merged + 1] = baseSlot
        end
    end

    for _, key in ipairs(overrideOrder) do
        if not applied[key] then
            local ov = overrideByKey[key]
            if ov and not ov.clear then
                merged[#merged + 1] = {
                    role         = ov.role,
                    key          = ov.key,
                    slot         = ov.slot,
                    macro        = ov.macro,
                    spells       = ov.spells,
                    onlyIfEmpty  = ov.onlyIfEmpty,
                    offrole      = ov.offrole,
                    specOverride = specKey,
                }
            end
            applied[key] = true
        end
    end

    return merged, true
end

local function BuiltinLayoutProfileID(classToken, specKey)
    return "builtin:layout:" .. classToken .. ":" .. (specKey or "BASE")
end

local function ResolveLayoutProfile(profileId, classToken)
    if type(profileId) ~= "string" or profileId == "" then
        return nil, "INVALID_PROFILE_ID"
    end
    EnsureDB()
    local saved = ForeverAltsMacrosDB.profiles.layouts[profileId]
    if saved then
        if saved.classToken ~= classToken then
            return nil, "PROFILE_CLASS_MISMATCH"
        end
        return saved
    end
    local builtinClass, builtinSpec = profileId:match("^builtin:layout:([A-Z]+):([%w_]+)$")
    if builtinClass ~= classToken then
        return nil, builtinClass and "PROFILE_CLASS_MISMATCH" or "PROFILE_NOT_FOUND"
    end
    local blueprint = ns.CLASS_BLUEPRINTS and ns.CLASS_BLUEPRINTS[builtinClass]
    if not blueprint then
        return nil, "PROFILE_NOT_FOUND"
    end
    local specKey = builtinSpec ~= "BASE" and builtinSpec or nil
    if specKey and not (blueprint.specs and blueprint.specs[specKey]) then
        return nil, "PROFILE_NOT_FOUND"
    end
    local slots = MergeSlotsWithSpec(blueprint, specKey)
    return {
        id = profileId,
        name = specKey and (builtinClass .. " " .. specKey) or (builtinClass .. " Base"),
        kind = "layout",
        classToken = builtinClass,
        specKey = specKey,
        slots = slots,
        readonly = true,
    }
end

-- Read-only built-in bar presets: 3x12 and 4x12 keybound grids plus fixed click-only bar slots.
local BUILTIN_BARS_PRESETS = {
    ["builtin:bars:3x12"] = {
        id = "builtin:bars:3x12",
        name = "3x12 Keybound + Fixed Click Bars",
        kind = "bars",
        gridRows = 3,
        gridCols = 12,
        fixedSlots = { 36, 37, 48 }, -- Mount, Hearthstone, Sit (mouse-click only)
        cells = {},
        readonly = true,
    },
    ["builtin:bars:4x12"] = {
        id = "builtin:bars:4x12",
        name = "4x12 Keybound + Fixed Click Bars",
        kind = "bars",
        gridRows = 4,
        gridCols = 12,
        fixedSlots = { 36, 37, 48 }, -- Mount, Hearthstone, Sit (mouse-click only)
        cells = {},
        readonly = true,
    },
}

local function ResolveBarsProfile(profileId)
    if type(profileId) ~= "string" or profileId == "" then
        return nil, "INVALID_PROFILE_ID"
    end
    EnsureDB()
    local profile = ForeverAltsMacrosDB.profiles.bars[profileId] or BUILTIN_BARS_PRESETS[profileId]
    if not profile then
        return nil, "PROFILE_NOT_FOUND"
    end
    local slots = {}
    for _, cell in ipairs(profile.cells or {}) do
        slots[cell.token] = cell.slot
    end
    return profile, slots
end

-- Flatten unified ClassData blueprint (+ active spec overrides) into Layer 1 (macros) and Layer 3 (spells).
local function BuildPackForCurrentCharacter(learnedSpells, layoutProfile)
    local _, classToken = UnitClass("player")
    local blueprint = ns.CLASS_BLUEPRINTS and ns.CLASS_BLUEPRINTS[classToken]
    local specKey, specSource, activeGroup, treeSplit = DetectActiveSpec(classToken, learnedSpells)
    local activeSlots, usedSpecLayer = MergeSlotsWithSpec(blueprint, specKey)
    if layoutProfile then
        activeSlots = layoutProfile.slots
        usedSpecLayer = layoutProfile.specKey ~= nil
        specKey = layoutProfile.specKey
        specSource = "saved layout profile"
    end
    local macroEntries = {}
    local spellEntries = {}

    if ns.GENERAL_MACROS then
        for _, entry in ipairs(ns.GENERAL_MACROS) do
            local rec = {}
            for key, value in pairs(entry) do
                rec[key] = value
            end
            rec.ownership = rec.ownership or "universal"
            macroEntries[#macroEntries + 1] = rec
        end
    end

    local sharedMacroNames = BuildSharedClassMacroSet()
    local priorityClassMacros = {}
    local regularClassMacros = {}

    for _, slotDef in ipairs(activeSlots) do
        if slotDef.macro then
            local isShared = sharedMacroNames[slotDef.macro.name] == true
            local macroScope = slotDef.macro.scope or "character"
            local rec = {
                key            = slotDef.key,
                slot           = slotDef.slot,
                role           = slotDef.role,
                name           = slotDef.macro.name,
                scope          = macroScope,
                ownership      = slotDef.macro.ownership
                    or (macroScope == "general" and "class" or "character"),
                ownerClass     = slotDef.macro.ownerClass or classToken,
                icon           = slotDef.macro.icon,
                body           = slotDef.macro.body,
                requiresSpell  = slotDef.macro.requiresSpell,
                legacyNames    = slotDef.macro.legacyNames,
                specOverride   = slotDef.specOverride,
                isSpecFallback = slotDef.isSpecFallback,
                preferChar     = isShared or slotDef.macro.preferChar == true,
            }
            -- Keep same-key spec/base pairs adjacent; only promote keys whose primary macro is shared.
            if rec.preferChar and not rec.isSpecFallback then
                priorityClassMacros[#priorityClassMacros + 1] = rec
            else
                regularClassMacros[#regularClassMacros + 1] = rec
            end
        end
        if slotDef.spells then
            spellEntries[#spellEntries + 1] = {
                key            = slotDef.key,
                slot           = slotDef.slot,
                role           = slotDef.role,
                spells         = slotDef.spells,
                onlyIfEmpty    = slotDef.onlyIfEmpty,
                specOverride   = slotDef.specOverride,
                isSpecFallback = slotDef.isSpecFallback,
            }
        end
    end

    for _, rec in ipairs(priorityClassMacros) do
        macroEntries[#macroEntries + 1] = rec
    end
    for _, rec in ipairs(regularClassMacros) do
        macroEntries[#macroEntries + 1] = rec
    end

    if ns.UNIVERSAL_SPELLS then
        for _, sp in ipairs(ns.UNIVERSAL_SPELLS) do
            spellEntries[#spellEntries + 1] = sp
        end
    end

    local specInfo = {
        key           = specKey,
        source        = specSource,
        activeGroup   = activeGroup,
        treeSplit     = treeSplit,
        usedSpecLayer = usedSpecLayer,
    }
    return classToken, blueprint, macroEntries, spellEntries, specInfo
end

local function FormatCandidates(candidates)
    if type(candidates) ~= "table" then
        return tostring(candidates)
    end
    return table.concat(candidates, ", ")
end

local function FormatReplaceNote(slot, targetType, targetKey)
    local desc, curType, curVal = DescribeSlotAction(slot)
    if not desc then
        return ""
    end
    if curType == targetType then
        if targetType == "macro" and curVal == targetKey then
            return ""
        elseif targetType == "spell" and type(curVal) == "string" and type(targetKey) == "string"
            and NormalizeSpellName(curVal) == NormalizeSpellName(targetKey) then
            return ""
        elseif targetType == "item" and curVal == targetKey then
            return ""
        end
    end
    return " [would replace " .. desc .. "]"
end

local function CollectMissingLoaderAPIs(mode, macroEntries, spellEntries, learnedSpells, actionPlan)
    local missing = {}
    local function requireFunction(name)
        if type(_G[name]) ~= "function" then
            missing[#missing + 1] = name
        end
    end
    local function hasLayerSlot(layerPlan)
        for _, planEntry in ipairs(layerPlan) do
            if planEntry.slot then
                return true
            end
        end
        return false
    end
    local function hasAnyActionSlot()
        local plans = { actionPlan.macros, actionPlan.autopilot, actionPlan.spells, actionPlan.items }
        for _, layerPlan in ipairs(plans) do
            if hasLayerSlot(layerPlan) then
                return true
            end
        end
        return false
    end

    if mode ~= "scan" then
        requireFunction("GetNumMacros")
        requireFunction("GetMacroInfo")
    end
    if mode ~= "scan" and (#macroEntries > 0 or #(ns.AUTOPILOT_MACROS or {}) > 0) then
        requireFunction("CreateMacro")
        requireFunction("EditMacro")
    end

    if mode == "run" and hasAnyActionSlot() then
        requireFunction("GetActionInfo")
        requireFunction("ClearCursor")
        requireFunction("PlaceAction")

        if hasLayerSlot(actionPlan.macros) or hasLayerSlot(actionPlan.autopilot) then
            requireFunction("PickupMacro")
        end

        for index, spellEntry in ipairs(spellEntries) do
            if actionPlan.spells[index].slot and FindFirstLearnedSpell(spellEntry.spells, learnedSpells) then
                local spellBookPickup = type(PickupSpellBookItem) == "function"
                    or (type(C_SpellBook) == "table" and type(C_SpellBook.PickupSpellBookItem) == "function")
                local spellIdPickup = type(PickupSpell) == "function"
                    or (type(C_Spell) == "table" and type(C_Spell.PickupSpell) == "function")
                if not spellBookPickup and not spellIdPickup then
                    missing[#missing + 1] = "spell pickup API (legacy or modern)"
                    break
                end
            end
        end

        if hasLayerSlot(actionPlan.items) then
            local itemCountAPI = type(GetItemCount) == "function"
                or (type(C_Item) == "table" and type(C_Item.GetItemCount) == "function")
            local itemPickupAPI = type(PickupItem) == "function"
                or (type(C_Item) == "table" and type(C_Item.PickupItem) == "function")
            if not itemCountAPI then
                missing[#missing + 1] = "item-count API (legacy or modern)"
            end
            if not itemPickupAPI then
                missing[#missing + 1] = "item pickup API (legacy or modern)"
            end
        end
    end

    return missing
end

local publicPlanSequence = 0

-- Fixed utility bar rules for tracking slots 26, 27 (Herbs/Minerals dedupe), and 38 (Dwarf Find Treasure).
-- Slots 25 ("Auto") and 39 ("Random Pet") live in ns.GENERAL_MACROS and are managed by Layer 1.
local function ApplyFixedUtilityBarRules(mode, learnedSpells, claimedSlots, mutationSnapshot)
    if mode == "create" or mode == "plan" then
        return
    end

    local function SnapshotActionIfNeeded(slot)
        if mutationSnapshot and mutationSnapshot.actions and not mutationSnapshot.actions[slot]
            and ns.API.IsAvailable("GetActionInfo") then
            mutationSnapshot.actions[slot] = CaptureActionState(slot)
        end
    end

    -- Resolve a tracking spell only if actually learned by the character.
    local function ResolveTrackingRec(spellName)
        local key = NormalizeSpellName(spellName)
        local rec = learnedSpells[key]
        if rec then
            return rec
        end
        local spellID
        if type(C_Spell) == "table" and type(C_Spell.GetSpellInfo) == "function" then
            local info = C_Spell.GetSpellInfo(spellName)
            if info and info.spellID then
                spellID = info.spellID
            end
        elseif type(GetSpellInfo) == "function" then
            spellID = select(7, GetSpellInfo(spellName))
        end
        if spellID then
            local known = (type(IsSpellKnown) == "function" and IsSpellKnown(spellID))
                or (type(IsPlayerSpell) == "function" and IsPlayerSpell(spellID))
            if known then
                return { name = spellName, spellID = spellID }
            end
        end
        return nil
    end

    local function IsTrackingSpellOnSlot(slot)
        if type(GetActionInfo) ~= "function" then
            return false
        end
        local actionType, actionID = GetActionInfo(slot)
        if actionType ~= "spell" or not actionID then
            return false
        end
        local name
        if type(C_Spell) == "table" and type(C_Spell.GetSpellInfo) == "function" then
            local info = C_Spell.GetSpellInfo(actionID)
            name = info and info.name
        elseif type(GetSpellInfo) == "function" then
            name = GetSpellInfo(actionID)
        end
        if type(name) ~= "string" then
            return false
        end
        local norm = NormalizeSpellName(name)
        return norm == "find herbs" or norm == "find minerals"
    end

    -- Slots 26 & 27: Find Herbs / Find Minerals deduplication
    local herbRec = ResolveTrackingRec("Find Herbs")
    local mineRec = ResolveTrackingRec("Find Minerals")
    local slot26Rec = herbRec or mineRec
    local slot27Rec = (herbRec and mineRec) and mineRec or nil

    if mode == "scan" then
        Print(string.format("  [U][%s] Slot 26 -> %s",
            slot26Rec and "OK" or "EMPTY", slot26Rec and slot26Rec.name or "<blank>"))
        Print(string.format("  [U][%s] Slot 27 -> %s",
            slot27Rec and "OK" or "KEEP/CLEAR", slot27Rec and slot27Rec.name or "<clear only if tracking>"))
    else
        if slot26Rec and not claimedSlots[26] and not IsProtectedKey("SLOT26") then
            SnapshotActionIfNeeded(26)
            if ns.API.PlaceSpell(slot26Rec, 26) then
                claimedSlots[26] = "U"
            else
                Warn(string.format("  [U][FAIL] Could not place %s on Slot 26.", slot26Rec.name))
            end
        end
        if not claimedSlots[27] and not IsProtectedKey("SLOT27") then
            if slot27Rec then
                SnapshotActionIfNeeded(27)
                if ns.API.PlaceSpell(slot27Rec, 27) then
                    claimedSlots[27] = "U"
                else
                    Warn(string.format("  [U][FAIL] Could not place %s on Slot 27.", slot27Rec.name))
                end
            elseif IsTrackingSpellOnSlot(27) and type(PickupAction) == "function" and type(ClearCursor) == "function" then
                SnapshotActionIfNeeded(27)
                RemoveActionFromSlot(27)
            end
        end
    end

    -- Slot 38: Find Treasure (Dwarf only; otherwise leave blank / untouched)
    local raceToken = (type(UnitRace) == "function") and select(2, UnitRace("player")) or nil
    local isDwarf = type(raceToken) == "string" and raceToken:upper() == "DWARF"
    local treasureRec = isDwarf and ResolveTrackingRec("Find Treasure") or nil
    if mode == "scan" then
        Print(string.format("  [U][%s] Slot 38 -> %s",
            treasureRec and "OK" or "BLANK", treasureRec and treasureRec.name or "<leave blank>"))
    elseif treasureRec and not claimedSlots[38] and not IsProtectedKey("SLOT38") then
        SnapshotActionIfNeeded(38)
        if ns.API.PlaceSpell(treasureRec, 38) then
            claimedSlots[38] = "U"
        else
            Warn("  [U][FAIL] Could not place Find Treasure on Slot 38.")
        end
    end
end


local function NormalizeLoaderErrors(code, detail, errors)
    local normalizedErrors = {}
    for _, planError in ipairs(errors or {}) do
        if type(planError) == "table" then
            normalizedErrors[#normalizedErrors + 1] = planError
        else
            normalizedErrors[#normalizedErrors + 1] = {
                code = code,
                detail = tostring(planError),
            }
        end
    end
    if #normalizedErrors == 0 then
        normalizedErrors[1] = { code = code, detail = detail }
    end
    return normalizedErrors
end

local function BuildSpecSpellOwnedKeys(spellEntries, learnedSpells, mode)
    local owned = {}
    if mode ~= "create" then
        for _, sp in ipairs(spellEntries) do
            if sp.specOverride and not IsProtectedKey(sp.key) then
                local rec = FindFirstLearnedSpell(sp.spells, learnedSpells)
                if rec then
                    owned[sp.key] = true
                end
            end
        end
    end
    return owned
end

local function RunLoader(mode, options)
    options = type(options) == "table" and options or {}
    local planningOnly = mode == "plan"
    if planningOnly then
        mode = options.mode == "create" and "create" or "run"
    end
    local function fail(code, detail, errors)
        local normalizedErrors = NormalizeLoaderErrors(code, detail, errors)
        local result = {
            mode = mode,
            success = false,
            code = code,
            detail = detail,
            errors = normalizedErrors,
        }
        ns.LAST_LOADER_RESULT = result
        if planningOnly or mode == "scan" then
            publicPlanSequence = publicPlanSequence + 1
            ns.LAST_PLAN = {
                id = publicPlanSequence,
                version = 1,
                mode = mode,
                validated = false,
                classToken = type(UnitClass) == "function" and select(2, UnitClass("player")) or nil,
                errors = normalizedErrors,
            }
            EmitAPIEvent("PLAN_UPDATED", ns.LAST_PLAN)
        end
        return result
    end

    if mode ~= "scan" or planningOnly then
        ns.LAST_LOADER_RESULT = nil
    end
    ns.LAST_PLAN = nil
    if mode ~= "scan" and not planningOnly then
        if type(InCombatLockdown) ~= "function" then
            Err("Required WoW API unavailable: InCombatLockdown.")
            return fail("UNSUPPORTED_API", "InCombatLockdown is unavailable.")
        end
        if InCombatLockdown() then
            Err("Cannot create or place macros while in combat. Leave combat and run /loadmacros again.")
            return fail("COMBAT_LOCKDOWN", "Leave combat before applying macros or actions.")
        end
    end

    local learnedSpells, scannedAny = BuildLearnedSpellSet()
    local _, currentClassToken = UnitClass("player")
    local layoutProfile, profileError
    if options.layoutProfileId then
        layoutProfile, profileError = ResolveLayoutProfile(options.layoutProfileId, currentClassToken)
        if not layoutProfile then
            Err("Layout profile unavailable: " .. tostring(profileError) .. ".")
            return fail(profileError, "The selected layout profile is unavailable for this class.")
        end
    end
    local barsProfile, profileSlots
    if options.barProfileId then
        barsProfile, profileSlots = ResolveBarsProfile(options.barProfileId)
        if not barsProfile then
            Err("Bars profile unavailable: " .. tostring(profileSlots) .. ".")
            return fail(profileSlots, "The selected bars profile is unavailable.")
        end
    end
    local classToken, blueprint, macroEntries, spellEntries, specInfo =
        BuildPackForCurrentCharacter(learnedSpells, layoutProfile)
    if not blueprint then
        Err("No blueprint found for class: " .. tostring(classToken))
        return fail("NO_BLUEPRINT", "No blueprint found for class: " .. tostring(classToken))
    end
    local entryShapeErrors = ValidateLoaderEntryShapes(macroEntries, spellEntries)
    if #entryShapeErrors > 0 then
        for _, validationError in ipairs(entryShapeErrors) do
            Err("[PLAN_ENTRY_INVALID] " .. validationError)
        end
        Print(string.format("Plan validation blocked: %d malformed entry/entries; no macros or action bars were changed.",
            #entryShapeErrors))
        return fail("PLAN_ENTRY_INVALID", "One or more plan entries are malformed.", entryShapeErrors)
    end

    local charName = UnitName("player") or "Unknown"
    local specLabel = specInfo.key or "BASE"
    local groupNote = specInfo.activeGroup and (" Spec " .. tostring(specInfo.activeGroup) .. ":") or ""
    local layerNote = specInfo.usedSpecLayer and " [spec override active]" or ""
    Print(string.format(
        "%s mode for %s (%s%s %s via %s%s — %d macros, %d spell slots)...",
        mode == "scan" and "Dry-run scan" or (mode == "create" and "Macro-only create" or "Loading"),
        charName,
        tostring(classToken),
        groupNote,
        specLabel,
        tostring(specInfo.source),
        layerNote,
        #macroEntries,
        #spellEntries
    ))
    local druidForms = (classToken == "DRUID") and BuildDruidFormMap(learnedSpells) or nil

    local charCreated, charUpdated = 0, 0
    local genCreated, genUpdated = 0, 0
    local overflowCreated, overflowUpdated = 0, 0
    local placed, unbound, errors = 0, 0, 0
    local unlearnedSkipped, removedFromBars, protectedSkipped, modifierConflicts = 0, 0, 0, 0
    local unboundTokens = {}
    local claimedKeys = {}
    local claimedSlots = {}

    local actionPlan = {
        macros = {},
        autopilot = {},
        spells = {},
        items = {},
    }
    local function PlanEntries(entries, layer, layerPlan)
        for _, entry in ipairs(entries or {}) do
            local slot, command, matched, confidence =
                ResolveKeyTokenToSlot(entry.key, entry.slot, profileSlots)
            local source = "unresolved"
            local reason
            if command == "SLOT_OVERRIDE" then
                source = "slot override"
            elseif command == "FIXED_SLOT" then
                source = "fixed slot"
            elseif command == "BAR_PROFILE" then
                source = "bars profile"
            elseif slot then
                source = "binding"
            end
            if slot then
                reason = "resolved via " .. source
            elseif command then
                reason = "binding command " .. tostring(command) .. " did not resolve to a static slot"
            else
                reason = "none of the candidate bindings resolved"
            end

            local planEntry = {
                layer = layer,
                token = entry.key,
                role = entry.role,
                label = entry.name or (type(entry.spells) == "table" and table.concat(entry.spells, " / "))
                    or (entry.itemID and tostring(entry.itemID)),
                ownership = entry.ownership,
                ownerClass = entry.ownerClass,
                ownerCharacter = entry.ownerCharacter,
                slot = slot,
                command = command,
                matched = matched,
                source = source,
                confidence = confidence or "unresolved",
                reason = reason,
            }
            layerPlan[#layerPlan + 1] = planEntry
        end
    end

    PlanEntries(macroEntries, "M", actionPlan.macros)
    PlanEntries(ns.AUTOPILOT_MACROS, "A", actionPlan.autopilot)
    PlanEntries(spellEntries, "S", actionPlan.spells)
    PlanEntries(ns.UNIVERSAL_ITEMS, "I", actionPlan.items)

    local planCollisions = {}
    local planKeyCollisions = {}
    local plannedSlots = {}
    local plannedKeys = {}
    local orderedPlans = { actionPlan.macros, actionPlan.autopilot, actionPlan.spells, actionPlan.items }
    for _, layerPlan in ipairs(orderedPlans) do
        for _, planEntry in ipairs(layerPlan) do
            local previousKeyEntry = plannedKeys[planEntry.token]
            if previousKeyEntry and previousKeyEntry.slot and planEntry.slot
                and previousKeyEntry.slot ~= planEntry.slot then
                planKeyCollisions[#planKeyCollisions + 1] = {
                    first = previousKeyEntry,
                    second = planEntry,
                }
            elseif not previousKeyEntry or (not previousKeyEntry.slot and planEntry.slot) then
                plannedKeys[planEntry.token] = planEntry
            end
            if planEntry.slot then
                local previous = plannedSlots[planEntry.slot]
                if previous and previous.token ~= planEntry.token then
                    planCollisions[#planCollisions + 1] = {
                        slot = planEntry.slot,
                        first = previous,
                        second = planEntry,
                    }
                elseif not previous then
                    plannedSlots[planEntry.slot] = planEntry
                end
            end
        end
    end

    local function DescribePlanEntry(planEntry)
        local role = planEntry.role and (" {" .. planEntry.role .. "}") or ""
        local label = planEntry.label and (" -> \"" .. tostring(planEntry.label) .. "\"") or ""
        return string.format("%s [%s]%s%s", planEntry.layer, tostring(planEntry.token), role, label)
    end

    for _, collision in ipairs(planKeyCollisions) do
        local message = string.format(
            "[PLAN_KEY_COLLISION] token %s resolves to different slots (%s: %s, %s: %s).",
            tostring(collision.first.token), DescribePlanEntry(collision.first), tostring(collision.first.slot),
            DescribePlanEntry(collision.second), tostring(collision.second.slot))
        if mode == "scan" then
            Warn("[WARNING]" .. message)
        else
            Err("[ERROR]" .. message)
        end
    end

    for _, collision in ipairs(planCollisions) do
        local message = string.format("[PLAN_SLOT_COLLISION] slot %d is claimed by %s and %s.",
            collision.slot, DescribePlanEntry(collision.first), DescribePlanEntry(collision.second))
        if mode == "scan" then
            Warn("[WARNING]" .. message)
        else
            Err("[ERROR]" .. message)
        end
    end
    if mode ~= "scan" and (#planCollisions > 0 or #planKeyCollisions > 0) then
        if #planCollisions > 0 then
            Print(string.format("Plan validation blocked: %d physical slot collision(s); no macros or action bars were changed.",
                #planCollisions))
            if #planKeyCollisions > 0 then
                Print(string.format("Plan validation also found %d symbolic key collision(s).", #planKeyCollisions))
            end
        elseif #planKeyCollisions > 0 then
            Print(string.format(
                "Plan validation blocked: %d symbolic key collision(s); no macros or action bars were changed.",
                #planKeyCollisions))
        end
        local collisions = {}
        for _, collision in ipairs(planCollisions) do
            collisions[#collisions + 1] = {
                code = "PLAN_SLOT_COLLISION",
                slot = collision.slot,
                first = DescribePlanEntry(collision.first),
                second = DescribePlanEntry(collision.second),
            }
        end
        for _, collision in ipairs(planKeyCollisions) do
            collisions[#collisions + 1] = {
                code = "PLAN_KEY_COLLISION",
                token = collision.first.token,
                firstSlot = collision.first.slot,
                secondSlot = collision.second.slot,
            }
        end
        return fail(#planCollisions > 0 and "PLAN_SLOT_COLLISION" or "PLAN_KEY_COLLISION",
            "The plan contains conflicting physical slots or symbolic keys.", collisions)
    end

    local missingAPIs = CollectMissingLoaderAPIs(mode, macroEntries, spellEntries, learnedSpells, actionPlan)
    if #missingAPIs > 0 then
        Err("Required WoW API unavailable: " .. table.concat(missingAPIs, ", ")
            .. ". No macros or action bars were changed.")
        return fail("UNSUPPORTED_API", "Required WoW API unavailable: " .. table.concat(missingAPIs, ", "),
            missingAPIs)
    end

    local characterKey = EnsureDB()
    local preparedMacroEntries, macroPlanErrors = ValidateMacroPlan(
        macroEntries, classToken, characterKey, learnedSpells, scannedAny, druidForms)
    if #macroPlanErrors > 0 then
        local report = mode == "scan" and Warn or Err
        local hasUntrackedOwnershipConflict = false
        for _, validationError in ipairs(macroPlanErrors) do
            report("[PLAN_MACRO_INVALID] " .. validationError)
            if validationError:find("ownership_conflict:", 1, true)
                and validationError:find("(untracked owner)", 1, true) then
                hasUntrackedOwnershipConflict = true
            end
        end
        if mode ~= "scan" then
            Print(string.format(
                "Plan validation blocked: %d macro validation/ownership conflict(s); no macros or action bars were changed.",
                #macroPlanErrors))
            if hasUntrackedOwnershipConflict then
                Print("Remediation: use /fam adopt <macro name> or /fam adopt all to claim untracked pack-named macros, then rerun.")
            end
            return fail("PLAN_VALIDATION_FAILED", "Macro plan validation failed.", macroPlanErrors)
        end
    end

    actionPlan.validated = #macroPlanErrors == 0
    if not actionPlan.validated and mode ~= "scan" then
        Err("Plan validation failed; no macros or action bars were changed.")
        return fail("PLAN_VALIDATION_FAILED", "Macro plan validation failed.", macroPlanErrors)
    end
    if planningOnly or mode == "scan" or mode == "run" or mode == "create" then
        publicPlanSequence = publicPlanSequence + 1
        local publicPlan = {
            id = publicPlanSequence,
            version = 1,
            mode = mode,
            validated = #planCollisions == 0 and #planKeyCollisions == 0 and #macroPlanErrors == 0
                and #missingAPIs == 0,
            classToken = classToken,
            activeSpec = specInfo.key,
            specSource = specInfo.source,
            dualSpecGroup = specInfo.activeGroup,
            layoutProfileId = options.layoutProfileId,
            barProfileId = options.barProfileId,
            layers = actionPlan,
            errors = {},
        }
        for _, collision in ipairs(planCollisions) do
            publicPlan.errors[#publicPlan.errors + 1] = {
                code = "PLAN_SLOT_COLLISION",
                slot = collision.slot,
                first = DescribePlanEntry(collision.first),
                second = DescribePlanEntry(collision.second),
            }
        end
        for _, collision in ipairs(planKeyCollisions) do
            publicPlan.errors[#publicPlan.errors + 1] = {
                code = "PLAN_KEY_COLLISION",
                token = collision.first.token,
                firstSlot = collision.first.slot,
                secondSlot = collision.second.slot,
            }
        end
        for _, validationError in ipairs(macroPlanErrors) do
            publicPlan.errors[#publicPlan.errors + 1] = {
                code = "PLAN_VALIDATION_FAILED",
                detail = validationError,
            }
        end
        for _, missingAPI in ipairs(missingAPIs) do
            publicPlan.errors[#publicPlan.errors + 1] = {
                code = "UNSUPPORTED_API",
                api = missingAPI,
            }
        end
        ns.LAST_PLAN = CloneDTO(publicPlan)
        EmitAPIEvent("PLAN_UPDATED", ns.LAST_PLAN)
        if planningOnly then
            return ns.LAST_PLAN
        end
    end
    local mutationSnapshot = BeginMutationSnapshot(mode, actionPlan)

    if mode == "run" then
        local warnedFallbackTokens = {}
        local plans = { actionPlan.macros, actionPlan.autopilot, actionPlan.spells, actionPlan.items }
        for _, layerPlan in ipairs(plans) do
            for _, planEntry in ipairs(layerPlan) do
                local token = tostring(planEntry.token)
                if planEntry.confidence == "fallback" and not warnedFallbackTokens[token] then
                    warnedFallbackTokens[token] = true
                    Warn(string.format(
                        "[WARNING][FALLBACK_SLOT] [%s] inferred slot %d from %s; verify with /fam scan or pin it with /fam slot.",
                        token, planEntry.slot, planEntry.source))
                end
            end
        end
    end

    if mode == "run" then
        EnforceAutoPushSetting(false)
    end

    -- Pre-check keys where an active spec override defines a learned plain spell (so base macros don't shadow spec spells).
    local specSpellOwnedKeys = BuildSpecSpellOwnedKeys(spellEntries, learnedSpells, mode)

    -- Layer 1: [M] Macros (General + Class; spec preference precedes base fallback on the same key)
    for entryIndex, entry in ipairs(macroEntries) do
        local roleTag = entry.role and (" {" .. entry.role .. "}") or ""
        if IsProtectedKey(entry.key) then
            protectedSkipped = protectedSkipped + 1
            claimedKeys[entry.key] = "PROTECTED"
            if mode == "scan" then
                Print(string.format("  [M][PROTECTED] [%s]%s -> \"%s\" (skipped by /fam protect)",
                    entry.key, roleTag, entry.name))
            end
        else
            local resolution = actionPlan.macros[entryIndex]
            local slot, cmdOrLast, matchedOrCandidates = resolution.slot, resolution.command, resolution.matched
            if claimedKeys[entry.key] or (slot and claimedSlots[slot]) then
                if mode == "scan" then
                    Print(string.format("  [M][SKIP] [%s]%s -> \"%s\" (claimed by higher-priority macro)",
                        entry.key, roleTag, entry.name))
                end
            elseif entry.isSpecFallback and specSpellOwnedKeys[entry.key] then
                if mode == "scan" then
                    Print(string.format("  [M][SKIP] [%s]%s -> \"%s\" (spec spell takes priority)",
                        entry.key, roleTag, entry.name))
                end
            else
                local prepared = preparedMacroEntries[entryIndex]
                local compiledBody, wasAdapted = prepared.compiledBody, prepared.wasAdapted
                local usable, usableReason = prepared.usable, prepared.usableReason
                local prefixedName = MakePrefixedName(classToken, entry.name)
                local resolvedWowKey = (cmdOrLast == "FIXED_SLOT") and "" or
                    ((cmdOrLast == "SLOT_OVERRIDE") and GetCandidateKeys(entry.key)[1] or matchedOrCandidates)

                if mode == "scan" then
                    if not usable then
                        unlearnedSkipped = unlearnedSkipped + 1
                        local wouldRemove = ""
                        if slot and ns.API.IsAvailable("GetActionInfo") then
                            local actionType, actionId = ns.API.GetActionInfo(slot)
                            if actionType == "macro" then
                                local macroName = GetSlotMacroName(slot, actionId)
                                if (not IsProtectedAutopilotMacro(macroName)) and MatchesPackEntryMacro(macroName, entry, prefixedName) then
                                    wouldRemove = string.format(" — would remove \"%s\" from slot %d",
                                        tostring(macroName), slot)
                                end
                            end
                        end
                        Print(string.format(
                            "  [M][UNLEARNED] [%s]%s -> \"%s\" (%s; %s — won't create)%s",
                            entry.key, roleTag, entry.name, entry.scope, tostring(usableReason), wouldRemove
                        ))
                    elseif slot then
                        claimedKeys[entry.key] = "M"
                        claimedSlots[slot] = "M"
                        local replaceNote = FormatReplaceNote(slot, "macro", entry.name)
                        if replaceNote ~= "" and FormatReplaceNote(slot, "macro", prefixedName) == "" then
                            replaceNote = ""
                        end
                        local specTag = entry.specOverride and (" [spec:" .. entry.specOverride .. "]") or ""
                        Print(string.format(
                            "  [M][OK] [%s]%s -> \"%s\" (%s)%s%s => key '%s' (%s) -> slot %d [via %s, %s confidence]%s",
                            entry.key, roleTag, entry.name, entry.scope,
                            specTag,
                            wasAdapted and " [leveling-adapted]" or "",
                            tostring(matchedOrCandidates), tostring(cmdOrLast), slot, resolution.source,
                            resolution.confidence, replaceNote
                        ))
                        modifierConflicts = modifierConflicts +
                            CheckMacroModifierConflicts(entry, resolvedWowKey, compiledBody)
                    else
                        claimedKeys[entry.key] = "M"
                        Warn(string.format(
                            "  [M][UNBOUND] [%s]%s -> \"%s\" (%s) (tried: %s%s)",
                            entry.key, roleTag, entry.name, entry.scope,
                            FormatCandidates(matchedOrCandidates),
                            cmdOrLast and (", last cmd: " .. tostring(cmdOrLast)) or ""
                        ))
                        unbound = unbound + 1
                    end
                elseif not usable then
                    -- Bugfix #3: Do NOT create macros whose spells aren't learned yet (saves macro slots & prevents premature General overflow).
                    unlearnedSkipped = unlearnedSkipped + 1
                    if mode ~= "create" and slot and not entry.preserveExisting then
                        local removed = RemoveUnlearnedMacroOnSlot(slot, entry, prefixedName)
                        if removed then
                            removedFromBars = removedFromBars + 1
                        end
                    end
                else
                    local macroIdx, status, tab = UpsertMacro(entry, classToken, compiledBody)
                    if not macroIdx then
                        errors = errors + 1
                        if status == "both_tabs_full" then
                            Warn(string.format(
                                "  Character class cap (%d slots reserved for Autopilot) and General (120/120) tabs are full; skipping \"%s\" [%s].",
                                GetAutopilotReservedSlots(classToken), entry.name, entry.key))
                        elseif status == "cross_class_macro_conflict" then
                            Err(string.format(
                                '  Skipped "%s" [%s]: an account-wide macro with the same name has a different body; refusing to overwrite it.',
                                entry.name, entry.key))
                        else
                            Err(string.format("  Failed \"%s\" [%s]: %s", entry.name, entry.key, tostring(status)))
                        end
                    else
                        if not entry.preserveExisting and status ~= "existing" then
                            RecordMacroOwnership(macroIdx, tab, entry, classToken, characterKey)
                        end
                        if status ~= "existing" then
                            if tab == "char" then
                                if status == "created" then
                                    charCreated = charCreated + 1
                                else
                                    charUpdated = charUpdated +
                                        1
                                end
                            elseif tab == "overflow" then
                                if status == "created" then
                                    overflowCreated = overflowCreated + 1
                                else
                                    overflowUpdated =
                                        overflowUpdated + 1
                                end
                            else
                                if status == "created" then genCreated = genCreated + 1 else genUpdated = genUpdated + 1 end
                            end
                        end

                        local tabLabel = (tab == "overflow") and "general-overflow" or tostring(tab)
                        if mode == "create" then
                            claimedKeys[entry.key] = "M"
                            Print(string.format("  [%s] \"%s\" (%s, idx %d)%s", status:upper(), entry.name, tabLabel,
                                macroIdx, wasAdapted and " [leveling-adapted]" or ""))
                        elseif slot then
                            if ns.API.PlaceMacro(macroIdx, slot) then
                                placed = placed + 1
                                claimedKeys[entry.key] = "M"
                                claimedSlots[slot] = "M"
                                modifierConflicts = modifierConflicts +
                                    CheckMacroModifierConflicts(entry, resolvedWowKey, compiledBody)
                            else
                                errors = errors + 1
                                Err(string.format("  Verification failed placing \"%s\" onto slot %d", entry.name, slot))
                            end
                        else
                            claimedKeys[entry.key] = "M"
                            unbound = unbound + 1
                            unboundTokens[#unboundTokens + 1] = entry.key
                            Warn(string.format(
                                "  [%s] \"%s\" (%s) saved, but key [%s] is unbound (tried: %s)",
                                status:upper(), entry.name, tabLabel, entry.key, FormatCandidates(matchedOrCandidates)
                            ))
                        end
                    end
                end
            end
        end
    end

    -- Layer 2: [A] Dalorrian's Consumable Autopilot (never edited; auto-stubs if missing using detected short/long style)
    local apTotal, apPlaced, apStubbed, apSkipped, apUnbound = 0, 0, 0, 0, 0
    local apSkippedDetails = {}
    local usesMana = IsManaClass(classToken)
    local apStyle = DetectAutopilotNamingStyle()

    if mode ~= "create" and ns.AUTOPILOT_MACROS then
        for apIndex, ap in ipairs(ns.AUTOPILOT_MACROS) do
            if ap.manaOnly and not usesMana then
                if mode == "scan" then
                    Print(string.format("  [A][SKIP] [%s] -> \"%s\" (non-mana class)", ap.key, ap.name))
                end
            else
                apTotal = apTotal + 1
                if IsProtectedKey(ap.key) then
                    apSkipped = apSkipped + 1
                    protectedSkipped = protectedSkipped + 1
                    apSkippedDetails[#apSkippedDetails + 1] = ap.name .. " (protected)"
                    if mode == "scan" then
                        Print(string.format("  [A][PROTECTED] [%s] -> \"%s\" (skipped by /fam protect)", ap.key, ap.name))
                    end
                else
                    local resolution = actionPlan.autopilot[apIndex]
                    local slot, cmdOrLast, matchedOrCandidates = resolution.slot, resolution.command, resolution.matched
                    if claimedKeys[ap.key] or (slot and claimedSlots[slot]) then
                        apSkipped = apSkipped + 1
                        apSkippedDetails[#apSkippedDetails + 1] = ap.name ..
                            " (claimed by " .. tostring(claimedKeys[ap.key] or claimedSlots[slot]) .. ")"
                        if mode == "scan" then
                            Print(string.format("  [A][SKIP] [%s] -> \"%s\" (higher-priority layer owns slot)", ap.key,
                                ap.name))
                        end
                    elseif mode == "scan" then
                        local apIdx, matchedApName = FindOrCreateAutopilotMacro(ap, false, apStyle)
                        if slot then
                            claimedKeys[ap.key] = "A"
                            claimedSlots[slot] = "A"
                            local replaceNote = FormatReplaceNote(slot, "macro", matchedApName)
                            local stubNote = (not apIdx) and (" [will create " .. apStyle .. " stub]") or ""
                            Print(string.format(
                                "  [A][OK] [%s] -> \"%s\" (Autopilot)%s => key '%s' (%s) -> slot %d [via %s, %s confidence]%s",
                                ap.key, matchedApName, stubNote, tostring(matchedOrCandidates), tostring(cmdOrLast), slot,
                                resolution.source, resolution.confidence, replaceNote
                            ))
                        else
                            apUnbound = apUnbound + 1
                            Warn(string.format(
                                "  [A][UNBOUND] [%s] -> \"%s\" (Autopilot) (tried: %s%s)",
                                ap.key, matchedApName, FormatCandidates(matchedOrCandidates),
                                cmdOrLast and (", last cmd: " .. tostring(cmdOrLast)) or ""
                            ))
                        end
                    else
                        local apIdx, matchedApName, createdStub = FindOrCreateAutopilotMacro(ap, true, apStyle)
                        if not apIdx then
                            apSkipped = apSkipped + 1
                            apSkippedDetails[#apSkippedDetails + 1] = matchedApName .. " (macro tabs full)"
                            Warn(string.format("  Could not create Autopilot stub \"%s\" (macro tabs full).",
                                matchedApName))
                        else
                            if createdStub then
                                apStubbed = apStubbed + 1
                                local macroTab = apIdx > (MAX_ACCOUNT_MACROS or 120) and "char" or "general"
                                RecordMacroOwnership(apIdx, macroTab, {
                                    name = matchedApName,
                                    ownership = "universal",
                                }, classToken, characterKey)
                            end
                            if slot then
                                if ns.API.PlaceMacro(apIdx, slot) then
                                    apPlaced = apPlaced + 1
                                    claimedKeys[ap.key] = "A"
                                    claimedSlots[slot] = "A"
                                else
                                    errors = errors + 1
                                    Err(string.format("  Verification failed placing Autopilot \"%s\" onto slot %d",
                                        matchedApName, slot))
                                end
                            else
                                apUnbound = apUnbound + 1
                                unboundTokens[#unboundTokens + 1] = ap.key
                                Warn(string.format(
                                    "  [A][UNBOUND] Autopilot \"%s\" ready, but key [%s] is unbound (tried: %s)",
                                    matchedApName, ap.key, FormatCandidates(matchedOrCandidates)
                                ))
                            end
                        end
                    end
                end
            end
        end
    end

    -- Layer 3: [S] Plain Spellbook Spells (including fallback spells when a Layer 1 macro is unlearned)
    local spellsPlaced, spellsSkipped, spellsUnbound = 0, 0, 0

    if mode ~= "create" then
        for spellIndex, sp in ipairs(spellEntries) do
            local roleTag = sp.role and (" {" .. sp.role .. "}") or ""
            if IsProtectedKey(sp.key) then
                spellsSkipped = spellsSkipped + 1
                protectedSkipped = protectedSkipped + 1
                if mode == "scan" then
                    Print(string.format("  [S][PROTECTED] [%s]%s -> %s (skipped by /fam protect)",
                        sp.key, roleTag, table.concat(sp.spells, " / ")))
                end
            else
                local resolution = actionPlan.spells[spellIndex]
                local slot, cmdOrLast, matchedOrCandidates = resolution.slot, resolution.command, resolution.matched
                if claimedKeys[sp.key] or (slot and claimedSlots[slot]) then
                    spellsSkipped = spellsSkipped + 1
                    if mode == "scan" then
                        Print(string.format("  [S][SKIP] [%s]%s -> \"%s\" (claimed by higher layer)",
                            sp.key, roleTag, table.concat(sp.spells, " / ")))
                    end
                elseif sp.onlyIfEmpty and slot and type(HasAction) == "function" and HasAction(slot) then
                    spellsSkipped = spellsSkipped + 1
                    if mode == "scan" then
                        Print(string.format("  [S][KEEP] [%s]%s -> slot %d already occupied (preserving custom mount)",
                            sp.key, roleTag, slot))
                    end
                else
                    local rec, matchedSpellName = FindFirstLearnedSpell(sp.spells, learnedSpells)
                    if not rec then
                        spellsSkipped = spellsSkipped + 1
                        if mode == "scan" then
                            Print(string.format("  [S][UNLEARNED] [%s]%s -> %s",
                                sp.key, roleTag, table.concat(sp.spells, " / ")))
                        end
                    elseif mode == "scan" then
                        if slot then
                            claimedKeys[sp.key] = "S"
                            claimedSlots[slot] = "S"
                            local rankNote = (rec.subName and rec.subName ~= "") and (" (" .. rec.subName .. ")") or ""
                            local replaceNote = FormatReplaceNote(slot, "spell", matchedSpellName)
                            local specTag = sp.specOverride and (" [spec:" .. sp.specOverride .. "]") or ""
                            Print(string.format(
                                "  [S][OK] [%s]%s -> \"%s%s\"%s => key '%s' (%s) -> slot %d [via %s, %s confidence]%s",
                                sp.key, roleTag, tostring(matchedSpellName), rankNote, specTag,
                                tostring(matchedOrCandidates), tostring(cmdOrLast), slot, resolution.source,
                                resolution.confidence, replaceNote
                            ))
                        else
                            spellsUnbound = spellsUnbound + 1
                            Warn(string.format(
                                "  [S][UNBOUND] [%s]%s -> \"%s\" (tried: %s%s)",
                                sp.key, roleTag, tostring(matchedSpellName), FormatCandidates(matchedOrCandidates),
                                cmdOrLast and (", last cmd: " .. tostring(cmdOrLast)) or ""
                            ))
                        end
                    elseif slot then
                        if ns.API.PlaceSpell(rec, slot) then
                            spellsPlaced = spellsPlaced + 1
                            claimedKeys[sp.key] = "S"
                            claimedSlots[slot] = "S"
                        else
                            errors = errors + 1
                            Err(string.format("  Verification failed placing spell \"%s\" onto slot %d",
                                tostring(matchedSpellName), slot))
                        end
                    else
                        spellsUnbound = spellsUnbound + 1
                        unboundTokens[#unboundTokens + 1] = sp.key
                        Warn(string.format(
                            "  [S][UNBOUND] \"%s\" learned, but key [%s] is unbound (tried: %s)",
                            tostring(matchedSpellName), sp.key, FormatCandidates(matchedOrCandidates)
                        ))
                    end
                end
            end
        end
    end

    -- Layer 4: [I] Universal Bag Items (e.g. Slot 37 Hearthstone)
    local itemsPlaced, itemsSkipped, itemsUnbound = 0, 0, 0
    local placedItemNames = {}

    if mode ~= "create" and ns.UNIVERSAL_ITEMS then
        for itemIndex, item in ipairs(ns.UNIVERSAL_ITEMS) do
            if IsProtectedKey(item.key) then
                itemsSkipped = itemsSkipped + 1
                protectedSkipped = protectedSkipped + 1
                if mode == "scan" then
                    Print(string.format("  [I][PROTECTED] [%s] -> \"%s\" (skipped by /fam protect)", item.key, item.name))
                end
            else
                local resolution = actionPlan.items[itemIndex]
                local slot, cmdOrLast, matchedOrCandidates = resolution.slot, resolution.command, resolution.matched
                if claimedKeys[item.key] or (slot and claimedSlots[slot]) then
                    itemsSkipped = itemsSkipped + 1
                elseif GetBagItemCount(item.itemID) <= 0 then
                    itemsSkipped = itemsSkipped + 1
                    if mode == "scan" then
                        Print(string.format("  [I][SKIP] [%s] -> \"%s\" (not in bags)", item.key, item.name))
                    end
                elseif mode == "scan" then
                    if slot then
                        claimedKeys[item.key] = "I"
                        claimedSlots[slot] = "I"
                        local replaceNote = FormatReplaceNote(slot, "item", item.itemID)
                        Print(string.format(
                            "  [I][OK] [%s] -> \"%s\" => key '%s' (%s) -> slot %d [via %s, %s confidence]%s",
                            item.key, item.name, tostring(matchedOrCandidates), tostring(cmdOrLast), slot,
                            resolution.source, resolution.confidence, replaceNote
                        ))
                    else
                        itemsUnbound = itemsUnbound + 1
                        Warn(string.format(
                            "  [I][UNBOUND] [%s] -> \"%s\" (tried: %s%s)",
                            item.key, item.name, FormatCandidates(matchedOrCandidates),
                            cmdOrLast and (", last cmd: " .. tostring(cmdOrLast)) or ""
                        ))
                    end
                elseif slot then
                    if ns.API.PlaceItem(item.itemID, slot) then
                        itemsPlaced = itemsPlaced + 1
                        placedItemNames[#placedItemNames + 1] = item.name
                        claimedKeys[item.key] = "I"
                        claimedSlots[slot] = "I"
                    else
                        errors = errors + 1
                        Err(string.format("  Verification failed placing item \"%s\" onto slot %d", item.name, slot))
                    end
                else
                    itemsUnbound = itemsUnbound + 1
                    unboundTokens[#unboundTokens + 1] = item.key
                    Warn(string.format(
                        "  [I][UNBOUND] \"%s\" in bags, but key [%s] is unbound (tried: %s)",
                        item.name, item.key, FormatCandidates(matchedOrCandidates)
                    ))
                end
            end
        end
    end

    ApplyFixedUtilityBarRules(mode, learnedSpells, claimedSlots, mutationSnapshot)

    if mutationSnapshot then
        local saved, changedMacros, changedSlots = CommitMutationSnapshot(characterKey, mutationSnapshot)
        if saved then
            Print(string.format("Rollback snapshot saved: %d macro change(s), %d action slot change(s).",
                changedMacros, changedSlots))
        end
    end

    local numGlobal, numChar = ns.API.GetMacroCount()
    local maxGlobal = MAX_ACCOUNT_MACROS or 120
    local maxChar = MAX_CHARACTER_MACROS or 18

    if mode == "scan" then
        Print(string.format(
            "Scan complete: [M] %d macros (%d unlearned, %d unbound, Modifier conflicts: %d) | [A] %d skipped | [S] %d skipped | [I] %d skipped | Protected: %d.",
            #macroEntries, unlearnedSkipped, unbound, modifierConflicts,
            apSkipped, spellsSkipped, itemsSkipped, protectedSkipped
        ))
        ns.LAST_LOADER_RESULT = {
            mode = "scan",
            success = ns.LAST_PLAN and ns.LAST_PLAN.validated == true,
            errors = 0,
            unbound = unbound + apUnbound + spellsUnbound + itemsUnbound,
        }
    elseif mode == "create" then
        Print(string.format(
            "Macros saved (bar placement skipped): Char +%d/~%d (%d/%d) | General +%d/~%d, Overflow +%d/~%d (%d/%d) | Unlearned skipped: %d | Errors: %d.",
            charCreated, charUpdated, numChar, maxChar,
            genCreated, genUpdated, overflowCreated, overflowUpdated, numGlobal, maxGlobal,
            unlearnedSkipped, errors
        ))
        ns.LAST_LOADER_RESULT = {
            mode = mode,
            success = errors == 0,
            errors = errors,
            unbound = 0,
            planId = ns.LAST_PLAN and ns.LAST_PLAN.id or nil,
        }
        if errors > 0 then
            Warn(string.format("[RESULT] Partial failure: %d macro operation(s) failed.", errors))
        else
            Print("[RESULT] Macro creation completed successfully.")
        end
        Print("Run /reload now to save new/updated macros to WTF.")
    else
        local totalUnbound = unbound + apUnbound + spellsUnbound + itemsUnbound
        Print(string.format(
            "[M] Macros: Char +%d/~%d (%d/%d) | General +%d/~%d, Overflow +%d/~%d (%d/%d) | %d placed, %d unlearned skipped (%d removed)%s",
            charCreated, charUpdated, numChar, maxChar,
            genCreated, genUpdated, overflowCreated, overflowUpdated, numGlobal, maxGlobal,
            placed, unlearnedSkipped, removedFromBars,
            unbound > 0 and (", " .. unbound .. " unbound") or ""
        ))
        local stubNote = (apStubbed > 0) and (", " .. apStubbed .. " stubbed as " .. apStyle) or ""
        local skipNote = (#apSkippedDetails > 0) and (" [" .. table.concat(apSkippedDetails, ", ") .. "]") or ""
        local itemNote = (#placedItemNames > 0) and (" (" .. table.concat(placedItemNames, ", ") .. ")") or ""
        Print(string.format(
            "[A] Autopilot: %d/%d placed%s (%d skipped%s) | [S] Spells: %d placed, %d skipped | [I] Items: %d placed%s | Protected: %d | Modifier conflicts: %d | Errors: %d.",
            apPlaced, apTotal, stubNote, apSkipped, skipNote,
            spellsPlaced, spellsSkipped,
            itemsPlaced, itemNote,
            protectedSkipped, modifierConflicts, errors
        ))
        ns.LAST_LOADER_RESULT = {
            mode = mode,
            success = errors == 0 and totalUnbound == 0,
            errors = errors,
            unbound = totalUnbound,
            planId = ns.LAST_PLAN and ns.LAST_PLAN.id or nil,
        }
        if ns.LAST_LOADER_RESULT.success then
            Print("[RESULT] All required entries completed successfully.")
        else
            Warn(string.format("[RESULT] Partial failure: %d operation error(s), %d unbound entry/entries.",
                errors, totalUnbound))
        end
        Print("Run /reload now to save new/updated macros to WTF.")
    end

    if #unboundTokens > 0 then
        Print("To bind or override an unbound key token:")
        Print("  /fam map <token> <WOW_KEY>           (e.g. /fam map | §)")
        Print("  /fam slot <token> <1..72|145..180>   (e.g. /fam slot SV 61)")
        Print("  /fam bars                            (inspect detected action bar slots & bindings)")
    end
    return ns.LAST_LOADER_RESULT
end

-- Shared internal helpers for sibling addon modules.
local I = ns.Internal
I.ActionStatesEqual = ActionStatesEqual
I.BUILTIN_BARS_PRESETS = BUILTIN_BARS_PRESETS
I.BuildDruidFormMap = BuildDruidFormMap
I.BuildLearnedSpellSet = BuildLearnedSpellSet
I.BuildPackForCurrentCharacter = BuildPackForCurrentCharacter
I.BuildSharedClassMacroSet = BuildSharedClassMacroSet
I.BuiltinLayoutProfileID = BuiltinLayoutProfileID
I.CaptureActionState = CaptureActionState
I.CloneDTO = CloneDTO
I.CompileMacroBodyForCharacter = CompileMacroBodyForCharacter
I.CopyData = CopyData
I.CountAutopilotMacrosByTab = CountAutopilotMacrosByTab
I.DetectActiveSpec = DetectActiveSpec
I.EmitAPIEvent = EmitAPIEvent
I.EnforceAutoPushSetting = EnforceAutoPushSetting
I.EnsureDB = EnsureDB
I.Err = Err
I.FindMacroIndexInScope = FindMacroIndexInScope
I.GetAutopilotReservedSlots = GetAutopilotReservedSlots
I.GetCharKey = GetCharKey
I.GetEffectiveClassCharCap = GetEffectiveClassCharCap
I.GetItemNameByID = GetItemNameByID
I.GetSlotFromButton = GetSlotFromButton
I.GetSlotMacroName = GetSlotMacroName
I.GetSpellNameByID = GetSpellNameByID
I.IsMacroEntryUsable = IsMacroEntryUsable
I.IsManaClass = IsManaClass
I.IsProtectedAutopilotMacro = IsProtectedAutopilotMacro
I.IsValidMacroIcon = IsValidMacroIcon
I.IsValidStaticSlot = IsValidStaticSlot
I.MacroOwnershipKey = MacroOwnershipKey
I.MakePrefixedName = MakePrefixedName
I.MergeSlotsWithSpec = MergeSlotsWithSpec
I.NormalizeSpecToken = NormalizeSpecToken
I.NormalizeWowKey = NormalizeWowKey
I.Print = Print
I.RecordMacroOwnership = RecordMacroOwnership
I.RemoveActionFromSlot = RemoveActionFromSlot
I.ResolveBarsProfile = ResolveBarsProfile
I.ResolveKeyTokenToSlot = ResolveKeyTokenToSlot
I.ResolveLayoutProfile = ResolveLayoutProfile
I.ResolveMacroOwner = ResolveMacroOwner
I.RunLoader = RunLoader
I.SameMacroOwner = SameMacroOwner
I.SetAutoPushCVar = SetAutoPushCVar
I.Trim = Trim
I.Warn = Warn
