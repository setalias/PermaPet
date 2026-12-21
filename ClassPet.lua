-- Class pets: one key for a Warlock's demon or a Hunter's pet, and an icon that shows out of
-- combat when the pet needs you. Warlock and Hunter each have a power button in the menu.
--
-- Warlock: you pick the Demonic Sacrifice buff you want, which picks the demon that gives it. The
-- key summons that demon; pressed again while it is out, it sacrifices it. With Demonic Pact a
-- third press summons the demon you keep out (picked too). A second pair can be set for dungeons
-- and raids. In a fight Fel Domination goes first. The icon shows while the buff is gone, with
-- your Soul Shard count.
-- Hunter: the key feeds your pet out of combat when it is not happy, calls it, revives it when it
-- is dead, and mends it when it is out. The icon shows while the pet is hungry, gone or dead.
--
-- The key is one secure button (PermaPetClassPet) bound in the game's Key Bindings, and the icon
-- is that same button. Its macro is built out of combat from what is readable then (spell names,
-- the demon families seen, the food in your bags) and works unchanged in a fight: the game's own
-- [pet:...] and [combat] checks decide on the spot.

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
local HAPPY = 3 -- C_PetInfo.GetPetHappiness: 1 unhappy, 2 content, 3 happy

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
	feed = { 6991, "Feed Pet" },
}

-- The sacrifice buffs: Classic's spell IDs, and English names (Classic's and Forever's). The IDs
-- the game really uses are learned the first time you sacrifice.
local BUFF_IDS = { [18789] = true, [18790] = true, [18791] = true, [18792] = true }
local BUFF_NAMES = {
	["Burning Wish"] = true, ["Burning Shadow"] = true, ["Touch of Shadow"] = true, ["Touch of Fire"] = true,
	["Fel Stamina"] = true, ["Fel Energy"] = true,
}

-- The saved tables, one per settings page so "Reset page" touches only its own (ns.char[name]).
ClassPet.TABLES = {
	classPower = { warlock = true, hunter = true }, -- the Warlock and Hunter power buttons
	warlock = {
		demon = "imp", -- the demon whose buff you want
		keep = "", -- the demon summoned after the sacrifice ("" none; needs Demonic Pact)
		felDom = true, -- Fel Domination first in a fight
		reserveOn = false, -- keep Soul Shards for Soulstones, Healthstones and summoning players
		reserve = 2, -- how many: at or below this, demons that cost a shard are not summoned
	},
	warlockDungeon = {
		on = false, -- a second pair in dungeons and raids
		demon = "imp",
		keep = "sayaad",
	},
	warlockIcon = {
		on = true, -- the icon while the buff is gone
		shards = true, -- the Soul Shard count on it
		eui = true, -- EllesmereUI's unlock mode unlocks it too
		scale = 1, -- its size
		snap = true, -- a dragged icon lines up on an invisible grid
		grid = 8, -- the grid's size in pixels
	},
	hunter = {
		feed = true, -- the key feeds a pet that is not happy (out of combat)
		order = "cheap", -- which food first: "cheap" (cheapest that keeps it happy), "level", "stack"
		keepBuff = true, -- never feed food that makes the player Well Fed
		keepOwn = false, -- never feed food the player can eat (only raw food)
	},
	hunterNever = {}, -- [itemID] = { name = name }: food never fed (a list: "Reset page" leaves it)
	hunterIcon = {
		on = true, -- the icon while the pet is hungry, gone or dead
		loyalty = true, -- a tooltip line while the pet is losing loyalty
		eui = true,
		scale = 1,
		snap = true,
		grid = 8,
	},
	-- What the game showed us: families = { [demon] = { [family] = true } }, buffs = { [spellID] = true },
	-- sacAt = time() of the last sacrifice (0: none since it was cancelled or you died), sacDemon =
	-- the demon sacrificed then, point = the icon's spot.
	classPetSeen = { families = {}, buffs = {}, sacAt = 0, sacDemon = "", point = {} },
}

local button -- the secure button (the key, and the icon)
local mover -- the frame over the icon while it is unlocked
local unlocked = false
local euiOpened = false -- unlocked by EllesmereUI's unlock mode (locks again when it closes)
local pending = false -- a rebuild asked for during a fight
local lastSummon = nil -- the demon whose summon finished last, to learn its family
local hunterState = nil -- what the Hunter icon is about: "feed", "hungry", "call", "revive"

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

-- True for a class with a class pet this addon knows.
function ClassPet.HasPage(class)
	return class == "WARLOCK" or class == "HUNTER"
end

-- True while this character's class part is on (its power button).
function ClassPet.On()
	local class = ClassPet.Class()
	local power = ns.char and ns.char.classPower
	if not power or not ClassPet.HasPage(class) then
		return false
	end
	return power[class == "WARLOCK" and "warlock" or "hunter"] ~= false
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
ClassPet.Known = Known

-- The demon entry for key (the Imp for anything unknown).
function ClassPet.Demon(key)
	for _, d in ipairs(ClassPet.DEMONS) do
		if d.key == key then
			return d
		end
	end
	return ClassPet.DEMONS[1]
end

-- True inside a dungeon or a raid.
local function InDungeon()
	if type(IsInInstance) ~= "function" then
		return false
	end
	local ok, inside, kind = pcall(IsInInstance)
	return ok and Kit.Known(inside) == true and (kind == "party" or kind == "raid")
end

-- The pair in use now: the dungeon pair inside dungeons and raids (when on), else the main one.
-- Returns the demon to sacrifice and the demon to keep out (nil: none, or the same kind).
function ClassPet.Pair(dungeon)
	local w, d = ns.char.warlock, ns.char.warlockDungeon
	if dungeon == nil then
		dungeon = InDungeon()
	end
	local src = (dungeon and d.on) and d or w
	local demon = ClassPet.Demon(src.demon)
	local keep = (src.keep ~= "" and src.keep ~= src.demon) and ClassPet.Demon(src.keep) or nil
	return demon, keep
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

-- Soul Shards in your bags (read out of combat), or nil.
function ClassPet.Shards()
	local I = C_Item
	return type(I) == "table" and Kit.Number(Try(I.GetItemCount, SHARD)) or nil
end

-- True when the demon to sacrifice needs a Soul Shard and you have none.
function ClassPet.NoShard()
	local demon = ClassPet.Pair()
	return not demon.free and ClassPet.Shards() == 0
end

-- True when summoning demon would dip into the Soul Shards the player keeps for other spells
-- (the Imp is free). Unknown shard counts never hold a summon back.
function ClassPet.Reserved(demon)
	local w = ns.char.warlock
	if not demon or demon.free or not w.reserveOn then
		return false
	end
	local shards = ClassPet.Shards()
	return shards ~= nil and shards > 0 and shards <= (tonumber(w.reserve) or 2)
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
		-- Nothing to summon (shards kept for other spells): an out demon can still be sacrificed.
		if o.sacrifice and o.families and #o.families > 0 then
			return "/cast [pet:" .. table.concat(o.families, "/") .. "] " .. o.sacrifice
		end
		return nil
	end
	if o.sacrifice and o.families and #o.families > 0 then
		lines[#lines + 1] = "/cast [pet:" .. table.concat(o.families, "/") .. "] " .. o.sacrifice
	end
	Stop(o.families)
	Summon(o.summon)
	return table.concat(lines, "\n")
end

-- The Hunter key's macro. o = { call, revive, mend, feed, food } (names known; food an item
-- name, only when the pet is out and not happy). Out of combat a hungry pet is fed. No pet: call
-- it, or revive it when it is dead. Pet out and alive: mend it.
function ClassPet.HunterMacro(o)
	local lines = {}
	if o.feed and o.food then
		local cond = "[nocombat,@pet,exists,nodead]"
		lines[#lines + 1] = "/cast " .. cond .. " " .. o.feed
		lines[#lines + 1] = "/use " .. cond .. " " .. o.food
		lines[#lines + 1] = "/stopmacro " .. cond
	end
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

-- True when the icon should show. s = { class, on, icon, sacrifice, summon, combat, dead, taxi,
-- vehicle, buffUp, unlocked, hunterState }.
function ClassPet.ShowIcon(s)
	if not ClassPet.HasPage(s.class) or s.combat or not s.on then
		return false
	end
	if s.unlocked then
		return true
	end
	if not s.icon or s.dead or s.taxi or s.vehicle then
		return false
	end
	if s.class == "HUNTER" then
		return s.hunterState ~= nil
	end
	return s.sacrifice == true and s.summon == true and not s.buffUp
end

-- -------------------------------------------------------------------- the buff

-- True when a sacrifice buff is on you (read out of combat), or one was cast less than its
-- duration ago with nothing since that ends it.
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

-- -------------------------------------------------------------------- the Hunter's pet

-- The pet's happiness (1 unhappy, 2 content, 3 happy) and loyalty rate (below 0: losing), or nil.
function ClassPet.Happiness()
	local P = C_PetInfo
	if type(P) ~= "table" or type(P.GetPetHappiness) ~= "function" then
		return nil
	end
	local ok, happiness, _, loyaltyRate = pcall(P.GetPetHappiness)
	if not ok then
		return nil
	end
	return Kit.Number(happiness), Kit.Number(loyaltyRate)
end

-- Feed Pet's eating buff on the pet (Classic's spell ID and English name; other languages are
-- learned by ID).
local EATING_IDS = { [1539] = true }
local EATING_NAMES = { ["Feed Pet Effect"] = true }

-- True while the pet is eating (out of combat): feeding again then only wastes food.
function ClassPet.PetEating()
	local A = C_UnitAuras
	if type(A) ~= "table" or type(A.GetAuraDataByIndex) ~= "function" or Kit.InCombat() then
		return false
	end
	for i = 1, 40 do
		local aura = Try(A.GetAuraDataByIndex, "pet", i, "HELPFUL")
		if type(aura) ~= "table" then
			break
		end
		local id, name = Kit.Number(aura.spellId), Kit.String(aura.name)
		if (id and EATING_IDS[id]) or (name and EATING_NAMES[name]) then
			return true
		end
	end
	return false
end

-- How far below the pet's level a food may be and still give full happiness (classic: food more
-- than 10 levels lower gives about half, 20 lower a quarter, 30 lower none). UNVERIFIED on Forever.
ClassPet.FULL_GAP = 10

-- True when food keeps a pet of petLevel fully happy (unknown levels count as yes).
function ClassPet.FullFood(food, petLevel)
	return not petLevel or not food.level or food.level <= 0 or petLevel - food.level <= ClassPet.FULL_GAP
end

-- The food to feed from foods ({ itemID, name, level, count, price }), pure. order "cheap": the
-- cheapest that keeps the pet happy; "level": the highest level; "stack": the biggest stack that
-- keeps it happy. When none keeps it happy, the highest level. nil when foods is empty.
function ClassPet.PickFood(foods, petLevel, order)
	local full = {}
	for _, f in ipairs(foods) do
		if ClassPet.FullFood(f, petLevel) then
			full[#full + 1] = f
		end
	end
	local function Better(a, b)
		if order == "cheap" then
			local pa, pb = a.price or math.huge, b.price or math.huge
			if pa ~= pb then
				return pa < pb
			end
			if (a.level or 0) ~= (b.level or 0) then
				return (a.level or 0) < (b.level or 0)
			end
		elseif order == "stack" and (a.count or 0) ~= (b.count or 0) then
			return (a.count or 0) > (b.count or 0)
		end
		if (a.level or 0) ~= (b.level or 0) then
			return (a.level or 0) > (b.level or 0)
		end
		return (a.count or 0) > (b.count or 0)
	end
	local list = (order ~= "level" and #full > 0) and full or foods
	if list == foods and order ~= "level" then
		order = "level" -- nothing keeps it happy: the best there is
	end
	local best
	for _, f in ipairs(list) do
		if not best or Better(f, best) then
			best = f
		end
	end
	return best
end

local buffFood = {} -- [itemID] = true/false: its tooltip says it makes you Well Fed

-- True when the item's tooltip says it makes you Well Fed (remembered per item).
local function IsBuffFood(itemID)
	if buffFood[itemID] == nil then
		local T, found = C_TooltipInfo, false
		local data = type(T) == "table" and type(T.GetItemByID) == "function" and Try(T.GetItemByID, itemID) or nil
		local needle = L["well fed"]:lower()
		for _, line in ipairs(type(data) == "table" and type(data.lines) == "table" and data.lines or {}) do
			local text = type(line) == "table" and Kit.String(line.leftText)
			if text and text:lower():find(needle, 1, true) then
				found = true
			end
		end
		buffFood[itemID] = found
	end
	return buffFood[itemID]
end

-- Every food in the bags this pet eats, minus the ones the settings keep from it:
-- { { itemID, name, icon, level, count, price } }. Out of combat.
function ClassPet.Foods()
	local P, I = C_PetInfo, C_Item
	if type(P) ~= "table" or type(P.CanPetEatItem) ~= "function" or type(I) ~= "table" then
		return {}
	end
	local settings, never = ns.char.hunter, ns.char.hunterNever
	local out, seen = {}, {}
	for _, bag in ipairs(Kit.CarriedBags()) do
		for slot = 1, Kit.NumSlots(bag) do
			local item = Kit.SlotItem(bag, slot)
			if item and not seen[item.itemID] then
				seen[item.itemID] = true
				if Try(P.CanPetEatItem, item.itemID) == true and not never[item.itemID] then
					local name = Kit.String(Try(I.GetItemNameByID, item.itemID))
					local ok, _, _, _, level, _, _, _, _, _, _, price, classID = pcall(I.GetItemInfo, item.itemID)
					local own = ok and Kit.Number(classID) == 0 -- food and drink: the player can eat it
					local keep = (settings.keepOwn and own) or (settings.keepBuff ~= false and IsBuffFood(item.itemID))
					if name and not keep then
						out[#out + 1] = { itemID = item.itemID, name = name, icon = item.icon,
							level = ok and Kit.Number(level) or 0, price = ok and Kit.Number(price) or nil,
							count = Kit.Number(Try(I.GetItemCount, item.itemID)) or item.count or 1 }
					end
				end
			end
		end
	end
	return out
end

-- Every food in the bags this pet eats, the Never feed list ignored (for the menu's picker).
function ClassPet.EdibleInBags()
	local P = C_PetInfo
	local out, seen = {}, {}
	if type(P) ~= "table" or type(P.CanPetEatItem) ~= "function" then
		return out
	end
	for _, bag in ipairs(Kit.CarriedBags()) do
		for slot = 1, Kit.NumSlots(bag) do
			local item = Kit.SlotItem(bag, slot)
			if item and not seen[item.itemID] and Try(P.CanPetEatItem, item.itemID) == true then
				seen[item.itemID] = true
				local name = Kit.String(Try(C_Item.GetItemNameByID, item.itemID))
				if name then
					out[#out + 1] = { itemID = item.itemID, name = name }
				end
			end
		end
	end
	table.sort(out, function(a, b)
		return a.name < b.name
	end)
	return out
end

-- The food the keybind feeds next, or nil (none in the bags, or all kept from the pet).
function ClassPet.Food()
	local petLevel = Kit.Number(Try(_G.UnitLevel, "pet"))
	return ClassPet.PickFood(ClassPet.Foods(), petLevel and petLevel > 0 and petLevel or nil,
		ns.char.hunter.order or "cheap")
end

-- What the Hunter icon is about (pure): "revive" (the pet is dead), "call" (no pet out), "feed"
-- (out and not happy, with food), "hungry" (not happy, no food), or nil (all is well, or it is
-- eating right now). "revive" and "call" only once you know Revive Pet and Call Pet (a Hunter
-- below level 10 has no pet yet). s = { petOut, petDead, happiness, food, eating, canCall, canRevive }.
function ClassPet.HunterNeed(s)
	if s.petDead then
		return s.canRevive and "revive" or nil
	elseif not s.petOut then
		return s.canCall and "call" or nil
	elseif s.happiness and s.happiness < HAPPY and not s.eating then
		return s.food and "feed" or "hungry"
	end
	return nil
end

-- -------------------------------------------------------------------- the button

-- What the key does now, from the spellbook: the macro text and the icon. Nil when nothing fits.
function ClassPet.Plan()
	local class = ClassPet.Class()
	if not ClassPet.On() then
		return nil
	end
	if class == "WARLOCK" then
		local demon, keep = ClassPet.Pair()
		local sacrifice = Known("sacrifice")
		local felDom = ns.char.warlock.felDom ~= false and Known("felDom") or nil
		local buffUp = sacrifice ~= nil and ClassPet.BuffUp()
		local summon = not ClassPet.Reserved(demon) and ClassPet.Summon(demon) or nil
		if keep and ClassPet.Reserved(keep) then
			keep = nil
		end
		return ClassPet.WarlockMacro({ summon = summon, sacrifice = sacrifice, felDom = felDom,
			families = ClassPet.Families(demon), keep = keep and ClassPet.Summon(keep),
			keepFamilies = keep and ClassPet.Families(keep), buffUp = buffUp }),
			ClassPet.Icon((buffUp and keep) or demon)
	end
	local call, callIcon = Known("call")
	local feed, feedIcon = nil, nil
	if ns.char.hunter.feed ~= false then
		feed, feedIcon = Known("feed")
	end
	local food = feed and hunterState == "feed" and ClassPet.food or nil
	local text = ClassPet.HunterMacro({ call = call, revive = Known("revive"), mend = Known("mend"), feed = feed,
		food = food and food.name })
	local icon = callIcon or "Interface\\Icons\\Ability_Hunter_BeastCall"
	if hunterState == "revive" then
		local _, reviveIcon = Known("revive")
		icon = reviveIcon or icon
	elseif hunterState == "feed" or hunterState == "hungry" then
		icon = (food and food.icon) or feedIcon or icon
	end
	return text, icon
end

-- The Hunter's line on the icon's tooltip for each need.
local HUNTER_TIPS = {
	feed = L["Your pet is hungry. Click to feed it."],
	hungry = L["Your pet is hungry, and you have no food it eats."],
	call = L["No pet out. Click to call it."],
	revive = L["Your pet is dead. Click to revive it."],
}

-- The icon's tooltip.
local function Tip(self)
	local tip = _G.GameTooltip
	if not tip then
		return
	end
	tip:SetOwner(self, "ANCHOR_RIGHT")
	if ClassPet.Class() == "WARLOCK" then
		local demon = ClassPet.Pair()
		tip:AddLine(L["Demonic Sacrifice"])
		tip:AddLine(demon.name .. ": " .. demon.buff, 1, 1, 1)
		if ClassPet.NoShard() then
			tip:AddLine(L["No Soul Shard"], 1, 0.4, 0.4)
		elseif ClassPet.Reserved(demon) then
			tip:AddLine(L["Keeping your last %d Soul Shards for other spells."]:format(ns.char.warlock.reserve or 2),
				1, 0.4, 0.4)
		end
		tip:AddLine(L["Click: summon, click again: sacrifice"], 0.7, 0.7, 0.7)
	else
		tip:AddLine(L["Your pet"])
		if hunterState then
			tip:AddLine(HUNTER_TIPS[hunterState], 1, 1, 1)
		end
		local food = ClassPet.food
		if hunterState == "feed" and food then
			tip:AddLine(food.name, 0.7, 0.7, 0.7)
		end
		local _, rate = ClassPet.Happiness()
		if ns.char.hunterIcon.loyalty ~= false and rate and rate < 0 then
			tip:AddLine(L["Losing loyalty"], 1, 0.4, 0.4)
		end
	end
	if unlocked then
		tip:AddLine(L["Drag to move."], 0.7, 0.7, 0.7)
	end
	tip:Show()
end

-- Hides the game tooltip.
local function HideTip()
	if _G.GameTooltip then
		_G.GameTooltip:Hide()
	end
end

-- The icon settings of this character's class.
local function IconDB()
	return ClassPet.Class() == "WARLOCK" and ns.char.warlockIcon or ns.char.hunterIcon
end

-- Lines a frame you just dropped up on an invisible grid (the icon's grid size, measured from
-- the middle of the screen) and anchors it at the screen's center.
local function Snap(f)
	local db = IconDB()
	if not (db and db.snap ~= false and f.GetCenter) then
		return
	end
	local cx, cy = f:GetCenter()
	local ux, uy = UIParent:GetCenter()
	if not (cx and cy and ux and uy) then
		return
	end
	local scale = f:GetEffectiveScale() / UIParent:GetEffectiveScale()
	local g = math.max(2, tonumber(db.grid) or 8)
	local dx = math.floor((cx * scale - ux) / g + 0.5) * g
	local dy = math.floor((cy * scale - uy) / g + 0.5) * g
	f:ClearAllPoints()
	f:SetPoint("CENTER", UIParent, "CENTER", dx / scale, dy / scale)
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
	button.count = button:CreateFontString(nil, "OVERLAY")
	button.count:SetFont(_G.STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", 12, "OUTLINE")
	button.count:SetPoint("BOTTOMRIGHT", -2, 2)
	button.count:SetTextColor(1, 0.86, 0.35)
	button:SetScript("OnEnter", Tip)
	button:SetScript("OnLeave", HideTip)
	button:Hide()
	-- While unlocked, a frame over the icon takes the drag (and the click), so moving it casts nothing.
	mover = CreateFrame("Frame", nil, button)
	mover:SetAllPoints()
	mover:SetFrameLevel(button:GetFrameLevel() + 10)
	Kit.Tex(mover, { 1, 0.82, 0, 0.18 }, "OVERLAY"):SetAllPoints()
	-- Its name under it on a soft dark plate, so you know what you are dragging.
	local plate = CreateFrame("Frame", nil, mover)
	plate:SetPoint("TOP", mover, "BOTTOM", 0, -2)
	plate:SetSize(ICON_SIZE + 24, 16)
	Kit.Tex(plate, { 0, 0, 0, 0.6 }, "BACKGROUND"):SetAllPoints()
	mover.label = Kit.Text(plate, 11, Kit.COLORS.text)
	mover.label:SetPoint("CENTER")
	mover:EnableMouse(true)
	mover:RegisterForDrag("LeftButton")
	mover:SetScript("OnEnter", function()
		Tip(button)
	end)
	mover:SetScript("OnLeave", HideTip)
	mover:SetScript("OnDragStart", function()
		if not Kit.InCombat() then
			button:StartMoving()
		end
	end)
	mover:SetScript("OnDragStop", function()
		button:StopMovingOrSizing()
		Snap(button)
		Kit.SavePoint(ns.char.classPetSeen, button, "point")
	end)
	mover:Hide()
	ClassPet.PlaceIcon()
	return button
end

-- Puts the icon at its saved spot, or the default one under the middle of the screen.
function ClassPet.PlaceIcon()
	if not button or Kit.InCombat() then
		return
	end
	if not Kit.RestorePoint(ns.char.classPetSeen, button, "point") then
		button:ClearAllPoints()
		button:SetPoint("CENTER", UIParent, "CENTER", 0, -160)
	end
end

-- Moves the icon back to its default spot.
function ClassPet.ResetSpot()
	ns.char.classPetSeen.point = {}
	ClassPet.PlaceIcon()
end

-- The Hunter's pet now (out of combat): sets hunterState and ClassPet.food.
local function ReadHunterPet()
	hunterState, ClassPet.food = nil, nil
	if ClassPet.Class() ~= "HUNTER" or not ClassPet.On() then
		return
	end
	local happiness = ClassPet.Happiness()
	local petOut = Try(UnitExists, "pet") == true
	if petOut and happiness and happiness < HAPPY then
		ClassPet.food = ClassPet.Food()
	end
	hunterState = ClassPet.HunterNeed({ petOut = petOut, petDead = petOut and Try(UnitIsDead, "pet") == true,
		happiness = happiness, food = ClassPet.food,
		eating = petOut and happiness and happiness < HAPPY and ClassPet.PetEating(),
		canCall = Known("call") ~= nil, canRevive = Known("revive") ~= nil })
	if (hunterState == "feed" or hunterState == "hungry") and ns.char.hunter.feed == false then
		hunterState = nil
	end
end

-- Out of combat: sets the key's macro and icon, and shows or hides the icon. In a fight it waits.
function ClassPet.Update()
	local class = ClassPet.Class()
	if not ns.char or not ClassPet.HasPage(class) then
		return
	end
	if Kit.InCombat() then
		pending = true
		return
	end
	pending = false
	local b = Make()
	ReadHunterPet()
	local text, icon = ClassPet.Plan()
	b:SetAttribute("macrotext", text)
	b.icon:SetTexture(icon or "Interface\\Icons\\INV_Misc_QuestionMark")
	local warlock = class == "WARLOCK"
	local demon = warlock and ClassPet.Pair() or nil
	local show = ClassPet.ShowIcon({
		class = class,
		on = ClassPet.On(),
		icon = IconDB().on ~= false,
		sacrifice = Known("sacrifice") ~= nil,
		summon = demon ~= nil and ClassPet.Summon(demon) ~= nil,
		dead = Try(UnitIsDeadOrGhost, "player") == true,
		taxi = Try(UnitOnTaxi, "player") == true,
		vehicle = Try(UnitInVehicle, "player") == true,
		buffUp = warlock and ClassPet.BuffUp(),
		unlocked = unlocked,
		hunterState = hunterState,
	})
	local dim = (warlock and (ClassPet.NoShard() or ClassPet.Reserved(demon))) or hunterState == "hungry"
	b:SetAlpha((dim and not unlocked) and 0.45 or 1)
	local shards = warlock and ns.char.warlockIcon.shards ~= false and ClassPet.Shards() or nil
	b.count:SetText(shards and tostring(shards) or "")
	b:SetScale(math.max(0.5, math.min(2.5, tonumber(IconDB().scale) or 1)))
	mover.label:SetText(warlock and L["demon"] or L["pet"])
	mover:SetShown(unlocked)
	b:SetShown(show)
end

-- Unlocks the icon to move it (shown while unlocked), or locks it. Out of combat only.
function ClassPet.SetUnlocked(on)
	if Kit.InCombat() then
		return
	end
	unlocked = on and true or false
	if not unlocked then
		euiOpened = false
	end
	ClassPet.Update()
	if ns.Settings and ns.Settings.SyncLock then
		ns.Settings.SyncLock()
	end
end

-- True while the icon is unlocked.
function ClassPet.IsUnlocked()
	return unlocked
end

-- EllesmereUI's unlock mode opened (active) or closed: unlock the icon with it, and lock it again
-- when it closes, unless it was already unlocked by hand.
function ClassPet.EllesmereUnlock(active)
	if not ns.char or not ClassPet.HasPage(ClassPet.Class()) or IconDB().eui == false or Kit.InCombat() then
		return
	end
	if active and not unlocked then
		ClassPet.SetUnlocked(true)
		euiOpened = true
	elseif not active and euiOpened then
		ClassPet.SetUnlocked(false)
	end
end

-- The key the player bound, as the game writes it, or nil.
function ClassPet.BoundKey()
	local key = Try(_G.GetBindingKey, ClassPet.BINDING)
	return type(key) == "string" and key ~= "" and key or nil
end

-- Binds key ("SHIFT-F") to the class pet keybind, or with nil clears it, and saves the game's
-- bindings. Its old keys let go of it. Out of combat only. Returns true when it was done.
function ClassPet.SetKey(key)
	local get, set = _G.GetBindingKey, _G.SetBinding
	if Kit.InCombat() or type(get) ~= "function" or type(set) ~= "function" then
		return false
	end
	local ok, key1, key2 = pcall(get, ClassPet.BINDING)
	for _, old in ipairs(ok and { key1, key2 } or {}) do
		if type(old) == "string" and old ~= "" then
			pcall(set, old)
		end
	end
	if key then
		pcall(set, key, ClassPet.BINDING)
	end
	if type(_G.SaveBindings) == "function" and type(_G.GetCurrentBindingSet) == "function" then
		pcall(_G.SaveBindings, _G.GetCurrentBindingSet())
	end
	return true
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

-- Your own finished casts: a summon cancels the buff, a sacrifice starts it, a feeding changes
-- the pet's mood.
local function OnCast(_, unit, _, spellID)
	if unit ~= "player" or Kit.IsSecret(spellID) or type(C_Spell) ~= "table" then
		return
	end
	local name = Kit.String(Try(C_Spell.GetSpellName, spellID))
	if not name then
		return
	end
	local seen = ns.char.classPetSeen
	local demon = ClassPet.Class() == "WARLOCK" and DemonForSpell(name) or nil
	if demon then
		lastSummon = demon.key
		-- Any summon cancels the buff. With Demonic Pact (a demon to keep out is picked) only a
		-- demon of the sacrificed kind does.
		local _, keep = ClassPet.Pair()
		if not keep or demon.key == seen.sacDemon then
			seen.sacAt = 0
		end
		C_Timer.After(0.5, ClassPet.Update)
	elseif name == Known("sacrifice") then
		seen.sacAt = type(time) == "function" and time() or 0
		seen.sacDemon = ClassPet.Pair().key
		C_Timer.After(1, function()
			LearnBuff()
			ClassPet.Update()
		end)
	elseif name == Known("feed") then
		C_Timer.After(1, ClassPet.Update)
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

-- Fills ns.char's class pet tables, and moves the settings of the first test builds (one
-- classPet table) into them once.
function ClassPet.InitDB()
	local char = ns.char
	local old = type(char.classPet) == "table" and char.classPet or nil
	local fresh = type(char.warlock) ~= "table"
	for name, defaults in pairs(ClassPet.TABLES) do
		char[name] = type(char[name]) == "table" and char[name] or {}
		ns.Fill(char[name], defaults)
	end
	if old and fresh and old.demon then
		char.warlock.demon = old.demon
		char.warlock.keep = type(old.keep) == "string" and old.keep or ""
		char.warlock.felDom = old.felDom ~= false
		char.warlockIcon.on = old.reminder ~= false
	end
	char.classPet = nil
end

-- At login: saved tables, the button, the events. Nothing for classes without a class pet.
function ClassPet.Setup()
	ClassPet.InitDB()
	local class = ClassPet.Class()
	if not ClassPet.HasPage(class) then
		return
	end
	_G["BINDING_NAME_" .. ClassPet.BINDING] = class == "WARLOCK" and L["Summon and sacrifice my demon"]
		or L["Feed, call, revive or mend my pet"]
	ns.On("PLAYER_REGEN_DISABLED", function()
		-- The last moment the icon may change before the fight locks it: hide it and lock it.
		unlocked, euiOpened = false, false
		if button then
			mover:Hide()
			button:Hide()
		end
		if ns.Settings and ns.Settings.SyncLock then
			ns.Settings.SyncLock()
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
	for _, event in ipairs({ "UNIT_AURA", "UNIT_HAPPINESS", "UNIT_HEALTH" }) do
		ns.On(event, function(_, unit)
			-- Health only matters for the pet (dead or not); the player's changes all the time.
			if unit == "pet" or (unit == "player" and event ~= "UNIT_HEALTH") then
				ClassPet.Update()
			end
		end)
	end
	for _, event in ipairs({ "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA", "PLAYER_ALIVE", "PLAYER_UNGHOST",
		"SPELLS_CHANGED", "BAG_UPDATE_DELAYED", "PLAYER_CONTROL_GAINED" }) do
		ns.On(event, ClassPet.Update)
	end
	local eui = _G.EllesmereUI
	if type(eui) == "table" and type(eui.RegisterUnlockModeListener) == "function" then
		pcall(eui.RegisterUnlockModeListener, eui, "PermaPet", ClassPet.EllesmereUnlock)
	end
	ClassPet.Update()
end

-- For tests: whether a rebuild waits for the end of a fight.
function ClassPet.Pending()
	return pending
end
