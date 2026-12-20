local addonName, ns = ...
local I = ns.Internal

-- Slash command dispatcher, delayed spec-swap rebuild, and addon event frame.

local EmitAPIEvent = I.EmitAPIEvent
local EnforceAutoPushSetting = I.EnforceAutoPushSetting
local EnsureDB = I.EnsureDB
local Err = I.Err
local NormalizeSpecToken = I.NormalizeSpecToken
local NormalizeWowKey = I.NormalizeWowKey
local Print = I.Print
local PrintHelp = I.PrintHelp
local Warn = I.Warn
local function HandleSlashCommand(input)
    local charKey = EnsureDB()
    local trimmed = (input or ""):match("^%s*(.-)%s*$")
    if trimmed == "" or trimmed:lower() == "run" then
        ns.API.Apply({ output = "chat" })
        return
    end

    local cmd, rest = trimmed:match("^(%S+)%s*(.-)%s*$")
    cmd = (cmd or ""):lower()

    if cmd == "scan" or cmd == "dryrun" or cmd == "check" then
        ns.API.Scan({ output = "chat" })
    elseif cmd == "matrix" or cmd == "roles" then
        ns.API.GetMatrixReport({ filterRole = rest, output = "chat" })
    elseif cmd == "clean" or cmd == "clear" then
        ns.API.CleanUnlearned({ output = "chat" })
    elseif cmd == "reclaim" then
        ns.API.ReclaimOverflow({ output = "chat" })
    elseif cmd == "create" or cmd == "macros" then
        ns.API.Apply({ mode = "create", output = "chat" })
    elseif cmd == "bars" or cmd == "inspect" then
        ns.API.GetActionBarState({ output = "chat" })
    elseif cmd == "adopt" then
        if rest == "" then
            Err("Usage: /fam adopt <macro name|all>")
            return
        end
        local result = ns.API.AdoptMacros(rest)
        if not result.success then
            Err(tostring(result.code) .. ": " .. tostring(result.detail))
        elseif result.adopted > 0 then
            Print(string.format("Adopted %d untracked pack macro(s): %s. Rerun /fam to apply updates.",
                result.adopted, table.concat(result.names, ", ")))
        elseif result.alreadyTracked > 0 then
            Print(string.format("No new macros adopted; %d matching macro(s) are already tracked.",
                result.alreadyTracked))
        else
            Print("No untracked pack-named macros were found to adopt.")
        end
    elseif cmd == "protect" then
        local token = rest:match("^(%S+)$")
        if not token then
            Err("Usage: /fam protect <token>   (e.g. /fam protect F8)")
            return
        end
        local ok, code, detail = ns.API.SetProtectedKey(charKey, token, true)
        if ok then
            Print(string.format("Protected key [%s] on %s — /fam will never overwrite it.", token, charKey))
        else
            Err(tostring(code) .. ": " .. tostring(detail))
        end
    elseif cmd == "unprotect" then
        local token = rest:match("^(%S+)$")
        if not token then
            Err("Usage: /fam unprotect <token>")
            return
        end
        local ok, code, detail = ns.API.SetProtectedKey(charKey, token, false)
        if ok then
            Print(string.format("Unprotected key [%s] on %s.", token, charKey))
        else
            Err(tostring(code) .. ": " .. tostring(detail))
        end
    elseif cmd == "protected" then
        local list = {}
        local context = ns.API.GetCharacterContext()
        for k, v in pairs(context.overrides.protectedKeys) do
            if v then list[#list + 1] = k end
        end
        table.sort(list)
        if #list == 0 then
            Print("No protected keys on " .. charKey .. ".")
        else
            Print("Protected keys on " .. charKey .. ": " .. table.concat(list, ", "))
        end
    elseif cmd == "map" then
        local token, wowKey = rest:match("^(%S+)%s+(.+)$")
        if not token or not wowKey then
            Err("Usage: /fam map <token> <WOW_KEY>")
            return
        end
        local ok, code, detail = ns.API.SetKeyOverride(token, wowKey)
        if ok then
            Print(string.format("Saved key override: [%s] -> '%s'", token, NormalizeWowKey(wowKey)))
        else
            Err(tostring(code) .. ": " .. tostring(detail))
        end
    elseif cmd == "slot" then
        local token, slotStr = rest:match("^(%S+)%s+(%d+)$")
        local slotNum = tonumber(slotStr)
        if not token or not slotNum then
            Err("Usage: /fam slot <token> <1..72 or 145..180>")
            return
        end
        local ok, code, detail = ns.API.SetSlotOverride(token, slotNum)
        if ok then
            Print(string.format("Saved slot override: [%s] -> slot %d", token, slotNum))
        else
            Err(tostring(code) .. ": " .. tostring(detail))
        end
    elseif cmd == "spec" then
        local context = ns.API.GetCharacterContext()
        local classToken = context.classToken
        local blueprint = ns.CLASS_BLUEPRINTS and ns.CLASS_BLUEPRINTS[classToken]
        local trees = ns.CLASS_SPEC_TREES and ns.CLASS_SPEC_TREES[classToken]
        local arg = rest:match("^(%S+)$")

        if not arg then
            local specKey, specSource, activeGroup = context.activeSpec, context.specSource, context.dualSpecGroup
            local hasLayer = (specKey and blueprint and blueprint.specs and blueprint.specs[specKey] ~= nil) and "yes" or
                "no (uses base)"
            local selectionMode = (specSource == "manual override") and "manual" or "automatic"
            local layoutSupport = (hasLayer == "yes") and "custom spec layer with base fallbacks" or "base blueprint only"
            local groupStr = activeGroup and (" | Dual Spec Group: " .. tostring(activeGroup)) or ""
            local avail = {}
            if blueprint and type(blueprint.specs) == "table" then
                for k in pairs(blueprint.specs) do avail[#avail + 1] = k end
                table.sort(avail)
            end
            Print(string.format(
                "Active spec for %s (%s): %s (via %s)%s | Selection: %s | Layout support: %s | Spec override layer: %s",
                charKey, tostring(classToken), tostring(specKey or "BASE"), tostring(specSource), groupStr,
                selectionMode, layoutSupport, hasLayer
            ))
            if #avail > 0 then
                Print("  Defined spec override layers for " .. tostring(classToken) .. ": " .. table.concat(avail, ", "))
            end
            return
        end

        if arg:lower() == "auto" or arg:lower() == "clear" or arg:lower() == "reset" then
            local ok, code, detail = ns.API.SetSpecOverride(charKey, nil)
            if ok then
                Print("Spec detection set back to AUTO for " .. charKey .. ".")
            else
                Err(tostring(code) .. ": " .. tostring(detail))
            end
            return
        end

        local normSpec = NormalizeSpecToken(arg)
        local validForClass = false
        if trees then
            for _, t in ipairs(trees) do
                if t == normSpec then
                    validForClass = true
                    break
                end
            end
        end
        if not validForClass then
            Err(string.format("Unknown spec \"%s\" for %s. Valid specs: %s (or 'auto').",
                tostring(arg), tostring(classToken), trees and table.concat(trees, ", ") or "none"))
            return
        end

        local ok, code, detail = ns.API.SetSpecOverride(charKey, normSpec)
        if not ok then
            Err(tostring(code) .. ": " .. tostring(detail))
            return
        end
        local hasLayer = (blueprint and blueprint.specs and blueprint.specs[normSpec] ~= nil)
        Print(string.format("Pinned spec override for %s -> %s%s.",
            charKey, normSpec,
            hasLayer and " (spec override layer active)" or " (no custom override table yet; will use base)"))
    elseif cmd == "autopush" then
        local arg = (rest:match("^(%S+)$") or ""):lower()
        if arg == "" or arg == "status" then
            local cur, cvarError = ns.API.GetCVar("autoPushSpellToActionBar")
            local context = ns.API.GetCharacterContext()
            Print(string.format(
                "autoPushSpellToActionBar is currently %s | Enforcement of 0 is %s.",
                cur or "unknown",
                not context.settings.autoPushEnabled and "ON (/fam autopush on to release)" or
                "OFF (/fam autopush off to enforce 0)"
            ))
            if cvarError then
                Warn(cvarError)
            end
        elseif arg == "off" or arg == "0" or arg == "disable" or arg == "enforce" then
            local ok, code, cvarError = ns.API.SetAutoPush(false)
            Print(string.format(
                "autoPushSpellToActionBar enforcement ENABLED%s. WoW will no longer auto-push spells onto empty slots on login or spec swaps.",
                ok and " (set to 0)" or ""
            ))
            if not ok then
                Warn(tostring(code) .. ": " .. tostring(cvarError))
            end
        elseif arg == "on" or arg == "1" or arg == "enable" then
            local ok, code, cvarError = ns.API.SetAutoPush(true)
            Print(ok and "autoPushSpellToActionBar enforcement DISABLED (restored to 1)." or
                "autoPushSpellToActionBar enforcement DISABLED.")
            if not ok then
                Warn(tostring(code) .. ": " .. tostring(cvarError))
            end
        else
            Err("Usage: /fam autopush [off|on]   ('off' enforces autoPushSpellToActionBar 0; 'on' restores default 1)")
        end
    elseif cmd == "autoswap" then
        local arg = (rest:match("^(%S+)$") or ""):lower()
        if arg == "" or arg == "status" then
            local context = ns.API.GetCharacterContext()
            Print(string.format(
                "Auto-rebuild on Dual Spec swap is %s (2s delay after spec change; /fam autoswap %s to toggle).",
                context.settings.autoSwapEnabled and "ON" or "OFF",
                context.settings.autoSwapEnabled and "off" or "on"
            ))
        elseif arg == "on" or arg == "1" or arg == "enable" then
            local ok, code, detail = ns.API.SetAutoSwap(true)
            if ok then
                Print("Auto-rebuild on Dual Spec swap ENABLED (bars will rebuild 2s after switching specs).")
            else
                Err(tostring(code) .. ": " .. tostring(detail))
            end
        elseif arg == "off" or arg == "0" or arg == "disable" then
            local ok, code, detail = ns.API.SetAutoSwap(false)
            if ok then
                Print("Auto-rebuild on Dual Spec swap DISABLED.")
            else
                Err(tostring(code) .. ": " .. tostring(detail))
            end
        else
            Err("Usage: /fam autoswap [on|off]")
        end
    elseif cmd == "reset" then
        local ok, code, detail = ns.API.ResetOverrides(charKey)
        if ok then
            Print("Cleared all saved key, slot, and spec overrides. Protected keys were retained.")
        else
            Err(tostring(code) .. ": " .. tostring(detail))
        end
    elseif cmd == "rollback" then
        ns.API.Rollback({ output = "chat" })
    else
        PrintHelp()
    end
end

-- Debounced delayed auto-rebuild after Dual Spec swaps (talent API lags the swap event).
local SPEC_SWAP_DELAY_SECONDS = 2.0
local specSwapSeq = 0
local specSwapDeferredCombat = false
local fallbackTimerRemaining = nil
local fallbackTimerCallback = nil

local function ScheduleAfter(delaySec, fn)
    if type(C_Timer) == "table" and type(C_Timer.After) == "function" then
        C_Timer.After(delaySec, fn)
        return
    end
    fallbackTimerRemaining = delaySec
    fallbackTimerCallback = fn
end

local function TriggerDelayedSpecSwapRebuild()
    EnsureDB()
    if not ForeverAltsMacrosDB.autoApplyOnSpecSwap then
        return
    end
    specSwapSeq = specSwapSeq + 1
    local mySeq = specSwapSeq
    ScheduleAfter(SPEC_SWAP_DELAY_SECONDS, function()
        if mySeq ~= specSwapSeq then
            return
        end
        EnsureDB()
        if not ForeverAltsMacrosDB.autoApplyOnSpecSwap then
            return
        end
        if type(InCombatLockdown) == "function" and InCombatLockdown() then
            specSwapDeferredCombat = true
            Warn("Spec swap detected in combat — will auto-rebuild bars once combat ends.")
            local context = ns.API.GetCharacterContext()
            EmitAPIEvent("SPEC_CHANGED", {
                characterKey = context.characterKey,
                classToken = context.classToken,
                activeSpec = context.activeSpec,
                source = context.specSource,
                deferredByCombat = true,
            })
            return
        end
        Print("Spec swap settled — auto-rebuilding action bars for active spec...")
        ns.API.Apply({ output = "chat", source = "auto_spec_swap" })
    end)
end

ns.API.ready = true

local eventFrame = CreateFrame("Frame")
eventFrame:RegisterEvent("ADDON_LOADED")
eventFrame:RegisterEvent("PLAYER_LOGIN")
eventFrame:RegisterEvent("PLAYER_REGEN_DISABLED")
eventFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
pcall(eventFrame.RegisterEvent, eventFrame, "ACTIVE_TALENT_GROUP_CHANGED")
pcall(eventFrame.RegisterEvent, eventFrame, "PLAYER_SPECIALIZATION_CHANGED")
eventFrame:SetScript("OnUpdate", function(_, elapsed)
    if fallbackTimerRemaining ~= nil then
        fallbackTimerRemaining = fallbackTimerRemaining - (elapsed or 0)
        if fallbackTimerRemaining <= 0 then
            local cb = fallbackTimerCallback
            fallbackTimerRemaining = nil
            fallbackTimerCallback = nil
            if type(cb) == "function" then
                cb()
            end
        end
    end
end)
eventFrame:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" and arg1 == addonName then
        EnsureDB()
        ns.API.savedVariablesLoaded = true
        EmitAPIEvent("API_READY", { version = ns.API.version })
        EnforceAutoPushSetting(true)
        eventFrame:UnregisterEvent("ADDON_LOADED")
    elseif event == "PLAYER_LOGIN" then
        EnforceAutoPushSetting(true)
    elseif event == "PLAYER_REGEN_DISABLED" then
        EmitAPIEvent("LOCKDOWN_CHANGED", { inCombat = true })
    elseif event == "PLAYER_REGEN_ENABLED" then
        EmitAPIEvent("LOCKDOWN_CHANGED", { inCombat = false })
        if specSwapDeferredCombat then
            specSwapDeferredCombat = false
            TriggerDelayedSpecSwapRebuild()
        end
    elseif event == "ACTIVE_TALENT_GROUP_CHANGED" then
        EnforceAutoPushSetting(true)
        local context = ns.API.GetCharacterContext()
        EmitAPIEvent("SPEC_CHANGED", {
            characterKey = context.characterKey,
            classToken = context.classToken,
            activeSpec = context.activeSpec,
            source = context.specSource,
            deferredByCombat = context.inCombat,
        })
        TriggerDelayedSpecSwapRebuild()
    elseif event == "PLAYER_SPECIALIZATION_CHANGED" then
        if arg1 and arg1 ~= "player" then
            return
        end
        EnforceAutoPushSetting(true)
        local context = ns.API.GetCharacterContext()
        EmitAPIEvent("SPEC_CHANGED", {
            characterKey = context.characterKey,
            classToken = context.classToken,
            activeSpec = context.activeSpec,
            source = context.specSource,
            deferredByCombat = context.inCombat,
        })
        TriggerDelayedSpecSwapRebuild()
    end
end)

SLASH_FOREVERALTSMACROS1 = "/loadmacros"
SLASH_FOREVERALTSMACROS2 = "/fam"
SlashCmdList["FOREVERALTSMACROS"] = HandleSlashCommand
