-- The pet journal: the companion pets you own, the one out now, summon and dismiss.
-- Forever has the classic pet journal (C_PetJournal with pet GUIDs, no pet battles). Pets are
-- read by GUID (GetOwnedPetIDs), so the journal window's search and filters never matter.

local _, ns = ...

local Pets = {}
ns.Pets = Pets

local cache -- sorted list of owned, summonable pets; nil when the journal changed

-- -------------------------------------------------------------------- reading

-- Everything known about one pet: { guid, species, name, icon, starred }, or nil.
function Pets.Info(guid)
	if type(guid) ~= "string" or guid == "" then
		return nil
	end
	local PJ = C_PetJournal
	if PJ.GetPetInfoTableByPetID then
		local ok, info = pcall(PJ.GetPetInfoTableByPetID, guid)
		if ok and type(info) == "table" and info.speciesID then
			local name = ns.String(info.customName) or ns.String(info.name)
			return { guid = guid, species = info.speciesID, name = name or "?", icon = info.icon,
				starred = info.isFavorite == true }
		end
	end
	if PJ.GetPetInfoByPetID then
		local ok, species, customName, _, _, _, _, starred, name, icon = pcall(PJ.GetPetInfoByPetID, guid)
		if ok and species then
			return { guid = guid, species = species, name = ns.String(customName) or ns.String(name) or "?",
				icon = icon, starred = starred == true }
		end
	end
	return nil
end

-- True when this pet can come out now (not revoked, not the other faction's...).
function Pets.Summonable(guid)
	local PJ = C_PetJournal
	if not PJ.PetIsSummonable then
		return true
	end
	local ok, yes = pcall(PJ.PetIsSummonable, guid)
	return ok and yes == true
end

-- Every pet you own that can be summoned, sorted by name. Kept until the journal changes.
function Pets.Owned()
	if cache then
		return cache
	end
	local list = {}
	local ok, ids = pcall(C_PetJournal.GetOwnedPetIDs)
	if ok and type(ids) == "table" then
		for _, guid in ipairs(ids) do
			local info = Pets.Info(guid)
			if info and Pets.Summonable(guid) then
				list[#list + 1] = info
			end
		end
	end
	table.sort(list, function(a, b)
		if a.name ~= b.name then
			return a.name < b.name
		end
		return a.guid < b.guid
	end)
	-- An empty answer right after login can mean the journal is not loaded yet: ask again next time.
	if #list > 0 then
		cache = list
	end
	return list
end

-- The owned pet with this GUID, else another copy of the same species, else nil.
function Pets.Find(guid, species)
	local sameSpecies
	for _, p in ipairs(Pets.Owned()) do
		if p.guid == guid then
			return p
		end
		if not sameSpecies and species and species ~= 0 and p.species == species then
			sameSpecies = p
		end
	end
	return sameSpecies
end

-- The GUID of the pet out now, or nil.
function Pets.Summoned()
	local ok, guid = pcall(C_PetJournal.GetSummonedPetGUID)
	if ok and type(guid) == "string" and guid ~= "" and not ns.IsSecret(guid) then
		return guid
	end
	return nil
end

-- -------------------------------------------------------------------- acting

Pets.busyUntil = 0 -- our own summon or dismiss is on its way until then (GetTime)
Pets.asked = nil -- the GUID it asked for (nil: a dismiss)

-- True while our last summon or dismiss has not shown yet (out is the GUID out now).
function Pets.Busy(out)
	return GetTime() < Pets.busyUntil and out ~= Pets.asked
end

-- Brings out this pet. Returns true when the game took the order.
function Pets.Summon(guid)
	Pets.ours = true
	Pets.asked = guid
	local ok, err = pcall(C_PetJournal.SummonPetByGUID, guid)
	Pets.ours = false
	Pets.busyUntil = GetTime() + 2
	if not ok then
		ns.Fault("summon: " .. tostring(err))
	end
	return ok
end

-- Puts the pet out now away.
function Pets.Dismiss()
	local guid = Pets.Summoned()
	if not guid then
		return
	end
	Pets.ours = true
	Pets.asked = nil
	local ok, err
	if C_PetJournal.DismissSummonedPet then
		ok, err = pcall(C_PetJournal.DismissSummonedPet, guid)
	else
		ok, err = pcall(C_PetJournal.SummonPetByGUID, guid) -- the pet out: summoning it again puts it away
	end
	Pets.ours = false
	Pets.busyUntil = GetTime() + 2
	if not ok then
		ns.Fault("dismiss: " .. tostring(err))
	end
end

-- -------------------------------------------------------------------- setup

-- Watches the journal, and tells the keeper when you put a pet away yourself (the journal's
-- Dismiss button, clicking the pet that is out, another addon).
function Pets.Setup()
	ns.On("PET_JOURNAL_LIST_UPDATE", function()
		cache = nil
	end)
	ns.On("NEW_PET_ADDED", function()
		cache = nil
	end)
	ns.On("PET_JOURNAL_PET_DELETED", function()
		cache = nil
	end)
	local PJ = C_PetJournal
	if PJ.DismissSummonedPet then
		hooksecurefunc(PJ, "DismissSummonedPet", function()
			if not Pets.ours then
				ns.Keeper.PlayerDismissed()
			end
		end)
	end
	hooksecurefunc(PJ, "SummonPetByGUID", function(guid)
		if Pets.ours then
			return
		end
		-- Summoning the pet that is out puts it away; any other comes out.
		-- (The game may already show it gone, so the pet seen out at the last look counts too.)
		if guid and (guid == Pets.Summoned() or guid == ns.Keeper.state.lastSeen) then
			ns.Keeper.PlayerDismissed()
		else
			ns.Keeper.PlayerSummoned(guid)
		end
	end)
	if PJ.SummonRandomPet then
		hooksecurefunc(PJ, "SummonRandomPet", function()
			if not Pets.ours then
				ns.Keeper.PlayerSummoned(nil)
			end
		end)
	end
end
