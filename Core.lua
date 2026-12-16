-- PermanentPet: shared namespace, saved settings, events and commands.
-- Nothing reads the game at file scope: setup waits for PLAYER_LOGIN.
--
-- The files:
--   Pets.lua      the pet journal: which pets you own, which one is out, summon and dismiss
--   Keeper.lua    keeps the pet out: which pet is wanted, when it is safe to summon, the triggers
--   Settings.lua  the settings window, the minimap button, the key bindings' labels

local ADDON, ns = ...
local Kit = LibStub("ForeverKit-1")

ns.ADDON = ADDON
ns.TITLE = "PermanentPet"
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
ns.MEDIA = "Interface\\AddOns\\PermanentPet\\media\\"
-- The painted whelp (the kit's badge_PET): TOC icon and the other addons' switcher.
ns.ICON = (Kit.BadgeIcon and Kit.BadgeIcon("PermanentPet")) or "Interface\\Icons\\INV_Box_PetCarrier_01"
-- The painted paw in the teal arrow: the minimap button.
ns.BUTTON = ns.MEDIA .. "button"

-- -------------------------------------------------------------------- chat

local PREFIX = "|cffffd100PermanentPet:|r "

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

-- Loads both saved tables. A table from an unknown format is set aside under `previous`.
function ns.InitDB()
	local db = type(PermanentPetDB) == "table" and PermanentPetDB or {}
	if db.version ~= nil and db.version ~= ns.DB_VERSION then
		db = { previous = db }
	end
	db.version = ns.DB_VERSION
	Fill(db, DEFAULTS)
	PermanentPetDB = db
	ns.db = db
	local char = type(PermanentPetCharDB) == "table" and PermanentPetCharDB or {}
	Fill(char, CHAR_DEFAULTS)
	PermanentPetCharDB = char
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
ns.COMMANDS = COMMANDS

SLASH_PERMANENTPET1 = "/permanentpet"
SLASH_PERMANENTPET2 = "/ppet"
SlashCmdList.PERMANENTPET = function(text)
	local word = (type(text) == "string" and text or ""):lower():match("^%s*(%S*)")
	if not ns.char then
		return
	end
	Safe("command", COMMANDS[word] or COMMANDS.help)
end

-- The "Summon another pet" key in the game's Key Bindings window (Bindings.xml).
function PermanentPet_Next()
	if ns.char then
		Safe("next", ns.Keeper.Next)
	end
end

-- The "Keep pets out on or off" key.
function PermanentPet_Toggle()
	if ns.char then
		Safe("toggle", function()
			ns.SetEnabled(not ns.char.enabled)
			if ns.Settings.IsShown() then
				ns.Settings.Window():Refresh()
			end
		end)
	end
end

-- -------------------------------------------------------------------- login

ns.On("PLAYER_LOGIN", function()
	if Kit.IsBlocked() then
		return
	end
	ns.InitDB()
	for _, module in ipairs({ ns.Pets, ns.Keeper, ns.Settings }) do
		Safe("setup", module.Setup)
	end
end)
