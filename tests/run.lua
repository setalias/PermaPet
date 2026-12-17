-- PermaPet test suite. Run from the repository root:  lua5.1 tests/run.lua
-- Exits non-zero when any test fails.

package.path = "./tests/?.lua;" .. package.path
local Mock = require("mock")

local passed, failed = 0, 0

local function test(name, fn)
	local ok, err = pcall(fn)
	if ok then
		passed = passed + 1
	else
		failed = failed + 1
		print("FAIL " .. name .. "\n     " .. tostring(err))
	end
end

local function eq(actual, expected, what)
	if actual ~= expected then
		error(("%s: expected %s, got %s"):format(what or "value", tostring(expected), tostring(actual)), 2)
	end
end

-- Logs in with the pet `out` remembered, and waits out the loading screen.
local function Start(state, char)
	state = state or Mock.DefaultState()
	state.savedChar = char
	local ns = Mock.Login(state)
	Mock.Fire("PLAYER_ENTERING_WORLD")
	Mock.Later(4)
	return ns, state
end

-- ---------------------------------------------------------------- the decision

test("Decide: every case", function()
	local ns = Mock.Login(Mock.DefaultState())
	local D = ns.Keeper.Decide
	local char = { enabled = true, hideStealth = true, skipPvP = true, skipInstance = false }
	local function S(extra)
		local s = { instance = "none" }
		for k, v in pairs(extra or {}) do
			s[k] = v
		end
		return s
	end
	eq(D(S(), char, "A"), "summon", "nothing out, nothing in the way")
	eq(D(S({ out = "A" }), char, "A"), nil, "a pet is out")
	eq(D(S({ out = "B" }), char, "A"), nil, "another pet is out: left alone")
	eq(D(S({ out = "B", swap = true }), char, "A"), "summon", "asked for a new pet")
	eq(D(S({ combat = true }), char, "A"), nil, "combat")
	eq(D(S({ dead = true }), char, "A"), nil, "dead")
	eq(D(S({ taxi = true }), char, "A"), nil, "flight path")
	eq(D(S({ vehicle = true }), char, "A"), nil, "vehicle")
	eq(D(S({ mounted = true }), char, "A"), nil, "mounted")
	eq(D(S({ casting = true }), char, "A"), nil, "casting")
	eq(D(S({ eating = true }), char, "A"), nil, "eating")
	eq(D(S({ waiting = true }), char, "A"), nil, "loading screen")
	eq(D(S({ paused = true }), char, "A"), nil, "put away by hand")
	eq(D(S({ stealth = true, out = "A" }), char, "A"), "dismiss", "stealthed: hide it")
	eq(D(S({ stealth = true }), char, "A"), nil, "stealthed, none out")
	eq(D(S({ instance = "arena" }), char, "A"), nil, "arena skipped")
	eq(D(S({ instance = "party" }), char, "A"), "summon", "dungeon allowed")
	eq(D(S(), char, nil), nil, "no pet to call")
	eq(D(S(), { enabled = false }, "A"), nil, "off")
end)

-- ---------------------------------------------------------------- keeping it out

test("last mode: the pet you summon comes back after death", function()
	local _, state = Start()
	eq(#Mock.summons, 0, "no pet known yet: nothing summoned")
	state.out = "BattlePet-0-C" -- you summon the cockroach
	Mock.Later(1)
	state.out, state.dead = nil, true
	Mock.Later(1)
	eq(#Mock.summons, 0, "not while dead")
	state.dead = false
	Mock.Fire("PLAYER_ALIVE")
	Mock.Later(2)
	eq(Mock.summons[1], "BattlePet-0-C", "back after the revive")
	eq(state.out, "BattlePet-0-C")
end)

test("login: the remembered pet comes back after the loading screen", function()
	local state = Mock.DefaultState()
	state.savedChar = { current = "BattlePet-0-B", currentSpecies = 2 }
	Mock.Login(state)
	Mock.Fire("PLAYER_ENTERING_WORLD")
	Mock.Later(1)
	eq(#Mock.summons, 0, "waits for the journal")
	Mock.Later(3)
	eq(Mock.summons[1], "BattlePet-0-B")
end)

test("mounted and flying: waits until you are down", function()
	local _, state = Start(nil, { current = "BattlePet-0-A", currentSpecies = 1 })
	eq(#Mock.summons, 1)
	state.out, state.mounted = nil, true
	Mock.Later(2)
	eq(#Mock.summons, 1, "not while mounted")
	state.mounted = false
	Mock.Later(3)
	eq(#Mock.summons, 2, "back after dismounting")
end)

test("eating: waits until the food is done", function()
	local _, state = Start(nil, { current = "BattlePet-0-A", currentSpecies = 1 })
	state.out = nil
	state.buffs = { "Well Fed", "Drink" }
	Mock.Later(3)
	eq(#Mock.summons, 1, "not while drinking")
	state.buffs = {}
	Mock.Later(1)
	eq(#Mock.summons, 2)
end)

test("a pet you put away stays away until you change zones", function()
	local _, state = Start(nil, { current = "BattlePet-0-A", currentSpecies = 1 })
	eq(state.out, "BattlePet-0-A")
	C_PetJournal.DismissSummonedPet("BattlePet-0-A") -- the journal's Dismiss button
	Mock.Later(3)
	Mock.Later(3)
	eq(#Mock.summons, 1, "left away")
	Mock.Fire("ZONE_CHANGED_NEW_AREA")
	Mock.Later(1)
	eq(#Mock.summons, 2, "back in the new zone")
end)

test("clicking the pet that is out in the journal counts as putting it away", function()
	local _, state = Start(nil, { current = "BattlePet-0-A", currentSpecies = 1 })
	Mock.Later(1)
	C_PetJournal.SummonPetByGUID("BattlePet-0-A")
	eq(state.out, nil)
	Mock.Later(3)
	eq(#Mock.summons, 1, "left away")
end)

test("stealth: hidden, then back when you step out", function()
	local _, state = Start(nil, { current = "BattlePet-0-A", currentSpecies = 1 })
	state.stealth = true
	Mock.Later(3)
	eq(state.out, nil, "hidden")
	eq(Mock.dismissals, 1)
	state.stealth = false
	Mock.Later(3)
	eq(state.out, "BattlePet-0-A", "back")
end)

test("favorite mode: the favorite comes back, not the last one", function()
	local _, state = Start(nil, { mode = "favorite", favorite = "BattlePet-0-D", favoriteSpecies = 4,
		current = "BattlePet-0-A", currentSpecies = 1 })
	eq(state.out, "BattlePet-0-D")
end)

test("favorite gone: another copy of the same species comes out", function()
	local state = Mock.DefaultState()
	state.pets[#state.pets + 1] = { guid = "BattlePet-0-F", species = 4, name = "Dragonhawk Hatchling" }
	table.remove(state.pets, 4) -- the D copy is gone
	local _, s = Start(state, { mode = "favorite", favorite = "BattlePet-0-D", favoriteSpecies = 4 })
	eq(s.out, "BattlePet-0-F")
end)

test("picks mode: only ticked pets, and the same one comes back after death", function()
	local picks = { ["BattlePet-0-B"] = true, ["BattlePet-0-E"] = true }
	local _, state = Start(nil, { mode = "picks", picks = picks })
	local first = state.out
	eq(picks[first], true, "from the picks")
	state.out = nil
	Mock.Later(3)
	eq(state.out, first, "the same pet back, not a new roll")
end)

test("starred mode: only journal favorites", function()
	for _ = 1, 10 do
		local _, state = Start(nil, { mode = "starred" })
		eq(state.out == "BattlePet-0-B" or state.out == "BattlePet-0-D", true, "a starred pet")
	end
end)

test("summon another pet: a different one comes out", function()
	local ns, state = Start(nil, { mode = "all", current = "BattlePet-0-A", currentSpecies = 1 })
	eq(state.out, "BattlePet-0-A")
	ns.Keeper.Next()
	eq(state.out ~= "BattlePet-0-A" and state.out ~= nil, true, "swapped")
	eq(ns.char.current, state.out, "remembered")
end)

test("timer: a new random pet once it is due", function()
	local ns, state = Start(nil, { mode = "all", rotate = 10, current = "BattlePet-0-A", currentSpecies = 1 })
	Mock.Later(60)
	eq(state.out, "BattlePet-0-A", "not yet")
	Mock.Later(600)
	Mock.Later(3)
	eq(state.out ~= "BattlePet-0-A", true, "swapped after 10 minutes")
	eq(ns.char.current, state.out)
end)

test("failed summons back off instead of spamming", function()
	local state = Mock.DefaultState()
	state.summonFails = true
	Start(state, { current = "BattlePet-0-A", currentSpecies = 1 })
	for _ = 1, 10 do
		Mock.Later(3)
	end
	eq(#Mock.summons <= 4, true, "at most a few tries in 30 seconds, got " .. #Mock.summons)
end)

test("previous pet: brings back the one before, again goes back further", function()
	local ns, state = Start(nil, { current = "BattlePet-0-A", currentSpecies = 1 })
	eq(state.out, "BattlePet-0-A")
	state.out = "BattlePet-0-B" -- summoned by hand
	Mock.Later(1)
	state.out = "BattlePet-0-C"
	Mock.Later(1)
	ns.Keeper.Back()
	Mock.Later(1)
	eq(state.out, "BattlePet-0-B", "one back")
	eq(ns.char.current, "BattlePet-0-B")
	ns.Keeper.Back()
	Mock.Later(1)
	eq(state.out, "BattlePet-0-C", "back again swaps the two")
	eq(#ns.char.history <= 5, true)
end)

test("your target's pet: your own copy comes out", function()
	local ns, state = Start(nil, { current = "BattlePet-0-A", currentSpecies = 1 })
	state.targetSpecies = 4
	eq(ns.Keeper.Target(), "ok")
	Mock.Later(1)
	eq(state.out, "BattlePet-0-D")
	state.targetSpecies = 99
	eq(ns.Keeper.Target(), "missing")
	state.targetSpecies = nil
	eq(ns.Keeper.Target(), "notpet")
	eq(state.out, "BattlePet-0-D", "nothing changed")
end)

test("random pet that won't come out: another one is tried", function()
	local state = Mock.DefaultState()
	state.stuck["BattlePet-0-A"] = true
	local ns = Start(state, { mode = "all", current = "BattlePet-0-A", currentSpecies = 1 })
	for _ = 1, 8 do
		Mock.Later(3)
	end
	eq(state.out ~= nil and state.out ~= "BattlePet-0-A", true, "another pet is out")
	eq(ns.char.current, state.out)
end)

test("timer: time played counts over logout", function()
	local ns, state = Start(nil, { mode = "all", rotate = 10, current = "BattlePet-0-A", currentSpecies = 1,
		rotateDone = 590 })
	Mock.Later(5)
	eq(state.out, "BattlePet-0-A", "not yet")
	Mock.Later(6)
	Mock.Later(3)
	eq(state.out ~= "BattlePet-0-A", true, "swapped once the saved time ran out")
	eq(ns.char.rotateDone < 60, true, "counter starts over")
end)

test("no chat lines on their own", function()
	local _, state = Start(nil, { current = "BattlePet-0-A", currentSpecies = 1 })
	state.out = nil
	Mock.Later(3)
	eq(#Mock.chat, 0)
end)

test("off: nothing comes out", function()
	local _, state = Start(nil, { enabled = false, current = "BattlePet-0-A", currentSpecies = 1 })
	eq(state.out, nil)
	SlashCmdList.PERMAPET("on")
	Mock.Later(3)
	eq(state.out, "BattlePet-0-A")
end)

test("settings window builds every page", function()
	local ns = Start(nil, { current = "BattlePet-0-A", currentSpecies = 1 })
	for _, key in ipairs({ "pet", "picks", "when", "help" }) do
		ns.Settings.Open(key)
	end
end)

test("renamed from PermanentPet: settings come over, the old copy goes off, PermaPet waits", function()
	local state = Mock.DefaultState()
	state.loadedAddons = { PermanentPet = true }
	state.oldDB = { version = 1, minimapHide = true }
	state.oldChar = { mode = "favorite", favorite = "BattlePet-0-B", favoriteSpecies = 2, rotate = 30 }
	state.bindings = { ["CTRL-P"] = "PERMANENTPET_NEXT", ["ALT-P"] = "PERMANENTPET_TOGGLE",
		["SHIFT-P"] = "PERMANENTPET_NEXT" }
	local ns = Mock.Login(state)
	eq(Mock.bindings["CTRL-P"], "PERMAPET_NEXT", "keys move to the new commands")
	eq(Mock.bindings["SHIFT-P"], "PERMAPET_NEXT")
	eq(Mock.bindings["ALT-P"], "PERMAPET_TOGGLE")
	eq(Mock.savedBindings, 1, "and are saved")
	eq(ns.db.minimapHide, true, "account settings came over")
	eq(ns.char.mode, "favorite", "character settings came over")
	eq(ns.char.rotate, 30)
	eq(ns.char ~= state.oldChar, true, "as a copy")
	eq(Mock.disabled[1][1], "PermanentPet", "old copy switched off")
	eq(Mock.disabled[1][2], "Player-1-0000ABCD", "for this character only, by GUID")
	eq(Mock.addonsSaved, true, "and saved")
	eq(ns.waiting, true)
	eq(#Mock.chat, 1, "one chat line")
	eq(Mock.chat[1]:find("new name of PermanentPet", 1, true) ~= nil, true)
	Mock.Fire("PLAYER_ENTERING_WORLD")
	Mock.Later(4)
	eq(#Mock.summons, 0, "the old copy keeps the pet out this session, not PermaPet")
	-- After the reload: the old copy is off, PermaPet runs on what it took over.
	local state2 = Mock.DefaultState()
	state2.savedDB, state2.savedChar = ns.db, ns.char
	local ns2 = Mock.Login(state2)
	eq(ns2.waiting, nil)
	eq(ns2.char.favorite, "BattlePet-0-B")
	Mock.Fire("PLAYER_ENTERING_WORLD")
	Mock.Later(4)
	eq(Mock.summons[1], "BattlePet-0-B")
end)

test("old copy still on at a later login: PermaPet keeps its own settings and asks again", function()
	local state = Mock.DefaultState()
	state.loadedAddons = { PermanentPet = true }
	state.oldChar = { mode = "all" }
	state.savedChar = { mode = "favorite", favorite = "BattlePet-0-B", favoriteSpecies = 2 }
	local ns = Mock.Login(state)
	eq(ns.char.mode, "favorite", "its own settings win")
	eq(Mock.disabled[1][1], "PermanentPet", "asked to switch the old copy off again")
	eq(ns.waiting, true)
end)

test("no old copy: a fresh start, old command name still works", function()
	local ns = Start(nil, nil)
	eq(ns.waiting, nil)
	eq(#Mock.disabled, 0)
	eq(ns.char.mode, "last")
	eq(SLASH_PERMAPET3, "/permanentpet")
end)

print(("%d passed, %d failed"):format(passed, failed))
os.exit(failed == 0 and 0 or 1)
