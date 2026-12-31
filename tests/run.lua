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
	for _, key in ipairs({ "pet", "picks", "when" }) do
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


-- ---------------------------------------------------------------- class pets

local WARLOCK = { ["Summon Imp"] = 688, ["Summon Voidwalker"] = 697, ["Summon Succubus"] = 712,
	["Summon Felhunter"] = 691, ["Demonic Sacrifice"] = 18788, ["Fel Domination"] = 18708 }
local HUNTER = { ["Call Pet"] = 883, ["Revive Pet"] = 982, ["Mend Pet"] = 136, ["Feed Pet"] = 6991 }

-- Logs in a Warlock (or class) knowing spells.
local function Lock(class, spells, char, extra)
	local state = Mock.DefaultState()
	state.class = class or "WARLOCK"
	state.spells = spells or WARLOCK
	state.shards = 3
	state.savedChar = char
	for k, v in pairs(extra or {}) do
		state[k] = v
	end
	_G.PermaPetClassPet = nil
	local ns = Mock.Login(state)
	return ns, state, _G.PermaPetClassPet
end

-- The page defs of a settings window, by key, and the group headings in order.
local function Defs(ns)
	local keys, groups = {}, {}
	for _, def in ipairs(ns.Settings.Window().defs) do
		if def.key then
			keys[def.key] = def
		else
			groups[#groups + 1] = def.group
		end
	end
	return keys, groups
end

test("Warlock macro: sacrifice the right demon, else summon it", function()
	local ns = Mock.Login(Mock.DefaultState())
	local M = ns.ClassPet.WarlockMacro
	eq(M({ summon = "Summon Imp", sacrifice = "Demonic Sacrifice", families = { "Imp" } }),
		"/cast [pet:Imp] Demonic Sacrifice\n/stopmacro [pet:Imp]\n/cast Summon Imp")
	eq(M({ summon = "Summon Felhunter", families = { "Felhunter" }, felDom = "Fel Domination" }),
		"/stopmacro [pet:Felhunter]\n/cast [combat] Fel Domination\n/cast Summon Felhunter", "no talent")
	eq(M({ summon = "Summon Succubus", sacrifice = "DS", families = { "Incubus", "Succubus" } }),
		"/cast [pet:Incubus/Succubus] DS\n/stopmacro [pet:Incubus/Succubus]\n/cast Summon Succubus", "either family")
	eq(M({ summon = nil }), nil, "demon not learned")
	eq(M({ summon = "Summon Imp", sacrifice = "DS", families = { "Imp" }, buffUp = true }), nil,
		"buff up, no demon to keep: nothing")
	eq(M({ summon = "Summon Imp", sacrifice = "DS", families = { "Imp" }, buffUp = true,
		keep = "Summon Succubus", keepFamilies = { "Succubus" } }),
		"/stopmacro [pet:Succubus]\n/cast Summon Succubus", "Demonic Pact: the demon to keep out")
end)

test("Hunter macro: feed out of combat, call, revive, mend", function()
	local ns = Mock.Login(Mock.DefaultState())
	local M = ns.ClassPet.HunterMacro
	eq(M({ call = "Call Pet", revive = "Revive Pet", mend = "Mend Pet" }),
		"/cast [nopet] Call Pet\n/cast [@pet,dead][nopet] Revive Pet\n/cast [@pet,exists,nodead] Mend Pet")
	eq(M({ call = "Call Pet", feed = "Feed Pet", food = "Tough Jerky" }),
		"/cast [nocombat,@pet,exists,nodead] Feed Pet\n/use [nocombat,@pet,exists,nodead] Tough Jerky\n"
			.. "/stopmacro [nocombat,@pet,exists,nodead]\n/cast [nopet] Call Pet", "hungry")
	eq(M({ call = "Call Pet", feed = "Feed Pet" }), "/cast [nopet] Call Pet", "no food: no feeding lines")
	eq(M({}), nil)
end)

test("HunterNeed: dead, gone, hungry, all well", function()
	local ns = Mock.Login(Mock.DefaultState())
	local N = ns.ClassPet.HunterNeed
	eq(N({ petOut = true, petDead = true, canRevive = true }), "revive")
	eq(N({ petOut = false, canCall = true }), "call")
	eq(N({ petOut = true, petDead = true }), nil) -- no Revive Pet yet
	eq(N({ petOut = false }), nil) -- no Call Pet yet (below level 10)
	eq(N({ petOut = true, happiness = 2, food = {} }), "feed")
	eq(N({ petOut = true, happiness = 1 }), "hungry")
	eq(N({ petOut = true, happiness = 3 }), nil)
	eq(N({ petOut = true, happiness = 2, food = {}, eating = true }), nil)
end)

test("ShowIcon: out of combat, power and icon on, only when needed", function()
	local ns = Mock.Login(Mock.DefaultState())
	local S = ns.ClassPet.ShowIcon
	local base = { class = "WARLOCK", on = true, icon = true, sacrifice = true, summon = true }
	local function With(k, v)
		local t = {}
		for a, b in pairs(base) do
			t[a] = b
		end
		t[k] = v
		return t
	end
	eq(S(base), true)
	eq(S(With("buffUp", true)), false, "buff on")
	eq(S(With("combat", true)), false, "combat")
	eq(S(With("dead", true)), false, "dead")
	eq(S(With("icon", false)), false, "icon turned off")
	eq(S(With("on", false)), false, "Warlock power off")
	eq(S(With("sacrifice", false)), false, "no talent")
	eq(S(With("unlocked", true)), true, "unlocked shows it to move")
	eq(S({ class = "HUNTER", on = true, icon = true, hunterState = "feed" }), true, "hunter: hungry")
	eq(S({ class = "HUNTER", on = true, icon = true }), false, "hunter: all well")
	eq(S({ class = "WARLOCK", on = true, unlocked = true, combat = true }), false, "never in combat")
end)

test("Warlock login: the key summons the Imp, the icon shows with shards, a sacrifice hides it", function()
	local ns, state, b = Lock()
	assert(b, "button made")
	eq(b:GetAttribute("macrotext"),
		"/cast [pet:Imp] Demonic Sacrifice\n/stopmacro [pet:Imp]\n/cast [combat] Fel Domination\n/cast Summon Imp")
	eq(b:IsShown(), true, "buff gone: icon")
	eq(b.count.text, "3", "Soul Shard count")
	Mock.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast", 688)
	state.demon = "Imp"
	Mock.Fire("UNIT_PET", "player")
	Mock.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast", 18788)
	state.demon = nil
	state.buffs = { { name = "Burning Shadow", spellId = 99999, duration = 7200, expirationTime = state.now + 7200,
		sourceUnit = "player" } }
	Mock.RunTimers()
	eq(b:IsShown(), false, "buff on: no icon")
	eq(ns.char.classPetSeen.buffs[99999], true, "its spell ID learned")
	eq(b:GetAttribute("macrotext"), nil, "no Pact pick: the key leaves the buff alone")
	ns.char.warlockIcon.shards = false
	ns.ClassPet.Update()
	eq(b.count.text, "", "count turned off")
end)

test("Warlock with Demonic Pact pick: third press summons the demon to keep, the buff stays", function()
	local ns, state, b = Lock(nil, nil, { warlock = { demon = "imp", keep = "sayaad" } })
	Mock.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast", 18788)
	Mock.RunTimers()
	eq(b:GetAttribute("macrotext"),
		"/stopmacro [pet:Incubus/Sayaad/Succubus]\n/cast [combat] Fel Domination\n/cast Summon Succubus")
	Mock.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast", 712)
	state.demon = "Sukkubus"
	Mock.Fire("UNIT_PET", "player")
	eq(ns.char.classPetSeen.families.sayaad.Sukkubus, true, "a new family name learned")
	eq(ns.char.classPetSeen.sacAt > 0, true, "a different demon keeps the buff")
	Mock.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast", 688)
	eq(ns.char.classPetSeen.sacAt, 0, "the sacrificed kind again ends it")
end)

test("Warlock dungeon pair: used inside dungeons and raids when on", function()
	local ns, state, b = Lock(nil, nil, { warlock = { demon = "felhunter", keep = "voidwalker" },
		warlockDungeon = { on = true, demon = "imp", keep = "sayaad" } })
	eq(b:GetAttribute("macrotext"):match("Summon Felhunter$") ~= nil, true, "outside: the usual pair")
	state.instance = "party"
	Mock.Fire("ZONE_CHANGED_NEW_AREA")
	eq(b:GetAttribute("macrotext"):match("Summon Imp$") ~= nil, true, "in a dungeon: the dungeon pair")
	ns.char.warlockDungeon.on = false
	ns.ClassPet.Update()
	eq(b:GetAttribute("macrotext"):match("Summon Felhunter$") ~= nil, true, "turned off")
end)

test("Warlock power off: the key does nothing, no icon", function()
	local ns, _, b = Lock()
	ns.char.classPower.warlock = false
	ns.ClassPet.Update()
	eq(b:GetAttribute("macrotext"), nil)
	eq(b:IsShown(), false)
end)

test("Warlock in a fight: changes wait, the icon hides and locks", function()
	local ns, state, b = Lock()
	ns.ClassPet.SetUnlocked(true)
	state.combat = true
	Mock.Fire("PLAYER_REGEN_DISABLED")
	eq(b:IsShown(), false, "hidden as the fight starts")
	eq(ns.ClassPet.IsUnlocked(), false, "locked")
	ns.char.warlock.demon = "felhunter"
	ns.ClassPet.Update()
	eq(ns.ClassPet.Pending(), true)
	state.combat = false
	Mock.Fire("PLAYER_REGEN_ENABLED")
	eq(b:GetAttribute("macrotext"):match("Summon Felhunter$") ~= nil, true, "rebuilt after")
end)

test("No Soul Shard dims the icon; the Imp needs none", function()
	local ns, state, b = Lock(nil, nil, { warlock = { demon = "voidwalker" } })
	state.shards = 0
	ns.ClassPet.Update()
	eq(b.alpha, 0.45)
	ns.char.warlock.demon = "imp"
	ns.ClassPet.Update()
	eq(b.alpha, 1)
end)

test("Keep Soul Shards: at or below the number, shard demons are not summoned; the Imp still is", function()
	local ns, state, b = Lock(nil, nil, { warlock = { demon = "voidwalker" } })
	eq(b:GetAttribute("macrotext"):match("Summon Voidwalker$") ~= nil, true, "off by default")
	ns.char.warlock.reserveOn = true
	ns.char.warlock.reserve = 3
	ns.ClassPet.Update()
	eq(b:GetAttribute("macrotext"):match("Summon"), nil, "3 shards kept: no summon")
	eq(b:GetAttribute("macrotext"):match("Demonic Sacrifice") ~= nil, true, "an out demon can still be sacrificed")
	eq(b.alpha, 0.45, "dim")
	state.shards = 4
	ns.ClassPet.Update()
	eq(b:GetAttribute("macrotext"):match("Summon Voidwalker$") ~= nil, true, "one to spare")
	state.shards = 2
	ns.char.warlock.demon = "imp"
	ns.ClassPet.Update()
	eq(b:GetAttribute("macrotext"):match("Summon Imp$") ~= nil, true, "the Imp is free")
	ns.Settings.Open("warlock")
	eq(ns.lastError, nil)
end)

test("EllesmereUI unlock mode unlocks the icon and locks it again; a hand unlock stays", function()
	local listener
	local eui = {}
	function eui:RegisterUnlockModeListener(name, fn)
		listener = fn
	end
	local ns, _, b = Lock(nil, nil, nil, { eui = eui })
	assert(listener, "registered")
	listener(true)
	eq(ns.ClassPet.IsUnlocked(), true)
	eq(b:IsShown(), true)
	listener(false)
	eq(ns.ClassPet.IsUnlocked(), false)
	ns.ClassPet.SetUnlocked(true)
	listener(true)
	listener(false)
	eq(ns.ClassPet.IsUnlocked(), true, "unlocked by hand stays")
	ns.ClassPet.SetUnlocked(false)
	ns.char.warlockIcon.eui = false
	listener(true)
	eq(ns.ClassPet.IsUnlocked(), false, "turned off")
end)

test("First test builds' settings move over", function()
	local ns = Lock(nil, nil, { classPet = { demon = "felhunter", keep = "voidwalker", felDom = false,
		reminder = false } })
	eq(ns.char.warlock.demon, "felhunter")
	eq(ns.char.warlock.keep, "voidwalker")
	eq(ns.char.warlock.felDom, false)
	eq(ns.char.warlockIcon.on, false)
	eq(ns.char.classPet, nil)
end)

test("Hunter: hungry pet gets fed, icon shows; happy pet: no icon", function()
	local ns, state, b = Lock("HUNTER", HUNTER, nil, { petOut = true, happiness = 2, petLevel = 20,
		bag = { { 117, "Tough Jerky", 5, 10, 1, 0 }, { 2287, "Haunch of Meat", 15, 4, 6, 0 },
			{ 4540, "Tough Hunk of Bread", 20, 8, 1, 0 } },
		edible = { [117] = true, [2287] = true } })
	eq(b:GetAttribute("macrotext"),
		"/cast [nocombat,@pet,exists,nodead] Feed Pet\n/use [nocombat,@pet,exists,nodead] Haunch of Meat\n"
			.. "/stopmacro [nocombat,@pet,exists,nodead]\n/cast [nopet] Call Pet\n"
			.. "/cast [@pet,dead][nopet] Revive Pet\n/cast [@pet,exists,nodead] Mend Pet")
	eq(b:IsShown(), true, "hungry: icon")
	state.happiness = 3
	Mock.Fire("UNIT_HAPPINESS", "pet")
	eq(b:IsShown(), false, "happy: no icon")
	eq(b:GetAttribute("macrotext"):match("^/cast %[nopet%] Call Pet") ~= nil, true, "no feeding lines")
	state.petDead = true
	Mock.Fire("UNIT_HEALTH", "pet")
	eq(b:IsShown(), true, "dead: icon")
	ns.char.hunterIcon.on = false
	ns.ClassPet.Update()
	eq(b:IsShown(), false, "icon turned off")
end)

test("Hunter: feeding turned off, or no food it eats", function()
	local ns, state, b = Lock("HUNTER", HUNTER, nil, { petOut = true, happiness = 1,
		bag = { { 4540, "Tough Hunk of Bread", 20, 8 } }, edible = {} })
	eq(b:IsShown(), true, "hungry with no food: icon")
	eq(b.alpha, 0.45, "dim")
	eq(b:GetAttribute("macrotext"):match("Feed Pet"), nil)
	state.edible = { [4540] = true }
	ns.char.hunter.feed = false
	ns.ClassPet.Update()
	eq(b:GetAttribute("macrotext"):match("Feed Pet"), nil, "feeding off")
	eq(b:IsShown(), false, "no icon for hunger with feeding off")
end)

test("Menu: Companions, Warlock, Hunter as headings; another class's is off for good; folds", function()
	local ns = Lock()
	local keys, groups = Defs(ns)
	local win = ns.Settings.Window()
	eq(table.concat(groups, ","), "PermaPet", "only the hidden heading")
	eq(keys.help, nil, "no Commands page")
	assert(keys.pet.power and keys.warlock.power and keys.hunter.power, "each a heading with power")
	eq(keys.warlock.tag .. "," .. keys.hunter.tag, "beta,beta", "beta tag for everyone")
	eq(keys.pet.tag, nil)
	eq(keys.dungeons, nil, "no extra pages")
	for _, key in ipairs({ "pet", "companion", "warlock", "dungeons", "warlockicon", "hunter", "huntericon",
		"classpet" }) do
		ns.Settings.Open(key)
	end
	eq(ns.lastError, nil)
	eq(keys.warlock.power.unavailable(), nil, "a Warlock's own section")
	eq(keys.hunter.power.unavailable(), "Only for Hunters.", "greyed out on a Warlock")
	eq(win:IsOff(keys.hunter), true, "the Hunter page is off")
	eq(win:IsOff(keys.warlock), false)
	-- Folding: Warlock and Hunter start folded, Companions open; each is remembered.
	ns.char.navFolded = nil
	eq(win:Folded(keys.pet), false)
	eq(win:Folded(keys.warlock), true)
	eq(win:Folded(keys.hunter), true)
	win:SetFolded(keys.warlock, false)
	eq(win:Folded(keys.warlock), false, "unfolded")
	eq(ns.char.navFolded.warlock, false, "saved")
	-- The Warlock page's sections and one reset for its three tables.
	ns.Settings.Open("warlock")
	local page = win.pages.warlock
	local labels = {}
	for _, sec in ipairs(page.sections) do
		labels[#labels + 1] = sec.label
	end
	eq(table.concat(labels, ","), "Demonic Sacrifice,Dungeons and raids,Icon,Keybind")
	ns.char.warlockIcon.shards = false
	ns.char.warlockDungeon.on = true
	page:Refresh()
	local undo = page:ResetToDefaults()
	eq(#undo, 2, "both tables reset")
	eq(ns.char.warlockIcon.shards, true)
	eq(ns.char.warlockDungeon.on, false)
	local hns = Lock("HUNTER", HUNTER)
	keys = Defs(hns)
	eq(keys.warlock.power.unavailable(), "Only for Warlocks.")
	eq(hns.Settings.Window():IsOff(keys.warlock), true)
	local pns = Lock("PRIEST", {})
	eq(_G.PermaPetClassPet, nil, "no button")
	keys = Defs(pns)
	for _, key in ipairs({ "warlock", "hunter" }) do
		pns.Settings.Open(key)
	end
	eq(pns.lastError, nil)
	eq(pns.Settings.Window():IsOff(keys.warlock), true)
	eq(pns.Settings.Window():IsOff(keys.hunter), true)
end)

test("Icon mover: Unlock button reads Lock while unlocked; the minimap clicks swap", function()
	local ns = Lock()
	ns.Settings.Open("warlock")
	local page = ns.Settings.Window().pages.warlock
	local row = page.items[1]
	assert(row and row.buttons, "Unlock and Reset spot come first on the page")
	local unlock = row.buttons[1]
	eq(unlock.label:GetText(), "Unlock")
	ns.ClassPet.SetUnlocked(true)
	eq(unlock.label:GetText(), "Lock", "reads Lock while unlocked")
	ns.ClassPet.SetUnlocked(false)
	eq(unlock.label:GetText(), "Unlock")
	eq(ns.char.warlockIcon.scale, 1)
	eq(ns.char.warlockIcon.snap, true, "snap on by default")
	local opened, summoned = 0, 0
	local toggle, nextPet = ns.Settings.Toggle, ns.Keeper.Next
	ns.Settings.Toggle = function() opened = opened + 1 end
	ns.Keeper.Next = function() summoned = summoned + 1 end
	ns.Settings.Click("LeftButton")
	ns.Settings.Click("RightButton")
	eq(opened .. "," .. summoned, "1,1")
	ns.db.minimapSwap = true
	ns.Settings.Click("LeftButton")
	eq(summoned, 2, "swapped: left-click summons")
	ns.Settings.Click("RightButton")
	eq(opened, 2, "swapped: right-click opens settings")
	ns.Settings.Toggle, ns.Keeper.Next = toggle, nextPet
end)

test("A heading page left unfolded is not built before the window's body exists", function()
	local ns = Lock("SHAMAN", {})
	ns.char.navFolded = { hunter = false, warlock = false }
	ns.Settings.Open("pet")
	local win = ns.Settings.Window()
	-- The menu lists pages only (no sections under a heading page), so a page is built when it is opened.
	eq(win.outlineUsed, 0, "no sections listed under the heading pages")
	for _, key in ipairs({ "warlock", "hunter" }) do
		win:Select(key)
		local page = win.pages[key]
		assert(page, key .. " page built when opened")
		eq(rawget(page.scroll, "mockParent"), win.frame.body, key .. " page sits in the body")
	end
	eq(ns.lastError, nil)
end)

test("Keybind set from the menu replaces the old one and can be cleared", function()
	local ns = Lock()
	local B = ns.ClassPet.BINDING
	eq(ns.ClassPet.SetKey("F"), true)
	eq(Mock.bindings.F, B)
	eq(ns.ClassPet.BoundKey(), "F")
	ns.ClassPet.SetKey("SHIFT-G")
	eq(Mock.bindings.F, nil, "the old key lets go")
	eq(ns.ClassPet.BoundKey(), "SHIFT-G")
	ns.ClassPet.SetKey(nil)
	eq(ns.ClassPet.BoundKey(), nil, "cleared")
end)

test("Hunter food: cheapest that keeps it happy, highest level, biggest stack", function()
	local ns = Mock.Login(Mock.DefaultState())
	local P = ns.ClassPet.PickFood
	local jerky = { itemID = 117, level = 5, count = 10, price = 1 }
	local haunch = { itemID = 2287, level = 15, count = 4, price = 6 }
	local ribs = { itemID = 2681, level = 25, count = 2, price = 12 }
	local foods = { jerky, haunch, ribs }
	eq(P(foods, 20, "cheap").itemID, 2287, "jerky is 15 levels low: the cheapest that keeps it happy")
	eq(P(foods, 10, "cheap").itemID, 117, "at 10 jerky is fine and cheapest")
	eq(P(foods, 40, "cheap").itemID, 2681, "nothing keeps it happy: the highest level")
	eq(P(foods, 20, "level").itemID, 2681)
	eq(P(foods, 20, "stack").itemID, 2287, "biggest stack of those that keep it happy")
	eq(P({}, 20, "cheap"), nil)
	eq(P(foods, nil, "cheap").itemID, 117, "pet level unknown: all count")
end)

test("Hunter food: Well Fed food, my own food and the Never feed list are kept", function()
	local ns, state = Lock("HUNTER", HUNTER, nil, { petOut = true, happiness = 2, petLevel = 20,
		bag = { { 2287, "Haunch of Meat", 15, 4, 6, 0 }, { 724, "Goretusk Liver Pie", 15, 5, 2, 0, true },
			{ 769, "Chunk of Boar Meat", 18, 6, 3, 7 } },
		edible = { [2287] = true, [724] = true, [769] = true } })
	eq(ns.ClassPet.Food().itemID, 769, "the buff pie is kept; boar meat is cheaper than the haunch")
	ns.char.hunter.keepBuff = false
	eq(ns.ClassPet.Food().itemID, 724, "pie allowed: cheapest")
	ns.char.hunter.keepOwn = true
	eq(ns.ClassPet.Food().itemID, 769, "only raw food")
	ns.char.hunter.keepOwn = false
	ns.char.hunterNever[724] = { name = "Goretusk Liver Pie" }
	eq(ns.ClassPet.Food().itemID, 769, "never fed")
	ns.Settings.Open("hunter")
	eq(ns.lastError, nil)
	state.bag = {}
	eq(ns.ClassPet.Food(), nil)
end)

print(("%d passed, %d failed"):format(passed, failed))
os.exit(failed == 0 and 0 or 1)
