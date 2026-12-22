local passed = 0

local function check(condition, message)
    if not condition then
        error("FAIL: " .. message, 2)
    end
    passed = passed + 1
end

local function loadAddonFile(path, addonName, namespace)
    local chunk, err = loadfile(path)
    assert(chunk, err)
    chunk(addonName, namespace)
end

local tocFile = assert(io.open("ForeverAltsMacros.toc", "r"), "missing ForeverAltsMacros.toc")
local tocText = tocFile:read("*a")
tocFile:close()
check(tocText:find("## Interface: 16001", 1, true) ~= nil, "TOC declares Interface 16001")
check(tocText:find("## SavedVariables: ForeverAltsMacrosDB", 1, true) ~= nil,
    "TOC declares ForeverAltsMacrosDB SavedVariables")
local tocFiles = {}
for line in tocText:gmatch("[^\r\n]+") do
    local trimmed = line:match("^%s*(.-)%s*$")
    if trimmed ~= "" and trimmed:sub(1, 1) ~= "#" then
        tocFiles[#tocFiles + 1] = trimmed
        local f = io.open(trimmed, "r")
        check(f ~= nil, "TOC file exists: " .. trimmed)
        if f then
            local content = f:read("*a")
            f:close()
            check(content:find("[A-Za-z0-9._%%+-]+@gmail%.com") == nil,
                "no personal email in " .. trimmed)
        end
    end
end
check(tocFiles[1] == "ClassData.lua" and tocFiles[2] == "Core.lua", "TOC loads ClassData.lua then Core.lua")
for _, metaFile in ipairs({ "ForeverAltsMacros.toc", "README.md" }) do
    local mf = io.open(metaFile, "r")
    if mf then
        local content = mf:read("*a")
        mf:close()
        check(content:find("[A-Za-z0-9._%%+-]+@gmail%.com") == nil, "no personal email in " .. metaFile)
    end
end

local namespace = {}
loadAddonFile("ClassData.lua", "ForeverAltsMacros", namespace)

-- Verify previously untested ClassData exports
check(type(namespace.ROLES) == "table" and next(namespace.ROLES) ~= nil, "ROLES table is non-empty")
check(type(namespace.ROLE_ORDER) == "table" and #namespace.ROLE_ORDER > 0, "ROLE_ORDER list is non-empty")
for _, roleKey in ipairs(namespace.ROLE_ORDER) do
    check(namespace.ROLES[roleKey] ~= nil, "ROLE_ORDER entry exists in ROLES: " .. tostring(roleKey))
end
check(type(namespace.KEY_CANDIDATES) == "table" and next(namespace.KEY_CANDIDATES) ~= nil,
    "KEY_CANDIDATES table is non-empty")
check(type(namespace.BLIZZARD_MULTIBAR_MAP) == "table" and next(namespace.BLIZZARD_MULTIBAR_MAP) ~= nil,
    "BLIZZARD_MULTIBAR_MAP table is non-empty")
for prefix, mapping in pairs(namespace.BLIZZARD_MULTIBAR_MAP) do
    local baseSlot = type(mapping) == "table" and mapping.base or mapping
    check(type(baseSlot) == "number" and baseSlot >= 1 and baseSlot <= 180,
        "BLIZZARD_MULTIBAR_MAP entry has numeric base slot: " .. tostring(prefix))
end

local function findBlueprintMacro(name)
    for _, blueprint in pairs(namespace.CLASS_BLUEPRINTS) do
        for _, slot in ipairs(blueprint.slots or {}) do
            if slot.macro and slot.macro.name == name then
                return slot.macro
            end
        end
        for _, spec in pairs(blueprint.specs or {}) do
            for _, slot in ipairs(spec.slots or {}) do
                if slot.macro and slot.macro.name == name then
                    return slot.macro
                end
            end
        end
    end
end

local function macroBodyContains(name, fragment)
    local macro = findBlueprintMacro(name)
    assert(macro, "expected profile macro exists: " .. name)
    return macro.body:find(fragment, 1, true) ~= nil
end

check(macroBodyContains("Repentance MO", "[@mouseover,harm,nodead][]"),
    "hostile mouseover macros retain a hostile-target fallback")
check(macroBodyContains("Cleanse MO", "[mod:alt,@player][@mouseover,help,nodead][help,nodead][@player]"),
    "friendly mouseover macros retain Alt-self and friendly-target fallbacks")
check(macroBodyContains("Polymorph MO", "[@focus,harm,nodead][@mouseover,harm,nodead][]"),
    "focus-first macros fall back to hostile mouseover and target")
check(macroBodyContains("Redemption", "[@mouseover,help,dead][help,dead]"),
    "resurrection macros target dead friendly mouseover or target")
check(macroBodyContains("Blizzard Cursor", "[@cursor]"),
    "cursor-targeted macros preserve cursor placement")
check(macroBodyContains("Shield Wall", "[nostance:2] Defensive Stance")
    and macroBodyContains("Shield Wall", "/cast Shield Wall"),
    "stance macros enter the required stance before casting")
check(macroBodyContains("Wand Shoot", "[equipped:Wands] !Shoot")
    and macroBodyContains("Wand Shoot", "[noequipped:Wands]"),
    "wand macros preserve equipped and unequipped fallbacks")

;(function()
    local function findSlot(bp, key)
        for _, slot in ipairs(bp.slots) do
            if slot.key == key then return slot end
        end
    end
    local function firstSpell(slot)
        return slot and slot.spells and slot.spells[1] or nil
    end
    local function macroName(slot)
        return slot and slot.macro and slot.macro.name or nil
    end

    local bps = namespace.CLASS_BLUEPRINTS
    -- Paladin
    check(macroName(findSlot(bps.PALADIN, "Q")) == "Seal Command",
        "Paladin Q holds Seal Command (not Exorcism)")
    check(firstSpell(findSlot(bps.PALADIN, "S|")) == "Exorcism",
        "Paladin S| holds situational Exorcism")
    check(firstSpell(findSlot(bps.PALADIN, "SV")) == "Divine Intervention",
        "Paladin SV holds Divine Intervention")
    check(firstSpell(findSlot(bps.PALADIN, "S3")) == "Seal of Justice",
        "Paladin S3 holds Seal of Justice")
    check(firstSpell(findSlot(bps.PALADIN, "SQ")) == "Holy Wrath",
        "Paladin SQ holds Holy Wrath")
    check(firstSpell(findSlot(bps.PALADIN, "SG")) == "Vindication",
        "Paladin SG holds Vindication")
    local holySGSlot, holySQSlot
    for _, slot in ipairs(bps.PALADIN.specs.HOLY.slots) do
        if slot.key == "SG" then holySGSlot = slot end
        if slot.key == "SQ" then holySQSlot = slot end
    end
    check(firstSpell(holySGSlot) == "Light's Vigil" and holySGSlot.role == "HEAL_GROUP",
        "Paladin Holy overrides SG (HEAL_GROUP) with Light's Vigil")
    check(firstSpell(holySQSlot) == "Oath of Light",
        "Paladin Holy overrides SQ (AOE) with Oath of Light")
    local protSGSlot
    for _, slot in ipairs(bps.PALADIN.specs.PROTECTION.slots) do
        if slot.key == "SG" then protSGSlot = slot end
    end
    check(firstSpell(protSGSlot) == "Swift Judgement" and protSGSlot.role == "HEAL_GROUP",
        "Paladin Protection overrides SG (HEAL_GROUP) with Swift Judgement")
    for _, pair in ipairs({ { "F5", "Kings" }, { "F6", "Might" }, { "F7", "Wisdom" } }) do
        local s = findSlot(bps.PALADIN, pair[1])
        check(macroName(s) == pair[2] and s.macro and #s.macro.body <= 255,
            "Paladin " .. pair[1] .. " holds " .. pair[2] .. " macro <= 255 chars")
    end
    local cleanseSlot = findSlot(bps.PALADIN, "N4")
    check(macroName(cleanseSlot) == "Cleanse MO", "Paladin N4 holds Cleanse MO")
    local protQSlot
    for _, slot in ipairs(bps.PALADIN.specs.PROTECTION.slots) do
        if slot.key == "Q" then protQSlot = slot end
    end
    check(macroName(protQSlot) == "Seal of Fury",
        "Paladin Protection overrides Q with Seal of Fury")

    -- Mage
    check(firstSpell(findSlot(bps.MAGE, "C")) == "Mana Shield", "Mage C holds Mana Shield")
    check(firstSpell(findSlot(bps.MAGE, "SV")) == "Conjure Food", "Mage SV holds Conjure Food")
    check(findSlot(bps.MAGE, "|") == nil, "Mage | stays empty to preserve Taunt/Stealth/Fade muscle memory")
    check(macroName(findSlot(bps.MAGE, "X")) == "Blink", "Mage X stays Blink")
    local function hasSpell(slot, name)
        for _, sp in ipairs(slot and slot.spells or {}) do
            if sp == name then return true end
        end
        return false
    end
    check(hasSpell(findSlot(bps.MAGE, "E"), "Fireball"), "Mage E fallback includes Fireball")
    check(hasSpell(findSlot(bps.MAGE, "SE"), "Frostfire Bolt") and hasSpell(findSlot(bps.MAGE, "SE"), "Scorch"),
        "Mage SE fallbacks include Frostfire Bolt and Scorch")
    local fireSESlot, firePipeSlot
    for _, slot in ipairs(bps.MAGE.specs.FIRE.slots) do
        if slot.key == "SE" then fireSESlot = slot end
        if slot.key == "|" then firePipeSlot = slot end
    end
    check(firstSpell(fireSESlot) == "Frostbolt" and firePipeSlot == nil,
        "Mage Fire puts Frostbolt backup on SE and leaves | empty")

    -- Warlock
    check(firstSpell(findSlot(bps.WARLOCK, "C")) == "Life Tap", "Warlock C holds Life Tap")
    check(firstSpell(findSlot(bps.WARLOCK, "V")) == "Health Funnel", "Warlock V holds Health Funnel")
    check(firstSpell(findSlot(bps.WARLOCK, "S2")) == "Create Soulstone", "Warlock S2 holds Create Soulstone")

    -- Druid
    check(macroName(findSlot(bps.DRUID, "4")) == "Primal Rip", "Druid 4 holds Primal Rip")
    check(firstSpell(findSlot(bps.DRUID, "SX")) == "Omen of Clarity", "Druid SX holds Omen of Clarity")
    check(firstSpell(findSlot(bps.DRUID, "N3")) == "Hibernate", "Druid N3 leads with Hibernate")
    check(macroName(findSlot(bps.DRUID, "X")) == "Dash Travel", "Druid X stays Dash Travel")

    -- Hunter (strictly preserve X = Aspect of the Cheetah for Sprint/mobility!)
    check(firstSpell(findSlot(bps.HUNTER, "X")) == "Aspect of the Cheetah",
        "Hunter X stays Aspect of the Cheetah (mobility key)")
    check(firstSpell(findSlot(bps.HUNTER, "C")) == "Frost Trap", "Hunter C holds Frost Trap")
    check(firstSpell(findSlot(bps.HUNTER, "SV")) == "Feed Pet", "Hunter SV holds Feed Pet")
    check(firstSpell(findSlot(bps.HUNTER, "F6")) == "Dismiss Pet", "Hunter F6 holds Dismiss Pet")

    -- Shaman
    check(firstSpell(findSlot(bps.SHAMAN, "|")) == "Stoneclaw Totem", "Shaman | holds Stoneclaw Totem")
    check(findSlot(bps.SHAMAN, "S|") == nil, "Shaman S| is freed")
    check(macroName(findSlot(bps.SHAMAN, "X")) == "Ghost Wolf", "Shaman X stays Ghost Wolf")

    -- Priest
    check(firstSpell(findSlot(bps.PRIEST, "N1")) == "Psychic Scream", "Priest N1 holds Psychic Scream")
    check(macroName(findSlot(bps.PRIEST, "N3")) == "Shackle MO", "Priest N3 holds Shackle MO")
    check(macroName(findSlot(bps.PRIEST, "E")) == "SW Pain MO", "Priest E holds SW Pain MO")
    check(firstSpell(findSlot(bps.PRIEST, "SR")) == "Devouring Plague", "Priest SR holds Devouring Plague")

    -- Rogue
    check(firstSpell(findSlot(bps.ROGUE, "G")) == "Slice and Dice", "Rogue G holds Slice and Dice")
    check(firstSpell(findSlot(bps.ROGUE, "SV")) == "Feint", "Rogue SV holds Feint")
    check(findSlot(bps.ROGUE, "SQ") == nil, "Rogue SQ is freed")
    check(firstSpell(findSlot(bps.ROGUE, "X")) == "Sprint", "Rogue X stays Sprint")

    -- Warrior
    check(firstSpell(findSlot(bps.WARRIOR, "SX")) == "Bloodrage", "Warrior SX holds Bloodrage")
    check(findSlot(bps.WARRIOR, "F5") == nil, "Warrior F5 is freed")
    check(firstSpell(findSlot(bps.WARRIOR, "X")) == "Piercing Howl", "Warrior X stays Piercing Howl")
end)()

local expectedClasses = {
    PALADIN = { "HOLY", "PROTECTION", "RETRIBUTION" },
    ROGUE = { "ASSASSINATION", "COMBAT", "SUBTLETY" },
    MAGE = { "ARCANE", "FIRE", "FROST" },
    WARLOCK = { "AFFLICTION", "DEMONOLOGY", "DESTRUCTION" },
    DRUID = { "BALANCE", "FERAL", "RESTORATION" },
    WARRIOR = { "ARMS", "FURY", "PROTECTION" },
    HUNTER = { "BEAST_MASTERY", "MARKSMANSHIP", "SURVIVAL" },
    PRIEST = { "DISCIPLINE", "HOLY", "SHADOW" },
    SHAMAN = { "ELEMENTAL", "ENHANCEMENT", "RESTORATION" },
}

local classCount = 0
for classToken, expectedSpecs in pairs(expectedClasses) do
    classCount = classCount + 1
    local blueprint = namespace.CLASS_BLUEPRINTS[classToken]
    local specTrees = namespace.CLASS_SPEC_TREES[classToken]
    check(type(blueprint) == "table", classToken .. " blueprint exists")
    check(type(specTrees) == "table" and #specTrees == #expectedSpecs, classToken .. " has three spec trees")
    for i, specName in ipairs(expectedSpecs) do
        check(specTrees[i] == specName, classToken .. " spec tree " .. i .. " matches")
    end

    local function checkMacro(macro, label)
        if not macro then
            return
        end
        check(type(macro.name) == "string" and #macro.name > 0 and #macro.name <= 16,
            label .. " macro name is within the WoW limit")
        check(type(macro.body) == "string" and #macro.body <= 255,
            label .. " macro body is within the WoW limit")
        check(macro.scope == nil or macro.scope == "character" or macro.scope == "general",
            label .. " macro scope is valid")
        check(macro.icon == nil or (type(macro.icon) == "string" and macro.icon:match("%S") ~= nil) or
            (type(macro.icon) == "number" and macro.icon > 0 and macro.icon < math.huge and
                macro.icon == math.floor(macro.icon)),
            label .. " macro icon is a texture string or positive integer")
    end

    for i, slot in ipairs(blueprint.slots) do
        check(type(slot.key) == "string" and slot.key ~= "", classToken .. " slot " .. i .. " has a key")
        checkMacro(slot.macro, classToken .. " slot " .. i)
    end

    for specName, spec in pairs(blueprint.specs or {}) do
        for i, slot in ipairs(spec.slots or {}) do
            checkMacro(slot.macro, classToken .. "/" .. specName .. " slot " .. i)
        end
    end
end
check(classCount == 9, "all nine class blueprints have spec mappings")

local messages = {}
DEFAULT_CHAT_FRAME = {
    AddMessage = function(_, message)
        messages[#messages + 1] = tostring(message)
    end,
}

SlashCmdList = {}
MAX_ACCOUNT_MACROS = 120
MAX_CHARACTER_MACROS = 18

function GetNumMacros()
    return 0, 0
end

function GetMacroIndexByName()
    return 0
end

function GetBindingAction(key)
    if key == "NUMPAD1" then
        return "ACTIONBUTTON1"
    end
end

function UnitName()
    return "TestCharacter"
end

function GetRealmName()
    return "TestRealm"
end

function UnitClass()
    return "Paladin", "PALADIN"
end

local addonEventFrame
function CreateFrame()
    local frame = { scripts = {} }
    function frame.RegisterEvent() end
    function frame.UnregisterEvent() end
    function frame:SetScript(scriptName, callback)
        self.scripts[scriptName] = callback
    end
    addonEventFrame = frame
    return frame
end

loadAddonFile("Core.lua", "ForeverAltsMacros", namespace)
for i = 3, #tocFiles do
    loadAddonFile(tocFiles[i], "ForeverAltsMacros", namespace)
end
addonEventFrame.scripts.OnEvent(addonEventFrame, "ADDON_LOADED", "ForeverAltsMacros")

;(function()
    local cleanseSlot
    for _, slot in ipairs(namespace.CLASS_BLUEPRINTS.PALADIN.slots) do
        if slot.key == "N4" then cleanseSlot = slot end
    end
    local cleanseAdapted, cleanseWasAdapted = namespace.Internal.CompileMacroBodyForCharacter(
        cleanseSlot.macro, "PALADIN", { ["purify"] = true }, true)
    check(cleanseWasAdapted == true
        and cleanseAdapted:find("#showtooltip Purify", 1, true) ~= nil
        and cleanseAdapted:find("Purify", 1, true) ~= nil
        and cleanseAdapted:find("Cleanse", 1, true) == nil,
        "Paladin Cleanse MO falls back to Purify when only Purify is learned")
    local cleanseLearned, cleanseLearnedAdapted = namespace.Internal.CompileMacroBodyForCharacter(
        cleanseSlot.macro, "PALADIN", { ["purify"] = true, ["cleanse"] = true }, true)
    check(cleanseLearnedAdapted == false
        and cleanseLearned:find("Cleanse", 1, true) ~= nil,
        "Paladin Cleanse MO stays Cleanse once Cleanse is learned")

    local kingsSlot
    for _, slot in ipairs(namespace.CLASS_BLUEPRINTS.PALADIN.slots) do
        if slot.key == "F5" then kingsSlot = slot end
    end
    local kingsOnlyReg, kingsOnlyRegAdapted = namespace.Internal.CompileMacroBodyForCharacter(
        kingsSlot.macro, "PALADIN", { ["blessing of kings"] = true }, true)
    check(kingsOnlyRegAdapted == true
        and kingsOnlyReg:find("Blessing of Kings", 1, true) ~= nil
        and kingsOnlyReg:find("Greater Blessing of Kings", 1, true) == nil
        and kingsOnlyReg:find("btn:2", 1, true) == nil,
        "Paladin Kings macro prunes Greater Blessing of Kings and btn:2 until learned")
    local kingsBoth, kingsBothAdapted = namespace.Internal.CompileMacroBodyForCharacter(
        kingsSlot.macro, "PALADIN", { ["blessing of kings"] = true, ["greater blessing of kings"] = true }, true)
    check(kingsBothAdapted == false
        and kingsBoth:find("btn:2", 1, true) ~= nil
        and kingsBoth:find("Greater Blessing of Kings", 1, true) ~= nil
        and kingsBoth:find("Blessing of Kings", 1, true) ~= nil,
        "Paladin Kings macro keeps btn:2 Greater Blessing of Kings once both are learned")

    local priestDispelSlot
    for _, slot in ipairs(namespace.CLASS_BLUEPRINTS.PRIEST.slots) do
        if slot.key == "N4" then priestDispelSlot = slot end
    end
    check(priestDispelSlot and priestDispelSlot.macro.name == "Dispel Magic MO"
        and #priestDispelSlot.macro.body <= 255
        and priestDispelSlot.macro.body:find("Abolish Disease", 1, true) ~= nil
        and priestDispelSlot.macro.body:find("Dispel Magic", 1, true) ~= nil,
        "Priest N4 holds Dispel Magic MO with Abolish Disease <= 255 chars")
    local prOnlyCure, prOnlyCureAdapted = namespace.Internal.CompileMacroBodyForCharacter(
        priestDispelSlot.macro, "PRIEST", { ["cure disease"] = true }, true)
    check(prOnlyCureAdapted == true
        and prOnlyCure:find("Cure Disease", 1, true) ~= nil
        and prOnlyCure:find("Dispel Magic", 1, true) == nil
        and prOnlyCure:find("Abolish Disease", 1, true) == nil
        and prOnlyCure:find("mod:ctrl", 1, true) == nil,
        "Priest Dispel Magic MO drops mod:ctrl and falls back to Cure Disease when only Cure Disease is learned")
    local prCureAndDispel, prCureAndDispelAdapted = namespace.Internal.CompileMacroBodyForCharacter(
        priestDispelSlot.macro, "PRIEST", { ["cure disease"] = true, ["dispel magic"] = true }, true)
    check(prCureAndDispelAdapted == true
        and prCureAndDispel:find("mod:ctrl", 1, true) ~= nil
        and prCureAndDispel:find("Cure Disease", 1, true) ~= nil
        and prCureAndDispel:find("Dispel Magic", 1, true) ~= nil
        and prCureAndDispel:find("Abolish Disease", 1, true) == nil,
        "Priest Dispel Magic MO uses Ctrl for Cure Disease when Dispel Magic is also learned")
    local prAbolishAndDispel, prAbolishAndDispelAdapted = namespace.Internal.CompileMacroBodyForCharacter(
        priestDispelSlot.macro, "PRIEST", { ["abolish disease"] = true, ["dispel magic"] = true }, true)
    check(prAbolishAndDispelAdapted == false
        and prAbolishAndDispel:find("Abolish Disease", 1, true) ~= nil
        and prAbolishAndDispel:find("Dispel Magic", 1, true) ~= nil,
        "Priest Dispel Magic MO stays Abolish Disease once learned")

    local shamanDispelSlot
    for _, slot in ipairs(namespace.CLASS_BLUEPRINTS.SHAMAN.slots) do
        if slot.key == "N4" then shamanDispelSlot = slot end
    end
    check(shamanDispelSlot and shamanDispelSlot.macro.name == "Cure Purge MO"
        and #shamanDispelSlot.macro.body <= 255
        and shamanDispelSlot.macro.body:find("Cure Disease", 1, true) ~= nil
        and shamanDispelSlot.macro.body:find("Cure Poison", 1, true) ~= nil
        and shamanDispelSlot.macro.body:find("Purge", 1, true) ~= nil,
        "Shaman N4 holds Cure Purge MO with Cure Disease <= 255 chars")
    local shNoDisease, shNoDiseaseAdapted = namespace.Internal.CompileMacroBodyForCharacter(
        shamanDispelSlot.macro, "SHAMAN", { ["purge"] = true, ["cure poison"] = true }, true)
    check(shNoDiseaseAdapted == true
        and shNoDisease:find("Cure Disease", 1, true) == nil
        and shNoDisease:find("Cure Poison", 1, true) ~= nil
        and shNoDisease:find("Purge", 1, true) ~= nil,
        "Shaman Cure Purge MO prunes Cure Disease until learned")
    local shAllThree, shAllThreeAdapted = namespace.Internal.CompileMacroBodyForCharacter(
        shamanDispelSlot.macro, "SHAMAN", { ["purge"] = true, ["cure poison"] = true, ["cure disease"] = true }, true)
    check(shAllThreeAdapted == false
        and #shAllThree <= 255
        and shAllThree:find("Cure Disease", 1, true) ~= nil
        and shAllThree:find("Cure Poison", 1, true) ~= nil
        and shAllThree:find("Purge", 1, true) ~= nil,
        "Shaman Cure Purge MO keeps all three spells <= 255 chars when learned")

    -- WoW: Forever scraped-spell assertions
    local prGreaterHealSlot, prFortSlot
    for _, slot in ipairs(namespace.CLASS_BLUEPRINTS.PRIEST.slots) do
        if slot.key == "G" then prGreaterHealSlot = slot end
        if slot.key == "F5" then prFortSlot = slot end
    end
    local ghLesser, ghLesserAd = namespace.Internal.CompileMacroBodyForCharacter(
        prGreaterHealSlot.macro, "PRIEST", { ["lesser heal"] = true }, true)
    check(ghLesserAd == true and ghLesser:find("Lesser Heal", 1, true) ~= nil
        and ghLesser:find("Greater Heal", 1, true) == nil,
        "Priest Greater Heal MO falls back to Lesser Heal (Lv 1-15)")
    local ghHeal, ghHealAd = namespace.Internal.CompileMacroBodyForCharacter(
        prGreaterHealSlot.macro, "PRIEST", { ["lesser heal"] = true, ["heal"] = true }, true)
    check(ghHealAd == true and ghHeal:find("#showtooltip Heal", 1, true) ~= nil
        and ghHeal:find("Greater Heal", 1, true) == nil,
        "Priest Greater Heal MO falls back to Heal (Lv 16-39)")
    local ghFull, ghFullAd = namespace.Internal.CompileMacroBodyForCharacter(
        prGreaterHealSlot.macro, "PRIEST", { ["lesser heal"] = true, ["heal"] = true, ["greater heal"] = true }, true)
    check(ghFullAd == false and ghFull:find("Greater Heal", 1, true) ~= nil,
        "Priest Greater Heal MO stays Greater Heal once learned (Lv 40+)")

    local fortOnly, fortOnlyAd = namespace.Internal.CompileMacroBodyForCharacter(
        prFortSlot.macro, "PRIEST", { ["power word: fortitude"] = true }, true)
    check(fortOnlyAd == true
        and fortOnly:find("Power Word: Fortitude", 1, true) ~= nil
        and fortOnly:find("Prayer of Fortitude", 1, true) == nil
        and fortOnly:find("btn:2", 1, true) == nil,
        "Priest Fortitude macro prunes Prayer of Fortitude and btn:2 until learned")
    local fortBoth, fortBothAd = namespace.Internal.CompileMacroBodyForCharacter(
        prFortSlot.macro, "PRIEST", { ["power word: fortitude"] = true, ["prayer of fortitude"] = true }, true)
    check(fortBothAd == false
        and fortBoth:find("btn:2", 1, true) ~= nil
        and fortBoth:find("Prayer of Fortitude", 1, true) ~= nil
        and fortBoth:find("Power Word: Fortitude", 1, true) ~= nil,
        "Priest Fortitude macro keeps btn:2 Prayer of Fortitude once both are learned")

    local druidResSlot
    for _, slot in ipairs(namespace.CLASS_BLUEPRINTS.DRUID.slots) do
        if slot.key == "F4" then druidResSlot = slot end
    end
    local drOnlyRevive, drOnlyReviveAd = namespace.Internal.CompileMacroBodyForCharacter(
        druidResSlot.macro, "DRUID", { ["revive"] = true }, true)
    check(drOnlyReviveAd == true
        and drOnlyRevive:find("Revive", 1, true) ~= nil
        and drOnlyRevive:find("Rebirth", 1, true) == nil,
        "Druid Revive Rebirth prunes Rebirth when only Revive is learned")
    local drBoth, drBothAd = namespace.Internal.CompileMacroBodyForCharacter(
        druidResSlot.macro, "DRUID", { ["revive"] = true, ["rebirth"] = true }, true)
    check(drBothAd == false
        and drBoth:find("combat", 1, true) ~= nil
        and drBoth:find("Rebirth", 1, true) ~= nil
        and drBoth:find("Revive", 1, true) ~= nil,
        "Druid Revive Rebirth keeps combat Rebirth and Revive when both are learned")

    local shamanSQSlot, rogueQSlot
    for _, slot in ipairs(namespace.CLASS_BLUEPRINTS.SHAMAN.slots) do
        if slot.key == "SQ" then shamanSQSlot = slot end
    end
    for _, slot in ipairs(namespace.CLASS_BLUEPRINTS.ROGUE.slots) do
        if slot.key == "Q" then rogueQSlot = slot end
    end
    check(shamanSQSlot and shamanSQSlot.spells[1] == "Chain Lightning" and shamanSQSlot.spells[2] == "Fire Nova",
        "Shaman SQ holds Chain Lightning with Fire Nova (not Fire Nova Totem)")
    local hasShank = false
    for _, sp in ipairs(rogueQSlot and rogueQSlot.spells or {}) do
        if sp == "Shank" then hasShank = true end
    end
    check(hasShank, "Rogue Q includes WoW Forever Shank")
    local warProt = namespace.CLASS_BLUEPRINTS.WARRIOR.specs.PROTECTION
    local warProtFiller
    for _, slot in ipairs(warProt and warProt.slots or {}) do
        if slot.key == "1" then warProtFiller = slot end
    end
    check(warProt and warProtFiller and warProtFiller.macro and warProtFiller.macro.name == "Shield Slam",
        "Warrior PROTECTION spec exists with Shield Slam on 1")
end)()

local originalCCVar, originalGetCVar, originalSetCVar = C_CVar, GetCVar, SetCVar
local modernWrites, legacyWrites = {}, {}
C_CVar = {
    GetCVar = function(name) return "modern:" .. name end,
    SetCVar = function(name, value) modernWrites[name] = value end,
}
GetCVar = function(name) return "legacy:" .. name end
SetCVar = function(name, value) legacyWrites[name] = value end
local cvarValue = namespace.API.GetCVar("testCVar")
check(cvarValue == "modern:testCVar", "CVar API prefers modern accessors")
check(namespace.API.SetCVar("testCVar", 0) and modernWrites.testCVar == "0",
    "CVar API prefers modern setters and stringifies values")
C_CVar = {}
check(namespace.API.GetCVar("testCVar") == "legacy:testCVar", "CVar API falls back to legacy getter")
check(namespace.API.SetCVar("testCVar", 1) and legacyWrites.testCVar == "1",
    "CVar API falls back to legacy setter")
C_CVar, GetCVar, SetCVar = nil, nil, nil
local unsupportedValue, unsupportedRead = namespace.API.GetCVar("testCVar")
local unsupportedWrite, unsupportedSet = namespace.API.SetCVar("testCVar", 0)
check(unsupportedValue == nil and unsupportedRead:find("unsupported feature", 1, true) ~= nil,
    "unsupported CVar reads return an explicit error")
check(not unsupportedWrite and unsupportedSet:find("unsupported feature", 1, true) ~= nil,
    "unsupported CVar writes return an explicit error")
C_CVar, GetCVar, SetCVar = originalCCVar, originalGetCVar, originalSetCVar

local originalTimer, originalCombatLockdown = C_Timer, InCombatLockdown
C_Timer = nil
local inCombat = true
InCombatLockdown = function() return inCombat end
local migrationCharKey = "TestCharacter-TestRealm"
local legacyKeyOverrides = { LEGACY_KEY = "E" }
local legacySlotOverrides = { LEGACY_SLOT = 61 }
local legacyProtectedKeys = { [migrationCharKey] = { LEGACY_PROTECTED = true } }
local legacySpecOverrides = { [migrationCharKey] = "HOLY" }
ForeverAltsMacrosDB = {
    keyOverrides = legacyKeyOverrides,
    slotOverrides = legacySlotOverrides,
    protectedKeys = legacyProtectedKeys,
    specOverrides = legacySpecOverrides,
    disableAutoPush = true,
    autoApplyOnSpecSwap = false,
}
SlashCmdList.FOREVERALTSMACROS("autoswap off")
check(ForeverAltsMacrosDB.schemaVersion == 3, "legacy SavedVariables receive the current schema version")
check(ForeverAltsMacrosDB.keyOverrides == legacyKeyOverrides
    and ForeverAltsMacrosDB.slotOverrides == legacySlotOverrides
    and ForeverAltsMacrosDB.protectedKeys == legacyProtectedKeys
    and ForeverAltsMacrosDB.specOverrides == legacySpecOverrides
    and type(ForeverAltsMacrosDB.macroOwnerships) == "table"
    and type(ForeverAltsMacrosDB.rollbackSnapshots) == "table"
    and type(ForeverAltsMacrosDB.profiles.layouts) == "table"
    and type(ForeverAltsMacrosDB.profiles.bars) == "table"
    and type(ForeverAltsMacrosDB.profiles.presets) == "table"
    and type(ForeverAltsMacrosDB.characterClasses) == "table"
    and legacyProtectedKeys[migrationCharKey].LEGACY_PROTECTED
    and legacySpecOverrides[migrationCharKey] == "HOLY",
    "schema migration preserves existing key, slot, protected-key, and spec overrides")
ForeverAltsMacrosDB.keyOverrides = {}
ForeverAltsMacrosDB.slotOverrides = {}
ForeverAltsMacrosDB.protectedKeys[migrationCharKey] = {}
ForeverAltsMacrosDB.specOverrides[migrationCharKey] = nil
ForeverAltsMacrosDB.disableAutoPush = false
check(namespace.API.IsReady(), "stateful service API is registered before UI consumers initialize")
check(namespace.API.IsSavedVariablesReady(), "SavedVariables readiness is exposed for GUI load-order guards")
check(ForeverAltsMacrosAPI == namespace.API,
    "service API is exported for loosely coupled companion addons")
local context = namespace.API.GetCharacterContext()
check(context.classToken == "PALADIN" and context.autopilotReserve == 7 and context.hasMana,
    "character context exposes class, mana status, and Autopilot capacity")
local mergedBlueprint = namespace.API.GetMergedBlueprint("PALADIN", "HOLY")
local originalFirstKey = namespace.CLASS_BLUEPRINTS.PALADIN.slots[1].key
mergedBlueprint.slots[1].key = "DTO_MUTATION"
check(namespace.CLASS_BLUEPRINTS.PALADIN.slots[1].key == originalFirstKey,
    "blueprint queries return detached DTOs")
local rosterCapacity = namespace.API.GetRosterCapacity({ "PALADIN" }, 1, 1)
check(rosterCapacity.totalDemand > rosterCapacity.totalCapacity and #rosterCapacity.overflowTray > 0,
    "roster capacity query reports demand, grid capacity, and overflow")
local matrixReport = namespace.API.GetMatrixReport()
check(type(matrixReport.findings) == "table" and type(matrixReport.summary) == "table",
    "matrix query returns structured audit data without chat parsing")
;(function()
    local mageDupCount = 0
    for _, finding in ipairs(matrixReport.findings or {}) do
        local code = tostring(finding.code or "")
        local msg = tostring(finding.message or "")
        if code:find("DUPLICATE_SPELL", 1, true) and msg:find("MAGE", 1, true) then
            mageDupCount = mageDupCount + 1
        end
    end
    check(mageDupCount == 0, "Mage has zero DUPLICATE_SPELL findings in matrix report")
end)()
local absentRollback = namespace.API.GetRollbackInfo(migrationCharKey)
check(not absentRollback.available and absentRollback.fingerprint == nil,
    "rollback query reports unavailable snapshots explicitly")
local stateEvents = 0
local stateSubscription = namespace.API.Subscribe("STATE_CHANGED", function(_, payload)
    if payload.changeType == "key_override_saved" then
        stateEvents = stateEvents + 1
    end
end)
check(type(stateSubscription) == "number", "event bus returns a subscription ID")
check(namespace.API.SetKeyOverride("API_KEY", "CTRL-1"), "key override command succeeds")
check(stateEvents == 1, "state mutation emits STATE_CHANGED")
check(namespace.API.SetKeyOverride("API_KEY", nil), "key override can be removed")
check(namespace.API.Unsubscribe(stateSubscription), "event subscription can be removed")
check(namespace.API.SetProtectedKey(migrationCharKey, "API_PROTECTED", true), "protected key command succeeds")
local specEventPayload
local specSubscription = namespace.API.Subscribe("SPEC_CHANGED", function(_, payload)
    specEventPayload = payload
end)
check(namespace.API.SetSpecOverride(migrationCharKey, "HOLY"), "manual spec override command succeeds")
check(namespace.API.GetCharacterContext().activeSpec == "HOLY" and specEventPayload
    and specEventPayload.activeSpec == "HOLY" and specEventPayload.source == "manual",
    "character context reports active manual specialization")
namespace.API.Unsubscribe(specSubscription)
check(namespace.API.ResetOverrides(migrationCharKey), "override reset command succeeds")
check(namespace.API.GetCharacterContext().overrides.protectedKeys.API_PROTECTED,
    "override reset preserves protected keys")
local savedLayoutOk = namespace.API.SaveLayoutOverride("api_layout", {
    classToken = "PALADIN",
    specKey = "HOLY",
    slots = { { key = "API_LAYOUT_KEY", macro = { name = "API Layout", body = "/say api" } } },
})
check(savedLayoutOk, "layout profile saves a validated detached layout")
check(namespace.API.GetMergedBlueprint("PALADIN", "HOLY", { profileId = "api_layout" }).slots[1].key
    == "API_LAYOUT_KEY", "merged blueprint can read a saved layout profile")
local layoutProfiles = namespace.API.ListProfiles("layouts")
local listedLayout
for _, profile in ipairs(layoutProfiles) do
    if profile.id == "api_layout" then listedLayout = profile end
end
listedLayout.slots[1].key = "LIST_DTO_MUTATION"
check(namespace.API.GetMergedBlueprint("PALADIN", "HOLY", { profileId = "api_layout" }).slots[1].key
    == "API_LAYOUT_KEY", "listed profile DTOs are detached from SavedVariables")
local copiedLayoutOk, _, copiedLayout = namespace.API.CopyProfile(
    "layouts", "builtin:layout:PALADIN:HOLY", "api_layout_copy")
check(copiedLayoutOk and copiedLayout.sourceId == "builtin:layout:PALADIN:HOLY",
    "built-in layout profiles copy on write")
local savedBarsOk = namespace.API.SaveBarsProfile("api_bars", {
    gridRows = 1,
    gridCols = 1,
    cells = { { token = "N2", row = 1, col = 1, slot = 61 } },
})
check(savedBarsOk, "bars profile saves validated grid assignments")
local listedBars
for _, profile in ipairs(namespace.API.ListProfiles("bars")) do
    if profile.id == "api_bars" then listedBars = profile end
end
check(listedBars and listedBars.cells[1].slot == 61,
    "bar profile listings expose detached grid-cell data")
local apiBindings = namespace.API.GetBindingMap({
    classToken = "PALADIN",
    specKey = "BASE",
    barProfileId = "api_bars",
})
local foundProfileBinding = false
for _, binding in ipairs(apiBindings.bindings) do
    if binding.token == "N2" then
        foundProfileBinding = binding.slot == 61 and binding.source == "bars profile"
            and binding.wowBinding == nil
    end
end
check(foundProfileBinding, "binding map applies bars-profile slots and reports their source")
check(namespace.API.SavePreset("api_preset", {
    classToken = "PALADIN",
    layoutProfileId = "api_layout",
    barProfileId = "api_bars",
}), "preset can reference a layout and bars profile")
local copiedPresetOk = namespace.API.CopyProfile("presets", "api_preset", "api_preset_copy")
check(copiedPresetOk and #namespace.API.ListProfiles("presets") == 2,
    "preset profiles can be copied and listed")
local lockdownEvents = {}
local lockdownSubscription = namespace.API.Subscribe("LOCKDOWN_CHANGED", function(_, payload)
    lockdownEvents[#lockdownEvents + 1] = payload.inCombat
end)
addonEventFrame.scripts.OnEvent(addonEventFrame, "PLAYER_REGEN_DISABLED")
addonEventFrame.scripts.OnEvent(addonEventFrame, "PLAYER_REGEN_ENABLED")
check(lockdownEvents[1] == true and lockdownEvents[2] == false,
    "combat transitions emit structured lockdown notifications")
namespace.API.Unsubscribe(lockdownSubscription)
ForeverAltsMacrosDB.keyOverrides.N2 = "NUMPAD1"
SlashCmdList.FOREVERALTSMACROS("autoswap on")
messages = {}
addonEventFrame.scripts.OnEvent(addonEventFrame, "ACTIVE_TALENT_GROUP_CHANGED")
addonEventFrame.scripts.OnUpdate(addonEventFrame, 2.1)
local combatSwapOutput = table.concat(messages, "\n")
check(combatSwapOutput:find("Spec swap detected in combat", 1, true) ~= nil
    and combatSwapOutput:find("Spec swap settled", 1, true) == nil,
    "spec swap rebuild is deferred during combat")
inCombat = false
addonEventFrame.scripts.OnEvent(addonEventFrame, "PLAYER_REGEN_ENABLED")
addonEventFrame.scripts.OnUpdate(addonEventFrame, 2.1)
local completedSwapOutput = table.concat(messages, "\n")
check(completedSwapOutput:find("Spec swap settled", 1, true) ~= nil
    and completedSwapOutput:find("Plan validation blocked", 1, true) ~= nil,
    "deferred spec swap resumes after combat and validates before apply")
SlashCmdList.FOREVERALTSMACROS("autoswap off")
ForeverAltsMacrosDB.keyOverrides.N2 = nil
C_Timer, InCombatLockdown = originalTimer, originalCombatLockdown

local function runMatrix(arguments)
    messages = {}
    SlashCmdList.FOREVERALTSMACROS("matrix " .. (arguments or ""))
    return table.concat(messages, "\n")
end

local matrixOutput = runMatrix()
check(matrixOutput:find("Matrix audit complete:", 1, true) ~= nil, "/fam matrix completes")
check(type(namespace.LAST_MATRIX_AUDIT) == "table"
    and type(namespace.LAST_MATRIX_AUDIT.findings) == "table"
    and type(namespace.LAST_MATRIX_AUDIT.summary) == "table",
    "matrix audit exposes structured results independently of chat output")
for _, classShort in ipairs({ "PAL", "ROG", "MAG", "WLK", "DRU", "WAR", "HUN", "PRI", "SHA" }) do
    check(matrixOutput:find(classShort .. ":", 1, true) ~= nil, "matrix includes " .. classShort)
end

local filteredOutput = runMatrix("INTERRUPT")
check(filteredOutput:find("INTERRUPT", 1, true) ~= nil, "role filter includes matching role")
check(filteredOutput:find("FILLER", 1, true) == nil, "role filter excludes unrelated matrix rows")

local originalBlueprintsForSpellTest = namespace.CLASS_BLUEPRINTS
local originalGeneralForSpellTest = namespace.GENERAL_MACROS
local originalAutopilotForSpellTest = namespace.AUTOPILOT_MACROS
local originalUniversalSpellsForSpellTest = namespace.UNIVERSAL_SPELLS
local originalItemsForSpellTest = namespace.UNIVERSAL_ITEMS
local originalNumSpellTabsForSpellTest = GetNumSpellTabs
local originalSpellTabInfoForSpellTest = GetSpellTabInfo
local originalBookItemInfoForSpellTest = GetSpellBookItemInfo
local originalBookItemNameForSpellTest = GetSpellBookItemName
local originalSpellInfoForSpellTest = GetSpellInfo
local originalGetActionInfoForSpellTest = GetActionInfo
local originalGetCursorInfoForSpellTest = GetCursorInfo
local originalClearCursorForSpellTest = ClearCursor
local originalPickupSpellBookItemForSpellTest = PickupSpellBookItem
local originalPlaceActionForSpellTest = PlaceAction
local originalCombatForSpellTest = InCombatLockdown
local originalMacroInfoForSpellTest = GetMacroInfo
local testActionStore, testPlaceCalls = {}, 0
local testCursor
local function runSpellPlacementTest(learnedSpellID, placedSpellID)
    testActionStore, testPlaceCalls, testCursor = {}, 0, nil
    InCombatLockdown = function() return false end
    GetMacroInfo = function() return nil end
    namespace.CLASS_BLUEPRINTS = {
        PALADIN = {
            slots = { { key = "TEST_SPELL", slot = 61, spells = { "Known Test Spell" } } },
            specs = {},
        },
    }
    namespace.GENERAL_MACROS = {}
    namespace.AUTOPILOT_MACROS = {}
    namespace.UNIVERSAL_SPELLS = {}
    namespace.UNIVERSAL_ITEMS = {}
    GetNumSpellTabs = function() return 1 end
    GetSpellTabInfo = function() return "Test", nil, 0, 1, false, nil end
    GetSpellBookItemInfo = function() return "SPELL", learnedSpellID end
    GetSpellBookItemName = function() return "Known Test Spell", "" end
    GetSpellInfo = function(value)
        if type(value) == "number" then
            return "Known Test Spell"
        end
        return "Known Test Spell", nil, nil, nil, nil, nil, nil
    end
    GetActionInfo = function(slot)
        local action = testActionStore[slot]
        if action then
            return action.actionType, action.actionID
        end
    end
    GetCursorInfo = function()
        return testCursor and "spell" or nil
    end
    ClearCursor = function() testCursor = nil end
    PickupSpellBookItem = function() testCursor = true end
    PlaceAction = function(slot)
        testPlaceCalls = testPlaceCalls + 1
        testActionStore[slot] = { actionType = "spell", actionID = placedSpellID }
        testCursor = nil
    end
    messages = {}
    SlashCmdList.FOREVERALTSMACROS("run")
    return table.concat(messages, "\n"), testPlaceCalls, namespace.LAST_LOADER_RESULT
end
local mismatchOutput, mismatchPlaceCalls, mismatchResult = runSpellPlacementTest(8001, 9003)
check(mismatchOutput:find("Verification failed placing spell", 1, true) ~= nil
    and mismatchOutput:find("[RESULT] Partial failure", 1, true) ~= nil
    and mismatchPlaceCalls == 2 and mismatchResult and not mismatchResult.success,
    "known spell ID mismatch is not accepted through a matching name")
local nameFallbackOutput, nameFallbackPlaceCalls, nameFallbackResult = runSpellPlacementTest(nil, 9003)
check(nameFallbackOutput:find("[S] Spells: 1 placed", 1, true) ~= nil and nameFallbackPlaceCalls == 1
    and nameFallbackResult and nameFallbackResult.success,
    "spell-name verification is used when the learned spell has no ID")
namespace.CLASS_BLUEPRINTS = originalBlueprintsForSpellTest
namespace.GENERAL_MACROS = originalGeneralForSpellTest
namespace.AUTOPILOT_MACROS = originalAutopilotForSpellTest
namespace.UNIVERSAL_SPELLS = originalUniversalSpellsForSpellTest
namespace.UNIVERSAL_ITEMS = originalItemsForSpellTest
GetNumSpellTabs = originalNumSpellTabsForSpellTest
GetSpellTabInfo = originalSpellTabInfoForSpellTest
GetSpellBookItemInfo = originalBookItemInfoForSpellTest
GetSpellBookItemName = originalBookItemNameForSpellTest
GetSpellInfo = originalSpellInfoForSpellTest
GetActionInfo = originalGetActionInfoForSpellTest
GetMacroInfo = originalMacroInfoForSpellTest
GetCursorInfo = originalGetCursorInfoForSpellTest
ClearCursor = originalClearCursorForSpellTest
PickupSpellBookItem = originalPickupSpellBookItemForSpellTest
PlaceAction = originalPlaceActionForSpellTest
InCombatLockdown = originalCombatForSpellTest

messages = {}
SlashCmdList.FOREVERALTSMACROS("scan")
local scanOutput = table.concat(messages, "\n")
check(scanOutput:find("[M][OK] [N1] {CC1}", 1, true) ~= nil,
    "dry-run output connects blueprint role to its key token")
check(scanOutput:find("slot 1 [via binding, fallback confidence]", 1, true) ~= nil,
    "dry-run output reports resolved destination and plan source")
check(scanOutput:find("slot 36 [via fixed slot, exact confidence]", 1, true) ~= nil,
    "fixed blueprint slots are marked exact")

SlashCmdList.FOREVERALTSMACROS("map N2 NUMPAD1")
messages = {}
SlashCmdList.FOREVERALTSMACROS("scan")
local duplicateSlotScan = table.concat(messages, "\n")
check(duplicateSlotScan:find("[PLAN_SLOT_COLLISION]", 1, true) ~= nil
    and duplicateSlotScan:find("[M][SKIP] [N2]", 1, true) ~= nil,
    "key override resolves to a bound candidate and detects a claimed physical slot")
ForeverAltsMacrosDB.keyOverrides.N2 = nil

SlashCmdList.FOREVERALTSMACROS("map TEST_TOKEN e")
check(ForeverAltsMacrosDB.keyOverrides.TEST_TOKEN == "E", "key override normalization uppercases ASCII")
SlashCmdList.FOREVERALTSMACROS("slot TEST_SLOT 73")
check(ForeverAltsMacrosDB.slotOverrides.TEST_SLOT == nil, "bonus action slots are rejected")
SlashCmdList.FOREVERALTSMACROS("slot TEST_SLOT 61")
check(ForeverAltsMacrosDB.slotOverrides.TEST_SLOT == 61, "valid static slot override is stored")
SlashCmdList.FOREVERALTSMACROS("spec NOT_A_SPEC")
check(ForeverAltsMacrosDB.specOverrides["TestCharacter-TestRealm"] == nil,
    "invalid specialization override is not stored")
check(table.concat(messages, "\n"):find("Unknown spec", 1, true) ~= nil,
    "invalid specialization override reports valid-spec error")
SlashCmdList.FOREVERALTSMACROS("spec HOLY")
local charKey = "TestCharacter-TestRealm"
check(ForeverAltsMacrosDB.specOverrides[charKey] == "HOLY", "manual specialization override is stored")
messages = {}
SlashCmdList.FOREVERALTSMACROS("spec")
check(table.concat(messages, "\n"):find("Layout support:", 1, true) ~= nil,
    "spec status reports layout support")
SlashCmdList.FOREVERALTSMACROS("spec auto")
check(ForeverAltsMacrosDB.specOverrides[charKey] == nil, "automatic spec detection clears manual override")

local paladin = namespace.CLASS_BLUEPRINTS.PALADIN
local targetMacro
for _, slot in ipairs(paladin.slots) do
    if slot.macro then
        targetMacro = slot.macro
        break
    end
end
assert(targetMacro, "Paladin has a macro to use for diagnostic tests")

local originalSpellTabCount = GetNumSpellTabs
local originalSpellTabInfo = GetSpellTabInfo
local originalSpellInfo = GetSpellBookItemInfo
local originalSpellName = GetSpellBookItemName
local originalSpellInfoByID = GetSpellInfo
local originalNumShapeshiftForms = GetNumShapeshiftForms
local originalShapeshiftFormInfo = GetShapeshiftFormInfo
local activeSpellNames = { "Known Test Spell" }
GetNumSpellTabs = function() return 1 end
GetSpellTabInfo = function() return "Test", nil, 0, #activeSpellNames, false, nil end
GetSpellBookItemInfo = function(slot) return "SPELL", 1000 + slot end
GetSpellBookItemName = function(slot) return activeSpellNames[slot], "" end

local unlearnedMacroSlot = {
    key = "TEST_UNLEARNED",
    macro = {
        name = "FAM_TEST_UNLEARN",
        body = "#showtooltip Unlearned Test Spell\n/cast Unlearned Test Spell",
        scope = "character",
    },
}
local learnedMacroSlot = {
    key = "TEST_KNOWN",
    macro = {
        name = "FAM_TEST_KNOWN",
        body = "#showtooltip Known Test Spell\n/cast Known Test Spell",
        scope = "character",
    },
}
paladin.slots[#paladin.slots + 1] = unlearnedMacroSlot
paladin.slots[#paladin.slots + 1] = learnedMacroSlot
ForeverAltsMacrosDB.slotOverrides.TEST_KNOWN = 61
messages = {}
SlashCmdList.FOREVERALTSMACROS("scan")
local usabilityOutput = table.concat(messages, "\n")
check(usabilityOutput:find("[M][UNLEARNED] [TEST_UNLEARNED]", 1, true) ~= nil,
    "macro with no learned cast remains unusable after pruning")
check(usabilityOutput:find("[M][OK] [TEST_KNOWN]", 1, true) ~= nil,
    "macro requiring a learned spell is usable and planned")
ForeverAltsMacrosDB.slotOverrides.TEST_KNOWN = nil
paladin.slots[#paladin.slots] = nil
paladin.slots[#paladin.slots] = nil

local originalUnitClass = UnitClass
UnitClass = function() return "Druid", "DRUID" end
activeSpellNames = { "Maul", "Claw", "Wrath" }
local shapeshiftSpellNames = { [4001] = "Bear Form", [4002] = "Cat Form" }
GetSpellInfo = function(spellID) return shapeshiftSpellNames[spellID] end
GetNumShapeshiftForms = function() return 6 end
GetShapeshiftFormInfo = function(index)
    if index == 4 then return nil, nil, nil, 4001 end
    if index == 6 then return nil, nil, nil, 4002 end
    return nil, nil, nil, 0
end
ForeverAltsMacrosDB.slotOverrides["1"] = 60
messages = {}
SlashCmdList.FOREVERALTSMACROS("scan")
local druidOutput = table.concat(messages, "\n")
check(druidOutput:find('[M][OK] [1] {FILLER}', 1, true) ~= nil
    and druidOutput:find("[leveling-adapted]", 1, true) ~= nil,
    "Druid macros adapt to live bear and cat form indices")
ForeverAltsMacrosDB.slotOverrides["1"] = nil
UnitClass = originalUnitClass
GetNumSpellTabs, GetSpellTabInfo = originalSpellTabCount, originalSpellTabInfo
GetSpellBookItemInfo, GetSpellBookItemName = originalSpellInfo, originalSpellName
GetSpellInfo = originalSpellInfoByID
GetNumShapeshiftForms, GetShapeshiftFormInfo = originalNumShapeshiftForms, originalShapeshiftFormInfo

UnitClass = function() return "Rogue", "ROGUE" end
messages = {}
SlashCmdList.FOREVERALTSMACROS("scan")
local rogueOutput = table.concat(messages, "\n")
check(rogueOutput:find("[A][SKIP] [F2]", 1, true) ~= nil
    and rogueOutput:find("[A][SKIP] [F11]", 1, true) ~= nil,
    "Rogue scan excludes mana-only Autopilot macros")
UnitClass = originalUnitClass

local originalScope = targetMacro.scope
targetMacro.scope = "invalid-test-scope"
matrixOutput = runMatrix()
check(matrixOutput:find("[ERROR][INVALID_MACRO_SCOPE]", 1, true) ~= nil, "matrix reports invalid macro scope")
local hasStructuredScopeError = false
for _, finding in ipairs(namespace.LAST_MATRIX_AUDIT.findings) do
    if finding.severity == "ERROR" and finding.code == "INVALID_MACRO_SCOPE" then
        hasStructuredScopeError = true
        break
    end
end
check(hasStructuredScopeError, "matrix report exposes invalid-scope finding fields")
targetMacro.scope = originalScope

local mage = namespace.CLASS_BLUEPRINTS.MAGE
local sharedTestName = "FAM_TEST_SHARED"
local sharedTestBody = "#showtooltip TestShared"
local paladinSharedSlot = {
    key = "TEST_SHARED_PAL",
    macro = { name = sharedTestName, body = sharedTestBody, scope = "character" },
}
local mageSharedSlot = {
    key = "TEST_SHARED_MAGE",
    macro = { name = sharedTestName, body = sharedTestBody, scope = "character" },
}
paladin.slots[#paladin.slots + 1] = paladinSharedSlot
mage.slots[#mage.slots + 1] = mageSharedSlot
runMatrix()
local identicalSharedBodyCollision = false
for _, finding in ipairs(namespace.LAST_MATRIX_AUDIT.findings) do
    if finding.code == "MACRO_COLLISION" and finding.message:find(sharedTestName, 1, true) then
        identicalSharedBodyCollision = true
        break
    end
end
check(not identicalSharedBodyCollision, "matrix permits identical shared macro names across classes")

mageSharedSlot.macro.body = sharedTestBody .. "\n# conflicting test body"
runMatrix()
local conflictingSharedBodyReported = false
for _, finding in ipairs(namespace.LAST_MATRIX_AUDIT.findings) do
    if finding.code == "MACRO_COLLISION" and finding.message:find(sharedTestName, 1, true) then
        conflictingSharedBodyReported = true
        break
    end
end
check(conflictingSharedBodyReported, "matrix reports conflicting shared macro names across classes")
paladin.slots[#paladin.slots] = nil
mage.slots[#mage.slots] = nil

local originalIcon = targetMacro.icon
targetMacro.icon = {}
matrixOutput = runMatrix()
check(matrixOutput:find("[ERROR][INVALID_MACRO_ICON]", 1, true) ~= nil, "matrix reports invalid macro icon")
targetMacro.icon = originalIcon

local originalBody = targetMacro.body
paladin.slots[#paladin.slots + 1] = {
    key = "TEST_DUPLICATE",
    macro = {
        name = targetMacro.name,
        body = (originalBody or "") .. "\n# test collision",
        scope = "character",
    },
}
matrixOutput = runMatrix()
check(matrixOutput:find("[ERROR][MACRO_COLLISION]", 1, true) ~= nil,
    "matrix reports conflicting same-class macro bodies")
paladin.slots[#paladin.slots] = nil

local specKey, specDef = next(paladin.specs or {})
if specDef then
    local duplicateSpecKey = "FAM_TEST_SPEC_KEY"
    local originalSpecSlotCount = #specDef.slots
    specDef.slots[#specDef.slots + 1] = {
        key = duplicateSpecKey,
        macro = { name = "FAM_TEST_LOSER", body = "#showtooltip Earlier", scope = "character" },
    }
    specDef.slots[#specDef.slots + 1] = {
        key = duplicateSpecKey,
        macro = { name = "FAM_TEST_WINNER", body = "#showtooltip Later", scope = "character" },
    }
    runMatrix()
    local duplicateOverrideReported = false
    for _, finding in ipairs(namespace.LAST_MATRIX_AUDIT.findings) do
        if finding.severity == "ERROR"
            and finding.code == "SPEC_OVERRIDE_COLLISION:" .. specKey
            and finding.message:find("later macro \"FAM_TEST_WINNER\" wins over earlier macro \"FAM_TEST_LOSER\"", 1, true) then
            duplicateOverrideReported = true
            break
        end
    end
    check(duplicateOverrideReported, "matrix explains which duplicate specialization override wins")

    SlashCmdList.FOREVERALTSMACROS("spec " .. specKey)
    messages = {}
    SlashCmdList.FOREVERALTSMACROS("scan")
    local duplicateWinnerCount = select(2, table.concat(messages, "\n"):gsub("FAM_TEST_WINNER", ""))
    check(duplicateWinnerCount == 1, "duplicate unmatched spec keys produce only one active entry")
    SlashCmdList.FOREVERALTSMACROS("spec auto")
    for index = #specDef.slots, originalSpecSlotCount + 1, -1 do
        specDef.slots[index] = nil
    end

    local baseSlotForOverride
    for _, baseSlot in ipairs(paladin.slots) do
        local alreadyOverridden = false
        for _, override in ipairs(specDef.slots) do
            if override.key == baseSlot.key then
                alreadyOverridden = true
                break
            end
        end
        if not alreadyOverridden then
            baseSlotForOverride = baseSlot
            break
        end
    end
    assert(baseSlotForOverride, "Paladin has a base slot available for override diagnostics")
    specDef.slots[#specDef.slots + 1] = {
        key = baseSlotForOverride.key,
        macro = { name = "FAM_TEST_BASE_OVERRIDE", body = "#showtooltip Spec", scope = "character" },
    }
    runMatrix()
    local baseOverridePrecedenceReported = false
    for _, finding in ipairs(namespace.LAST_MATRIX_AUDIT.findings) do
        if finding.severity == "INFO"
            and finding.code == "SPEC_OVERRIDE:" .. specKey
            and finding.message:find("spec entry is tried first and the base entry remains as fallback", 1, true) then
            baseOverridePrecedenceReported = true
            break
        end
    end
    check(baseOverridePrecedenceReported, "matrix explains specialization-over-base fallback precedence")
    specDef.slots[#specDef.slots] = nil

    local roleToDuplicate
    for _, slot in ipairs(paladin.slots) do
        if slot.role then
            roleToDuplicate = slot.role
            break
        end
    end
    assert(roleToDuplicate, "Paladin has a role for specialization collision test")

    specDef.slots[#specDef.slots + 1] = {
        key = "TEST_SPEC_ROLE",
        role = roleToDuplicate,
    }
    matrixOutput = runMatrix()
    check(matrixOutput:find("[ERROR][ROLE_COLLISION:" .. specKey .. "]", 1, true) ~= nil,
        "matrix reports duplicate roles in a merged specialization")
    specDef.slots[#specDef.slots] = nil

    specDef.slots[#specDef.slots + 1] = {
        key = "TEST_SPEC_MACRO",
        macro = {
            name = targetMacro.name,
            body = (originalBody or "") .. "\n# spec collision",
            scope = "character",
        },
    }
    matrixOutput = runMatrix()
    check(matrixOutput:find("[ERROR][MACRO_COLLISION]", 1, true) ~= nil,
        "matrix reports conflicting base and specialization macro bodies")
    specDef.slots[#specDef.slots] = nil
end

local originalBlueprints = namespace.CLASS_BLUEPRINTS
local originalGeneralMacros = namespace.GENERAL_MACROS
local originalMaxAccountMacros = MAX_ACCOUNT_MACROS
local originalMaxCharacterMacros = MAX_CHARACTER_MACROS
local originalGetNumMacros = GetNumMacros
local originalGetMacroInfo = GetMacroInfo
local originalGetMacroIndexByName = GetMacroIndexByName
local originalCreateMacro = CreateMacro
local originalEditMacro = EditMacro
local originalInCombatLockdown = InCombatLockdown
local macroStore = {}

MAX_ACCOUNT_MACROS = 10
MAX_CHARACTER_MACROS = 0
function InCombatLockdown()
    return false
end
function GetNumMacros()
    return #macroStore, 0
end
function GetMacroInfo(index)
    local macro = macroStore[index]
    if macro then
        return macro.name, macro.icon, macro.body
    end
end
function GetMacroIndexByName(name)
    for index, macro in ipairs(macroStore) do
        if macro.name == name then
            return index
        end
    end
    return 0
end
function CreateMacro(name, icon, body)
    macroStore[#macroStore + 1] = { name = name, icon = icon, body = body }
    return #macroStore
end
function EditMacro(index, name, icon, body)
    local macro = macroStore[index]
    macro.name = name or macro.name
    macro.icon = icon
    macro.body = body
end

local originalFindMacroIndex = GetMacroIndexByName
macroStore = { { name = "FacadeMacro", icon = "icon", body = "/say test" } }
GetMacroIndexByName = nil
check(namespace.API.GetMacroCount() == 1
    and namespace.API.GetMacroInfo(1) == "FacadeMacro"
    and namespace.API.FindMacroIndex("FacadeMacro") == 1,
    "macro API facade reads macro state and falls back when indexed lookup is unavailable")
GetMacroIndexByName = originalFindMacroIndex
macroStore = {}

local function runCreateWith(entry, existingMacros, classToken, mode)
    classToken = classToken or "PALADIN"
    macroStore = existingMacros or {}
    namespace.CLASS_BLUEPRINTS = { [classToken] = { slots = {}, specs = {} } }
    namespace.GENERAL_MACROS = type(entry[1]) == "table" and entry or { entry }
    UnitClass = function() return classToken, classToken end
    messages = {}
    SlashCmdList.FOREVERALTSMACROS(mode or "create")
    return table.concat(messages, "\n")
end

ForeverAltsMacrosDB.keyOverrides.N2 = "NUMPAD1"
matrixOutput = runCreateWith({
    { key = "N1", name = "Plan First", body = "#showtooltip First", scope = "general" },
    { key = "N2", name = "Plan Second", body = "#showtooltip Second", scope = "general" },
})
check(matrixOutput:find("Plan validation blocked: 1 physical slot collision", 1, true) ~= nil,
    "blocking plan collision reports a validation summary")
check(matrixOutput:find('M [N1] -> "Plan First" and M [N2] -> "Plan Second"', 1, true) ~= nil,
    "plan collision report identifies both conflicting entries")
check(#macroStore == 0, "plan collision aborts macro creation before mutation")
local invalidPlan = namespace.API.Plan({ mode = "create" })
check(invalidPlan and not invalidPlan.validated
    and namespace.API.Validate(invalidPlan).valid == false,
    "invalid plans remain structured and cannot pass validation")
local applyEventPayload
local applySubscription = namespace.API.Subscribe("APPLY_COMPLETED", function(_, payload)
    applyEventPayload = payload
end)
local invalidApply = namespace.API.Apply({ mode = "invalid" })
check(invalidApply.code == "INVALID_MODE" and namespace.LAST_LOADER_RESULT.code == "INVALID_MODE",
    "apply rejects unsupported modes without falling back to a mutation")
local rejectedApply = namespace.API.Apply({ mode = "create" })
check(rejectedApply.code == "PLAN_SLOT_COLLISION" and applyEventPayload
    and applyEventPayload.code == "PLAN_SLOT_COLLISION",
    "rejected apply returns structured errors and emits APPLY_COMPLETED")
namespace.API.Unsubscribe(applySubscription)
ForeverAltsMacrosDB.keyOverrides.N2 = nil
local planEventPayload
local planSubscription = namespace.API.Subscribe("PLAN_UPDATED", function(_, payload)
    planEventPayload = payload
end)
local validPlan = namespace.API.Plan({ mode = "create" })
check(planEventPayload and planEventPayload.validated,
    "plan command emits a structured PLAN_UPDATED event")
namespace.API.Unsubscribe(planSubscription)
local planCombatLockdown = InCombatLockdown
InCombatLockdown = function() return false end
check(validPlan and validPlan.validated and namespace.API.Validate(validPlan).valid,
    "validated create plan is exposed through the public command API")
namespace.API.Plan({ mode = "create" })
check(namespace.API.Validate(validPlan).code == "STALE_PLAN",
    "validation rejects a plan after a newer plan replaces it")
InCombatLockdown = planCombatLockdown

local originalCreateMacroForAPITest = CreateMacro
CreateMacro = nil
matrixOutput = runCreateWith({
    key = "API_CHECK",
    name = "API Check",
    body = "#showtooltip Test",
    scope = "general",
})
check(matrixOutput:find("Required WoW API unavailable: CreateMacro", 1, true) ~= nil
    and #macroStore == 0,
    "missing macro API aborts before macro creation")
CreateMacro = originalCreateMacroForAPITest

local ownerTestKey = "general:OwnedMacro"
ForeverAltsMacrosDB.macroOwnerships[ownerTestKey] = { kind = "class", classToken = "WARLOCK" }
matrixOutput = runCreateWith({
    key = "OWNER_TEST",
    name = "OwnedMacro",
    body = "#showtooltip Replacement",
    scope = "general",
    ownership = "universal",
}, {
    { name = "OwnedMacro", icon = "INV_MISC_QUESTIONMARK", body = "#showtooltip Warlock" },
})
check(matrixOutput:find("ownership_conflict", 1, true) ~= nil and #macroStore == 1
    and macroStore[1].body == "#showtooltip Warlock",
    "ownership conflict blocks account-wide macro edits before mutation")
ForeverAltsMacrosDB.macroOwnerships[ownerTestKey] = nil

local legacyPackEntry = {
    key = "LEGACY_PACK",
    name = "Legacy Pack",
    scope = "general",
    body = "#showtooltip Current",
}
local legacyPackMacro = { name = "Legacy Pack", icon = "INV_MISC_QUESTIONMARK", body = "#showtooltip Old" }
matrixOutput = runCreateWith(legacyPackEntry, { legacyPackMacro })
check(matrixOutput:find("ownership_conflict:Legacy Pack (untracked owner)", 1, true) ~= nil
    and matrixOutput:find("/fam adopt <macro name>", 1, true) ~= nil
    and macroStore[1].body == "#showtooltip Old",
    "untracked ownership conflicts explain the adopt remediation without mutation")
messages = {}
SlashCmdList.FOREVERALTSMACROS("adopt Legacy Pack")
local adoptOutput = table.concat(messages, "\n")
local alreadyAdoptedLegacy = namespace.API.AdoptMacros("Legacy Pack")
check(adoptOutput:find("Adopted 1 untracked pack macro", 1, true) ~= nil
    and ForeverAltsMacrosDB.macroOwnerships["general:Legacy Pack"].kind == "universal"
    and macroStore[1].body == "#showtooltip Old"
    and alreadyAdoptedLegacy.alreadyTracked == 1,
    "adopt command claims ownership metadata without changing macro contents")
messages = {}
SlashCmdList.FOREVERALTSMACROS("create")
check(macroStore[1].body == "#showtooltip Current",
    "adopted legacy macro can be safely updated by the next create")

local legacyAllEntries = {
    { key = "LEGACY_ONE", name = "Legacy One", scope = "general", body = "#showtooltip One" },
    { key = "LEGACY_TWO", name = "Legacy Two", scope = "general", body = "#showtooltip Two" },
}
local legacyAllMacros = {
    { name = "Legacy One", icon = "INV_MISC_QUESTIONMARK", body = "#showtooltip Old One" },
    { name = "Legacy Two", icon = "INV_MISC_QUESTIONMARK", body = "#showtooltip Old Two" },
    { name = "Unrelated User Macro", icon = "INV_MISC_QUESTIONMARK", body = "/say custom" },
}
runCreateWith(legacyAllEntries, legacyAllMacros)
local adoptedAll = namespace.API.AdoptMacros("all")
check(adoptedAll.success and adoptedAll.adopted == 2 and adoptedAll.skippedOwned == 0
    and ForeverAltsMacrosDB.macroOwnerships["general:Legacy One"]
    and ForeverAltsMacrosDB.macroOwnerships["general:Legacy Two"]
    and not ForeverAltsMacrosDB.macroOwnerships["general:Unrelated User Macro"],
    "adopt all claims untracked pack names while leaving unrelated macros untouched")
ForeverAltsMacrosDB.macroOwnerships["general:Legacy Pack"] = nil
ForeverAltsMacrosDB.macroOwnerships["general:Legacy One"] = nil
ForeverAltsMacrosDB.macroOwnerships["general:Legacy Two"] = nil

local originalGetActionInfoForAPITest = GetActionInfo
GetActionInfo = nil
matrixOutput = runCreateWith({
    { key = "API_SLOT", slot = 61, name = "API Slot", body = "#showtooltip Test", scope = "general" },
}, nil, nil, "run")
check(matrixOutput:find("Required WoW API unavailable: GetActionInfo", 1, true) ~= nil
    and #macroStore == 0,
    "missing action lookup API aborts before macro or bar mutation")
GetActionInfo = originalGetActionInfoForAPITest

matrixOutput = runCreateWith({
    { key = "FIXED_DUP", name = "Unbound First", body = "#showtooltip Unbound", scope = "general" },
    { key = "FIXED_DUP", slot = 61, name = "Fixed First", body = "#showtooltip First", scope = "general" },
    { key = "FIXED_DUP", slot = 62, name = "Fixed Second", body = "#showtooltip Second", scope = "general" },
})
check(matrixOutput:find("[PLAN_KEY_COLLISION]", 1, true) ~= nil
    and matrixOutput:find('M [FIXED_DUP] -> "Fixed First"', 1, true) ~= nil
    and matrixOutput:find('M [FIXED_DUP] -> "Fixed Second"', 1, true) ~= nil,
    "symbolic-key plan collision identifies both entries and destinations")
check(matrixOutput:find("Plan validation blocked: 1 symbolic key collision", 1, true) ~= nil
    and #macroStore == 0,
    "symbolic-key plan collision blocks macro creation before mutation")

matrixOutput = runCreateWith({
    key = "F1",
    name = "BadScope",
    body = "#showtooltip Test",
    scope = "invalid-test-scope",
    icon = "INV_MISC_QUESTIONMARK",
})
check(matrixOutput:find("invalid_scope", 1, true) ~= nil, "macro creation rejects invalid scopes")
check(#macroStore == 0, "invalid-scope macro is not created")

matrixOutput = runCreateWith({
    key = "F1",
    name = "BadIcon",
    body = "#showtooltip Test",
    scope = "general",
    icon = {},
})
check(matrixOutput:find("invalid_icon", 1, true) ~= nil, "macro creation rejects invalid icons")
check(#macroStore == 0, "invalid-icon macro is not created")

matrixOutput = runCreateWith({
    key = "F1",
    name = "OverlongMacroName",
    body = "#showtooltip Test",
    scope = "general",
    icon = "INV_MISC_QUESTIONMARK",
})
check(matrixOutput:find("name_too_long", 1, true) ~= nil, "macro creation rejects names over 16 characters")
check(#macroStore == 0, "overlong-name macro is not created")

matrixOutput = runCreateWith({
    key = "F1",
    name = "LongBody",
    body = string.rep("x", 256),
    scope = "general",
    icon = "INV_MISC_QUESTIONMARK",
})
check(matrixOutput:find("body_too_long", 1, true) ~= nil, "macro creation rejects bodies over 255 characters")
check(#macroStore == 0, "overlong-body macro is not created")

local existingBody = "#showtooltip Existing"
runCreateWith({
    key = "F1",
    name = "SharedMacro",
    body = "#showtooltip Paladin",
    scope = "character",
    icon = "INV_MISC_QUESTIONMARK",
})
local paladinClassMacroBody = macroStore[1] and macroStore[1].body
check(#macroStore == 1 and macroStore[1].name == "PAL_SharedMacro",
    "first class gets a class-owned overflow macro")
check(ForeverAltsMacrosDB.macroOwnerships["general:PAL_SharedMacro"].kind == "overflow"
    and ForeverAltsMacrosDB.macroOwnerships["general:PAL_SharedMacro"].classToken == "PALADIN",
    "overflow metadata records its class owner")
runCreateWith({
    key = "F1",
    name = "SharedMacro",
    body = "#showtooltip Warlock",
    scope = "character",
    icon = "INV_MISC_QUESTIONMARK",
}, macroStore, "WARLOCK")
check(#macroStore == 2 and macroStore[1].name == "PAL_SharedMacro"
    and macroStore[1].body == paladinClassMacroBody
    and macroStore[2].name == namespace.CLASS_PREFIXES.WARLOCK .. "SharedMacro",
    "classes sharing a blueprint macro name keep separate overflow ownership")

runCreateWith({
    key = "F1",
    name = "SharedMacro",
    body = "#showtooltip CurrentClass",
    scope = "character",
    icon = "INV_MISC_QUESTIONMARK",
}, {
    { name = "SharedMacro", icon = "INV_MISC_QUESTIONMARK", body = existingBody },
})
check(#macroStore == 2 and macroStore[1].body == existingBody,
    "conflicting account-wide macro is preserved when a class overflow copy is created")
check(macroStore[2].name == "PAL_SharedMacro", "class overflow macro uses its class-prefixed name")

runCreateWith({
    key = "F1",
    name = "SharedMacro",
    body = existingBody,
    scope = "character",
    icon = "INV_MISC_QUESTIONMARK",
}, {
    { name = "SharedMacro", icon = "INV_MISC_QUESTIONMARK", body = existingBody },
})
check(#macroStore == 1 and macroStore[1].body == existingBody,
    "identical account-wide macro bodies can be safely shared")

MAX_ACCOUNT_MACROS = 1
matrixOutput = runCreateWith({
    key = "F1",
    name = "SharedMacro",
    body = "#showtooltip CurrentClass",
    scope = "character",
    icon = "INV_MISC_QUESTIONMARK",
}, {
    { name = "SharedMacro", icon = "INV_MISC_QUESTIONMARK", body = existingBody },
})
check(matrixOutput:find("tabs are full", 1, true) ~= nil, "full macro pools report skipped overflow")
check(#macroStore == 1 and macroStore[1].body == existingBody,
    "full account pool never overwrites a conflicting macro")
MAX_ACCOUNT_MACROS = originalMaxAccountMacros

runCreateWith({
    key = "F1",
    name = "CustomMacro",
    scope = "general",
    preserveExisting = true,
}, {
    { name = "CustomMacro", icon = "INV_MISC_QUESTIONMARK", body = "#showtooltip Custom" },
})
check(#macroStore == 1 and macroStore[1].body == "#showtooltip Custom",
    "preserveExisting macros are left unchanged")
check(ForeverAltsMacrosDB.macroOwnerships["general:CustomMacro"] == nil,
    "preserveExisting user macros are not claimed by addon ownership metadata")

runCreateWith({
    key = "OWNER_UNIVERSAL",
    name = "UniversalOwned",
    body = "#showtooltip Universal",
    scope = "general",
})
check(ForeverAltsMacrosDB.macroOwnerships["general:UniversalOwned"].kind == "universal",
    "general macros carry universal ownership metadata")

runCreateWith({
    key = "OWNER_CLASS",
    name = "ClassOwned",
    body = "#showtooltip Class",
    scope = "general",
    ownership = "class",
    ownerClass = "PALADIN",
})
check(ForeverAltsMacrosDB.macroOwnerships["general:ClassOwned"].kind == "class"
    and ForeverAltsMacrosDB.macroOwnerships["general:ClassOwned"].classToken == "PALADIN",
    "class-wide macros carry explicit class ownership metadata")

local originalCharacterMacroLimit = MAX_CHARACTER_MACROS
MAX_CHARACTER_MACROS = 8
runCreateWith({
    key = "OWNER_CHARACTER",
    name = "CharacterOwned",
    body = "#showtooltip Character",
    scope = "character",
    ownership = "character",
    ownerCharacter = "TestCharacter-TestRealm",
})
check(ForeverAltsMacrosDB.macroOwnerships[
    "character:TestCharacter-TestRealm:CharacterOwned"].kind == "character",
    "character macros carry per-character ownership metadata")
MAX_CHARACTER_MACROS = originalCharacterMacroLimit

matrixOutput = runCreateWith({
    { key = "VALID_FIRST", name = "ValidFirst", body = "#showtooltip First", scope = "general" },
    { key = "INVALID_SECOND", name = "InvalidSecond", body = "#showtooltip Second", scope = "invalid" },
})
check(matrixOutput:find("Plan validation blocked", 1, true) ~= nil and #macroStore == 0,
    "invalid entry in validated plan prevents earlier macros from being created")
local originalItemsForPlanValidation = namespace.UNIVERSAL_ITEMS
namespace.UNIVERSAL_ITEMS = { { key = "BAD_ITEM", name = "Invalid Item", itemID = 0, slot = 61 } }
matrixOutput = runCreateWith({
    key = "VALID_BEFORE_ITEM",
    name = "Valid Before Item",
    body = "#showtooltip Valid",
    scope = "general",
})
check(matrixOutput:find("[PLAN_ENTRY_INVALID]", 1, true) ~= nil and #macroStore == 0,
    "malformed item entry blocks all macro mutations during validation")
namespace.UNIVERSAL_ITEMS = originalItemsForPlanValidation

local originalRollbackAP = namespace.AUTOPILOT_MACROS
local originalRollbackSpells = namespace.UNIVERSAL_SPELLS
local originalRollbackItems = namespace.UNIVERSAL_ITEMS
local originalRollbackActionInfo = GetActionInfo
local originalRollbackCursorInfo = GetCursorInfo
local originalRollbackClearCursor = ClearCursor
local originalRollbackPickupMacro = PickupMacro
local originalRollbackPickupAction = PickupAction
local originalRollbackPickupItem = PickupItem
local originalRollbackPlaceAction = PlaceAction
local originalRollbackDeleteMacro = DeleteMacro
local rollbackActions, rollbackCursor = {}, nil
local failRollbackPlacement = false
namespace.AUTOPILOT_MACROS = {}
namespace.UNIVERSAL_SPELLS = {}
namespace.UNIVERSAL_ITEMS = {}
GetActionInfo = function(slot)
    local action = rollbackActions[slot]
    if action then
        return action.actionType, action.actionID
    end
end
GetCursorInfo = function()
    return rollbackCursor and rollbackCursor.actionType or nil
end
ClearCursor = function() rollbackCursor = nil end
PickupMacro = function(index)
    rollbackCursor = { actionType = "macro", actionID = index }
end
PickupAction = function(slot)
    rollbackCursor = rollbackActions[slot]
    rollbackActions[slot] = nil
end
PickupItem = function(itemID)
    rollbackCursor = { actionType = "item", actionID = itemID }
end
PlaceAction = function(slot)
    if failRollbackPlacement then
        return
    end
    if rollbackCursor then
        local displaced = rollbackActions[slot]
        rollbackActions[slot] = rollbackCursor
        rollbackCursor = displaced
    end
end
DeleteMacro = function(index)
    table.remove(macroStore, index)
    for slot, action in pairs(rollbackActions) do
        if action.actionType == "macro" then
            if action.actionID == index then
                rollbackActions[slot] = nil
            elseif action.actionID > index then
                action.actionID = action.actionID - 1
            end
        end
    end
end

matrixOutput = runCreateWith({
    { key = "N1", name = "Fallback First", body = "#showtooltip First", scope = "general" },
    { key = "N1", name = "Fallback Second", body = "#showtooltip Second", scope = "general" },
}, nil, nil, "run")
local _, fallbackWarningCount = matrixOutput:gsub("%[WARNING%]%[FALLBACK_SLOT%]", "")
check(fallbackWarningCount == 1,
    "fallback slot warning is emitted once per symbolic key")
rollbackActions = {}
rollbackCursor = nil

failRollbackPlacement = true
matrixOutput = runCreateWith({
    key = "ROLLBACK_FAIL",
    slot = 61,
    name = "RollbackFail",
    body = "#showtooltip RollbackFail",
    scope = "general",
}, nil, nil, "run")
check(matrixOutput:find("Partial failure", 1, true) ~= nil
    and ForeverAltsMacrosDB.rollbackSnapshots["TestCharacter-TestRealm"] ~= nil,
    "partial apply saves a rollback snapshot")
messages = {}
SlashCmdList.FOREVERALTSMACROS("rollback")
check(#macroStore == 0 and ForeverAltsMacrosDB.rollbackSnapshots["TestCharacter-TestRealm"] == nil
    and ForeverAltsMacrosDB.macroOwnerships["general:RollbackFail"] == nil
    and table.concat(messages, "\n"):find("Rollback complete", 1, true) ~= nil,
    "rollback removes an addon-created macro after a partial placement failure")

failRollbackPlacement = false
rollbackActions[61] = { actionType = "item", actionID = 777 }
runCreateWith({
    key = "ROLLBACK_OK",
    slot = 61,
    name = "RollbackOK",
    body = "#showtooltip RollbackOK",
    scope = "general",
}, nil, nil, "run")
check(rollbackActions[61] and rollbackActions[61].actionType == "macro",
    "successful apply replaces the planned action slot")
messages = {}
SlashCmdList.FOREVERALTSMACROS("rollback")
check(#macroStore == 0 and rollbackActions[61] and rollbackActions[61].actionType == "item"
    and rollbackActions[61].actionID == 777
    and ForeverAltsMacrosDB.macroOwnerships["general:RollbackOK"] == nil,
    "rollback restores the previous action and removes the created macro")

rollbackActions[61] = nil
runCreateWith({
    key = "ROLLBACK_MACRO_GUARD",
    slot = 61,
    name = "RollMacroEdit",
    body = "#showtooltip Managed",
    scope = "general",
}, nil, nil, "run")
EditMacro(1, nil, "INV_MISC_QUESTIONMARK", "#showtooltip UserEdit")
messages = {}
SlashCmdList.FOREVERALTSMACROS("rollback")
check(#macroStore == 1 and macroStore[1].body == "#showtooltip UserEdit"
    and rollbackActions[61] and rollbackActions[61].actionType == "macro",
    "rollback leaves a macro and its slot untouched after a manual macro edit")

rollbackActions[61] = nil
runCreateWith({
    key = "ROLLBACK_GUARD",
    slot = 61,
    name = "RollbackGuard",
    body = "#showtooltip RollbackGuard",
    scope = "general",
}, nil, nil, "run")
rollbackActions[61] = { actionType = "item", actionID = 999 }
messages = {}
SlashCmdList.FOREVERALTSMACROS("rollback")
check(rollbackActions[61] and rollbackActions[61].actionID == 999
    and table.concat(messages, "\n"):find("partially complete", 1, true) ~= nil,
    "rollback leaves an action slot untouched after a later manual change")

-- Regression tests for v3.3.5 fixes:
-- 1. Zero DUPLICATE_SPELL warnings in /fam matrix
messages = {}
SlashCmdList.FOREVERALTSMACROS("matrix")
local matrixDupCount = 0
for _, msg in ipairs(messages) do
    if msg:find("[WARNING][DUPLICATE_SPELL", 1, true) then
        matrixDupCount = matrixDupCount + 1
    end
end
check(matrixDupCount == 0, "matrix emits zero DUPLICATE_SPELL warnings after F7/F8 dedupe")

-- 2. /fam scan does not mutate macros (strictly read-only dry run)
macroStore = {}
ForeverAltsMacrosDB.macroOwnerships = {}
namespace.AUTOPILOT_MACROS = {}
namespace.UNIVERSAL_SPELLS = {}
namespace.UNIVERSAL_ITEMS = {}
namespace.GENERAL_MACROS = {
    { key = "SLOT25", slot = 25, name = "Auto", scope = "general", icon = "INV_Chest_Chain_05", body = "/fam" },
    { key = "SLOT39", slot = 39, name = "Random Pet", scope = "general", icon = "Ability_Hunter_BeastCall", body = "/run" },
}
messages = {}
SlashCmdList.FOREVERALTSMACROS("scan")
check(#macroStore == 0, "dry-run scan does not create Auto or Random Pet macros")

-- 3. Slot 27 custom action is preserved when lacking Herbalism/Mining
rollbackActions = { [27] = { actionType = "item", actionID = 555 } }
rollbackCursor = nil
GetActionInfo = function(slot)
    local action = rollbackActions[slot]
    if action then
        return action.actionType, action.actionID
    end
end
GetCursorInfo = function()
    return rollbackCursor and rollbackCursor.actionType or nil
end
ClearCursor = function() rollbackCursor = nil end
PickupMacro = function(index)
    rollbackCursor = { actionType = "macro", actionID = index }
end
PickupAction = function(slot)
    rollbackCursor = rollbackActions[slot]
    rollbackActions[slot] = nil
end
PlaceAction = function(slot)
    if rollbackCursor then
        local displaced = rollbackActions[slot]
        rollbackActions[slot] = rollbackCursor
        rollbackCursor = displaced
    end
end
DeleteMacro = function(index)
    table.remove(macroStore, index)
end
runCreateWith({
    key = "SLOT_GUARD_OK",
    slot = 61,
    name = "SlotGuardOK",
    body = "#showtooltip SlotGuardOK",
    scope = "general",
}, nil, nil, "run")
check(rollbackActions[27] and rollbackActions[27].actionType == "item" and rollbackActions[27].actionID == 555,
    "ApplyFixedUtilityBarRules preserves custom Slot 27 action when tracking spells are missing")

-- 4. /fam reclaim removes a tracked General overflow duplicate without runtime error
local reclaimGeneral = {
    { name = "PAL_Judgement", icon = "INV_MISC_QUESTIONMARK", body = "#showtooltip Judgement\n/cast Judgement" },
}
local reclaimChar = {
    { name = "Judgement", icon = "INV_MISC_QUESTIONMARK", body = "#showtooltip Judgement\n/cast Judgement" },
}
MAX_ACCOUNT_MACROS = 120
MAX_CHARACTER_MACROS = 18
GetNumMacros = function() return #reclaimGeneral, #reclaimChar end
GetMacroInfo = function(index)
    if index <= 120 then
        local m = reclaimGeneral[index]
        if m then return m.name, m.icon, m.body end
    else
        local m = reclaimChar[index - 120]
        if m then return m.name, m.icon, m.body end
    end
end
GetMacroIndexByName = function(name)
    for i, m in ipairs(reclaimGeneral) do
        if m.name == name then return i end
    end
    for i, m in ipairs(reclaimChar) do
        if m.name == name then return 120 + i end
    end
    return 0
end
DeleteMacro = function(index)
    if index <= 120 then
        table.remove(reclaimGeneral, index)
    else
        table.remove(reclaimChar, index - 120)
    end
end
UnitClass = function() return "Paladin", "PALADIN" end
namespace.CLASS_BLUEPRINTS = {
    PALADIN = {
        altName = "TestPally",
        slots = {
            {
                key = "2",
                macro = { name = "Judgement", body = "#showtooltip Judgement\n/cast Judgement", scope = "character", icon = "INV_MISC_QUESTIONMARK" },
            },
        },
    },
}
namespace.GENERAL_MACROS = {}
ForeverAltsMacrosDB.macroOwnerships = {
    ["general:PAL_Judgement"] = { kind = "overflow", classToken = "PALADIN" },
}
messages = {}
SlashCmdList.FOREVERALTSMACROS("reclaim")
local reclaimOutput = table.concat(messages, "\n")
check(#reclaimGeneral == 0 and #reclaimChar == 1 and reclaimChar[1].name == "Judgement"
    and reclaimOutput:find("[REMOVED] PAL_Judgement", 1, true) ~= nil,
    "reclaim removes tracked General overflow duplicate when Character copy exists without quote crash")

-- 5. Coverage for remaining ns.API.* methods and slash subcommands
;(function()
check(namespace.API.IsAvailable("GetNumMacros") == true, "API.IsAvailable returns true for mocked API")
check(namespace.API.IsAvailable("NonExistentWoWAPI") == false, "API.IsAvailable returns false for missing API")

local originalGetActionText = rawget(_G, "GetActionText")
GetActionText = function(slot) return slot == 12 and "TestMacro" or nil end
check(namespace.API.GetActionText(12) == "TestMacro" and namespace.API.GetActionText(13) == nil,
    "API.GetActionText reads action slot text")
GetActionText = originalGetActionText

local barStateRes = namespace.API.GetActionBarState()
check(type(barStateRes) == "table" and barStateRes.success ~= false,
    "API.GetActionBarState returns structured snapshot")

local setSlotOk, setSlotErr = namespace.API.SetSlotOverride("SV", 61)
check(setSlotOk == true and setSlotErr == nil and ForeverAltsMacrosDB.slotOverrides.SV == 61,
    "API.SetSlotOverride accepts valid static slot 61")
local setSlotBad, setSlotBadCode = namespace.API.SetSlotOverride("SV", 80)
check(setSlotBad == false and setSlotBadCode == "INVALID_SLOT",
    "API.SetSlotOverride rejects bonus bar slot 80")

local prevTestCCVar, prevTestGetCVar, prevTestSetCVar = C_CVar, GetCVar, SetCVar
local cvarStore = {}
C_CVar = {
    GetCVar = function(name) return cvarStore[name] end,
    SetCVar = function(name, value) cvarStore[name] = tostring(value) end,
}
local autoPushOff = namespace.API.SetAutoPush(false)
check(autoPushOff == true and ForeverAltsMacrosDB.disableAutoPush == true
    and cvarStore.autoPushSpellToActionBar == "0", "API.SetAutoPush(false) succeeds")
local autoPushOn = namespace.API.SetAutoPush(true)
check(autoPushOn == true and ForeverAltsMacrosDB.disableAutoPush == false
    and cvarStore.autoPushSpellToActionBar == "1", "API.SetAutoPush(true) succeeds")

local autoSwapOn = namespace.API.SetAutoSwap(true)
check(autoSwapOn == true and ForeverAltsMacrosDB.autoApplyOnSpecSwap == true, "API.SetAutoSwap(true) succeeds")
local autoSwapOff = namespace.API.SetAutoSwap(false)
check(autoSwapOff == true and ForeverAltsMacrosDB.autoApplyOnSpecSwap == false, "API.SetAutoSwap(false) succeeds")

local apiScanRes = namespace.API.Scan()
check(type(apiScanRes) == "table" and type(apiScanRes.result) == "table" and apiScanRes.result.mode == "scan",
    "API.Scan returns dry-run result without error")

local reclaimApiRes = namespace.API.ReclaimOverflow()
check(type(reclaimApiRes) == "table" and reclaimApiRes.success ~= nil,
    "API.ReclaimOverflow returns structured result")

local cleanApiRes = namespace.API.CleanUnlearned()
check(type(cleanApiRes) == "table" and cleanApiRes.success ~= nil,
    "API.CleanUnlearned returns structured result")

-- Slash command smoke coverage for previously untested subcommands
local prevSmokeEditMacro, prevSmokeCreateMacro = EditMacro, CreateMacro
EditMacro = function(index, name, icon, body)
    local target = index <= 120 and reclaimGeneral[index] or reclaimChar[index - 120]
    if target then
        target.name = name or target.name
        target.icon = icon
        target.body = body
    end
end
CreateMacro = function(name, icon, body, perCharacter)
    local pool = perCharacter and reclaimChar or reclaimGeneral
    pool[#pool + 1] = { name = name, icon = icon, body = body }
    return perCharacter and (120 + #pool) or #pool
end
local slashSmokeCommands = {
    "protect F8",
    "protected",
    "unprotect F8",
    "map | §",
    "slot SV 61",
    "autopush",
    "autopush off",
    "autopush on",
    "autoswap on",
    "autoswap off",
    "adopt all",
    "roles",
    "inspect",
    "check",
    "dryrun",
    "macros",
    "clean",
    "clear",
    "reset",
}
for _, slashArg in ipairs(slashSmokeCommands) do
    local okSlash, slashErr = pcall(SlashCmdList.FOREVERALTSMACROS, slashArg)
    check(okSlash == true, "slash command '/fam " .. slashArg .. "' runs cleanly: " .. tostring(slashErr))
end
EditMacro, CreateMacro = prevSmokeEditMacro, prevSmokeCreateMacro
C_CVar, GetCVar, SetCVar = prevTestCCVar, prevTestGetCVar, prevTestSetCVar
end)()

namespace.AUTOPILOT_MACROS = originalRollbackAP
namespace.UNIVERSAL_SPELLS = originalRollbackSpells
namespace.UNIVERSAL_ITEMS = originalRollbackItems
GetActionInfo = originalRollbackActionInfo
GetCursorInfo = originalRollbackCursorInfo
ClearCursor = originalRollbackClearCursor
PickupMacro = originalRollbackPickupMacro
PickupAction = originalRollbackPickupAction
PickupItem = originalRollbackPickupItem
PlaceAction = originalRollbackPlaceAction
DeleteMacro = originalRollbackDeleteMacro

namespace.CLASS_BLUEPRINTS = originalBlueprints
namespace.GENERAL_MACROS = originalGeneralMacros
MAX_ACCOUNT_MACROS = originalMaxAccountMacros
MAX_CHARACTER_MACROS = originalMaxCharacterMacros
GetNumMacros = originalGetNumMacros
GetMacroInfo = originalGetMacroInfo
GetMacroIndexByName = originalGetMacroIndexByName
CreateMacro = originalCreateMacro
EditMacro = originalEditMacro
InCombatLockdown = originalInCombatLockdown
UnitClass = originalUnitClass

print(string.format("ForeverAltsMacros tests passed: %d checks", passed))
