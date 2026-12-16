-- Keeps a companion pet out. Once a second (and right after the events that matter) it looks:
-- is a pet out, and is now a safe moment to summon one? The moment is safe when you are alive,
-- out of combat, on your feet (not mounted, on a flight path or in a vehicle), not casting,
-- eating or drinking, and not stealthed. The pet that comes back is the one the mode wants.
--
-- A pet you put away yourself stays away until you change zones or summon one.

local _, ns = ...

local Keeper = {}
ns.Keeper = Keeper

Keeper.MODES = { "last", "favorite", "all", "picks", "starred" }
local RANDOM = { all = true, picks = true, starred = true }

local POLL = 1 -- seconds between looks
local SETTLE = 3 -- seconds to wait after a loading screen (the journal fills in)
local TRIES = 3 -- failed summons in a row before a longer pause
local BACKOFF = 20 -- that pause, in seconds

-- What happened since the last look.
local state = {
	paused = false, -- you put the pet away yourself
	swap = false, -- a new pet is wanted even though one is out ("Summon another pet", zone, timer)
	waitUntil = 0, -- no summons before this time (loading screens)
	lastSeen = nil, -- GUID out at the last look
	tries = 0, -- summons in a row that brought nothing out
	lastNew = 0, -- when the last new random pet came out (for the timer)
}
Keeper.state = state -- for tests and the settings page

-- Names of the food and drink buffs: casting anything would stand you up and waste them.
local EATING = {
	["Food"] = true, ["Drink"] = true, ["Food & Drink"] = true, ["Refreshment"] = true,
	["Essen"] = true, ["Trinken"] = true, ["Essen & Trinken"] = true, ["Erfrischung"] = true,
	["Nourriture"] = true, ["Boisson"] = true, ["Nourriture et boisson"] = true, ["Rafraîchissement"] = true,
	["Comida"] = true, ["Bebida"] = true, ["Comida y bebida"] = true, ["Refrigerio"] = true,
}

local function Now()
	return GetTime()
end

-- -------------------------------------------------------------------- which pet

-- The pets random modes pick from (all your pets when the chosen group is empty).
function Keeper.Pool(mode)
	local owned = ns.Pets.Owned()
	local pool = {}
	if mode == "picks" then
		for _, p in ipairs(owned) do
			if ns.char.picks[p.guid] then
				pool[#pool + 1] = p
			end
		end
	elseif mode == "starred" then
		for _, p in ipairs(owned) do
			if p.starred then
				pool[#pool + 1] = p
			end
		end
	end
	if #pool == 0 then
		return owned
	end
	return pool
end

-- A random pet from the pool, a different one from `not` when there is a choice.
function Keeper.Random(mode, notGuid)
	local pool = Keeper.Pool(mode)
	if #pool == 0 then
		return nil
	end
	if #pool == 1 then
		return pool[1]
	end
	local pick
	repeat
		pick = pool[math.random(#pool)]
	until pick.guid ~= notGuid
	return pick
end

-- Remembers this pet as the one that comes back.
local function Remember(pet)
	if pet then
		ns.char.current = pet.guid
		ns.char.currentSpecies = pet.species or 0
	end
end

-- The pet that should be out now, or nil when there is none to call.
function Keeper.Wanted()
	local char = ns.char
	local mode = char.mode
	if mode == "favorite" then
		local fav = ns.Pets.Find(char.favorite, char.favoriteSpecies)
		if fav then
			return fav
		end
		return ns.Pets.Find(char.current, char.currentSpecies)
	end
	local current = ns.Pets.Find(char.current, char.currentSpecies)
	if not RANDOM[mode] then
		return current
	end
	-- A random mode: the current pet while it is in the pool, else a new one from it.
	if current then
		for _, p in ipairs(Keeper.Pool(mode)) do
			if p.guid == current.guid then
				return current
			end
		end
	end
	local pick = Keeper.Random(mode)
	Remember(pick)
	return pick
end

-- -------------------------------------------------------------------- the moment

-- True while a food or drink buff is on you.
local function Eating()
	if not (C_UnitAuras and C_UnitAuras.GetAuraDataByIndex) then
		return false
	end
	for i = 1, 40 do
		local aura = C_UnitAuras.GetAuraDataByIndex("player", i, "HELPFUL")
		if not aura then
			return false
		end
		local name = ns.String(aura.name)
		if name and EATING[name] then
			return true
		end
	end
	return false
end

-- Everything Decide needs, read from the game now.
function Keeper.Snapshot()
	local _, instance = IsInInstance()
	local out = ns.Pets.Summoned()
	return {
		combat = ns.InCombat() or UnitAffectingCombat("player") == true,
		dead = UnitIsDeadOrGhost("player") == true,
		feign = UnitIsFeignDeath("player") == true,
		taxi = UnitOnTaxi("player") == true,
		vehicle = UnitInVehicle("player") == true,
		mounted = IsMounted() == true,
		stealth = IsStealthed() == true,
		casting = UnitCastingInfo("player") ~= nil or UnitChannelInfo("player") ~= nil,
		eating = Eating(),
		instance = instance,
		waiting = Now() < state.waitUntil or ns.Pets.Busy(out),
		out = out,
	}
end

-- What to do now: "summon", "dismiss" (to hide the pet while stealthed) or nil.
-- s is a Snapshot, char the character's settings, wanted the GUID the mode wants (or nil).
function Keeper.Decide(s, char, wanted)
	if not char.enabled or s.combat or s.dead or s.feign or s.taxi or s.vehicle or s.waiting then
		return nil
	end
	if s.stealth then
		if char.hideStealth and s.out then
			return "dismiss"
		end
		return nil
	end
	if s.mounted or s.casting or s.eating then
		return nil
	end
	if char.skipPvP and (s.instance == "pvp" or s.instance == "arena") then
		return nil
	end
	if char.skipInstance and (s.instance == "party" or s.instance == "raid") then
		return nil
	end
	if not wanted then
		return nil
	end
	if s.out then
		if s.swap and s.out ~= wanted then
			return "summon"
		end
		return nil
	end
	if s.paused then
		return nil
	end
	return "summon"
end

-- -------------------------------------------------------------------- the look

-- Notes the pet out now (out: its GUID or nil). A pet that came out since the last look,
-- whoever called it, is the pet that comes back from now on.
function Keeper.Observe(out)
	if out ~= state.lastSeen then
		if out then
			Remember(ns.Pets.Info(out) or { guid = out, species = 0 })
			state.paused = false
			state.tries = 0
		end
		state.lastSeen = out
	end
end

-- Looks once, and summons or hides the pet when the moment is right.
function Keeper.Check()
	if not ns.char then
		return
	end
	local s = Keeper.Snapshot()
	if s.combat then
		return -- GUIDs and auras can be hidden in combat: look again after
	end
	Keeper.Observe(s.out)
	if s.out and state.swap and s.out == ns.char.current then
		state.swap = false -- the new pet is out
	end
	s.paused = state.paused
	s.swap = state.swap
	-- A swap brings out the pet just picked, whatever the mode would choose.
	local wanted = state.swap and ns.Pets.Find(ns.char.current, ns.char.currentSpecies) or Keeper.Wanted()
	local act = Keeper.Decide(s, ns.char, wanted and wanted.guid)
	if act == "dismiss" then
		ns.Pets.Dismiss()
	elseif act == "summon" then
		if state.tries >= TRIES then
			state.tries = 0
			state.waitUntil = Now() + BACKOFF
			return
		end
		state.tries = state.tries + 1
		ns.Pets.Summon(wanted.guid)
	end
	Keeper.Timer()
end

-- The "new random pet every N minutes" timer: asks for a swap once it is due.
function Keeper.Timer()
	local minutes = ns.char.rotate
	if not (minutes and minutes > 0 and RANDOM[ns.char.mode]) or not state.lastSeen then
		return
	end
	if state.lastNew == 0 then
		state.lastNew = Now()
	elseif Now() - state.lastNew >= minutes * 60 then
		Keeper.Next(true)
	end
end

-- -------------------------------------------------------------------- asks

-- Picks a new random pet (from the mode's group, or all pets in the "last" and "favorite"
-- modes) and brings it out. quiet: from the timer, so no look right away.
function Keeper.Next(quiet)
	Keeper.Observe(ns.Pets.Summoned())
	local mode = RANDOM[ns.char.mode] and ns.char.mode or "all"
	local pick = Keeper.Random(mode, ns.Pets.Summoned() or ns.char.current)
	if not pick then
		return
	end
	Remember(pick)
	state.swap = true
	state.paused = false
	state.tries = 0
	state.lastNew = Now()
	if not quiet then
		Keeper.Check()
	end
end

-- You put the pet away yourself.
function Keeper.PlayerDismissed()
	state.swap = false
	if ns.char and ns.char.respectDismiss then
		state.paused = true
	end
end

-- You summoned a pet yourself: it becomes the one that comes back (the next look remembers it).
function Keeper.PlayerSummoned()
	state.paused = false
	state.swap = false
	state.tries = 0
end

-- A setting changed: look again now.
function Keeper.Changed()
	state.tries = 0
	if ns.char.enabled then
		Keeper.Check()
	end
end

-- -------------------------------------------------------------------- setup

-- A short wait, then a look.
local function Settle(seconds)
	state.waitUntil = math.max(state.waitUntil, Now() + seconds)
end

function Keeper.Setup()
	ns.On("PLAYER_ENTERING_WORLD", function()
		Settle(SETTLE)
		state.paused = false
		state.tries = 0
	end)
	ns.On("ZONE_CHANGED_NEW_AREA", function()
		state.paused = false
		if ns.char.newOnZone and RANDOM[ns.char.mode] then
			Keeper.Next(true)
		end
	end)
	ns.On("PLAYER_ALIVE", function()
		Settle(1)
	end)
	ns.On("PLAYER_UNGHOST", function()
		Settle(1)
	end)
	ns.On("PLAYER_CONTROL_GAINED", function() -- off a flight path
		Settle(1)
	end)
	ns.On("PLAYER_REGEN_ENABLED", Keeper.Check)
	ns.On("PLAYER_MOUNT_DISPLAY_CHANGED", Keeper.Check)
	ns.On("UPDATE_STEALTH", Keeper.Check)
	ns.On("COMPANION_UPDATE", Keeper.Check)
	Settle(SETTLE)
	C_Timer.NewTicker(POLL, function()
		local ok, err = pcall(Keeper.Check)
		if not ok then
			ns.Fault("check: " .. tostring(err))
		end
	end)
end
