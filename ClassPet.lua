-- Class pets: one key for a Warlock's demon or a Hunter's pet.
--
-- Warlock: you pick the Demonic Sacrifice buff you want, which picks the demon that gives it. The
-- key summons that demon; pressed again while it is out, it sacrifices it. With Demonic Pact a
-- third press summons the demon you keep out (picked too). In a fight Fel Domination goes first,
-- so the summon is faster. Without Demonic Sacrifice the key only summons. A small icon shows out
-- of combat while the buff is gone, and does the same as the key.
-- Hunter: the key calls your pet, revives it when it is dead, and mends it when it is out.
--
-- The key is one secure button (PermaPetClassPet) bound in the game's Key Bindings. Its macro is
-- built out of combat from what is readable then (spell names, the demon families seen) and works
-- unchanged in a fight: the game's own [pet:...] check tells which demon is out.

local _, ns = ...
local L = ns.L
local Kit = LibStub("ForeverKit-1")

local ClassPet = {}
ns.ClassPet = ClassPet

ClassPet.BUTTON = "PermaPetClassPet"
ClassPet.BINDING = "CLICK PermaPetClassPet:LeftButton"

local SHARD = 6265 -- Soul Shard
local BUFF_TIME = 7200 -- Demonic Sacrifice lasts 2 hours on Forever (warcraft.wiki.gg)
local ICON_SIZE = 40

-- The four demons, in the picker's order. ids: their summon spells (the Sayaad is a Succubus or an
-- Incubus); families: what the game calls each pet type in English (others are learned in game);
-- buff: what sacrificing it gives on Forever.
ClassPet.DEMONS = {
	{ key = "imp", name = L["Imp"], ids = { 688 }, families = { "Imp" }, free = true,
		buff = L["+15% Shadow damage"], icon = "Interface\\Icons\\Spell_Shadow_SummonImp" },
	{ key = "voidwalker", name = L["Voidwalker"], ids = { 697 }, families = { "Voidwalker" },
		buff = L["Mana back over time"], icon = "Interface\\Icons\\Spell_Shadow_SummonVoidWalker" },
	{ key = "sayaad", name = L["Sayaad"], ids = { 712, 713, 366222 }, families = { "Succubus", "Incubus", "Sayaad" },
		buff = L["+15% Fire damage"], icon = "Interface\\Icons\\Spell_Shadow_SummonSuccubus" },
	{ key = "felhunter", name = L["Felhunter"], ids = { 691 }, families = { "Felhunter" },
		buff = L["Health back over time"], icon = "Interface\\Icons\\Spell_Shadow_SummonFelHunter" },
}

-- Other spells by ID, with the English name as a fallback.
local SPELLS = {
	sacrifice = { 18788, "Demonic Sacrifice" },
	felDom = { 18708, "Fel Domination" },
	call = { 883, "Call Pet" },
	revive = { 982, "Revive Pet" },
	mend = { 136, "Mend Pet" },
}

-- The sacrifice buffs: Classic's spell IDs, and English names (Classic's and Forever's). The IDs
-- the game really uses are learned the first time you sacrifice.
local BUFF_IDS = { [18789] = true, [18790] = true, [18791] = true, [18792] = true }
local BUFF_NAMES = {
	["Burning Wish"] = true, ["Burning Shadow"] = true, ["Touch of Shadow"] = true, ["Touch of Fire"] = true,
	["Fel Stamina"] = true, ["Fel Energy"] = true,
}

-- The settings (Reset page puts these back). What is learned in game sits in ns.char.classPetSeen.
ClassPet.DEFAULTS = {
	demon = "imp", -- the demon whose buff you want
	keep = "", -- the demon summoned after the sacrifice ("" none; needs Demonic Pact)
	felDom = true, -- Fel Domination first in a fight
	reminder = true, -- the icon while the buff is gone
}

-- What the game showed us: { families = { [demon] = { [family] = true } }, buffs = { [spellID] = true },
-- sacAt = time() of the last sacrifice (0: none since it was cancelled or you died), sacDemon = the
-- demon sacrificed then, point = icon spot }.
local SEEN = { families = {}, buffs = {}, sacAt = 0, sacDemon = "", point = {} }

local button -- the secure button (the key, and the icon)
local mover -- the frame over the icon while it is unlocked
local unlocked = false
local pending = false -- a rebuild asked for during a fight
local lastSummon = nil -- the demon whose summon finished last, to learn its family

-- -------------------------------------------------------------------- reading the game

-- fn(...) under pcall; nil for an error or a secret value.
local function Try(fn, ...)
	if type(fn) ~= "function" then
		return nil
	end
	local ok, value = pcall(fn, ...)
	if not ok then
		return nil
	end
	return Kit.Known(value)
end

-- The player's class file name ("WARLOCK", "HUNTER"...), or nil.
function ClassPet.Class()
	if type(UnitClass) ~= "function" then
		return nil
	end
	local ok, _, file = pcall(UnitClass, "player")
	return ok and Kit.String(file) or nil
end

-- True for a class with a class pet this page knows.
function ClassPet.HasPage(class)
	return class == "WARLOCK" or class == "HUNTER"
end

-- The spellbook's name and icon for the first of ids the player knows (or the English name), or nil.
function ClassPet.Spell(ids, english)
	local S = C_Spell
	if type(S) ~= "table" then
		return nil
	end
	local names = {}
	for _, id in ipairs(ids) do
		names[#names + 1] = Kit.String(Try(S.GetSpellName, id))
	end
	names[#names + 1] = english
	for _, name in ipairs(names) do
		-- Looked up by name, the game only answers for spells in your spellbook.
		local info = Try(S.GetSpellInfo, name)
		if type(info) == "table" then
			return Kit.String(info.name) or name, info.iconID
		end
	end
	return nil
end

-- A named spell from SPELLS: its name and icon when known.
local function Known(key)
	local s = SPELLS[key]
	return ClassPet.Spell({ s[1] }, s[2])
end

-- The demon entry for key (the Imp for anything unknown).
function ClassPet.Demon(key)
	for _, d in ipairs(ClassPet.DEMONS) do
		if d.key == key then
			return d
		end
	end
	return ClassPet.DEMONS[1]
end

-- The demon to keep out after the sacrifice, or nil (none picked, or the sacrificed one).
function ClassPet.KeepDemon()
	local o = ns.char.classPet
	if o.keep == "" or o.keep == o.demon then
		return nil
	end
	return ClassPet.Demon(o.keep)
end

-- The demon's summon spell: name and icon when known.
function ClassPet.Summon(demon)
	return ClassPet.Spell(demon.ids)
end

-- The demon's picture: the game's summon icon, or the classic icon file.
function ClassPet.Icon(demon)
	local S = C_Spell
	local icon = type(S) == "table" and Try(S.GetSpellTexture, demon.ids[1])
	return icon or demon.icon
end

-- Every family name that means this demon: the English ones and those seen in game, sorted.
function ClassPet.Families(demon)
	local set, out = {}, {}
	for _, f in ipairs(demon.families) do
		set[f] = true
	end
	for f in pairs(ns.char.classPetSeen.families[demon.key] or {}) do
		set[f] = true
	end
	for f in pairs(set) do
		out[#out + 1] = f
	end
	table.sort(out)
	return out
end

-- -------------------------------------------------------------------- the macros (pure)

-- The Warlock key's macro. o = { summon, sacrifice, felDom, families, keep, keepFamilies, buffUp }
-- (spell names; families lists). Without the buff: the demon you picked is summoned, and pressed
-- again it is sacrificed. With the buff: the demon to keep out (o.keep, for Demonic Pact) is
-- summoned, or nothing happens, since any other summon would cancel the buff.
function ClassPet.WarlockMacro(o)
	local lines = {}
	-- Nothing when the pet you want is out already.
	local function Stop(families)
		if families and #families > 0 then
			lines[#lines + 1] = "/stopmacro [pet:" .. table.concat(families, "/") .. "]"
		end
	end
	local function Summon(name)
		if o.felDom then
			lines[#lines + 1] = "/cast [combat] " .. o.felDom
		end
		lines[#lines + 1] = "/cast " .. name
	end
	if o.buffUp then
		if not (o.keep and o.sacrifice) then
			return nil
		end
		Stop(o.keepFamilies)
		Summon(o.keep)
		return table.concat(lines, "\n")
	end
	if not o.summon then
		return nil
	end
	if o.sacrifice and o.families and #o.families > 0 then
		lines[#lines + 1] = "/cast [pet:" .. table.concat(o.families, "/") .. "] " .. o.sacrifice
	end
	Stop(o.families)
	Summon(o.summon)
	return table.concat(lines, "\n")
end

-- The Hunter key's macro. o = { call, revive, mend } (names of the spells known).
-- No pet: call it, or revive it when it is dead. Pet out and alive: mend it.
function ClassPet.HunterMacro(o)
	local lines = {}
	if o.call then
		lines[#lines + 1] = "/cast [nopet] " .. o.call
	end
	if o.revive then
		lines[#lines + 1] = "/cast [@pet,dead][nopet] " .. o.revive
	end
	if o.mend then
		lines[#lines + 1] = "/cast [@pet,exists,nodead] " .. o.mend
	end
	return #lines > 0 and table.concat(lines, "\n") or nil
end

-- True when the icon should show. s = { class, reminder, sacrifice, summon, combat, dead, taxi,
-- vehicle, buffUp, unlocked }.
function ClassPet.ShowIcon(s)
	if s.class ~= "WARLOCK" or s.combat then
		return false
	end
	if s.unlocked then
		return true
	end
	return s.reminder == true and s.sacrifice == true and s.summon == true and not s.dead and not s.taxi
		and not s.vehicle and not s.buffUp
end

-- -------------------------------------------------------------------- the buff

-- True when a sacrifice buff is on you (read out of combat), or one was cast less than its
-- duration ago with no summon or death since.
function ClassPet.BuffUp()
	local seen = ns.char.classPetSeen
	local A = C_UnitAuras
	if type(A) == "table" and type(A.GetAuraDataByIndex) == "function" and not Kit.InCombat() then
		for i = 1, 40 do
			local aura = Try(A.GetAuraDataByIndex, "player", i, "HELPFUL")
			if type(aura) ~= "table" then
				break
			end
			local id, name = Kit.Number(aura.spellId), Kit.String(aura.name)
			if (id and (BUFF_IDS[id] or seen.buffs[id])) or (name and BUFF_NAMES[name]) then
				return true
			end
		end
	end
	local now = type(time) == "function" and time() or 0
	return seen.sacAt > 0 and now - seen.sacAt < BUFF_TIME
end

-- Right after a sacrifice: the long buff you cast on yourself that just started is its buff.
local function LearnBuff()
	local A = C_UnitAuras
	if type(A) ~= "table" or Kit.InCombat() then
		return
	end
	local now = GetTime()
	for i = 1, 40 do
		local aura = Try(A.GetAuraDataByIndex, "player", i, "HELPFUL")
		if type(aura) ~= "table" then
			break
		end
		local id = Kit.Number(aura.spellId)
		local duration, ends = Kit.Number(aura.duration), Kit.Number(aura.expirationTime)
		if id and duration and ends and duration >= 1700 and duration <= BUFF_TIME + 60
			and ends - now > duration - 15 and Kit.String(aura.sourceUnit) == "player" then
			ns.char.classPetSeen.buffs[id] = true
		end
	end
end

-- -------------------------------------------------------------------- the button

-- What the key does now, from the spellbook: the macro text and the icon. Nil when nothing fits.
function ClassPet.Plan()
	local class = ClassPet.Class()
	local o = ns.char.classPet
	if class == "WARLOCK" then
		local demon = ClassPet.Demon(o.demon)
		local summon = ClassPet.Summon(demon)
		local sacrifice = Known("sacrifice")
		local felDom = o.felDom ~= false and Known("felDom") or nil
		local keep = ClassPet.KeepDemon()
		local buffUp = sacrifice ~= nil and ClassPet.BuffUp()
		return ClassPet.WarlockMacro({ summon = summon, sacrifice = sacrifice, felDom = felDom,
			families = ClassPet.Families(demon), keep = keep and ClassPet.Summon(keep),
			keepFamilies = keep and ClassPet.Families(keep), buffUp = buffUp }),
			ClassPet.Icon((buffUp and keep) or demon)
	elseif class == "HUNTER" then
		local call, icon = Known("call")
		return ClassPet.HunterMacro({ call = call, revive = Known("revive"), mend = Known("mend") }),
			icon or "Interface\\Icons\\Ability_Hunter_BeastCall"
	end
	return nil
end

-- The icon's tooltip.
local function Tip(self)
	local tip = _G.GameTooltip
	if not tip then
		return
	end
	local demon = ClassPet.Demon(ns.char.classPet.demon)
	tip:SetOwner(self, "ANCHOR_RIGHT")
	tip:AddLine(L["Demonic Sacrifice"])
	tip:AddLine(demon.name .. ": " .. demon.buff, 1, 1, 1)
	if ClassPet.NoShard() then
		tip:AddLine(L["No Soul Shard"], 1, 0.4, 0.4)
	end
	tip:AddLine(L["Click: summon, click again: sacrifice"], 0.7, 0.7, 0.7)
	tip:Show()
end

-- True when the chosen demon needs a Soul Shard and you have none (read out of combat).
function ClassPet.NoShard()
	local demon = ClassPet.Demon(ns.char.classPet.demon)
	if demon.free then
		return false
	end
	local I = C_Item
	local count = type(I) == "table" and Kit.Number(Try(I.GetItemCount, SHARD))
	return count == 0
end

-- Makes the button (once, out of combat). The key clicks it even while it is hidden.
local function Make()
	if button then
		return button
	end
	button = CreateFrame("Button", ClassPet.BUTTON, UIParent, "SecureActionButtonTemplate")
	button:SetSize(ICON_SIZE, ICON_SIZE)
	button:RegisterForClicks("AnyUp")
	-- Acts on release for keys too, so a key, a mouse click and a /click macro all work once.
	button:SetAttribute("useOnKeyDown", false)
	button:SetAttribute("type", "macro")
	button:SetFrameStrata("MEDIUM")
	button:SetClampedToScreen(true)
	button:SetMovable(true)
	button.icon = button:CreateTexture(nil, "ARTWORK")
	button.icon:SetAllPoints()
	button.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
	button:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
	button:SetScript("OnEnter", Tip)
	button:SetScript("OnLeave", function()
		if _G.GameTooltip then
			_G.GameTooltip:Hide()
		end
	end)
	if not Kit.RestorePoint(ns.char.classPetSeen, button, "point") then
		button:SetPoint("CENTER", UIParent, "CENTER", 0, -160)
	end
	button:Hide()
	-- While unlocked, a frame over the icon takes the drag (and the click), so moving it casts nothing.
	mover = CreateFrame("Frame", nil, button)
	mover:SetAllPoints()
	mover:SetFrameLevel(button:GetFrameLevel() + 10)
	Kit.Tex(mover, { 1, 0.82, 0, 0.18 }, "OVERLAY"):SetAllPoints()
	mover:EnableMouse(true)
	mover:RegisterForDrag("LeftButton")
	mover:SetScript("OnDragStart", function()
		if not Kit.InCombat() then
			button:StartMoving()
		end
	end)
	mover:SetScript("OnDragStop", function()
		button:StopMovingOrSizing()
		Kit.SavePoint(ns.char.classPetSeen, button, "point")
	end)
	mover:Hide()
	return button
end

-- Out of combat: sets the key's macro and icon, and shows or hides the icon. In a fight it waits.
function ClassPet.Update()
	if not ns.char or not ClassPet.HasPage(ClassPet.Class()) then
		return
	end
	if Kit.InCombat() then
		pending = true
		return
	end
	pending = false
	local b = Make()
	local text, icon = ClassPet.Plan()
	b:SetAttribute("macrotext", text)
	b.icon:SetTexture(icon)
	local o = ns.char.classPet
	local show = ClassPet.ShowIcon({
		class = ClassPet.Class(),
		reminder = o.reminder ~= false,
		sacrifice = Known("sacrifice") ~= nil,
		summon = ClassPet.Summon(ClassPet.Demon(o.demon)) ~= nil,
		dead = Try(UnitIsDeadOrGhost, "player") == true,
		taxi = Try(UnitOnTaxi, "player") == true,
		vehicle = Try(UnitInVehicle, "player") == true,
		buffUp = ClassPet.BuffUp(),
		unlocked = unlocked,
	})
	b:SetAlpha((ClassPet.NoShard() and not unlocked) and 0.45 or 1)
	mover:SetShown(unlocked)
	b:SetShown(show)
end

-- Unlocks the icon to move it (shown while unlocked), or locks it.
function ClassPet.SetUnlocked(on)
	unlocked = on and true or false
	ClassPet.Update()
end

-- True while the icon is unlocked.
function ClassPet.IsUnlocked()
	return unlocked
end

-- The key the player bound, as the game writes it, or nil.
function ClassPet.BoundKey()
	local key = Try(_G.GetBindingKey, ClassPet.BINDING)
	return type(key) == "string" and key ~= "" and key or nil
end

-- -------------------------------------------------------------------- events

-- The demon whose summon spell has this name, or nil.
local function DemonForSpell(name)
	for _, d in ipairs(ClassPet.DEMONS) do
		if ClassPet.Summon(d) == name then
			return d
		end
	end
	return nil
end

-- Your own finished casts: a summon cancels the buff, a sacrifice starts it.
local function OnCast(_, unit, _, spellID)
	if unit ~= "player" or Kit.IsSecret(spellID) or type(C_Spell) ~= "table" then
		return
	end
	local name = Kit.String(Try(C_Spell.GetSpellName, spellID))
	if not name then
		return
	end
	local seen = ns.char.classPetSeen
	local demon = DemonForSpell(name)
	if demon then
		lastSummon = demon.key
		-- Any summon cancels the buff. With Demonic Pact (a demon to keep out is picked) only a
		-- demon of the sacrificed kind does.
		if ns.char.classPet.keep == "" or demon.key == seen.sacDemon then
			seen.sacAt = 0
		end
		C_Timer.After(0.5, ClassPet.Update)
	elseif name == Known("sacrifice") then
		seen.sacAt = type(time) == "function" and time() or 0
		seen.sacDemon = ns.char.classPet.demon
		C_Timer.After(1, function()
			LearnBuff()
			ClassPet.Update()
		end)
	end
end

-- A new pet: learn what the game calls the demon you just summoned.
local function OnPet(unit)
	if unit ~= "player" or not lastSummon or Kit.InCombat() then
		return
	end
	if not Try(UnitExists, "pet") then
		return
	end
	local family = Kit.String(Try(UnitCreatureFamily, "pet"))
	if family then
		local seen = ns.char.classPetSeen.families
		seen[lastSummon] = seen[lastSummon] or {}
		seen[lastSummon][family] = true
		lastSummon = nil
	end
end

-- At login: saved tables, the button, the events. Nothing for classes without a class pet.
function ClassPet.Setup()
	ns.char.classPet = type(ns.char.classPet) == "table" and ns.char.classPet or {}
	ns.Fill(ns.char.classPet, ClassPet.DEFAULTS)
	ns.char.classPetSeen = type(ns.char.classPetSeen) == "table" and ns.char.classPetSeen or {}
	ns.Fill(ns.char.classPetSeen, SEEN)
	local class = ClassPet.Class()
	if not ClassPet.HasPage(class) then
		return
	end
	_G["BINDING_NAME_" .. ClassPet.BINDING] = class == "WARLOCK" and L["Summon and sacrifice my demon"]
		or L["Call, revive or mend my pet"]
	ns.On("PLAYER_REGEN_DISABLED", function()
		-- The last moment the icon may change before the fight locks it: hide it and lock it.
		unlocked = false
		if button then
			mover:Hide()
			button:Hide()
		end
	end)
	ns.On("PLAYER_REGEN_ENABLED", ClassPet.Update)
	ns.On("UNIT_SPELLCAST_SUCCEEDED", OnCast)
	ns.On("UNIT_PET", function(_, unit)
		OnPet(unit)
		ClassPet.Update()
	end)
	ns.On("PLAYER_DEAD", function()
		ns.char.classPetSeen.sacAt = 0
		ClassPet.Update()
	end)
	ns.On("UNIT_AURA", function(_, unit)
		if unit == "player" then
			ClassPet.Update()
		end
	end)
	for _, event in ipairs({ "PLAYER_ENTERING_WORLD", "PLAYER_ALIVE", "PLAYER_UNGHOST", "SPELLS_CHANGED",
		"BAG_UPDATE_DELAYED", "PLAYER_CONTROL_GAINED" }) do
		ns.On(event, ClassPet.Update)
	end
	ClassPet.Update()
end

-- For tests: whether a rebuild waits for the end of a fight.
function ClassPet.Pending()
	return pending
end
