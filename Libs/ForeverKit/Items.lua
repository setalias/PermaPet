-- ForeverKit items: reads bags, items and the character through whichever API generation the
-- client offers. Every answer is a plain table with secret values removed; a call the client
-- refuses answers nil (or an empty table), never an error.

local _, ns = ...
local Kit = ns.ForeverKitLoading
if not Kit then
	return
end

local Known, Number, String = Kit.Known, Kit.Number, Kit.String

-- A function from a C_ namespace (C_Container.GetContainerNumSlots), or nil.
local function Fn(namespace, name)
	local t = _G[namespace]
	if type(t) == "table" and type(t[name]) == "function" then
		return t[name]
	end
	return nil
end
Kit.Fn = Fn

-- A global function by name, or nil.
local function Global(name)
	local f = _G[name]
	if type(f) == "function" then
		return f
	end
	return nil
end

-- fn(...) under pcall: all its results, or nothing when fn is missing or fails.
local function Try(fn, ...)
	if type(fn) ~= "function" then
		return
	end
	local results = { pcall(fn, ...) }
	if not results[1] then
		return
	end
	return unpack(results, 2, table.maxn(results))
end

-- fn(...) under pcall: its first result if known, else nil.
local function Ask(fn, ...)
	return Known((Try(fn, ...)))
end

-- -------------------------------------------------------------------- bags

-- Bag ids the character carries: the backpack (0), the equipped bags and the reagent bag.
function Kit.CarriedBags()
	local last = Number(NUM_TOTAL_EQUIPPED_BAG_SLOTS) or Number(NUM_BAG_SLOTS) or 4
	local bags = {}
	for bag = 0, last do
		bags[#bags + 1] = bag
	end
	return bags
end

-- How many slots a bag has, 0 when unknown.
function Kit.NumSlots(bag)
	return Number(Try(Fn("C_Container", "GetContainerNumSlots") or Global("GetContainerNumSlots"), bag)) or 0
end

-- Free slots and the bag family (0 = holds anything; other values are profession bags).
function Kit.FreeSlots(bag)
	local free, family = Try(Fn("C_Container", "GetContainerNumFreeSlots") or Global("GetContainerNumFreeSlots"), bag)
	return Number(free), Number(family)
end

-- What sits in one bag slot, or nil when it is empty or the client will not say.
-- { itemID, count, link, quality, icon, isLocked, isBound, hasNoValue }
function Kit.SlotItem(bag, slot)
	local fn = Fn("C_Container", "GetContainerItemInfo")
	if fn then
		local info = Try(fn, bag, slot)
		if type(info) ~= "table" or Kit.IsSecret(info) then
			return nil
		end
		local itemID = Number(info.itemID)
		if not itemID then
			return nil
		end
		return {
			itemID = itemID,
			count = Number(info.stackCount),
			link = String(info.hyperlink),
			quality = Number(info.quality),
			icon = Known(info.iconFileID),
			isLocked = Known(info.isLocked) == true,
			isBound = Known(info.isBound),
			hasNoValue = Known(info.hasNoValue),
		}
	end
	fn = Global("GetContainerItemInfo")
	if not fn then
		return nil
	end
	local icon, count, locked, quality, _, _, link, _, noValue, itemID, bound = Try(fn, bag, slot)
	itemID = Number(itemID)
	if not itemID then
		return nil
	end
	return {
		itemID = itemID,
		count = Number(count),
		link = String(link),
		quality = Number(quality),
		icon = Known(icon),
		isLocked = Known(locked) == true,
		isBound = Known(bound),
		hasNoValue = Known(noValue),
	}
end

-- True when the item in a bag slot belongs to an equipment set, false when not, nil when the
-- client will not say.
function Kit.InEquipmentSet(bag, slot)
	local inSet = Ask(Fn("C_Container", "GetContainerItemEquipmentSetInfo"), bag, slot)
	if inSet == nil then
		return nil
	end
	return inSet == true
end

-- -------------------------------------------------------------------- items

-- An item's icon, or the question mark icon when the client does not say.
function Kit.ItemIcon(itemID)
	return Ask(Fn("C_Item", "GetItemIconByID"), itemID) or "Interface\\Icons\\INV_Misc_QuestionMark"
end

-- The bag family bits of an item (which profession bags take it), 0 when unknown.
function Kit.ItemFamily(itemID)
	return Number(Ask(Fn("C_Item", "GetItemFamily"), itemID)) or 0
end

-- Asks the client to load an item's data. Accepts an item id or a link.
function Kit.RequestItem(item)
	local itemID = type(item) == "number" and item or nil
	if not itemID and type(item) == "string" then
		itemID = tonumber(item:match("item:(%d+)"))
	end
	if itemID then
		Try(Fn("C_Item", "RequestLoadItemDataByID"), itemID)
	end
end

-- Static facts about an item, or nil when the client has not loaded it yet (and then asks for it).
-- { name, quality, itemLevel, reqLevel, typeName, subtypeName, maxStack, equipLoc,
--   sellPrice, classID, subclassID, bindType, isCraftingReagent }
function Kit.ItemFacts(item)
	local name, _, quality, itemLevel, reqLevel, typeName, subtypeName, maxStack, equipLoc, _, sellPrice,
		classID, subclassID, bindType, _, _, isCraftingReagent =
		Try(Fn("C_Item", "GetItemInfo") or Global("GetItemInfo"), item)
	name = String(name)
	if not name then
		Kit.RequestItem(item)
		return nil
	end
	return {
		name = name,
		quality = Number(quality),
		itemLevel = Number(itemLevel),
		reqLevel = Number(reqLevel),
		typeName = String(typeName),
		subtypeName = String(subtypeName),
		maxStack = Number(maxStack),
		equipLoc = String(equipLoc),
		sellPrice = Number(sellPrice),
		classID = Number(classID),
		subclassID = Number(subclassID),
		bindType = Number(bindType),
		isCraftingReagent = Known(isCraftingReagent),
	}
end

-- An item's name: the one given, else the client's, else "item 12345".
function Kit.ItemName(itemID, name)
	if type(name) == "string" and name ~= "" then
		return name
	end
	local facts = Kit.ItemFacts(itemID)
	return (facts and facts.name) or ("item " .. tostring(itemID))
end

-- True for anything that can be worn or wielded (facts from Kit.ItemFacts).
function Kit.Equippable(facts)
	local loc = facts and facts.equipLoc
	return type(loc) == "string" and loc ~= "" and loc ~= "INVTYPE_NON_EQUIP" and loc ~= "INVTYPE_NON_EQUIP_IGNORE"
end

-- True only when the game says plainly that this item's look can still be collected by this
-- character and has not been. Anything the client cannot answer reads false.
function Kit.NewAppearance(link)
	local info = Fn("C_TransmogCollection", "GetItemInfo")
	local has = Fn("C_TransmogCollection", "PlayerHasTransmogByItemInfo")
	if not link or not info or not has then
		return false
	end
	local ok, appearanceID, sourceID = pcall(info, link)
	if not ok or not Number(appearanceID) or not Number(sourceID) then
		return false
	end
	local okHas, owned = pcall(has, link)
	if not okHas or owned ~= false then
		return false
	end
	local can = Fn("C_TransmogCollection", "PlayerCanCollectSource")
	if can then
		local okCan, hasData, canCollect = pcall(can, sourceID)
		if okCan and hasData == true and canCollect == false then
			return false
		end
	end
	return true
end

-- Auctionator's last price for an item and how many days old it is, or nil without a price.
local function AuctionatorPrice(caller, itemID)
	local lib = type(Auctionator) == "table" and type(Auctionator.API) == "table" and Auctionator.API.v1
	if type(lib) ~= "table" then
		return nil
	end
	local priceFn, ageFn, key = lib.GetAuctionPriceByItemID, lib.GetAuctionAgeByItemID, itemID
	if type(priceFn) ~= "function" then
		priceFn, ageFn, key = lib.GetAuctionPriceByItemLink, lib.GetAuctionAgeByItemLink, "item:" .. itemID
	end
	local price = Number(Try(priceFn, caller, key))
	if not price or price <= 0 then
		return nil
	end
	return price, Number(Try(ageFn, caller, key))
end

-- auxForever's latest market price (its global AuxForeverAPI) and how many days old it is.
local function AuxPrice(_, itemID)
	local api = _G.AuxForeverAPI
	if type(api) ~= "table" or type(api.GetLatestPrice) ~= "function" then
		return nil
	end
	local price, age = Try(api.GetLatestPrice, itemID)
	price = Number(price)
	if not price or price <= 0 then
		return nil
	end
	return price, Number(age)
end

-- TradeSkillMaster's market value (DBMarket), or its lowest buyout. TSM does not say how old it is.
local function TSMPrice(_, itemID)
	local api = _G.TSM_API
	if type(api) ~= "table" or type(api.GetCustomPriceValue) ~= "function" then
		return nil
	end
	local key = "i:" .. itemID
	for _, source in ipairs({ "DBMarket", "DBMinBuyout" }) do
		local price = Number(Try(api.GetCustomPriceValue, source, key))
		if price and price > 0 then
			return price, nil
		end
	end
	return nil
end

-- Auctioneer's market value (AucAdvanced.API, also in its community versions). It wants an item
-- link; an item the game has not loaded yet has none, so its number goes instead, and the answer
-- may be missing until the next time. Auctioneer does not say how old it is.
local function AuctioneerPrice(_, itemID)
	local api = type(_G.AucAdvanced) == "table" and _G.AucAdvanced.API
	if type(api) ~= "table" then
		return nil
	end
	local _, link = Try(Fn("C_Item", "GetItemInfo") or Global("GetItemInfo"), itemID)
	local price = Number((Try(api.GetMarketValue, String(link) or itemID)))
	if not price or price <= 0 then
		return nil
	end
	return price, nil
end

-- Auction House DataBase's (AHDB) lowest price in its last scan of your faction's auction house,
-- and how many days old that is. Its price points are { time, lowest, median, listed }.
local function AHDBPrice(_, itemID)
	local db = _G.AuctionDB
	if type(db) ~= "table" or type(db.PlayerHouse) ~= "function" then
		return nil
	end
	local house = Ask(db.PlayerHouse, db)
	local point = house and Ask(db.LastPrice, db, itemID, house)
	local price = type(point) == "table" and Number(point[2])
	if not price or price <= 0 then
		return nil
	end
	local now, seen = Number(Ask(Global("GetServerTime"))), Number(point[1])
	return price, now and seen and math.max(0, math.floor((now - seen) / 86400)) or nil
end

-- The auction addons asked for prices, in order: { name, ask, present }.
Kit.AUCTION_SOURCES = {
	{ name = "Auctionator", ask = AuctionatorPrice, present = function()
		return type(Auctionator) == "table" and type(Auctionator.API) == "table"
	end },
	{ name = "auxForever", ask = AuxPrice, present = function()
		return type(_G.AuxForeverAPI) == "table"
	end },
	{ name = "TradeSkillMaster", ask = TSMPrice, present = function()
		return type(_G.TSM_API) == "table"
	end },
	{ name = "Auctioneer", ask = AuctioneerPrice, present = function()
		return type(_G.AucAdvanced) == "table" and type(_G.AucAdvanced.API) == "table"
	end },
	{ name = "AHDB", ask = AHDBPrice, present = function()
		return type(_G.AuctionDB) == "table" and type(_G.AuctionDB.LastPrice) == "function"
	end },
}

-- The names of the installed auction addons Kit.AuctionPrice asks, in order (may be empty).
function Kit.AuctionSources()
	local out = {}
	for _, source in ipairs(Kit.AUCTION_SOURCES) do
		if source.present() then
			out[#out + 1] = source.name
		end
	end
	return out
end

-- An item's auction price per item and how many days old it is (nil when the addon does not
-- say), from the first installed auction addon that has one, in the order of
-- Kit.AUCTION_SOURCES. nil without any of them or a price. caller is the addon's name, as
-- Auctionator's API asks.
function Kit.AuctionPrice(caller, itemID)
	if type(itemID) ~= "number" then
		return nil
	end
	for _, source in ipairs(Kit.AUCTION_SOURCES) do
		if source.present() then
			local price, age = source.ask(caller, itemID)
			if price then
				return price, age
			end
		end
	end
	return nil
end

-- -------------------------------------------------------------------- the world and the character

-- True inside a dungeon, raid, battleground or arena; false in the open world; nil when unknown.
function Kit.InInstance()
	local inside = Ask(Global("IsInInstance"))
	if inside == nil then
		return nil
	end
	return inside == true
end

-- A quest's title, or nil.
function Kit.QuestTitle(questID)
	return String(Ask(Fn("C_QuestLog", "GetTitleForQuestID"), questID))
end

-- "Name-Realm" for this character, or nil before the game knows the name.
function Kit.CharacterKey()
	local name = String(Ask(Global("UnitName"), "player"))
	if not name or name == "Unknown" then
		return nil
	end
	return name .. "-" .. (String(Ask(Global("GetRealmName"))) or "?")
end

-- Profession skill lines Forever knows.
Kit.PROFESSION_LINES = {
	[129] = "First Aid",
	[164] = "Blacksmithing",
	[165] = "Leatherworking",
	[171] = "Alchemy",
	[182] = "Herbalism",
	[185] = "Cooking",
	[186] = "Mining",
	[197] = "Tailoring",
	[202] = "Engineering",
	[333] = "Enchanting",
	[356] = "Fishing",
	[393] = "Skinning",
	[2944] = "Herbalism (Forever)",
	[2946] = "Mining (Forever)",
	[2947] = "Skinning (Forever)",
}

-- The character's professions: { [skillLine] = { rank, maxRank } }.
function Kit.Skills()
	local fn = Fn("C_SkillInfo", "GetSkillLineInfoByID")
	local skills = {}
	for id in pairs(fn and Kit.PROFESSION_LINES or {}) do
		local info = Try(fn, id)
		if type(info) == "table" and not Kit.IsSecret(info) then
			local rank = Number(info.rank)
			if rank and rank > 0 then
				skills[id] = { rank = rank, maxRank = Number(info.maxRank) }
			end
		end
	end
	return skills
end

-- True when an addon is loaded.
function Kit.IsAddOnLoaded(name)
	return Known(Try(Fn("C_AddOns", "IsAddOnLoaded") or Global("IsAddOnLoaded"), name)) == true
end
