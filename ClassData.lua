local _, ns = ...

local QUESTION_MARK = "INV_MISC_QUESTIONMARK"

--------------------------------------------------------------------------------
-- 1. Cross-Class Muscle-Memory Roles (Single Source of Truth)
--------------------------------------------------------------------------------
ns.ROLES = {
    -- Mouse Top (N1-N3): CC, Stops, Interrupts
    CC1         = "N1",
    INTERRUPT   = "N2",
    CC2         = "N3",
    -- Mouse Mid (N4-N6): Dispel & Racials / External
    DISPEL      = "N4",
    RACIAL_DEF  = "N5",
    RACIAL_EXT  = "N6",
    -- Mouse Low (N7-N9): Oh-Shit Bubbles, BoPs, Shields, Defensives
    DEF_PANIC   = "N7",
    DEF_SHIELD  = "N8",
    DEF_UTIL    = "N9",
    -- Core Keyboard Anchors
    FILLER      = "1",
    SECONDARY   = "2",
    TERTIARY    = "3",
    RANGED_UTIL = "4",  -- Wand/Ranged Pull (Mage/Warlock/Priest/Rogue); 4th rotational/util key (offrole) on others
    AOE         = "SQ",
    INSTANT     = "Q",
    OFF_CD      = "E",
    ROT_EXTRA   = "SE",
    GAP_AOE     = "R",
    DOT_SLOW    = "SR",
    CLASS_UTIL  = "SX",
    TAUNT_STLTH = "|",
    PULL_UTIL   = "S|",
    MOBILITY    = "X",
    HEAL_FAST   = "C",
    HEAL_BIG    = "G",
    HEAL_GROUP  = "SG",
    EMERGENCY   = "V",
    RES         = "F4",
}

ns.ROLE_ORDER = {
    "CC1", "INTERRUPT", "CC2",
    "DISPEL", "RACIAL_DEF", "RACIAL_EXT",
    "DEF_PANIC", "DEF_SHIELD", "DEF_UTIL",
    "FILLER", "SECONDARY", "TERTIARY", "RANGED_UTIL",
    "AOE", "INSTANT", "OFF_CD", "ROT_EXTRA",
    "GAP_AOE", "DOT_SLOW", "CLASS_UTIL",
    "TAUNT_STLTH", "PULL_UTIL", "MOBILITY",
    "HEAL_FAST", "HEAL_BIG", "HEAL_GROUP", "EMERGENCY",
    "RES",
}

--------------------------------------------------------------------------------
-- 2. Macro Helper Builders (Eliminates Repetitive Conditionals & Typos)
--------------------------------------------------------------------------------
local function MakeMacro(name, body, opts)
    opts = opts or {}
    return {
        name          = name,
        body          = body,
        icon          = opts.icon or QUESTION_MARK,
        scope         = opts.scope or "character",
        requiresSpell = opts.requiresSpell,
        legacyNames   = opts.legacyNames,
    }
end

local function JoinLines(...)
    local lines = {}
    for i = 1, select("#", ...) do
        local line = select(i, ...)
        if line and line ~= "" then
            lines[#lines + 1] = line
        end
    end
    return table.concat(lines, "\n")
end

local function HelpMO(name, spell, preLine, opts)
    local body = JoinLines(
        "#showtooltip " .. spell,
        preLine,
        "/cast [mod:alt,@player][@mouseover,help,nodead][help,nodead][@player] " .. spell
    )
    return MakeMacro(name, body, opts)
end

local function HarmMO(name, spell, preLine, opts)
    local body = JoinLines(
        "#showtooltip " .. spell,
        preLine,
        "/cast [@mouseover,harm,nodead][] " .. spell
    )
    return MakeMacro(name, body, opts)
end

local function FocusHarmMO(name, spell, preLine, opts)
    local body = JoinLines(
        "#showtooltip " .. spell,
        preLine,
        "/cast [@focus,harm,nodead][@mouseover,harm,nodead][] " .. spell
    )
    return MakeMacro(name, body, opts)
end

local function DualMO(name, spell, preLine, opts)
    local body = JoinLines(
        "#showtooltip " .. spell,
        preLine,
        "/cast [mod:alt,@player][@mouseover,exists,nodead][] " .. spell
    )
    return MakeMacro(name, body, opts)
end

local function RezMO(name, spell, opts)
    local body = JoinLines(
        "#showtooltip " .. spell,
        "/cast [@mouseover,help,dead][help,dead] " .. spell
    )
    return MakeMacro(name, body, opts)
end

local function BlessingMO(name, greaterSpell, regularSpell, opts)
    local body = JoinLines(
        "#showtooltip",
        string.format(
            "/cast [btn:2,@mouseover,help,nodead][btn:2,help,nodead][btn:2,@player] %s; [@mouseover,help,nodead][help,nodead][@player] %s",
            greaterSpell, regularSpell
        )
    )
    return MakeMacro(name, body, opts)
end

local function AttackCast(name, spell, opts)
    local body = JoinLines(
        "#showtooltip " .. spell,
        "/startattack",
        "/cast " .. spell
    )
    return MakeMacro(name, body, opts)
end

local function ToggleAura(name, spell, opts)
    local body = JoinLines(
        "#showtooltip " .. spell,
        "/stopcasting",
        "/cancelaura " .. spell,
        "/cast " .. spell
    )
    return MakeMacro(name, body, opts)
end

local function CursorCast(name, spell, opts)
    local body = JoinLines(
        "#showtooltip " .. spell,
        "/cast [@cursor] " .. spell
    )
    return MakeMacro(name, body, opts)
end

local function WandShoot()
    return MakeMacro("Wand Shoot", "#showtooltip [equipped:Wands] Shoot; 16\n/startattack [noequipped:Wands]\n/cast [equipped:Wands] !Shoot")
end

local function StanceCast(name, stanceIdx, stanceName, spell, startAttack, opts)
    local body = JoinLines(
        "#showtooltip " .. spell,
        startAttack and "/startattack" or nil,
        string.format("/cast [nostance:%d] %s", stanceIdx, stanceName),
        "/cast " .. spell
    )
    return MakeMacro(name, body, opts)
end

local function StanceHarmMO(name, stanceIdx, stanceName, spell, opts)
    local body = JoinLines(
        "#showtooltip " .. spell,
        string.format("/cast [nostance:%d] %s", stanceIdx, stanceName),
        "/cast [@mouseover,harm,nodead][] " .. spell
    )
    return MakeMacro(name, body, opts)
end

-- Allowed raw blueprint key tokens (prevents silent typos like "INTERUPT" in Slot()).
local VALID_RAW_KEYS = {
    ["1"] = true, ["2"] = true, ["3"] = true, ["4"] = true,
    ["Q"] = true, ["E"] = true, ["R"] = true, ["X"] = true,
    ["C"] = true, ["G"] = true, ["V"] = true, ["|"] = true,
    ["+"] = true, ["\\"] = true,
    ["S1"] = true, ["S2"] = true, ["S3"] = true, ["S|"] = true,
    ["SQ"] = true, ["SE"] = true, ["SR"] = true, ["SG"] = true,
    ["SV"] = true, ["SX"] = true,
    ["F1"] = true, ["F2"] = true, ["F3"] = true, ["F4"] = true,
    ["F5"] = true, ["F6"] = true, ["F7"] = true, ["F8"] = true,
    ["F9"] = true, ["F10"] = true, ["F11"] = true, ["F12"] = true,
    ["N0"] = true, ["N1"] = true, ["N2"] = true, ["N3"] = true,
    ["N4"] = true, ["N5"] = true, ["N6"] = true, ["N7"] = true,
    ["N8"] = true, ["N9"] = true, ["N-"] = true, ["N+"] = true,
}

-- Unified slot record builder.
-- Asserts that roleOrKey is either a known role in ns.ROLES or a valid raw key token.
local function Slot(roleOrKey, spec)
    spec = spec or {}
    local isRole = ns.ROLES[roleOrKey] ~= nil
    assert(isRole or VALID_RAW_KEYS[roleOrKey],
        "ForeverAltsMacros: unknown role or key token in Slot(): " .. tostring(roleOrKey))
    local role = isRole and roleOrKey or spec.role
    local key = isRole and ns.ROLES[roleOrKey] or roleOrKey
    return {
        role        = role,
        key         = key,
        macro       = spec.macro,
        spells      = spec.spells,
        onlyIfEmpty = spec.onlyIfEmpty,
        offrole     = spec.offrole == true,
        clear       = spec.clear == true,
    }
end

--------------------------------------------------------------------------------
-- 3. Universal Layers (General Macros, Autopilot, Universal Spells & Items)
--------------------------------------------------------------------------------
ns.GENERAL_MACROS = {
    {
        key   = "+",
        name  = "Trinket 1",
        scope = "general",
        icon  = QUESTION_MARK,
        body  = "#showtooltip 13\n/use 13",
    },
    {
        key   = "\\",
        name  = "Trinket 2",
        scope = "general",
        icon  = QUESTION_MARK,
        body  = "#showtooltip 14\n/use 14",
    },
    {
        key   = "N0",
        name  = "Focus MO",
        scope = "general",
        icon  = "Ability_Hunter_MasterMarksman",
        body  = "/clearfocus [mod:alt]\n/focus [nomod:alt,@mouseover,exists,nodead][nomod:alt]",
    },
    {
        key   = "SLOT36",
        slot  = 36,
        name  = "Mount",
        scope = "general",
        icon  = "Ability_Mount_RidingHorse",
        body  = "/run if IsMounted()then Dismount()else C_MountJournal.SummonByID(0)end",
    },
    {
        key              = "SLOT48",
        slot             = 48,
        name             = "Sit",
        scope            = "general",
        preserveExisting = true,
    },
    {
        key   = "SLOT25",
        slot  = 25,
        name  = "Auto",
        scope = "general",
        icon  = "INV_Chest_Chain_05",
        body  = "/fam",
    },
    {
        key   = "SLOT39",
        slot  = 39,
        name  = "Random Pet",
        scope = "general",
        icon  = "Ability_Hunter_BeastCall",
        body  = '/run if C_PetJournal and C_PetJournal.SummonRandomPet then C_PetJournal.SummonRandomPet(false) else local n=GetNumCompanions and GetNumCompanions("CRITTER") or 0 if n>0 then CallCompanion("CRITTER",random(1,n)) end end',
    },
}

-- Dalorrian's Consumable Autopilot macros (protected from edits; stub-created & placed even with empty bags).
ns.AUTOPILOT_MACROS = {
    { name = "HP+",    key = "F1",  aliases = { "HealthAuto" } },
    { name = "MP+",    key = "F2",  aliases = { "ManaAuto" },    manaOnly = true },
    { name = "Wpn+",   key = "F3",  aliases = { "WeaponAuto" } },
    { name = "Food+",  key = "F10", aliases = { "FoodAuto" } },
    { name = "Drink+", key = "F11", aliases = { "DrinkAuto" },   manaOnly = true },
    { name = "Buff+",  key = "N-",  aliases = { "BuffAuto" } },
    { name = "Band+",  key = "N+",  aliases = { "BandageAuto" } },
}

-- Layer 3 universal spellbook entries.
ns.UNIVERSAL_SPELLS = {
    { key = "F9", spells = { "Basic Campfire" } },
}

-- Layer 4 universal bag items (pinned directly to Ellesmere Bar 4 Slot 37, freeing F12).
ns.UNIVERSAL_ITEMS = {
    { key = "SLOT37", slot = 37, itemID = 6948, name = "Hearthstone" },
}

--------------------------------------------------------------------------------
-- 4. Unified 9-Class Role Blueprints (Macros + Spellbook Fallbacks in One Place)
--------------------------------------------------------------------------------
ns.CLASS_BLUEPRINTS = {
    PALADIN = {
        altName = "Nashew Ferrum",
        slots = {
            -- Mouse N1-N3: CC / Interrupt / Stop
            Slot("CC1",        { macro = HarmMO("Repentance MO", "Repentance", "/stopcasting\n/stopattack") }),
            Slot("INTERRUPT",  { macro = HarmMO("HoJ MO", "Hammer of Justice", "/stopcasting") }),
            Slot("CC2",        { spells = { "Turn Undead" } }),
            -- Mouse N4-N6: Dispel / Racials / External
            Slot("DISPEL",     { macro = HelpMO("Cleanse MO", "Cleanse", "/stopcasting") }),
            Slot("RACIAL_DEF", { spells = { "Stoneform", "Will to Survive" } }),
            Slot("RACIAL_EXT", { macro = MakeMacro("Sacrifice MO", "#showtooltip Blessing of Sacrifice\n/cast [@mouseover,help,nodead][help,nodead] Blessing of Sacrifice") }),
            -- Mouse N7-N9: Oh-Shit Bubbles / BoP / Freedom
            Slot("DEF_PANIC",  { macro = ToggleAura("Divine Shield", "Divine Shield"), spells = { "Divine Protection" } }),
            Slot("DEF_SHIELD", { macro = HelpMO("BoP MO", "Blessing of Protection", "/stopcasting") }),
            Slot("DEF_UTIL",   { macro = HelpMO("Freedom MO", "Blessing of Freedom") }),

            -- Keyboard (Ret Ergonomics Preserved)
            Slot("FILLER",      { spells = { "Consecration" } }),
            Slot("SECONDARY",   { macro = AttackCast("Judgement", "Judgement") }),
            Slot("TERTIARY",    { macro = MakeMacro("Holy Strike", "#showtooltip Holy Strike\n/startattack\n/cast Judgement\n/cast Holy Strike") }),
            Slot("RANGED_UTIL", { spells = { "Seal of the Crusader" }, offrole = true }),
            Slot("AOE",         { spells = { "Holy Wrath" } }),
            Slot("INSTANT",     { macro = AttackCast("Seal Command", "Seal of Command"), offrole = true }),
            Slot("OFF_CD",      { macro = AttackCast("Seal Right", "Seal of Righteousness"), offrole = true }),
            Slot("ROT_EXTRA",   { spells = { "Seal of Wisdom" } }),
            Slot("GAP_AOE",     { macro = HarmMO("HoW MO", "Hammer of Wrath") }),
            Slot("DOT_SLOW",    { macro = MakeMacro("Consecrate R1", "#showtooltip Consecration(Rank 1)\n/cast Consecration(Rank 1)") }),
            Slot("CLASS_UTIL",  { spells = { "Righteous Fury" } }),
            Slot("TAUNT_STLTH", { macro = HarmMO("Judgement MO", "Judgement") }),
            Slot("PULL_UTIL",   { spells = { "Exorcism" } }),
            -- X is free (Alt+N9 on Freedom MO self-casts)
            Slot("HEAL_FAST",   { macro = HelpMO("Flash Light MO", "Flash of Light") }),
            Slot("HEAL_BIG",    { macro = HelpMO("Holy Light MO", "Holy Light") }),
            Slot("HEAL_GROUP",  { spells = { "Vindication" }, offrole = true }),
            Slot("EMERGENCY",   { macro = HelpMO("Lay on Hands", "Lay on Hands", "/stopcasting") }),
            Slot("RES",         { macro = RezMO("Redemption", "Redemption", { legacyNames = { "Redemption MO" } }) }),

            -- Extra Bar Slots
            Slot("SV", { spells = { "Divine Intervention" }, offrole = true }),
            Slot("S1", { spells = { "Seal of Light" } }),
            Slot("S2", { spells = { "Seal of Fury" } }),
            Slot("S3", { spells = { "Seal of Justice" } }),
            Slot("F5", { macro = BlessingMO("Kings",  "Greater Blessing of Kings",  "Blessing of Kings") }),
            Slot("F6", { macro = BlessingMO("Might",  "Greater Blessing of Might",  "Blessing of Might") }),
            Slot("F7", { macro = BlessingMO("Wisdom", "Greater Blessing of Wisdom", "Blessing of Wisdom") }),
            Slot("F8", { spells = { "Find Herbs", "Find Minerals" } }),
        },
        specs = {
            HOLY = {
                detectSpells = { "Holy Shock", "Divine Favor", "Oath of Light" },
                slots = {
                    Slot("FILLER",   { macro = DualMO("Holy Shock MO", "Holy Shock"), spells = { "Consecration" } }),
                    Slot("TERTIARY", { spells = { "Divine Favor" } }),
                    Slot("AOE",        { spells = { "Oath of Light", "Holy Wrath" }, offrole = true }),
                    Slot("HEAL_GROUP", { spells = { "Light's Vigil" }, offrole = true }),
                },
            },
            PROTECTION = {
                detectSpells = { "Holy Shield", "Templar's Bulwark", "Swift Judgement" },
                slots = {
                    Slot("RANGED_UTIL", { spells = { "Holy Shield" }, offrole = true }),
                    Slot("INSTANT",     { macro = AttackCast("Seal of Fury", "Seal of Fury"), offrole = true }),
                    Slot("OFF_CD",      { spells = { "Templar's Bulwark" }, offrole = true }),
                    Slot("HEAL_GROUP",  { spells = { "Swift Judgement", "Vindication" }, offrole = true }),
                    Slot("S2",          { spells = { "Seal of the Crusader" } }),
                },
            },
        },
    },

    ROGUE = {
        altName = "Nasguile Scintilla",
        slots = {
            -- Mouse N1-N3: CC / Interrupt / Stop
            Slot("CC1",        { macro = HarmMO("Blind MO", "Blind", "/stopattack") }),
            Slot("INTERRUPT",  { macro = HarmMO("Kick MO", "Kick") }),
            Slot("CC2",        { macro = HarmMO("Kidney Shot MO", "Kidney Shot") }),
            -- Mouse N4-N6: Gouge / Racials
            Slot("DISPEL",     { macro = HarmMO("Gouge MO", "Gouge", "/stopattack") }),
            Slot("RACIAL_DEF", { spells = { "Shadowmeld" } }),
            Slot("RACIAL_EXT", { spells = { "Elune's Light" } }),
            -- Mouse N7-N9: Oh-Shit Defensives
            Slot("DEF_PANIC",  { spells = { "Evasion" } }),
            Slot("DEF_UTIL",   { spells = { "Preparation" } }),

            -- Keyboard (Static-Bar Ready)
            Slot("FILLER",      { macro = MakeMacro("Ambush SS", "#showtooltip\n/startattack [nostealth]\n/cast [stealth] Ambush; Sinister Strike") }),
            Slot("SECONDARY",   { macro = MakeMacro("Garrote Evis", "#showtooltip\n/startattack [nostealth]\n/cast [stealth] Garrote; Eviscerate") }),
            Slot("TERTIARY",    { macro = MakeMacro("CS Backstab", "#showtooltip\n/cast [stealth] Cheap Shot; Backstab") }),
            Slot("RANGED_UTIL", { spells = { "Throw", "Shoot" } }),
            -- SQ is free (Slice and Dice promoted to G)
            Slot("INSTANT",     { spells = { "Mutilate", "Hemorrhage", "Ghostly Strike", "Shank" } }),
            Slot("OFF_CD",      { spells = { "Adrenaline Rush" } }),
            Slot("ROT_EXTRA",   { spells = { "Blade Flurry" } }),
            Slot("DOT_SLOW",    { spells = { "Rupture" } }),
            Slot("CLASS_UTIL",  { spells = { "Distract" } }),
            Slot("TAUNT_STLTH", { macro = MakeMacro("Stealth", "#showtooltip Stealth\n/stopattack [nostealth]\n/cast Stealth") }),
            Slot("PULL_UTIL",   { macro = MakeMacro("Sap Spam", "#showtooltip Sap\n/cleartarget\n/targetenemy\n/cast Sap") }),
            Slot("MOBILITY",    { spells = { "Sprint" } }),
            Slot("HEAL_BIG",    { spells = { "Slice and Dice" }, offrole = true }),
            Slot("HEAL_GROUP",  { spells = { "Cold Blood" }, offrole = true }),
            Slot("EMERGENCY",   { macro = MakeMacro("Vanish", "#showtooltip Vanish\n/stopattack\n/cast Vanish") }),

            -- Extra Bar Slots
            Slot("SV", { spells = { "Feint" }, offrole = true }),
            Slot("S1", { spells = { "Riposte" } }),
            Slot("S2", { spells = { "Expose Armor" } }),
            Slot("S3", { macro = MakeMacro("PickPocket CS", "#showtooltip Cheap Shot\n/cast Pick Pocket\n/cast Cheap Shot") }),
            Slot("F2", { macro = MakeMacro("Thistle Tea", "#showtooltip Thistle Tea\n/use Thistle Tea") }),
            Slot("F4", { spells = { "Poisons" } }),
            Slot("F5", { spells = { "Pick Lock" } }),
            Slot("F6", { spells = { "Disarm Trap" } }),
            Slot("F7", { spells = { "Find Minerals" } }),
            Slot("F8", { spells = { "Find Herbs" } }),
        },
        specs = {
            ASSASSINATION = {
                detectSpells = { "Mutilate", "Cold Blood" },
                slots = {
                    Slot("FILLER",     { macro = MakeMacro("Ambush Mut", "#showtooltip\n/startattack [nostealth]\n/cast [stealth] Ambush; Mutilate") }),
                    Slot("INSTANT",    { spells = { "Shank" } }),
                    Slot("OFF_CD",     { spells = { "Cold Blood" } }),
                },
            },
            SUBTLETY = {
                detectSpells = { "Hemorrhage", "Death Mark", "Premeditation" },
                slots = {
                    Slot("FILLER",    { macro = MakeMacro("Ambush Hemo", "#showtooltip\n/startattack [nostealth]\n/cast [stealth] Ambush; Hemorrhage") }),
                    Slot("INSTANT",   { spells = { "Ghostly Strike", "Shank" } }),
                    Slot("OFF_CD",    { spells = { "Death Mark", "Premeditation" } }),
                    Slot("HEAL_FAST", { spells = { "Shank" }, offrole = true }),
                },
            },
        },
    },

    MAGE = {
        altName = "Nascana Stamen",
        slots = {
            -- Mouse N1-N3: CC / Interrupt / Root
            Slot("CC1",        { macro = FocusHarmMO("Polymorph MO", "Polymorph", "/stopcasting") }),
            Slot("INTERRUPT",  { macro = HarmMO("Counterspell MO", "Counterspell", "/stopcasting") }),
            Slot("CC2",        { spells = { "Frost Nova" } }),
            -- Mouse N4-N6: Dispel / Racials
            Slot("DISPEL",     { macro = HelpMO("Remove Curse MO", "Remove Lesser Curse", "/stopcasting") }),
            Slot("RACIAL_DEF", { spells = { "Escape Artist" } }),
            Slot("RACIAL_EXT", { spells = { "Eureka!" } }),
            -- Mouse N7-N9: Oh-Shit Immunity / Shields
            Slot("DEF_PANIC",  { macro = ToggleAura("Ice Block", "Ice Block") }),
            Slot("DEF_SHIELD", { spells = { "Ice Barrier" } }),
            Slot("DEF_UTIL",   { spells = { "Fire Ward", "Frost Ward" } }),

            -- Keyboard (Wand standardized on 4)
            Slot("FILLER",      { spells = { "Frostbolt", "Arcane Blast" } }),
            Slot("SECONDARY",   { spells = { "Ice Lance", "Arcane Missiles" } }),
            Slot("TERTIARY",    { spells = { "Cone of Cold" } }),
            Slot("RANGED_UTIL", { macro = WandShoot() }),
            Slot("AOE",         { spells = { "Arcane Explosion" } }),
            Slot("INSTANT",     { macro = HarmMO("Fire Blast MO", "Fire Blast") }),
            Slot("OFF_CD",      { spells = { "Arcane Power", "Combustion", "Fireball" } }),
            Slot("ROT_EXTRA",   { spells = { "Presence of Mind", "Frostfire Bolt", "Scorch" } }),
            Slot("GAP_AOE",     { macro = CursorCast("Blizzard Cursor", "Blizzard") }),
            Slot("DOT_SLOW",    { macro = HarmMO("Frostbolt R1", "Frostbolt(Rank 1)") }),
            Slot("CLASS_UTIL",  { spells = { "Slow Fall" } }),
            -- | is free
            Slot("PULL_UTIL",   { spells = { "Dampen Magic", "Amplify Magic" } }),
            Slot("MOBILITY",    { macro = MakeMacro("Blink", "#showtooltip Blink\n/stopcasting\n/cast Blink") }),
            Slot("HEAL_FAST",   { spells = { "Mana Shield" }, offrole = true }),
            Slot("HEAL_BIG",    { spells = { "Evocation" }, offrole = true }),
            Slot("HEAL_GROUP",  { spells = { "Conjure Mana Ruby", "Conjure Mana Citrine", "Conjure Mana Jade", "Conjure Mana Agate" }, offrole = true }),
            Slot("EMERGENCY",   { spells = { "Cold Snap" } }),

            -- Extra Bar Slots
            Slot("SV", { spells = { "Conjure Food" }, offrole = true }),
            Slot("S1", { spells = { "Ice Armor", "Frost Armor", "Mage Armor" } }),
            Slot("S2", { spells = { "Arcane Intellect" } }),
            Slot("S3", { spells = { "Conjure Water" } }),
            Slot("F4", { spells = { "Teleport: Ironforge", "Teleport: Stormwind", "Teleport: Dalaran" } }),
            Slot("F5", { spells = { "Arcane Brilliance" } }),
            Slot("F6", { spells = { "Tailoring" } }),
            Slot("F7", { spells = { "Find Herbs" } }),
            Slot("F8", { spells = { "Find Minerals" } }),
        },
        specs = {
            ARCANE = {
                detectSpells = { "Arcane Power", "Arcane Wrath", "Presence of Mind" },
                slots = {
                    Slot("FILLER",    { spells = { "Arcane Blast", "Frostbolt" } }),
                    Slot("SECONDARY", { spells = { "Arcane Missiles", "Ice Lance" } }),
                    Slot("TERTIARY",  { spells = { "Arcane Wrath", "Cone of Cold" } }),
                    Slot("OFF_CD",    { spells = { "Arcane Power" } }),
                    Slot("S1",        { spells = { "Mage Armor", "Ice Armor", "Frost Armor" } }),
                },
            },
            FIRE = {
                detectSpells = { "Pyroblast", "Combustion", "Blast Wave" },
                slots = {
                    Slot("FILLER",    { spells = { "Fireball" } }),
                    Slot("SECONDARY", { spells = { "Pyroblast", "Scorch" } }),
                    Slot("TERTIARY",  { spells = { "Blast Wave", "Cone of Cold" } }),
                    Slot("OFF_CD",    { spells = { "Combustion" } }),
                    Slot("ROT_EXTRA", { spells = { "Frostbolt", "Frostfire Bolt" } }),
                    Slot("GAP_AOE",   { macro = CursorCast("Flamestrike", "Flamestrike") }),
                },
            },
        },
    },

    WARLOCK = {
        altName = "Nasroht Mortis",
        slots = {
            -- Mouse N1-N3: CC / Interrupt / CC2
            Slot("CC1",        { macro = HarmMO("Fear MO", "Fear") }),
            Slot("INTERRUPT",  { macro = HarmMO("Spell Lock MO", "Spell Lock", nil, { requiresSpell = "Summon Felhunter" }) }),
            Slot("CC2",        { macro = HarmMO("Banish MO", "Banish") }),
            -- Mouse N4-N6: Dispel / Racials
            Slot("DISPEL",     { macro = DualMO("Devour Magic MO", "Devour Magic", nil, { requiresSpell = "Summon Felhunter" }) }),
            Slot("RACIAL_DEF", { spells = { "Escape Artist" } }),
            Slot("RACIAL_EXT", { spells = { "Eureka!" } }),
            -- Mouse N7-N9: Oh-Shit Shield / Ward / Panic Coil
            Slot("DEF_PANIC",  { macro = MakeMacro("VW Sacrifice", "#showtooltip Sacrifice\n/stopcasting\n/cast Sacrifice", { requiresSpell = "Summon Voidwalker" }) }),
            Slot("DEF_SHIELD", { spells = { "Shadow Ward" } }),
            Slot("DEF_UTIL",   { macro = HarmMO("Death Coil MO", "Death Coil", "/stopcasting") }),

            -- Keyboard (Wand on 4)
            Slot("FILLER",      { spells = { "Shadow Bolt", "Incinerate", "Wrack" } }),
            Slot("SECONDARY",   { macro = MakeMacro("Corruption Pet", "#showtooltip Corruption\n/petattack [@mouseover,harm,nodead][]\n/cast [@mouseover,harm,nodead][] Corruption") }),
            Slot("TERTIARY",    { spells = { "Immolate" } }),
            Slot("RANGED_UTIL", { macro = WandShoot() }),
            Slot("AOE",         { spells = { "Hellfire" } }),
            Slot("INSTANT",     { macro = HarmMO("Shadowburn MO", "Shadowburn", "/stopcasting") }),
            Slot("OFF_CD",      { spells = { "Bane of Havoc", "Amplify Curse" } }),
            Slot("ROT_EXTRA",   { spells = { "Bane of Agony" } }),
            Slot("GAP_AOE",     { macro = CursorCast("Rain of Fire", "Rain of Fire") }),
            Slot("DOT_SLOW",    { spells = { "Curse of the Elements", "Bane of Doom", "Curse of Recklessness" } }),
            Slot("CLASS_UTIL",  { spells = { "Unending Breath" } }),
            Slot("TAUNT_STLTH", { macro = MakeMacro("Torment MO", "#showtooltip Torment\n/petattack [@mouseover,harm,nodead][]\n/cast [@mouseover,harm,nodead][] Torment", { requiresSpell = "Summon Voidwalker" }) }),
            Slot("PULL_UTIL",   { macro = MakeMacro("Pet Recall", "/petpassive\n/petfollow", { icon = "Ability_Hunter_BeastCall" }) }),
            Slot("MOBILITY",    { spells = { "Curse of Exhaustion" } }),
            Slot("HEAL_FAST",   { spells = { "Life Tap" }, offrole = true }),
            Slot("HEAL_BIG",    { spells = { "Drain Life" }, offrole = true }),
            Slot("HEAL_GROUP",  { spells = { "Siphon Life", "Howl of Terror" }, offrole = true }),
            Slot("EMERGENCY",   { spells = { "Health Funnel" }, offrole = true }),

            -- Extra Bar Slots
            Slot("S1", { spells = { "Demon Armor", "Demon Skin" } }),
            Slot("S2", { spells = { "Create Soulstone" } }),
            Slot("S3", { macro = HarmMO("Drain Soul MO", "Drain Soul", "/stopcasting") }),
            Slot("F4", { spells = { "Ritual of Summoning" } }),
            Slot("F5", { spells = { "Create Healthstone" } }),
            Slot("F6", { spells = { "Summon Voidwalker", "Summon Imp" } }),
            Slot("F7", { spells = { "Find Herbs", "Find Minerals" } }),
            Slot("F8", { spells = { "Eye of Kilrogg" } }),
        },
        specs = {
            DEMONOLOGY = {
                detectSpells = { "Soul Link", "Fel Domination", "Demonic Sacrifice" },
                slots = {
                    Slot("OFF_CD",     { spells = { "Fel Domination", "Demonic Sacrifice" } }),
                    Slot("DEF_SHIELD", { spells = { "Soul Link", "Shadow Ward" } }),
                },
            },
            DESTRUCTION = {
                detectSpells = { "Conflagrate", "Incinerate", "Bane of Havoc" },
                slots = {
                    Slot("FILLER",    { spells = { "Incinerate", "Shadow Bolt" } }),
                    Slot("ROT_EXTRA", { spells = { "Conflagrate", "Bane of Agony" } }),
                },
            },
        },
    },

    DRUID = {
        altName = "Nasumbra Corium",
        slots = {
            -- Mouse N1-N3: CC / Interrupt-Stun / CC2
            Slot("CC1",        { macro = HarmMO("Roots MO", "Entangling Roots") }),
            Slot("INTERRUPT",  { macro = MakeMacro("Bash Pounce", "#showtooltip\n/cast [form:1] Bash; [form:3,stealth] Pounce") }),
            Slot("CC2",        { spells = { "Hibernate", "Nature's Grasp", "Soothe Animal" } }),
            -- Mouse N4-N6: Dispel / Racials
            Slot("DISPEL",     { macro = MakeMacro("Poison Curse MO", "#showtooltip\n/cast [mod:ctrl,mod:alt,@player][mod:ctrl,@mouseover,help,nodead][mod:ctrl,help,nodead][mod:ctrl,@player] Remove Curse; [mod:alt,@player][@mouseover,help,nodead][help,nodead][@player] Abolish Poison") }),
            Slot("RACIAL_DEF", { spells = { "Shadowmeld", "Skysight" } }),
            Slot("RACIAL_EXT", { spells = { "Elune's Light", "Read Leyline" } }),
            -- Mouse N7-N9: Oh-Shit Defensives
            Slot("DEF_PANIC",  { spells = { "Barkskin" } }),
            Slot("DEF_SHIELD", { spells = { "Frenzied Regeneration" } }),
            Slot("DEF_UTIL",   { macro = HelpMO("Innervate MO", "Innervate") }),

            -- Keyboard (Static-Bar Ready)
            Slot("FILLER",      { macro = MakeMacro("Druid Filler", "#showtooltip\n/startattack [form:1/3]\n/cast [form:1] Maul; [form:3] Claw; Wrath") }),
            Slot("SECONDARY",   { macro = MakeMacro("Lac Shred Star", "#showtooltip\n/startattack [form:1/3]\n/cast [form:1] Lacerate; [form:3] Shred; Starfire") }),
            Slot("TERTIARY",    { macro = MakeMacro("Swipe Rake MF", "#showtooltip\n/startattack [form:1/3]\n/cast [form:1] Swipe; [form:3,mod:ctrl] Ferocious Bite; [form:3] Rake; Moonfire") }),
            Slot("RANGED_UTIL", { macro = MakeMacro("Primal Rip", "#showtooltip\n/startattack [form:1/3]\n/cast [form:1] Primal Bite; [form:3] Rip"), offrole = true }),
            Slot("AOE",         { spells = { "Hurricane", "Swipe" } }),
            Slot("INSTANT",     { macro = HarmMO("Faerie Fire MO", "Faerie Fire") }),
            Slot("OFF_CD",      { spells = { "Shifting Power", "Enrage" } }),
            Slot("ROT_EXTRA",   { spells = { "Demoralizing Roar" } }),
            Slot("GAP_AOE",     { spells = { "Feral Charge", "Starfire" } }),
            Slot("DOT_SLOW",    { macro = HarmMO("Moonfire MO", "Moonfire") }),
            Slot("CLASS_UTIL",  { spells = { "Omen of Clarity" } }),
            Slot("TAUNT_STLTH", { macro = MakeMacro("Growl Prowl", "#showtooltip\n/cast [form:1,@mouseover,harm,nodead][form:1] Growl; [noform:3] Cat Form; Prowl") }),
            Slot("PULL_UTIL",   { spells = { "Challenging Roar" } }),
            Slot("MOBILITY",    { macro = MakeMacro("Dash Travel", "#showtooltip\n/cast [form:3] Dash; [swimming] Aquatic Form; Travel Form") }),
            Slot("HEAL_FAST",   { macro = HelpMO("Regrowth MO", "Regrowth") }),
            Slot("HEAL_BIG",    { macro = HelpMO("Rejuvenation MO", "Rejuvenation") }),
            Slot("HEAL_GROUP",  { macro = HelpMO("Wild Growth MO", "Wild Growth") }),
            Slot("EMERGENCY",   { macro = MakeMacro("NS Heal Touch", "#showtooltip Nature's Swiftness\n/stopcasting\n/cast Nature's Swiftness\n/cast [mod:alt,@player][@mouseover,help,nodead][help,nodead][@player] Healing Touch") }),
            Slot("RES",         { macro = MakeMacro("Revive Rebirth", "#showtooltip\n/cast [combat,@mouseover,help,dead][combat,help,dead] Rebirth; [@mouseover,help,dead][help,dead] Revive", { legacyNames = { "Rebirth MO" } }) }),

            -- Extra Bar Slots
            Slot("S1", { spells = { "Dire Bear Form", "Bear Form" } }),
            Slot("S2", { spells = { "Cat Form" } }),
            Slot("S3", { spells = { "Mark of the Wild" } }),
            Slot("F5", { spells = { "Thorns" } }),
            Slot("F6", { spells = { "Gift of the Wild" } }),
            Slot("F7", { spells = { "Find Minerals" } }),
            Slot("F8", { spells = { "Find Herbs" } }),
        },
        specs = {
            RESTORATION = {
                detectSpells = { "Swiftmend", "Wild Growth" },
                slots = {
                    Slot("FILLER",    { macro = HelpMO("Heal Touch MO", "Healing Touch") }),
                    Slot("SECONDARY", { macro = HelpMO("Swiftmend MO", "Swiftmend") }),
                    Slot("TERTIARY",  { macro = HelpMO("Wild Growth MO", "Wild Growth") }),
                    Slot("OFF_CD",    { spells = { "Tranquility" } }),
                },
            },
            BALANCE = {
                detectSpells = { "Moonkin Form", "Insect Swarm" },
                slots = {
                    Slot("FILLER",      { spells = { "Wrath" } }),
                    Slot("SECONDARY",   { spells = { "Starfire" } }),
                    Slot("TERTIARY",    { macro = HarmMO("Insect Swarm MO", "Insect Swarm") }),
                    Slot("RANGED_UTIL", { spells = { "Nature's Grasp" }, offrole = true }),
                    Slot("GAP_AOE",     { spells = { "Hurricane" } }),
                    Slot("S1",          { spells = { "Moonkin Form", "Dire Bear Form", "Bear Form" } }),
                },
            },
        },
    },

    WARRIOR = {
        altName = "Naswarden Silex",
        slots = {
            -- Mouse N1-N3: CC / Interrupt / Stop
            Slot("CC1",        { spells = { "Intimidating Shout" } }),
            Slot("INTERRUPT",  { macro = MakeMacro("Interrupt MO", "#showtooltip [equipped:Shields] Shield Bash; Pummel\n/cast [noequipped:Shields,nostance:3] Berserker Stance\n/cast [equipped:Shields,@mouseover,harm,nodead][equipped:Shields] Shield Bash; [@mouseover,harm,nodead][] Pummel") }),
            Slot("CC2",        { macro = StanceHarmMO("Disarm MO", 2, "Defensive Stance", "Disarm") }),
            -- Mouse N4-N6: Fear-Break / Racials
            Slot("DISPEL",     { macro = StanceCast("Berserker Rage", 3, "Berserker Stance", "Berserker Rage") }),
            Slot("RACIAL_DEF", { spells = { "Stoneform" } }),
            Slot("RACIAL_EXT", { spells = { "Death Wish", "Concussion Blow" } }),
            -- Mouse N7-N9: Oh-Shit Wall / Last Stand / Retaliation
            Slot("DEF_PANIC",  { macro = StanceCast("Shield Wall", 2, "Defensive Stance", "Shield Wall") }),
            Slot("DEF_SHIELD", { spells = { "Last Stand" } }),
            Slot("DEF_UTIL",   { spells = { "Retaliation" } }),

            -- Keyboard (Bloodrage promoted from F5 to SX; Battle Shout lives on SG)
            Slot("FILLER",      { macro = AttackCast("Sunder Armor", "Sunder Armor") }),
            Slot("SECONDARY",   { macro = AttackCast("Heroic Strike", "Heroic Strike") }),
            Slot("TERTIARY",    { spells = { "Shield Slam", "Revenge", "Overpower", "Slam" } }),
            Slot("RANGED_UTIL", { spells = { "Thunder Clap" }, offrole = true }),
            Slot("AOE",         { spells = { "Whirlwind", "Cleave" } }),
            Slot("INSTANT",     { macro = AttackCast("Execute", "Execute") }),
            Slot("OFF_CD",      { spells = { "Shield Block", "Sweeping Strikes" } }),
            Slot("ROT_EXTRA",   { spells = { "Demoralizing Shout" } }),
            Slot("GAP_AOE",     { macro = StanceCast("Charge", 1, "Battle Stance", "Charge", true) }),
            Slot("DOT_SLOW",    { macro = StanceCast("Intercept", 3, "Berserker Stance", "Intercept", true) }),
            Slot("CLASS_UTIL",  { spells = { "Bloodrage" } }),
            Slot("TAUNT_STLTH", { macro = StanceHarmMO("Taunt MO", 2, "Defensive Stance", "Taunt") }),
            Slot("PULL_UTIL",   { macro = StanceHarmMO("Mocking Blow MO", 1, "Battle Stance", "Mocking Blow") }),
            Slot("MOBILITY",    { spells = { "Piercing Howl" } }),
            Slot("HEAL_FAST",   { spells = { "Hamstring" }, offrole = true }),
            Slot("HEAL_BIG",    { spells = { "Victory Rush" }, offrole = true }),
            Slot("HEAL_GROUP",  { spells = { "Battle Shout" }, offrole = true }),
            Slot("EMERGENCY",   { spells = { "Challenging Shout" } }),

            -- Extra Bar Slots
            Slot("S1", { spells = { "Battle Stance" } }),
            Slot("S2", { spells = { "Defensive Stance" } }),
            Slot("S3", { spells = { "Berserker Stance" } }),
            Slot("F2", { macro = MakeMacro("Rage Potion", "#showtooltip\n/use Mighty Rage Potion\n/use Great Rage Potion\n/use Rage Potion") }),
            Slot("F4", { spells = { "Shoot", "Throw" } }),
            Slot("F6", { spells = { "Recklessness" } }),
            Slot("F7", { spells = { "Find Minerals" } }),
            Slot("F8", { spells = { "Find Herbs" } }),
        },
        specs = {
            FURY = {
                detectSpells = { "Bloodthirst", "Reckless Swings" },
                slots = {
                    Slot("FILLER",      { macro = AttackCast("Bloodthirst", "Bloodthirst") }),
                    Slot("SECONDARY",   { macro = AttackCast("Whirlwind", "Whirlwind") }),
                    Slot("TERTIARY",    { spells = { "Overpower", "Slam", "Revenge" } }),
                    Slot("RANGED_UTIL", { macro = AttackCast("Heroic Strike", "Heroic Strike"), offrole = true }),
                    Slot("AOE",         { spells = { "Cleave" } }),
                    Slot("OFF_CD",      { spells = { "Reckless Swings", "Sunder Armor" } }),
                },
            },
            ARMS = {
                detectSpells = { "Mortal Strike", "Spearing Strike" },
                slots = {
                    Slot("FILLER",      { macro = AttackCast("Mortal Strike", "Mortal Strike") }),
                    Slot("TERTIARY",    { spells = { "Overpower", "Spearing Strike", "Revenge" } }),
                    Slot("RANGED_UTIL", { spells = { "Rend", "Thunder Clap" }, offrole = true }),
                    Slot("OFF_CD",      { spells = { "Sweeping Strikes" } }),
                },
            },
            PROTECTION = {
                detectSpells = { "Shield Slam", "Concussion Blow" },
                slots = {
                    Slot("FILLER",      { macro = AttackCast("Shield Slam", "Shield Slam") }),
                    Slot("RANGED_UTIL", { macro = AttackCast("Sunder Armor", "Sunder Armor"), offrole = true }),
                },
            },
        },
    },

    HUNTER = {
        altName = "Nastrek Pellis",
        slots = {
            -- Mouse N1-N3: CC / Stop / Slow
            Slot("CC1",        { macro = MakeMacro("Freezing Trap", "#showtooltip Freezing Trap\n/stopattack\n/petpassive\n/cast Freezing Trap") }),
            Slot("INTERRUPT",  { macro = HarmMO("Scatter Shot MO", "Scatter Shot", "/stopcasting\n/petpassive\n/petfollow") }),
            Slot("CC2",        { macro = HarmMO("Concussive MO", "Concussive Shot") }),
            -- Mouse N4-N6: Dispel / Racials
            Slot("DISPEL",     { macro = HarmMO("Tranq Shot MO", "Tranquilizing Shot", "/stopcasting") }),
            Slot("RACIAL_DEF", { spells = { "Will to Survive", "Stoneform" } }),
            Slot("RACIAL_EXT", { spells = { "Disengage", "Viper Sting" } }),
            -- Mouse N7-N9: Oh-Shit Defensives
            Slot("DEF_PANIC",  { spells = { "Deterrence" } }),
            Slot("DEF_SHIELD", { spells = { "Aspect of the Monkey" } }),
            Slot("DEF_UTIL",   { spells = { "Wing Clip" } }),

            -- Keyboard
            Slot("FILLER",      { spells = { "Aimed Shot", "Black Arrow" } }),
            Slot("SECONDARY",   { macro = MakeMacro("Auto Shot", "#showtooltip Auto Shot\n/cast !Auto Shot") }),
            Slot("TERTIARY",    { macro = MakeMacro("Melee Weave", "#showtooltip Raptor Strike\n/startattack\n/cast Mongoose Bite\n/cast Raptor Strike") }),
            Slot("RANGED_UTIL", { spells = { "Explosive Trap", "Immolation Trap" }, offrole = true }),
            Slot("AOE",         { spells = { "Multi-Shot" } }),
            Slot("INSTANT",     { macro = MakeMacro("Hawk Arcane", "#showtooltip\n/cast [mod:ctrl] Arcane Shot; Summon Hawk") }),
            Slot("OFF_CD",      { spells = { "Rapid Fire", "Bestial Wrath" } }),
            Slot("ROT_EXTRA",   { spells = { "Serpent Sting" } }),
            Slot("GAP_AOE",     { macro = CursorCast("Volley Cursor", "Volley") }),
            Slot("DOT_SLOW",    { macro = MakeMacro("Hunters Mark", "#showtooltip Hunter's Mark\n/cast Hunter's Mark\n/petattack") }),
            Slot("CLASS_UTIL",  { macro = MakeMacro("Aspect Toggle", "#showtooltip\n/cast [combat] !Aspect of the Hawk; !Aspect of the Cheetah") }),
            Slot("TAUNT_STLTH", { macro = HarmMO("Distracting MO", "Distracting Shot") }),
            Slot("PULL_UTIL",   { macro = MakeMacro("Pet Recall", "/petpassive\n/petfollow", { icon = "Ability_Hunter_BeastCall" }) }),
            Slot("MOBILITY",    { spells = { "Aspect of the Cheetah" } }),
            Slot("HEAL_FAST",   { spells = { "Frost Trap" }, offrole = true }),
            Slot("HEAL_BIG",    { macro = MakeMacro("Pet Care", "#showtooltip\n/cast [nopet] Call Pet; [@pet,dead] Revive Pet; Mend Pet"), offrole = true }),
            Slot("HEAL_GROUP",  { spells = { "Black Arrow", "Enchanted Flare", "Flare" }, offrole = true }),
            Slot("EMERGENCY",   { macro = MakeMacro("Feign Death", "#showtooltip Feign Death\n/stopcasting\n/stopattack\n/petpassive\n/petfollow\n/cast Feign Death") }),

            -- Extra Bar Slots
            Slot("SV", { spells = { "Feed Pet" }, offrole = true }),
            Slot("S1", { spells = { "Aspect of the Hawk" } }),
            Slot("S2", { spells = { "Aspect of the Pack" } }),
            Slot("S3", { spells = { "Track Beasts", "Track Humanoids" } }),
            Slot("F4", { spells = { "Eagle Eye" } }),
            Slot("F5", { spells = { "Tame Beast" } }),
            Slot("F6", { spells = { "Dismiss Pet", "Eyes of the Beast" } }),
            Slot("F7", { spells = { "Track Hidden", "Find Minerals" } }),
            Slot("F8", { spells = { "Find Herbs" } }),
        },
        specs = {
            BEAST_MASTERY = {
                detectSpells = { "Bestial Wrath", "Intimidation" },
                slots = {
                    Slot("INTERRUPT", { macro = HarmMO("Intimidation MO", "Intimidation") }),
                    Slot("OFF_CD",    { spells = { "Bestial Wrath", "Rapid Fire" } }),
                },
            },
            MARKSMANSHIP = {
                detectSpells = { "Sniper Shot", "Trueshot Aura" },
                slots = {
                    Slot("FILLER", { spells = { "Sniper Shot", "Aimed Shot" } }),
                    Slot("S2",     { spells = { "Trueshot Aura", "Aspect of the Pack" } }),
                },
            },
            SURVIVAL = {
                detectSpells = { "Strider Kick", "Counterattack" },
                slots = {
                    Slot("FILLER",   { spells = { "Strider Kick", "Aimed Shot" } }),
                    Slot("TERTIARY", { macro = MakeMacro("Surv Weave", "#showtooltip Raptor Strike\n/startattack\n/cast Counterattack\n/cast Mongoose Bite\n/cast Raptor Strike") }),
                },
            },
        },
    },

    PRIEST = {
        altName = "Naslumen Sanct",
        slots = {
            -- Mouse N1-N3: CC / Interrupt / Fear
            Slot("CC1",        { spells = { "Psychic Scream" } }),
            Slot("INTERRUPT",  { macro = HarmMO("Silence MO", "Silence", "/stopcasting") }),
            Slot("CC2",        { macro = FocusHarmMO("Shackle MO", "Shackle Undead") }),
            -- Mouse N4-N6: Dispel / Racials / External
            Slot("DISPEL",     { macro = MakeMacro("Dispel Magic MO", "#showtooltip\n/stopcasting\n/cast [mod:ctrl,mod:alt,@player][mod:ctrl,@mouseover,help,nodead][mod:ctrl,help,nodead][mod:ctrl,@player] Abolish Disease; [mod:alt,@player][@mouseover,exists,nodead][] Dispel Magic") }),
            Slot("RACIAL_DEF", { spells = { "Escape Artist", "Will to Survive" } }),
            Slot("RACIAL_EXT", { macro = MakeMacro("Power Infuse MO", "#showtooltip Power Infusion\n/cast [mod:alt,@player][@mouseover,help,nodead][@focus,help,nodead][help,nodead][@player] Power Infusion") }),
            -- Mouse N7-N9: Oh-Shit Panic / PW:Shield / Fear Ward
            Slot("DEF_PANIC",  { spells = { "Desperate Prayer", "Divine Grace", "Confounding Flash", "Chastise" } }),
            Slot("DEF_SHIELD", { macro = HelpMO("PW Shield MO", "Power Word: Shield") }),
            Slot("DEF_UTIL",   { macro = HelpMO("Fear Ward MO", "Fear Ward") }),

            -- Keyboard (C=Flash Heal, G=Greater Heal, SE=PoM, E=Devouring Plague, X freed)
            Slot("FILLER",      { macro = MakeMacro("Mind Flay", "#showtooltip Mind Flay\n/cast [nochanneling:Mind Flay] Mind Flay"), spells = { "Smite" } }),
            Slot("SECONDARY",   { macro = DualMO("Penance MO", "Penance") }),
            Slot("TERTIARY",    { spells = { "Mind Blast", "Holy Fire" } }),
            Slot("RANGED_UTIL", { macro = WandShoot() }),
            Slot("AOE",         { spells = { "Holy Nova", "Prayer of Healing" } }),
            Slot("INSTANT",     { macro = HarmMO("SW Death MO", "Shadow Word: Death", "/stopcasting") }),
            Slot("OFF_CD",      { macro = HarmMO("SW Pain MO", "Shadow Word: Pain"), offrole = true }),
            Slot("ROT_EXTRA",   { macro = HelpMO("PoM MO", "Prayer of Mending") }),
            Slot("GAP_AOE",     { spells = { "Vampiric Embrace", "Mana Burn", "Mind Control" } }),
            Slot("DOT_SLOW",    { spells = { "Devouring Plague" } }),
            Slot("CLASS_UTIL",  { macro = MakeMacro("Levitate MO", "#showtooltip Levitate\n/dismount [mounted]\n/cast [@mouseover,help,nodead][@player] Levitate", { legacyNames = { "Levitate Toggle" } }) }),
            Slot("TAUNT_STLTH", { spells = { "Fade" } }),
            Slot("PULL_UTIL",   { spells = { "Mind Soothe" } }),
            -- X is free (Fade stays on |)
            Slot("HEAL_FAST",   { macro = HelpMO("Flash Heal MO", "Flash Heal") }),
            Slot("HEAL_BIG",    { macro = HelpMO("Greater Heal MO", "Greater Heal") }),
            Slot("HEAL_GROUP",  { macro = HelpMO("Renew MO", "Renew") }),
            Slot("EMERGENCY",   { macro = MakeMacro("IF PoH", "#showtooltip Inner Focus\n/cast Inner Focus\n/cast Prayer of Healing") }),
            Slot("RES",         { macro = RezMO("Resurrection MO", "Resurrection") }),

            -- Extra Bar Slots
            Slot("S1", { spells = { "Inner Fire" } }),
            Slot("S2", { spells = { "Shadowform" } }),
            Slot("S3", { spells = { "Contingency Plan" } }),
            Slot("F5", { macro = BlessingMO("Fortitude",   "Prayer of Fortitude",         "Power Word: Fortitude") }),
            Slot("F6", { macro = BlessingMO("Spirit",      "Prayer of Spirit",            "Divine Spirit") }),
            Slot("F7", { macro = BlessingMO("Shadow Prot", "Prayer of Shadow Protection", "Shadow Protection") }),
            Slot("F8", { spells = { "Find Herbs", "Find Minerals" } }),
        },
        specs = {
            DISCIPLINE = {
                detectSpells = { "Power Infusion", "Penance" },
                slots = {
                    Slot("FILLER",    { macro = DualMO("Penance MO", "Penance") }),
                    Slot("SECONDARY", { spells = { "Smite" } }),
                },
            },
            HOLY = {
                detectSpells = { "Prayer of Mending", "Lightwell" },
                slots = {
                    Slot("FILLER",    { macro = HelpMO("PoM MO", "Prayer of Mending"), spells = { "Smite" } }),
                    Slot("SECONDARY", { spells = { "Holy Fire", "Smite" } }),
                    Slot("S3",        { spells = { "Lightwell", "Contingency Plan" } }),
                },
            },
        },
    },

    SHAMAN = {
        altName = "Nascrag Basalt",
        slots = {
            -- Mouse N1-N3: CC / Interrupt / Slow
            Slot("CC1",        { spells = { "Earthbind Totem" } }),
            Slot("INTERRUPT",  { macro = HarmMO("Earth Shock R1", "Earth Shock(Rank 1)", "/stopcasting") }),
            Slot("CC2",        { macro = HarmMO("Frost Shock MO", "Frost Shock") }),
            -- Mouse N4-N6: Dispel / Racials / Burst
            Slot("DISPEL",     { macro = MakeMacro("Cure Purge MO", "#showtooltip\n/stopcasting\n/cast [mod:ctrl,@mouseover,help,nodead][mod:ctrl,help,nodead][mod:ctrl,@player] Cure Disease; [mod:alt,@player][@mouseover,help,nodead][help,nodead] Cure Poison; [@mouseover,harm,nodead][harm,nodead] Purge; [@player] Cure Poison") }),
            Slot("RACIAL_DEF", { spells = { "Stoneform" } }),
            -- Mouse N7-N9: Oh-Shit Def / Grounding / Tremor
            Slot("DEF_PANIC",  { spells = { "Nature's Swiftness", "Stoneskin Totem" } }),
            Slot("DEF_SHIELD", { spells = { "Grounding Totem" } }),
            Slot("DEF_UTIL",   { spells = { "Tremor Totem" } }),

            -- Keyboard
            Slot("FILLER",      { spells = { "Lightning Bolt", "Stormstrike" } }),
            Slot("SECONDARY",   { spells = { "Earth Shock" } }),
            Slot("TERTIARY",    { macro = HelpMO("Riptide MO", "Riptide") }),
            Slot("RANGED_UTIL", { macro = HelpMO("Chain Heal MO", "Chain Heal"), offrole = true }),
            Slot("AOE",         { spells = { "Chain Lightning", "Fire Nova" } }),
            Slot("INSTANT",     { spells = { "Flame Shock" } }),
            Slot("OFF_CD",      { spells = { "Lightning Mastery", "Rage of the Farseer" } }),
            Slot("ROT_EXTRA",   { spells = { "Mana Tide Totem", "Mana Spring Totem" } }),
            Slot("GAP_AOE",     { spells = { "Magma Totem", "Searing Totem" } }),
            Slot("DOT_SLOW",    { spells = { "Call of the Elements" }, offrole = true }),
            Slot("CLASS_UTIL",  { spells = { "Water Walking" } }),
            Slot("TAUNT_STLTH", { spells = { "Stoneclaw Totem" } }),
            -- S| is free (Rockbiter Weapon moved to S2 fallback)
            Slot("MOBILITY",    { macro = MakeMacro("Ghost Wolf", "#showtooltip Ghost Wolf\n/cast [noform] Ghost Wolf") }),
            Slot("HEAL_FAST",   { macro = HelpMO("Lesser HW MO", "Lesser Healing Wave") }),
            Slot("HEAL_BIG",    { macro = HelpMO("Healing Wave MO", "Healing Wave") }),
            Slot("HEAL_GROUP",  { spells = { "Healing Stream Totem" } }),
            Slot("EMERGENCY",   { macro = MakeMacro("NS Heal Wave", "#showtooltip Nature's Swiftness\n/stopcasting\n/cast Nature's Swiftness\n/cast [mod:alt,@player][@mouseover,help,nodead][help,nodead][@player] Healing Wave") }),
            Slot("RES",         { macro = RezMO("Ancestral MO", "Ancestral Spirit") }),

            -- Extra Bar Slots
            Slot("SV", { spells = { "Totemic Recall" }, offrole = true }),
            Slot("S1", { spells = { "Water Shield", "Lightning Shield" } }),
            Slot("S2", { spells = { "Windfury Weapon", "Flametongue Weapon", "Rockbiter Weapon" } }),
            Slot("S3", { spells = { "Strength of Earth Totem", "Stoneskin Totem" } }),
            Slot("F5", { spells = { "Windfury Totem", "Grace of Air Totem" } }),
            Slot("F6", { spells = { "Poison Cleansing Totem", "Disease Cleansing Totem" } }),
            Slot("F7", { spells = { "Find Minerals" } }),
            Slot("F8", { spells = { "Astral Recall" } }),
        },
        specs = {
            ENHANCEMENT = {
                detectSpells = { "Stormstrike", "Rage of the Farseer" },
                slots = {
                    Slot("FILLER",    { macro = AttackCast("Stormstrike", "Stormstrike") }),
                    Slot("SECONDARY", { spells = { "Earth Shock" } }),
                    Slot("TERTIARY",  { spells = { "Lightning Bolt" } }),
                    Slot("OFF_CD",    { spells = { "Rage of the Farseer" } }),
                },
            },
            ELEMENTAL = {
                detectSpells = { "Lightning Mastery" },
                slots = {
                    Slot("FILLER",    { spells = { "Lightning Bolt" } }),
                    Slot("SECONDARY", { spells = { "Earth Shock" } }),
                    Slot("OFF_CD",    { spells = { "Lightning Mastery" } }),
                    Slot("GAP_AOE",   { spells = { "Magma Totem", "Searing Totem" } }),
                },
            },
        },
    },
}

--------------------------------------------------------------------------------
-- 5. Keybinding, Prefix, and Blizzard Action Bar Maps
--------------------------------------------------------------------------------
ns.CLASS_PREFIXES = {
    PALADIN = "PAL_",
    PRIEST  = "PRI_",
    DRUID   = "DRU_",
    WARLOCK = "WLK_",
    WARRIOR = "WAR_",
    HUNTER  = "HUN_",
    ROGUE   = "ROG_",
    MAGE    = "MAG_",
    SHAMAN  = "SHA_",
}

-- Canonical talent tree order (tabs 1, 2, 3) for automatic Dual Spec detection.
ns.CLASS_SPEC_TREES = {
    PALADIN = { "HOLY", "PROTECTION", "RETRIBUTION" },
    ROGUE   = { "ASSASSINATION", "COMBAT", "SUBTLETY" },
    MAGE    = { "ARCANE", "FIRE", "FROST" },
    WARLOCK = { "AFFLICTION", "DEMONOLOGY", "DESTRUCTION" },
    DRUID   = { "BALANCE", "FERAL", "RESTORATION" },
    WARRIOR = { "ARMS", "FURY", "PROTECTION" },
    HUNTER  = { "BEAST_MASTERY", "MARKSMANSHIP", "SURVIVAL" },
    PRIEST  = { "DISCIPLINE", "HOLY", "SHADOW" },
    SHAMAN  = { "ELEMENTAL", "ENHANCEMENT", "RESTORATION" },
}

ns.KEY_CANDIDATES = {
    ["+"]  = { "+", "=" },
    ["\\"] = { "\\", "NUMPADDIVIDE", "´", "'" },
    ["|"]  = { "|", "§", "`", "½", "^", "OEM_5" },
    ["S|"] = { "SHIFT-|", "SHIFT-§", "SHIFT-`", "SHIFT-½", "SHIFT-^", "SHIFT-OEM_5", "SHIFT-\\" },
    ["S1"] = { "SHIFT-1" },
    ["S2"] = { "SHIFT-2" },
    ["S3"] = { "SHIFT-3" },
    ["SQ"] = { "SHIFT-Q" },
    ["SE"] = { "SHIFT-E" },
    ["SR"] = { "SHIFT-R" },
    ["SG"] = { "SHIFT-G" },
    ["SV"] = { "SHIFT-V" },
    ["SX"] = { "SHIFT-X" },
    ["N-"] = { "NUMPADMINUS" },
    ["N+"] = { "NUMPADPLUS" },
    ["N0"] = { "NUMPAD0" },
    ["N1"] = { "NUMPAD1" },
    ["N2"] = { "NUMPAD2" },
    ["N3"] = { "NUMPAD3" },
    ["N4"] = { "NUMPAD4" },
    ["N5"] = { "NUMPAD5" },
    ["N6"] = { "NUMPAD6" },
    ["N7"] = { "NUMPAD7" },
    ["N8"] = { "NUMPAD8" },
    ["N9"] = { "NUMPAD9" },
}

-- Standard Blizzard MultiActionBar mapping: index -> { prefix, baseSlot }.
ns.BLIZZARD_MULTIBAR_MAP = {
    [1] = { prefix = "MultiBarBottomLeftButton",  base = 60 },  -- slots 61..72
    [2] = { prefix = "MultiBarBottomRightButton", base = 48 },  -- slots 49..60
    [3] = { prefix = "MultiBarRightButton",       base = 24 },  -- slots 25..36
    [4] = { prefix = "MultiBarLeftButton",        base = 36 },  -- slots 37..48
    [5] = { prefix = "MultiBar5Button",           base = 144 }, -- slots 145..156
    [6] = { prefix = "MultiBar6Button",           base = 156 }, -- slots 157..168
    [7] = { prefix = "MultiBar7Button",           base = 168 }, -- slots 169..180
}
