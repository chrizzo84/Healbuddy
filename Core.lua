local addonName, ns = ...
local L = ns.L

-- Maustasten und Modifikatoren, die belegt werden können
ns.BUTTONS = { L["Left click"], L["Right click"], L["Middle click"], L["Mouse button 4"], L["Mouse button 5"] }
ns.MODS = {
    { key = "", label = L["None"] },
    { key = "shift-", label = "Shift" },
    { key = "ctrl-", label = L["Ctrl"] },
    { key = "alt-", label = "Alt" },
}

-- Secret Values (Midnight/Forever): Werte, mit denen man nicht rechnen/vergleichen darf
ns.issecret = issecretvalue or function() return false end
local issecret = ns.issecret

local MANA = (Enum and Enum.PowerType and Enum.PowerType.Mana) or 0
ns.MANA = MANA

-- Diagnose: Fehler und Selbsttests landen zusätzlich in HealbuddyDB.diag, damit
-- man sie nach /reload oder Ausloggen in den SavedVariables nachlesen kann.
local MAX_LOG = 20
local function Plain(text)
    return (text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
end

function ns.Diag()
    local db = ns.db
    if not db then return nil end
    local get = C_AddOns and C_AddOns.GetAddOnMetadata
    local version = get and get(addonName, "Version") or "?"
    if type(db.diag) ~= "table" or db.diag.version ~= version then
        db.diag = { version = version, errors = {}, tests = {}, clicks = {} }
    end
    return db.diag
end

function ns.LogError(text)
    local diag = ns.Diag()
    if not diag then return end
    local now = date("%Y-%m-%d %H:%M:%S")
    for _, e in ipairs(diag.errors) do
        if e.text == text then
            e.count, e.last = e.count + 1, now
            return
        end
    end
    if #diag.errors >= MAX_LOG then return end
    table.insert(diag.errors, { text = text, count = 1, first = now, last = now, combat = InCombatLockdown() and true or false })
end

local reported, reportCount = {}, 0
function ns.Report(err)
    err = issecret(err) and "(secret)" or tostring(err)
    ns.LogError(err)
    if reported[err] or reportCount >= 5 then return end
    reported[err] = true
    reportCount = reportCount + 1
    DEFAULT_CHAT_FRAME:AddMessage("|cff66ddffHealbuddy|r " .. L["Error"] .. ": " .. err, 1, 0.4, 0.4)
end

function ns.Safe(func, ...)
    local ok, err = pcall(func, ...)
    if not ok then ns.Report(err) end
end

-- ns.capture: Tabelle, die während des Selbsttests alle Ausgaben mitschreibt
function ns.Capture(text)
    if ns.capture then table.insert(ns.capture, Plain(text)) end
end

function ns.Print(msg)
    ns.Capture(msg)
    DEFAULT_CHAT_FRAME:AddMessage("|cff66ddffHealbuddy|r: " .. msg)
end

-- Geschützte Aktionen (Attribute, Position, Sichtbarkeit) sind im Kampf gesperrt
local queue = {}
function ns.AfterCombat(func)
    if InCombatLockdown() then
        queue[func] = true
    else
        func()
    end
end

function ns.SpellName(id)
    if C_Spell and C_Spell.GetSpellName then return C_Spell.GetSpellName(id) end
    if GetSpellInfo then return (GetSpellInfo(id)) end
end

-- Manakosten eines Zaubers; nil, wenn unbekannt
function ns.ManaCost(id)
    if not id or issecret(id) or not (C_Spell and C_Spell.GetSpellPowerCost) then return nil end
    local costs = C_Spell.GetSpellPowerCost(id)
    if not costs then return nil end
    for _, c in ipairs(costs) do
        if issecret(c.type) or issecret(c.cost) then return nil end
        if c.type == MANA then return c.cost end
    end
    return 0
end

---------------------------------------------------------------------------
-- Klassendaten (Zauber-IDs von Rang 1; die Namen liefert der Client)
---------------------------------------------------------------------------
-- { Modifikator, Maustaste, Kandidaten in Wunschreihenfolge }
local CLASS_DEFAULTS = {
    PRIEST = {
        { "", 1, 2061, 2054, 2050 },      -- Blitzheilung / Heilen / Geringes Heilen
        { "", 2, 2060, 2054, 2050 },      -- Große Heilung
        { "shift-", 1, 139 },             -- Erneuerung
        { "shift-", 2, 17 },              -- Machtwort: Schild
        { "ctrl-", 1, 527 },              -- Magiebannung
        { "ctrl-", 2, 552, 528 },         -- Krankheit aufheben / heilen
    },
    DRUID = {
        { "", 1, 5185 },                  -- Heilende Berührung
        { "", 2, 8936 },                  -- Nachwachsen
        { "shift-", 1, 774 },             -- Verjüngung
        { "shift-", 2, 18562 },           -- Rasche Heilung
        { "ctrl-", 1, 2782 },             -- Fluch aufheben
        { "ctrl-", 2, 2893, 8946 },       -- Vergiftung aufheben / heilen
    },
    PALADIN = {
        { "", 1, 19750, 635 },            -- Lichtblitz / Heiliges Licht
        { "", 2, 635 },                   -- Heiliges Licht
        { "ctrl-", 1, 4987, 1152 },       -- Reinigung des Glaubens / Läutern
    },
    SHAMAN = {
        { "", 1, 8004, 331 },             -- Geringe Welle der Heilung / Welle der Heilung
        { "", 2, 331 },                   -- Welle der Heilung
        { "shift-", 1, 1064 },            -- Kettenheilung
        { "ctrl-", 1, 526 },              -- Vergiftung heilen
        { "ctrl-", 2, 2870 },             -- Krankheit heilen
    },
    MAGE = {
        { "ctrl-", 1, 475 },              -- Geringen Fluch aufheben
    },
}
ns.CLASS_DEFAULTS = CLASS_DEFAULTS
local RES = { PRIEST = 2006, PALADIN = 7328, SHAMAN = 2008, DRUID = 50769 }
-- Wiederbelebung im Kampf
local BREZ = { DRUID = 20484 }
-- Notheilung: { sofort wirkender Verstärker, Heilzauber-Kandidaten }
local COMBO = {
    DRUID = { 17116, 5185 },
    SHAMAN = { 16188, 331 },
    PRIEST = { 14751, 2060, 2054 },
    PALADIN = { 20216, 635 },
}
-- Zauber, die die ganze Gruppe des Ziels heilen (Gebet der Heilung, Kreis der Heilung)
local GROUP_HEALS = { 596, 34861 }
local WAND = 5019
ns.ICONS = {
    target = "Interface\\Icons\\Ability_Hunter_SniperShot",
    menu = "Interface\\Icons\\INV_Misc_Note_01",
    pin = "Interface\\Icons\\Spell_ChargePositive",
}
-- Klassenbuff: Einzelbuff zuerst (wird beim Klick gewirkt), danach Gruppenversion
local CLASS_BUFF = {
    PRIEST = { 1243, 21562 },
    DRUID = { 1126, 21849 },
    MAGE = { 1459, 23028 },
}

---------------------------------------------------------------------------
-- Zauberbuch
---------------------------------------------------------------------------
ns.spells = {}     -- [name] = { name, icon, ranks = { { id, label, sub, n }, ... } }
ns.spellList = {}  -- alphabetisch sortiert
ns.known = {}      -- [name] = Eintrag, auch für Nicht-Hilfszauber
ns.harmList = {}   -- Schadenszauber, alphabetisch (Zauberstab zuerst)
ns.groupSpells = {}

local function IsHelpful(id, name)
    if C_Spell and C_Spell.IsSpellHelpful then return C_Spell.IsSpellHelpful(id) end
    if IsHelpfulSpell then return IsHelpfulSpell(name) end
    return nil
end

local function IsHarmful(id, name)
    if C_Spell and C_Spell.IsSpellHarmful then return C_Spell.IsSpellHarmful(id) end
    if IsHarmfulSpell then return IsHarmfulSpell(name) end
    return nil
end

-- Zauber, die auf Freund UND Feind wirken: der Client führt sie oft nur als
-- Schadenszauber. Sühne, Heiliger Schock, Magiebannung.
local DUAL_IDS = { 47540, 20473, 527 }
local function DualNames()
    local names = {}
    for _, id in ipairs(DUAL_IDS) do
        local name = ns.SpellName(id)
        if name then names[name] = true end
    end
    return names
end

local function Subtext(id, sub)
    if sub and sub ~= "" then return sub end
    if C_Spell and C_Spell.GetSpellSubtext then
        sub = C_Spell.GetSpellSubtext(id)
    elseif GetSpellSubtext then
        sub = GetSpellSubtext(id)
    end
    return sub
end

local function ScanSpellBook(add)
    if C_SpellBook and C_SpellBook.GetNumSpellBookSkillLines then
        local bank = Enum.SpellBookSpellBank.Player
        local spellType = Enum.SpellBookItemType.Spell
        for tab = 1, C_SpellBook.GetNumSpellBookSkillLines() do
            local line = C_SpellBook.GetSpellBookSkillLineInfo(tab)
            if line then
                local first = line.itemIndexOffset + 1
                for i = first, line.itemIndexOffset + line.numSpellBookItems do
                    local info = C_SpellBook.GetSpellBookItemInfo(i, bank)
                    if info and info.itemType == spellType and not info.isPassive and not info.isOffSpec then
                        add(info.name, info.spellID, info.iconID, info.subName)
                    end
                end
            end
        end
    elseif GetNumSpellTabs then
        for tab = 1, GetNumSpellTabs() do
            local _, _, offset, num = GetSpellTabInfo(tab)
            for i = offset + 1, offset + num do
                local kind, id = GetSpellBookItemInfo(i, "spell")
                local name, sub = GetSpellBookItemName(i, "spell")
                if kind == "SPELL" and id and name and not IsPassiveSpell(i, "spell") then
                    add(name, id, GetSpellTexture(id), sub)
                end
            end
        end
    end
end

local function UpdateClassData()
    local _, class = UnitClass("player")
    ns.class = class

    local res = RES[class] and ns.SpellName(RES[class])
    ns.resName = res and ns.known[res] and res or nil
    local brez = BREZ[class] and ns.SpellName(BREZ[class])
    ns.brezName = brez and ns.known[brez] and brez or nil

    ns.combo = nil
    local combo = COMBO[class]
    local boost = combo and ns.SpellName(combo[1])
    if boost and ns.known[boost] then
        for i = 2, #combo do
            local heal = ns.SpellName(combo[i])
            if heal and ns.known[heal] then
                local entry = ns.known[boost]
                ns.combo = { cd = boost, heal = heal, icon = entry.icon, id = entry.ranks[#entry.ranks].id }
                break
            end
        end
    end

    ns.groupSpells = {}
    for _, id in ipairs(GROUP_HEALS) do
        local name = ns.SpellName(id)
        if name then ns.groupSpells[name] = true end
    end

    ns.classBuff = nil
    local ids = CLASS_BUFF[class]
    if ids then
        local names = {}
        for _, id in ipairs(ids) do
            local name = ns.SpellName(id)
            if name then table.insert(names, name) end
        end
        local cast = names[1]
        if cast and ns.known[cast] then
            ns.classBuff = { names = names, cast = cast, icon = ns.known[cast].icon }
        end
    end
end

function ns.ScanSpells()
    local all, helpfulCount = {}, 0
    local dual = DualNames()
    ScanSpellBook(function(name, id, icon, sub)
        if not name or not id then return end
        local entry = all[name]
        if not entry then
            entry = { name = name, icon = icon, ranks = {}, seen = {} }
            all[name] = entry
        end
        if entry.seen[id] then return end
        entry.seen[id] = true
        if not icon and C_Spell and C_Spell.GetSpellTexture then icon = C_Spell.GetSpellTexture(id) end
        entry.icon = icon or entry.icon
        local helpful = IsHelpful(id, name)
        if helpful then entry.helpful = true end
        if helpful == nil then entry.unknown = true end
        -- Weder Hilfs- noch Schadenszauber (z. B. ohne Ziel): ebenfalls anbieten
        local harmful = IsHarmful(id, name)
        if harmful then entry.harmful = true end
        if not helpful and harmful == false then entry.neutral = true end
        if dual[name] then entry.helpful = true end
        sub = Subtext(id, sub)
        local n = sub and tonumber(sub:match("%d+"))
        table.insert(entry.ranks, { id = id, sub = sub, n = n })
    end)

    for _, e in pairs(all) do
        if e.helpful then helpfulCount = helpfulCount + 1 end
    end

    local spells, list = {}, {}
    for name, e in pairs(all) do
        e.seen = nil
        table.sort(e.ranks, function(a, b)
            if a.n and b.n and a.n ~= b.n then return a.n < b.n end
            return a.id < b.id
        end)
        for i, r in ipairs(e.ranks) do
            r.label = (r.sub and r.sub ~= "") and r.sub or L["Rank %d"]:format(i)
        end
        -- Nur Hilfszauber; falls der Client das nicht verrät, alle aktiven Zauber
        if e.helpful or e.neutral or e.unknown or helpfulCount == 0 then
            spells[name] = e
            table.insert(list, e)
        end
    end
    table.sort(list, function(a, b) return a.name < b.name end)

    -- Schadenszauber für "Angriff über den angeklickten Spieler"; der Zauberstab zuerst
    local harm = {}
    local wand = ns.SpellName(WAND)
    ns.wandName = wand and all[wand] and wand or nil
    for name, e in pairs(all) do
        if e.harmful and name ~= ns.wandName then table.insert(harm, e) end
    end
    table.sort(harm, function(a, b) return a.name < b.name end)
    if ns.wandName then table.insert(harm, 1, all[ns.wandName]) end

    ns.spells, ns.spellList, ns.known, ns.harmList = spells, list, all, harm
    UpdateClassData()
end

-- /hbu zauber <Name>: zeigt, warum ein Zauber (nicht) in der Auswahl steht
function ns.SpellDebug(query)
    local found = false
    for name, e in pairs(ns.known) do
        if name:lower():find(query, 1, true) then
            found = true
            local top = e.ranks[#e.ranks]
            ns.Print((L["%s: %d rank(s), ID %d, helpful: %s, harmful: %s, in the list: %s"]):format(
                name, #e.ranks, top.id, tostring(IsHelpful(top.id, name)), tostring(IsHarmful(top.id, name)),
                ns.spells[name] and L["yes"] or L["no"]))
        end
    end
    if not found then
        ns.Print(L["No active spell containing \"%s\" found in the spellbook (passive, not learned or not reported by the client)."]:format(query))
    end
end

---------------------------------------------------------------------------
-- Datenbank und Belegung
---------------------------------------------------------------------------
local function Defaults()
    HealbuddyDB = HealbuddyDB or {}
    HealbuddyCharDB = HealbuddyCharDB or {}
    local db, cdb = HealbuddyDB, HealbuddyCharDB
    if db.scale == nil then db.scale = 1 end
    if db.locked == nil then db.locked = false end
    if db.fsr == nil then db.fsr = true end
    if db.context == nil then db.context = false end
    if db.pets == nil then db.pets = false end
    if db.preset == nil then db.preset = "Kompakt" end
    if db.width == nil then db.width = 88 end
    if db.height == nil then db.height = 40 end
    if db.texture == nil then db.texture = "Standard" end
    if db.colorMode == nil then db.colorMode = "class" end
    if db.percent == nil then db.percent = true end
    if db.minimapAngle == nil then db.minimapAngle = 215 end
    if db.legend == nil then db.legend = false end
    if db.autoTank == nil then db.autoTank = true end
    if db.legendEmpty == nil then db.legendEmpty = true end
    if not cdb.bindings then
        cdb.bindings = {}
        cdb.needSetup = true
    end
    for _, mod in ipairs(ns.MODS) do
        cdb.bindings[mod.key] = cdb.bindings[mod.key] or {}
    end
    cdb.cooldowns = cdb.cooldowns or {}
    if not cdb.pins then
        cdb.pins = {}
        -- Bestehende Belegung: "Heilziel anpinnen" auf Alt + Mittelklick, falls frei
        local slot = cdb.bindings["alt-"][3]
        if not cdb.needSetup and (not slot or slot.kind == "none") then
            cdb.bindings["alt-"][3] = { kind = "pin" }
        end
    end
    ns.db, ns.cdb = db, cdb
end

-- Liefert das Binding (legt es bei Bedarf an)
function ns.GetBinding(mod, button)
    local t = ns.cdb.bindings[mod]
    t[button] = t[button] or { kind = "none" }
    return t[button]
end

-- Was beim Klick tatsächlich gecastet wird: Name = immer höchster Rang, ID = fester Rang
function ns.ResolveSpell(binding)
    if binding.max or not binding.id then return binding.spell end
    return binding.id
end

-- Dasselbe als Text für Makros: "Name" bzw. "Name(Rang 2)"
function ns.MacroSpell(binding)
    if not binding.max and binding.id then
        local spell = ns.known[binding.spell]
        for _, r in ipairs(spell and spell.ranks or {}) do
            if r.id == binding.id and r.sub and r.sub ~= "" then
                return binding.spell .. "(" .. r.sub .. ")"
            end
        end
    end
    return binding.spell
end

-- Anzeige einer Belegung: Text, Icon und Zauber-ID (für die Abklingzeit)
function ns.BindingInfo(bind)
    local kind = bind and bind.kind
    if kind == "spell" and bind.spell then
        local entry = ns.known[bind.spell]
        local id = entry and ((not bind.max and bind.id) or entry.ranks[#entry.ranks].id)
        return bind.max and bind.spell or ns.MacroSpell(bind), entry and entry.icon, id
    elseif kind == "assist" and bind.spell then
        local entry = ns.known[bind.spell]
        return L["Attack: %s"]:format(bind.spell), entry and entry.icon, entry and entry.ranks[#entry.ranks].id
    elseif kind == "combo" then
        local combo = ns.combo
        if not combo then return L["Emergency heal"] end
        return L["Emergency heal"] .. " (" .. combo.cd .. " + " .. combo.heal .. ")", combo.icon, combo.id
    elseif kind == "target" then
        return L["Target"], ns.ICONS.target
    elseif kind == "menu" then
        return L["Menu"], ns.ICONS.menu
    elseif kind == "pin" then
        return L["Pin heal target"], ns.ICONS.pin
    end
end

-- Sinnvolle Startbelegung für die Klasse; force = vorhandene Belegung überschreiben
function ns.AutoSetup(force)
    local cdb = ns.cdb
    if not (force or cdb.needSetup) then return end
    local def = CLASS_DEFAULTS[ns.class]
    local b, used, any = {}, {}, false
    for _, mod in ipairs(ns.MODS) do b[mod.key] = {} end

    for _, d in ipairs(def or {}) do
        for i = 3, #d do
            local name = ns.SpellName(d[i])
            if name and ns.spells[name] and not used[name] then
                b[d[1]][d[2]] = { kind = "spell", spell = name, max = true }
                used[name], any = true, true
                break
            end
        end
    end
    -- Anvisieren und Menü: auf der bloßen Taste, sonst mit Alt
    if b[""][1] then b["alt-"][1] = { kind = "target" } else b[""][1] = { kind = "target" } end
    if b[""][2] then b["alt-"][2] = { kind = "menu" } else b[""][2] = { kind = "menu" } end
    b["alt-"][3] = { kind = "pin" }
    if ns.combo then b["shift-"][3] = { kind = "combo" } end

    cdb.bindings = b
    cdb.grown, cdb.suggested = {}, {}
    -- Hat die Klasse Heilzauber, kennt sie aber noch nicht: später erneut versuchen
    cdb.needSetup = (def ~= nil and not any) or nil
    if ns.ApplyBindings then ns.ApplyBindings() end
    if any then ns.Print(L["Default bindings for your class have been set – view/change them with /hbu."]) end
end

---------------------------------------------------------------------------
-- Mitwachsende Belegung: neu gelernte Zauber der Standardbelegung kommen auf
-- ihre Taste, wenn sie frei ist. Bessere Zauber für eine belegte Taste werden
-- nur vorgeschlagen und mit /hbu upgrade übernommen.
---------------------------------------------------------------------------
local COMBO_KEY = "*combo"

function ns.KeyLabel(mod, button)
    for _, m in ipairs(ns.MODS) do
        if m.key == mod and mod ~= "" then return m.label .. " + " .. ns.BUTTONS[button] end
    end
    return ns.BUTTONS[button]
end

-- Frei = nie belegt; ein selbst gewähltes "nichts" (user) bleibt leer
local function IsFree(bind)
    return not bind or (bind.kind == "none" and not bind.user)
end

local function BoundSpells()
    local bound = {}
    for _, slots in pairs(ns.cdb.bindings) do
        for _, bind in pairs(slots) do
            if bind.kind == "spell" and bind.spell then bound[bind.spell] = true end
            if bind.kind == "combo" then bound[COMBO_KEY] = true end
        end
    end
    return bound
end

-- Bester bekannter Zauber einer Standardtaste und seine Stelle in der Wunschliste
local function BestCandidate(d)
    for i = 3, #d do
        local name = ns.SpellName(d[i])
        if name and ns.spells[name] then return name, i end
    end
end

local function FindUpgrades()
    local list, bound = {}, BoundSpells()
    for _, d in ipairs(CLASS_DEFAULTS[ns.class] or {}) do
        local bind = ns.cdb.bindings[d[1]][d[2]]
        local best, rank = BestCandidate(d)
        if best and not bound[best] and bind and bind.kind == "spell" and bind.max then
            for i = rank + 1, #d do
                if ns.SpellName(d[i]) == bind.spell then
                    table.insert(list, { mod = d[1], button = d[2], old = bind.spell, spell = best })
                    bound[best] = true
                    break
                end
            end
        end
    end
    return list
end

function ns.GrowBindings()
    local cdb = ns.cdb
    if cdb.needSetup or not CLASS_DEFAULTS[ns.class] then return end
    cdb.grown, cdb.suggested = cdb.grown or {}, cdb.suggested or {}
    local bound, added = BoundSpells(), false
    -- Was schon einmal belegt war, wird nach dem Entfernen nicht erneut belegt
    for name in pairs(bound) do cdb.grown[name] = true end

    local function fill(mod, button, key, bind)
        local slots = cdb.bindings[mod]
        if bound[key] or cdb.grown[key] or not IsFree(slots[button]) then return end
        slots[button] = bind
        bound[key], cdb.grown[key], added = true, true, true
        ns.Print(L["%s is now on %s."]:format(ns.BindingInfo(bind), ns.KeyLabel(mod, button)))
    end
    for _, d in ipairs(CLASS_DEFAULTS[ns.class]) do
        local best = BestCandidate(d)
        if best then fill(d[1], d[2], best, { kind = "spell", spell = best, max = true }) end
    end
    if ns.combo then fill("shift-", 3, COMBO_KEY, { kind = "combo" }) end

    for _, u in ipairs(FindUpgrades()) do
        if not cdb.suggested[u.spell] then
            cdb.suggested[u.spell] = true
            ns.Print(L["%s would fit on %s instead of %s. Type /hbu upgrade to apply."]:format(
                u.spell, ns.KeyLabel(u.mod, u.button), u.old))
        end
    end
    if added then
        ns.ApplyBindings()
        if ns.RefreshOptions then ns.RefreshOptions() end
    end
end

-- Der verdrängte Zauber bekommt eine andere Standardtaste, wenn dort nichts
-- oder nur "Anvisieren"/"Menü" als Lückenfüller liegt (das wandert auf Alt)
local function Relocate(spell)
    if BoundSpells()[spell] then return end
    local bindings = ns.cdb.bindings
    for _, d in ipairs(CLASS_DEFAULTS[ns.class]) do
        for i = 3, #d do
            if ns.SpellName(d[i]) == spell then
                local bind = bindings[d[1]][d[2]]
                local filler = d[1] == "" and bind and (bind.kind == "menu" or bind.kind == "target")
                    and IsFree(bindings["alt-"][d[2]])
                if filler then bindings["alt-"][d[2]] = bind end
                if filler or IsFree(bind) then
                    bindings[d[1]][d[2]] = { kind = "spell", spell = spell, max = true }
                    ns.Print(L["%s is now on %s."]:format(spell, ns.KeyLabel(d[1], d[2])))
                    return
                end
            end
        end
    end
end

function ns.UpgradeBindings()
    local list = FindUpgrades()
    if #list == 0 then return ns.Print(L["Nothing to upgrade, your bindings are up to date."]) end
    for _, u in ipairs(list) do
        ns.cdb.bindings[u.mod][u.button] = { kind = "spell", spell = u.spell, max = true }
        ns.Print(L["%s is now on %s."]:format(u.spell, ns.KeyLabel(u.mod, u.button)))
    end
    for _, u in ipairs(list) do Relocate(u.old) end
    ns.ApplyBindings()
    if ns.RefreshOptions then ns.RefreshOptions() end
    if InCombatLockdown() then ns.Print(L["Change takes effect after combat."]) end
end

-- Heilung eines Rangs laut Zauberbeschreibung (erste Zahl bzw. Mittelwert
-- von "X bis Y"); nil, wenn der Client den Text nicht hergibt. Nur ein
-- Näherungswert für den Vergleich der Ränge untereinander.
function ns.HealAmount(id)
    if not (C_Spell and C_Spell.GetSpellDescription) then return nil end
    local ok, text = pcall(C_Spell.GetSpellDescription, id)
    if not ok or type(text) ~= "string" or issecret(text) then return nil end
    local function num(s) return tonumber((s:gsub("%D", ""))) end
    local a, between, b = text:match("(%d[%d%.,]*)(%D+)(%d[%d%.,]*)")
    if a and #between <= 6 then
        a, b = num(a), num(b)
        if a and b and b >= a then return (a + b) / 2 end
    end
    local first = text:match("%d[%d%.,]*")
    return first and num(first) or nil
end

-- Rang-Leiter: drei Ränge eines Zaubers auf eine Maustaste legen
-- (Klick = sparsam, Shift = mittel, Strg = höchster Rang)
function ns.MakeLadder(button, name)
    local spell = ns.spells[name]
    local count = spell and #spell.ranks or 0
    if count < 2 then return end
    local picks = count == 2 and { 1, 2 }
        or { math.max(1, math.ceil(count / 3)), math.ceil(count * 2 / 3), count }
    local mods = { "", "shift-", "ctrl-" }
    local labels = { L["Click"], "Shift", L["Ctrl"] }
    local parts = {}
    for i, index in ipairs(picks) do
        local rank = spell.ranks[index]
        local top = index == count
        ns.cdb.bindings[mods[i]][button] = { kind = "spell", spell = name, max = top, id = rank.id }
        local text = labels[i] .. " = " .. rank.label
        local heal, cost = ns.HealAmount(rank.id), ns.ManaCost(rank.id)
        if heal and cost and cost > 0 then
            text = text .. " (" .. L["~%.1f healing per mana"]:format(heal / cost) .. ")"
        end
        table.insert(parts, text)
    end
    ns.cdb.needSetup = nil
    ns.ApplyBindings()
    ns.Print(L["Rank ladder for %s: %s"]:format(name, table.concat(parts, ", ")))
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
local f = CreateFrame("Frame")
f:RegisterEvent("ADDON_LOADED")
f:RegisterEvent("PLAYER_LOGIN")
f:RegisterEvent("SPELLS_CHANGED")
f:RegisterEvent("PLAYER_REGEN_ENABLED")
pcall(f.RegisterEvent, f, "ADDON_ACTION_BLOCKED")
pcall(f.RegisterEvent, f, "ADDON_ACTION_FORBIDDEN")
f:SetScript("OnEvent", function(_, event, arg1, arg2)
    if event == "ADDON_LOADED" then
        if arg1 == addonName then Defaults() end
    elseif event == "PLAYER_LOGIN" then
        ns.Safe(ns.ScanSpells)
        ns.Safe(ns.AutoSetup)
        ns.Safe(ns.CreateFrames)
        ns.Safe(ns.CreateMinimapButton)
        ns.Safe(ns.GrowBindings)
        ns.loggedIn = true
    elseif event == "SPELLS_CHANGED" and ns.loggedIn then
        ns.Safe(ns.ScanSpells)
        ns.Safe(ns.AutoSetup)
        ns.Safe(ns.GrowBindings)
        ns.ApplyBindings()
        if ns.UpdateCooldowns then ns.Safe(ns.UpdateCooldowns) end
        if ns.RefreshOptions then ns.RefreshOptions() end
    elseif event == "ADDON_ACTION_BLOCKED" or event == "ADDON_ACTION_FORBIDDEN" then
        -- Der Client hat eine geschützte Aktion verweigert: nur mitschreiben
        if arg1 == addonName then ns.LogError(event .. ": " .. tostring(arg2)) end
    elseif event == "PLAYER_REGEN_ENABLED" then
        local q = queue
        queue = {}
        for func in pairs(q) do ns.Safe(func) end
    end
end)

SLASH_HEALBUDDY1 = "/hbu"
SLASH_HEALBUDDY2 = "/healbuddy"
SlashCmdList["HEALBUDDY"] = function(msg)
    msg = (msg or ""):lower()
    if msg == "lock" or msg == "unlock" then
        ns.db.locked = (msg == "lock")
        ns.UpdateLock()
        if ns.RefreshOptions then ns.RefreshOptions() end
    elseif msg == "reset" then
        ns.ResetPosition()
    elseif msg == "test" then
        ns.Safe(ns.RunTest)
    elseif msg == "upgrade" then
        ns.Safe(ns.UpgradeBindings)
    elseif msg == "ticks" then
        ns.FSRDebug()
    elseif msg:match("^spell%s+%S") or msg:match("^zauber%s+%S") then
        ns.Safe(ns.SpellDebug, msg:match("^%a+%s+(.-)%s*$"))
    else
        ns.ToggleOptions()
    end
end
