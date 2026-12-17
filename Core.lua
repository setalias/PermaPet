-- PermaPet: shared namespace, saved settings, events and commands.
-- Nothing reads the game at file scope: setup waits for PLAYER_LOGIN.
--
-- The files:
--   Pets.lua      the pet journal: which pets you own, which one is out, summon and dismiss
--   Keeper.lua    keeps the pet out: which pet is wanted, when it is safe to summon, the triggers
--   ClassPet.lua  one key for a Warlock's demon (summon, then Demonic Sacrifice) or a Hunter's pet
--   Settings.lua  the settings window, the minimap button, the key bindings' labels

local ADDON, ns = ...
local Kit = LibStub("ForeverKit-1")

ns.ADDON = ADDON
ns.TITLE = "PermaPet"
-- Translations: L[english] gives the client's language (Locales/*.lua fill it), or the English.
ns.L, ns.AddLocale = Kit.NewLocale()
local L = ns.L
ns.DB_VERSION = 1

ns.IsSecret = Kit.IsSecret
ns.Known = Kit.Known
ns.Number = Kit.Number
ns.String = Kit.String
ns.InCombat = Kit.InCombat

-- Where the addon's textures live.
ns.MEDIA = "Interface\\AddOns\\PermaPet\\media\\"
-- The painted whelp (the kit's badge_PET): TOC icon and the other addons' switcher.
ns.ICON = (Kit.BadgeIcon and Kit.BadgeIcon("PermaPet")) or "Interface\\Icons\\INV_Box_PetCarrier_01"
-- The painted paw in the teal arrow: the minimap button.
ns.BUTTON = ns.MEDIA .. "button"

-- -------------------------------------------------------------------- chat

local PREFIX = "|cffffd100PermaPet:|r "

-- A chat line with the prefix. Only typed commands answer in chat.
function ns.Print(message)
	DEFAULT_CHAT_FRAME:AddMessage(PREFIX .. message)
end

-- An error, kept for /ppet help (no chat line on its own).
function ns.Fault(text)
	ns.lastError = tostring(text)
end

-- -------------------------------------------------------------------- saved settings

-- Account-wide: only the minimap button.
local DEFAULTS = {
	minimapHide = false,
}
ns.DEFAULTS = DEFAULTS

-- Per character: everything about which pet and when.
local CHAR_DEFAULTS = {
	enabled = true, -- the power button
	mode = "last", -- "last", "favorite", "all", "picks", "starred" (Keeper.MODES)
	favorite = "", -- pet GUID picked as the one favorite
	favoriteSpecies = 0, -- its species, to find another copy if that one is gone
	current = "", -- GUID of the pet out last (what comes back)
	currentSpecies = 0,
	picks = {}, -- [GUID] = true: the few to pick from at random
	rotate = 0, -- minutes between new random pets (0: never)
	newOnZone = false, -- a new random pet in each new zone
	hideStealth = true, -- put the pet away while stealthed, back after
	skipPvP = false, -- no summons in battlegrounds and arenas
	skipInstance = false, -- no summons in dungeons and raids
	respectDismiss = true, -- a pet you put away stays away until you zone or summon one
	history = {}, -- pets out before the current one, newest first: { guid, species } (Previous pet)
	rotateDone = 0, -- seconds played toward the next timed random pet (kept over logout)
	classPet = {}, -- the Class pet page's settings (ClassPet.DEFAULTS fills it)
	classPetSeen = {}, -- what the game showed about class pets (demon families, buff IDs, icon spot)
}
ns.CHAR_DEFAULTS = CHAR_DEFAULTS

-- Fills in what a saved table is missing, and drops values of the wrong type.
local function Fill(db, defaults)
	for key, value in pairs(defaults) do
		if db[key] == nil or type(db[key]) ~= type(value) then
			if type(value) == "table" then
				db[key] = {}
			else
				db[key] = value
			end
		end
	end
end
ns.Fill = Fill

-- The addon's first name was PermanentPet. Its saved tables can only be read while that old copy is
-- still installed and enabled; then they come over once, as copies.
local OLD = "PermanentPet"

-- A copy of a saved table, nested tables included.
local function Copy(value)
	if type(value) ~= "table" then
		return value
	end
	local out = {}
	for key, inner in pairs(value) do
		out[key] = Copy(inner)
	end
	return out
end

-- Loads both saved tables. A table from an unknown format is set aside under `previous`.
function ns.InitDB()
	if type(PermaPetDB) ~= "table" and type(_G.PermanentPetDB) == "table" then
		PermaPetDB = Copy(_G.PermanentPetDB)
	end
	if type(PermaPetCharDB) ~= "table" and type(_G.PermanentPetCharDB) == "table" then
		PermaPetCharDB = Copy(_G.PermanentPetCharDB)
	end
	local db = type(PermaPetDB) == "table" and PermaPetDB or {}
	if db.version ~= nil and db.version ~= ns.DB_VERSION then
		db = { previous = db }
	end
	db.version = ns.DB_VERSION
	Fill(db, DEFAULTS)
	PermaPetDB = db
	ns.db = db
	local char = type(PermaPetCharDB) == "table" and PermaPetCharDB or {}
	Fill(char, CHAR_DEFAULTS)
	PermaPetCharDB = char
	ns.char = char
	return db
end

-- -------------------------------------------------------------------- events

-- Game events. Several modules may listen to one; each handler runs under pcall.
ns.On = Kit.NewEvents(function(text)
	ns.Fault(text)
end)

-- -------------------------------------------------------------------- commands

-- Every command, one line each, in the client's language.
function ns.Help()
	return {
		L["/ppet - open or close settings"],
		L["/ppet random - summon another random pet now"],
		L["/ppet back - bring back the pet you had before"],
		L["/ppet target - summon the pet you are targeting, if you have it"],
		L["/ppet on, /ppet off - keep pets out, or stop"],
	}
end

-- Turns keeping pets out on or off for this character (the settings power button does the same).
function ns.SetEnabled(on)
	ns.char.enabled = on and true or false
	ns.Keeper.Changed()
end

-- Runs fn under pcall; a fault is kept for /ppet help.
local function Safe(what, fn)
	local ok, err = pcall(fn)
	if not ok then
		ns.Fault(what .. ": " .. tostring(err))
	end
end

local COMMANDS = {
	[""] = function()
		ns.Settings.Toggle()
	end,
	new = function()
		ns.Keeper.Next()
	end,
	back = function()
		ns.Keeper.Back()
	end,
	target = function()
		local result = ns.Keeper.Target()
		if result == "notpet" then
			ns.Print(L["Target a companion pet first."])
		elseif result == "missing" then
			ns.Print(L["You don't have that pet."])
		end
	end,
	on = function()
		ns.SetEnabled(true)
		ns.Print(L["Keeping your pet out."])
	end,
	off = function()
		ns.SetEnabled(false)
		ns.Print(L["Stopped keeping your pet out."])
	end,
	help = function()
		for _, line in ipairs(ns.Help()) do
			ns.Print(line)
		end
		if ns.lastError then
			ns.Print("|cff999999" .. ns.lastError .. "|r")
		end
	end,
}
COMMANDS.options = COMMANDS[""]
COMMANDS.settings = COMMANDS[""]
COMMANDS.config = COMMANDS[""]
COMMANDS.next = COMMANDS.new
COMMANDS.random = COMMANDS.new
COMMANDS.previous = COMMANDS.back
COMMANDS.prev = COMMANDS.back
ns.COMMANDS = COMMANDS

SLASH_PERMAPET1 = "/permapet"
SLASH_PERMAPET2 = "/ppet"
SLASH_PERMAPET3 = "/permanentpet" -- the first name still works
SlashCmdList.PERMAPET = function(text)
	local word = (type(text) == "string" and text or ""):lower():match("^%s*(%S*)")
	if not ns.char then
		return
	end
	if ns.waiting then
		ns.SayMoved()
		return
	end
	Safe("command", COMMANDS[word] or COMMANDS.help)
end

-- The "Summon another pet" key in the game's Key Bindings window (Bindings.xml).
function PermaPet_Next()
	if ns.char and not ns.waiting then
		Safe("next", ns.Keeper.Next)
	end
end

-- The "Previous pet" key.
function PermaPet_Back()
	if ns.char and not ns.waiting then
		Safe("back", ns.Keeper.Back)
	end
end

-- The "Summon your target's pet" key (quiet when there is nothing to do).
function PermaPet_Target()
	if ns.char and not ns.waiting then
		Safe("target", ns.Keeper.Target)
	end
end

-- The "Keep pets out on or off" key.
function PermaPet_Toggle()
	if ns.char and not ns.waiting then
		Safe("toggle", function()
			ns.SetEnabled(not ns.char.enabled)
			if ns.Settings.IsShown() then
				ns.Settings.Window():Refresh()
			end
		end)
	end
end

-- -------------------------------------------------------------------- login

-- Tells the player how to finish the move from PermanentPet (one chat line, only in that case).
function ns.SayMoved()
	ns.Print(L["PermaPet is the new name of PermanentPet. Your settings came over. Type /reload to finish, then delete the old PermanentPet folder."]) -- luacheck: no max line length
end

-- Key bindings under the first name's commands move to PermaPet's (old command -> new command).
local OLD_KEYS = { PERMANENTPET_NEXT = "PERMAPET_NEXT", PERMANENTPET_TOGGLE = "PERMAPET_TOGGLE" }

-- Moves any key bound to a PermanentPet command onto the same PermaPet command and saves the
-- bindings. The old commands only exist while the old copy is loaded, so this runs then.
function ns.MoveKeys()
	local get, set = _G.GetBindingKey, _G.SetBinding
	if type(get) ~= "function" or type(set) ~= "function" or (_G.InCombatLockdown and _G.InCombatLockdown()) then
		return false
	end
	local moved = false
	for old, new in pairs(OLD_KEYS) do
		local ok, key1, key2 = pcall(get, old)
		for _, key in ipairs(ok and { key1, key2 } or {}) do
			if type(key) == "string" and key ~= "" and pcall(set, key, new) then
				moved = true
			end
		end
	end
	if moved and type(_G.SaveBindings) == "function" and type(_G.GetCurrentBindingSet) == "function" then
		pcall(_G.SaveBindings, _G.GetCurrentBindingSet())
	end
	return moved
end

-- True when the old copy under the addon's first name, PermanentPet, is loaded as well.
function ns.OldCopyRuns()
	local loaded = _G.C_AddOns and _G.C_AddOns.IsAddOnLoaded
	if type(loaded) ~= "function" then
		return false
	end
	local ok, yes = pcall(loaded, OLD)
	return ok and ns.Known(yes) == true
end

ns.On("PLAYER_LOGIN", function()
	if Kit.IsBlocked() then
		return
	end
	ns.InitDB()
	if ns.OldCopyRuns() then
		ns.MoveKeys()
		-- Settings taken over (once; later logins keep PermaPet's own). The old copy goes off for this
		-- character from the next login, asked again at each login it still runs. Until
		-- then it keeps the pet out and PermaPet waits, so two addons never summon at once.
		-- The game names a character here by its GUID (as its own AddOns list does), not its name.
		local addons = _G.C_AddOns
		if type(addons.DisableAddOn) == "function" then
			pcall(addons.DisableAddOn, OLD, UnitGUID("player"))
		end
		if type(addons.SaveAddOns) == "function" then
			pcall(addons.SaveAddOns)
		end
		ns.waiting = true
		ns.SayMoved()
		return
	end
	for _, module in ipairs({ ns.Pets, ns.Keeper, ns.ClassPet, ns.Settings }) do
		Safe("setup", module.Setup)
	end
end)
