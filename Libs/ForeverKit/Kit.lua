-- ForeverKit: small shared pieces for these WoW: Forever addons (BagsNasty, PackYerBags).
-- Each addon ships its own copy in Libs/ForeverKit. LibStub keeps only the newest copy: an
-- older or equal copy loaded later skips every file, a newer one replaces the functions.
--
-- This file: secret-value guards, text helpers, money, events, the log, saved window spots and
-- which look the menus wear (Kit.Look, Kit.SetLook; the drawing itself is in Settings.lua).
-- Nothing here reads the game at file scope.

local MAJOR, MINOR = "ForeverKit-1", 55 -- raise on every kit change, so the newest copy wins

local ADDON, ns = ...
local Kit = LibStub:NewLibrary(MAJOR, MINOR)
-- The other kit files load only when this copy is the one in use.
ns.ForeverKitLoading = Kit
if not Kit then
	return
end

Kit.MINOR = MINOR
-- Where the kit's own textures live, in whichever addon's folder this copy came from.
Kit.MEDIA = "Interface\\AddOns\\" .. ADDON .. "\\Libs\\ForeverKit\\media\\"

-- -------------------------------------------------------------------- block list

-- Players who may not use these addons: one line per player, "Name-Realm" in quotes with a
-- comma after it, spelled as the /who list shows it (case and spaces do not matter):
--     "Texan-Doug",
-- For a listed player every addon that uses the kit quietly does not start: no events, no
-- windows, no commands, nothing in chat. After editing: raise MINOR above and sync the kit
-- into every addon.
Kit.BLOCKED = {
}

-- -------------------------------------------------------------------- secret values

-- True when the client handed over a "secret" value, which may not be compared or used in
-- arithmetic. Every secret value is treated as unknown.
function Kit.IsSecret(value)
	return type(issecretvalue) == "function" and issecretvalue(value) == true
end

-- The value, or nil when it is secret.
function Kit.Known(value)
	if Kit.IsSecret(value) then
		return nil
	end
	return value
end

-- A known number, or nil.
function Kit.Number(value)
	value = Kit.Known(value)
	if type(value) == "number" then
		return value
	end
	return nil
end

-- A known, non-empty string, or nil.
function Kit.String(value)
	value = Kit.Known(value)
	if type(value) == "string" and value ~= "" then
		return value
	end
	return nil
end

-- -------------------------------------------------------------------- text

-- Escape "|" so text typed by a player or read from the game is shown as typed.
function Kit.EscapeText(text)
	return (tostring(text):gsub("|", "||"))
end

-- Text with the game's color codes taken out ("|cffff0000Red|r" -> "Red").
function Kit.StripColors(text)
	return (tostring(text):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|cn[^:]*:", ""):gsub("|r", ""))
end

-- Plain text for a log: links become their [name], colors and icons go.
function Kit.PlainText(text)
	text = tostring(text):gsub("|H.-|h(.-)|h", "%1"):gsub("|T.-|t", "")
	return Kit.StripColors(text)
end

-- True while the player is in combat.
function Kit.InCombat()
	return type(InCombatLockdown) == "function" and InCombatLockdown() == true
end

-- Seconds since the client started, or 0 where the game will not say.
function Kit.Now()
	return type(GetTime) == "function" and GetTime() or 0
end

-- An addon's version from its TOC, or "dev" in an unpackaged copy.
function Kit.Version(addon)
	local version
	local A = C_AddOns
	if type(A) == "table" and type(A.GetAddOnMetadata) == "function" then
		local ok, v = pcall(A.GetAddOnMetadata, addon, "Version")
		version = ok and Kit.String(v) or nil
	end
	if not version or version:sub(1, 1) == "@" then
		return "dev"
	end
	return version
end

-- -------------------------------------------------------------------- block list check

-- "Name-Realm" in lower case without spaces or apostrophes, so list entries and the game's
-- own spelling of a realm compare equal.
local function BlockKey(text)
	return (text:lower():gsub("[%s']", ""))
end

-- True when the player is on Kit.BLOCKED. Unknown until the game knows the character's name
-- and realm; asks again until then and keeps the answer after.
function Kit.IsBlocked()
	if Kit.blocked ~= nil then
		return Kit.blocked
	end
	local name, realm
	if type(UnitFullName) == "function" then
		name, realm = UnitFullName("player")
	end
	name = Kit.String(name)
	if not name and type(UnitName) == "function" then
		name = Kit.String((UnitName("player")))
	end
	realm = Kit.String(realm)
	if not realm and type(GetNormalizedRealmName) == "function" then
		realm = Kit.String(GetNormalizedRealmName())
	end
	if not realm and type(GetRealmName) == "function" then
		realm = Kit.String(GetRealmName())
	end
	if not name or name == "" or name == UNKNOWNOBJECT or not realm or realm == "" then
		return false
	end
	local me = BlockKey(name .. "-" .. realm)
	Kit.blocked = false
	for _, entry in ipairs(Kit.BLOCKED or {}) do
		if type(entry) == "string" and BlockKey(entry) == me then
			Kit.blocked = true
			break
		end
	end
	return Kit.blocked
end

-- -------------------------------------------------------------------- translations

-- The client's language ("deDE"). Latin American Spanish reads the Spanish (Spain) text.
function Kit.Locale()
	local code = type(GetLocale) == "function" and GetLocale() or "enUS"
	if code == "esMX" then
		return "esES"
	end
	return code
end

-- A translation table for an addon: L["English text"] gives the client's language, or the
-- English text itself when there is no translation. Add(code, strings) fills it, and only keeps
-- the strings of the client's own language. Usage:
--   local L, Add = Kit.NewLocale()
--   Add("deDE", { ["Close"] = "Schließen" })
function Kit.NewLocale()
	local L = setmetatable({}, {
		__index = function(_, key)
			return key
		end,
	})
	local mine = Kit.Locale()
	local function Add(code, strings)
		if code == mine and type(strings) == "table" then
			for english, text in pairs(strings) do
				if type(text) == "string" and text ~= "" then
					rawset(L, english, text)
				end
			end
		end
	end
	return L, Add
end

-- The kit's own words (buttons, hints), in every language the addons ship.
local L, Add = Kit.NewLocale()
Kit.L = L
Add("deDE", {
	["Search"] = "Suchen",
	["%s is on"] = "%s ist an",
	["%s is off"] = "%s ist aus",
	["%s is off. Turn it on with the power button in the menu."] =
		"%s ist aus. Schalte es mit dem Ein/Aus-Knopf im Menü ein.",
	["Nothing found for \"%s\". Try another word."] = "Nichts gefunden für \"%s\". Versuch ein anderes Wort.",
	["1 setting found. Click it to go there."] = "1 Einstellung gefunden. Klick sie an, um hinzuspringen.",
	["%d settings found. Click one to go there."] = "%d Einstellungen gefunden. Klick eine an, um hinzuspringen.",
	["Click to open its settings."] = "Klicken, um die Einstellungen zu öffnen.",
	["Reset page"] = "Seite zurücksetzen",
	["Undo"] = "Rückgängig",
	["Brings back the settings you just reset."] = "Stellt die eben zurückgesetzten Einstellungen wieder her.",
	["Puts every setting on this page back to its default. Lists and positions stay."] =
		"Setzt jede Einstellung dieser Seite auf den Standard zurück. Listen und Positionen bleiben.",
	["Your settings are back."] = "Deine Einstellungen sind wieder da.",
	["This page is already at its defaults."] = "Diese Seite steht bereits auf Standard.",
	["1 setting is back to its default."] = "1 Einstellung steht wieder auf Standard.",
	["%d settings are back to their defaults."] = "%d Einstellungen stehen wieder auf Standard.",
	["Close"] = "Schließen",
	["Remove"] = "Entfernen",
	["Clear all"] = "Alle entfernen",
	["Click again"] = "Nochmal klicken",
	["Click to turn it off."] = "Klicken zum Ausschalten.",
	["Click to turn it on."] = "Klicken zum Einschalten.",
	["Ctrl+C copies the selected text. Ctrl+A selects all. Escape closes."] =
		"Strg+C kopiert den markierten Text. Strg+A markiert alles. Esc schließt.",
	["Menu"] = "Menü",
	["Menu look"] = "Aussehen der Menüs",
	["Changes the menus of all these addons at once."] = "Ändert die Menüs all dieser Addons auf einmal.",
	["Night violet"] = "Nachtviolett",
})
Add("frFR", {
	["Search"] = "Rechercher",
	["%s is on"] = "%s est activé",
	["%s is off"] = "%s est désactivé",
	["%s is off. Turn it on with the power button in the menu."] =
		"%s est désactivé. Activez-le avec le bouton marche/arrêt du menu.",
	["Nothing found for \"%s\". Try another word."] = "Rien trouvé pour \"%s\". Essayez un autre mot.",
	["1 setting found. Click it to go there."] = "1 réglage trouvé. Cliquez dessus pour y aller.",
	["%d settings found. Click one to go there."] = "%d réglages trouvés. Cliquez sur l'un d'eux pour y aller.",
	["Click to open its settings."] = "Cliquez pour ouvrir ses réglages.",
	["Reset page"] = "Réinitialiser la page",
	["Undo"] = "Annuler",
	["Brings back the settings you just reset."] = "Rétablit les réglages que vous venez de réinitialiser.",
	["Puts every setting on this page back to its default. Lists and positions stay."] =
		"Remet chaque réglage de cette page à sa valeur par défaut. Les listes et les positions restent.",
	["Your settings are back."] = "Vos réglages sont rétablis.",
	["This page is already at its defaults."] = "Cette page est déjà aux valeurs par défaut.",
	["1 setting is back to its default."] = "1 réglage est revenu à sa valeur par défaut.",
	["%d settings are back to their defaults."] = "%d réglages sont revenus à leur valeur par défaut.",
	["Close"] = "Fermer",
	["Remove"] = "Retirer",
	["Clear all"] = "Tout effacer",
	["Click again"] = "Recliquez",
	["Click to turn it off."] = "Cliquez pour le désactiver.",
	["Click to turn it on."] = "Cliquez pour l'activer.",
	["Ctrl+C copies the selected text. Ctrl+A selects all. Escape closes."] =
		"Ctrl+C copie le texte sélectionné. Ctrl+A sélectionne tout. Échap ferme.",
	["Menu"] = "Menu",
	["Menu look"] = "Apparence des menus",
	["Changes the menus of all these addons at once."] = "Change les menus de tous ces addons en même temps.",
	["Night violet"] = "Violet nocturne",
})
Add("esES", {
	["Search"] = "Buscar",
	["%s is on"] = "%s está activado",
	["%s is off"] = "%s está desactivado",
	["%s is off. Turn it on with the power button in the menu."] =
		"%s está desactivado. Actívalo con el botón de encendido del menú.",
	["Nothing found for \"%s\". Try another word."] = "No se encontró nada para \"%s\". Prueba con otra palabra.",
	["1 setting found. Click it to go there."] = "1 ajuste encontrado. Haz clic para ir a él.",
	["%d settings found. Click one to go there."] = "%d ajustes encontrados. Haz clic en uno para ir a él.",
	["Click to open its settings."] = "Haz clic para abrir sus ajustes.",
	["Reset page"] = "Restablecer página",
	["Undo"] = "Deshacer",
	["Brings back the settings you just reset."] = "Recupera los ajustes que acabas de restablecer.",
	["Puts every setting on this page back to its default. Lists and positions stay."] =
		"Devuelve cada ajuste de esta página a su valor por defecto. Las listas y las posiciones se quedan.",
	["Your settings are back."] = "Tus ajustes han vuelto.",
	["This page is already at its defaults."] = "Esta página ya está en sus valores por defecto.",
	["1 setting is back to its default."] = "1 ajuste ha vuelto a su valor por defecto.",
	["%d settings are back to their defaults."] = "%d ajustes han vuelto a su valor por defecto.",
	["Close"] = "Cerrar",
	["Remove"] = "Quitar",
	["Clear all"] = "Borrar todo",
	["Click again"] = "Haz clic otra vez",
	["Click to turn it off."] = "Haz clic para desactivarlo.",
	["Click to turn it on."] = "Haz clic para activarlo.",
	["Ctrl+C copies the selected text. Ctrl+A selects all. Escape closes."] =
		"Ctrl+C copia el texto seleccionado. Ctrl+A selecciona todo. Esc cierra.",
	["Menu"] = "Menú",
	["Menu look"] = "Aspecto de los menús",
	["Changes the menus of all these addons at once."] = "Cambia los menús de todos estos addons a la vez.",
	["Night violet"] = "Violeta nocturno",
})

-- -------------------------------------------------------------------- the look
--
-- The menus come in two looks: "forever" (WoW Forever, the default: the game's own borders, red
-- buttons and gold) and "night" (Night violet). One choice counts for every addon of the family.
--
-- Saved variables belong to one addon each, so the choice is written into every addon's saved
-- settings the kit can reach, as db.menuLook = { look = "forever", at = <time of the choice> }.
-- Whoever is loaded later reads them all and the newest wins, so an addon that was switched off
-- meanwhile catches up. Nothing is written until a player makes a choice.

local LOOKS = { night = true, forever = true }
-- Kept on Kit, so a newer copy of the kit takes over what an older one collected.
Kit.look = Kit.look or { at = 0 } -- the look in use, and when it was chosen (0: nobody chose yet)
if Kit.look.at == 0 then
	Kit.look.id = "forever" -- also over the default of an older copy that loaded first
end
Kit.lookDbs = Kit.lookDbs or {} -- functions that return an addon's saved settings
Kit.lookParts = Kit.lookParts or {} -- { object, fn, a, b }: what redraws itself when the look changes

-- The look in use: "night" or "forever".
function Kit.Look()
	return Kit.look.id
end

-- Has fn(object, a, b, part) called after every change of look; part[3] and part[4] are a and b.
function Kit.OnLook(object, fn, a, b)
	Kit.lookParts[#Kit.lookParts + 1] = { object, fn, a, b }
end

-- Names a function that returns an addon's saved settings (nil before login is fine), so the
-- choice is read from there and kept there.
function Kit.AddLookDb(fn)
	if type(fn) ~= "function" then
		return
	end
	for _, known in ipairs(Kit.lookDbs) do
		if known == fn then
			return
		end
	end
	Kit.lookDbs[#Kit.lookDbs + 1] = fn
end

-- Every saved table the choice may live in, each once: those of the settings windows made so far
-- and those of the registered addons (Kit.RegisterSuite).
local function LookTables()
	local out, seen = {}, {}
	-- Adds what fn returns, when it is a table not seen before. An addon's error stays its own.
	local function Take(fn)
		if type(fn) ~= "function" then
			return
		end
		local ok, db = pcall(fn)
		if ok and type(db) == "table" and not seen[db] then
			seen[db] = true
			out[#out + 1] = db
		end
	end
	for _, entry in ipairs(Kit.suite or {}) do
		if type(entry.db) == "function" then
			Take(entry.db)
		elseif type(entry.window) == "function" then
			local ok, window = pcall(entry.window)
			if ok and type(window) == "table" then
				Take(window.db)
			end
		end
	end
	for _, fn in ipairs(Kit.lookDbs) do
		Take(fn)
	end
	return out
end

-- The choice saved in db: its look and time, or nil when there is none (or it is damaged).
local function SavedLook(db)
	local saved = rawget(db, "menuLook")
	if type(saved) == "table" and LOOKS[saved.look] and type(saved.at) == "number" then
		return saved.look, saved.at
	end
	return nil
end

-- Writes the choice in use into every saved table that has none or an older one.
local function SaveLook(tables)
	if Kit.look.at <= 0 then
		return
	end
	for _, db in ipairs(tables) do
		local _, at = SavedLook(db)
		if not at or at < Kit.look.at then
			db.menuLook = { look = Kit.look.id, at = Kit.look.at }
		end
	end
end

-- Takes over the newest saved choice and brings every addon's saved settings up to date with it.
-- Runs at login and whenever a kit window opens.
function Kit.SyncLook()
	local tables = LookTables()
	local was = Kit.look.id
	for _, db in ipairs(tables) do
		local id, at = SavedLook(db)
		if id and at > Kit.look.at then
			Kit.look.id, Kit.look.at = id, at
		end
	end
	SaveLook(tables)
	if Kit.look.id ~= was and Kit.ApplyLook then
		Kit.ApplyLook()
	end
end

-- The player picked a look: every open kit window and panel changes at once, and the choice is
-- saved for all the addons. False for a look that does not exist.
function Kit.SetLook(id)
	if not LOOKS[id] then
		return false
	end
	Kit.SyncLook()
	if id == Kit.look.id then
		return true
	end
	-- Always later than the choice before it, also when the computer's clock was set back.
	local now = type(_G.time) == "function" and tonumber((_G.time())) or 0
	Kit.look.id, Kit.look.at = id, math.max(now, Kit.look.at + 1)
	SaveLook(LookTables())
	if Kit.ApplyLook then
		Kit.ApplyLook()
	end
	return true
end

-- The first loading screen comes after every addon's login work: by then all saved settings are
-- there and every addon of the family has registered.
Kit.lookFrame = Kit.lookFrame or CreateFrame("Frame")
Kit.lookFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
Kit.lookFrame:SetScript("OnEvent", function(frame)
	frame:UnregisterEvent("PLAYER_ENTERING_WORLD")
	if not Kit.IsBlocked() then
		Kit.SyncLook()
	end
end)

-- -------------------------------------------------------------------- money

-- "1g 2s 3c", "2s 3c" or "3c". "?" for anything but a number.
function Kit.MoneyText(copper)
	if type(copper) ~= "number" then
		return "?"
	end
	local g = math.floor(copper / 10000)
	local s = math.floor(copper / 100) % 100
	local c = copper % 100
	-- The game's own coin letters ("g s c", German "g s k").
	local G, S, C = GOLD_AMOUNT_SYMBOL or "g", SILVER_AMOUNT_SYMBOL or "s", COPPER_AMOUNT_SYMBOL or "c"
	if g > 0 then
		return ("%d%s %d%s %d%s"):format(g, G, s, S, c, C)
	elseif s > 0 then
		return ("%d%s %d%s"):format(s, S, c, C)
	end
	return ("%d%s"):format(c, C)
end

-- Money with the game's coin icons where the client offers them, else Kit.MoneyText.
function Kit.Money(copper)
	local C = C_CurrencyInfo
	local fn = (type(C) == "table" and C.GetCoinTextureString) or GetCoinTextureString
	if type(fn) == "function" and type(copper) == "number" then
		local ok, text = pcall(fn, copper)
		if ok and type(text) == "string" and text ~= "" then
			return text
		end
	end
	return Kit.MoneyText(copper)
end

-- -------------------------------------------------------------------- events

-- A private event hub: returns On(event, handler). Several handlers may listen to one event;
-- each runs under pcall, and onError(event .. ": " .. message) hears about a failure.
function Kit.NewEvents(onError)
	local frame = CreateFrame("Frame")
	local handlers = {}
	frame:SetScript("OnEvent", function(_, event, ...)
		if Kit.IsBlocked() then
			frame:UnregisterAllEvents()
			return
		end
		for _, handler in ipairs(handlers[event] or {}) do
			local ok, err = pcall(handler, event, ...)
			if not ok and onError then
				onError(event .. ": " .. tostring(err))
			end
		end
	end)
	return function(event, handler)
		if not handlers[event] then
			handlers[event] = {}
			frame:RegisterEvent(event)
		end
		table.insert(handlers[event], handler)
	end
end

-- -------------------------------------------------------------------- the log

Kit.LOG_MAX = 500

-- Adds a line to db.log, newest last, at most Kit.LOG_MAX lines. The same line twice in a row
-- is kept once. Swaps, sales and errors go here instead of chat.
function Kit.Log(db, message)
	if type(db) ~= "table" then
		return
	end
	local text = Kit.PlainText(message)
	if db.logLast == text then
		return
	end
	db.logLast = text
	local log = type(db.log) == "table" and db.log or {}
	db.log = log
	local stamp = type(date) == "function" and date("%Y-%m-%d %H:%M:%S") or "?"
	log[#log + 1] = stamp .. "  " .. text
	while #log > Kit.LOG_MAX do
		table.remove(log, 1)
	end
end

-- -------------------------------------------------------------------- window spots

-- Saves where a window sits as db[key] = { point, relativePoint, x, y }.
function Kit.SavePoint(db, frame, key)
	local point, _, relativePoint, x, y = frame:GetPoint(1)
	if point and type(db) == "table" then
		db[key] = { point, relativePoint, x, y }
	end
end

-- Puts a window back where Kit.SavePoint left it. Returns true when there was a saved spot.
function Kit.RestorePoint(db, frame, key)
	local p = type(db) == "table" and db[key]
	if type(p) ~= "table" or not p[1] then
		return false
	end
	frame:ClearAllPoints()
	frame:SetPoint(p[1], UIParent, p[2], p[3], p[4])
	return true
end

-- -------------------------------------------------------------------- right-click menus

-- Menus lifted by Kit.LiftMenu: [menu] = the strata it had, put back when it closes (the game
-- reuses menu frames for every addon's menus).
local lifted = setmetatable({}, { __mode = "k" })

-- Puts a game menu above every window, ours included: our windows sit in FULLSCREEN_DIALOG (over
-- the settings window), where the game's menus open too and so ended up behind them.
function Kit.LiftMenu(menu)
	if type(menu) ~= "table" or type(menu.SetFrameStrata) ~= "function" then
		return
	end
	if not lifted[menu] then
		lifted[menu] = menu.GetFrameStrata and menu:GetFrameStrata() or "FULLSCREEN_DIALOG"
		if menu.HookScript then
			menu:HookScript("OnHide", function(self)
				if lifted[self] then
					self:SetFrameStrata(lifted[self])
				end
			end)
		end
	end
	menu:SetFrameStrata("TOOLTIP")
	if menu.Raise then
		menu:Raise()
	end
end

-- Opens the game's right-click menu (MenuUtil.CreateContextMenu) at owner, above our windows.
-- generator(owner, root) fills it. Returns false when the client has no such menus.
function Kit.ContextMenu(owner, generator)
	local M = _G.MenuUtil
	if type(M) ~= "table" or type(M.CreateContextMenu) ~= "function" then
		return false
	end
	-- A submenu is a menu frame of its own, opened later with no owner: the game puts it back in
	-- FULLSCREEN_DIALOG, behind our windows. The root's "menu acquired" callback is told of every
	-- menu frame in the tree as it opens, so each one is lifted.
	Kit.LiftMenu(M.CreateContextMenu(owner, function(region, root, ...)
		if type(root) == "table" and type(root.AddMenuAcquiredCallback) == "function" then
			root:AddMenuAcquiredCallback(Kit.LiftMenu)
		end
		return generator(region, root, ...)
	end))
	return true
end
