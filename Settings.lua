-- PermanentPet's settings window (the kit's), its minimap button, its place in the other Forever
-- addons' switcher, and the labels of its keys in the game's Key Bindings window.
-- Settings are per character (ns.char); only the minimap button's place is account-wide.

local _, ns = ...
local L = ns.L
local Kit = LibStub("ForeverKit-1")

local Settings = {}
ns.Settings = Settings

local BANNER_W, BANNER_H = 1024, 341 -- the part of media/banner.tga the art uses (tools/make-banner.py)

BINDING_HEADER_PERMANENTPET = "PermanentPet"
BINDING_NAME_PERMANENTPET_NEXT = L["Summon another pet"]
BINDING_NAME_PERMANENTPET_TOGGLE = L["Keep pets out on or off"]

local RANDOM = { all = true, picks = true, starred = true }

-- A pet's name with its icon in front, for dropdowns and lines.
local function PetLabel(pet)
	if not pet then
		return L["None"]
	end
	return ("|T%s:16:16:0:0:64:64:5:59:5:59|t %s"):format(tostring(pet.icon or ns.ICON), Kit.EscapeText(pet.name))
end

-- The mode choices for the dropdown.
local function ModeChoices()
	return {
		{ "last", L["The pet I had out last"] },
		{ "favorite", L["My favorite"] },
		{ "all", L["Random from all my pets"] },
		{ "picks", L["Random from my picks"] },
		{ "starred", L["Random from pet journal favorites"] },
	}
end

-- Every pet, for the favorite dropdown.
local function PetChoices()
	local out = {}
	for _, p in ipairs(ns.Pets.Owned()) do
		out[#out + 1] = { p.guid, PetLabel(p) }
	end
	return out
end

-- One line on what happens now: which pet comes back, or why none does.
local function StatusText()
	local char = ns.char
	if not char.enabled then
		return L["Off for this character. Turn it on with the power button."]
	end
	if #ns.Pets.Owned() == 0 then
		return L["No pets found in your journal yet."]
	end
	if ns.Keeper.state.paused then
		return L["You put your pet away, so it stays away until you change zones or summon one."]
	end
	local pet = ns.Pets.Find(char.current, char.currentSpecies)
	if char.mode == "favorite" then
		pet = ns.Pets.Find(char.favorite, char.favoriteSpecies) or pet
	end
	if not pet then
		if char.mode == "last" then
			return L["Summon any pet once, and it will keep coming back."]
		end
		return L["A pet comes out at the next safe moment."]
	end
	return L["Comes back: %s"]:format(PetLabel(pet))
end

-- ----------------------------------------------------------------- the picks list

-- Every pet you own, each with a checkbox: ticked pets are the few "Random from my picks" uses.
local function PicksList(page)
	local C = Kit.COLORS
	local rows, pets = {}, {}
	local function Row(i)
		if rows[i] then
			return rows[i]
		end
		local r = CreateFrame("Frame", nil, page.content)
		r:SetHeight(26)
		Kit.Tex(r, C.row):SetAllPoints()
		r:EnableMouse(true)
		r.check = Kit.Checkbox(r, function()
			return r.guid and ns.char.picks[r.guid] == true
		end, function(v)
			if r.guid then
				ns.char.picks[r.guid] = v or nil
				ns.Keeper.Changed()
			end
		end)
		r.check:SetPoint("LEFT", 8, 0)
		r.icon = r:CreateTexture(nil, "ARTWORK")
		r.icon:SetSize(20, 20)
		r.icon:SetPoint("LEFT", r.check, "RIGHT", 10, 0)
		r.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
		r.name = Kit.Text(r, 12, C.text)
		r.name:SetPoint("LEFT", r.icon, "RIGHT", 8, 0)
		r.name:SetPoint("RIGHT", -8, 0)
		r.name:SetWordWrap(false)
		r:SetScript("OnMouseUp", function()
			r.check:Click()
		end)
		rows[i] = r
		return r
	end
	return page:Add({
		refresh = function()
			wipe(pets)
			for _, p in ipairs(ns.Pets.Owned()) do
				pets[#pets + 1] = p
			end
			for i, p in ipairs(pets) do
				local r = Row(i)
				r.guid = p.guid
				r.icon:SetTexture(p.icon)
				r.name:SetText(Kit.EscapeText(p.name))
				r.check.Paint()
			end
			for i = #pets + 1, #rows do
				rows[i]:Hide()
				rows[i].guid = nil
			end
		end,
		place = function(y)
			for i = 1, #pets do
				local r = rows[i]
				r:ClearAllPoints()
				r:SetPoint("TOPLEFT", 0, -y)
				r:SetPoint("TOPRIGHT", 0, -y)
				r:Show()
				y = y + 28
			end
			return y
		end,
	})
end

-- ----------------------------------------------------------------- pages

local win -- the kit window, made on first use

-- Reloads the open page (after a pet or the mode changed).
local function Refresh()
	if win and win:IsShown() then
		win:Refresh()
	end
end

-- The Pet page: which pet, what comes back now, and the buttons.
local function BuildPet(page)
	page:Section(L["Which pet"])
	page:Dropdown(L["Keep out"], L["Which pet comes back after a login, death, zone change, mount or flight."],
		ModeChoices, function()
			return ns.char.mode
		end, function(v)
			ns.char.mode = v
			ns.Keeper.state.swap = false
			if v == "favorite" and ns.char.favorite == "" then
				-- No favorite picked yet: the pet out now (or last) becomes it.
				ns.char.favorite = ns.Pets.Summoned() or ns.char.current
				local pet = ns.Pets.Info(ns.char.favorite)
				ns.char.favoriteSpecies = pet and pet.species or 0
			end
			ns.Keeper.Changed()
			Refresh()
		end)
	-- Always open: picking a favorite also switches the mode to it, so it never looks stuck.
	page:Dropdown(L["Favorite pet"], L["Picking one switches Keep out to My favorite."], PetChoices, function()
		return ns.char.favorite
	end, function(v)
		local pet = ns.Pets.Info(v)
		ns.char.favorite = v
		ns.char.favoriteSpecies = pet and pet.species or 0
		if ns.char.mode ~= "favorite" then
			ns.char.mode = "favorite"
			ns.Keeper.state.swap = false
		end
		ns.Keeper.Changed()
		Refresh()
	end, L["No pets yet"])
	page:Text(page:PageLink("picks", L["Choose your picks"]) .. "  " .. L["for Random from my picks."])
	page:Section(L["Right now"])
	local status = page:Text("", 12, Kit.COLORS.text)
	status.refresh = function()
		status.fs:SetText(StatusText())
	end
	page:Buttons({
		{ L["Summon another pet"], 170, function()
			ns.Keeper.Next()
			C_Timer.After(0.5, Refresh)
		end },
		{ L["Put my pet away"], 150, function()
			ns.Pets.Dismiss()
			ns.Keeper.PlayerDismissed()
			C_Timer.After(0.5, Refresh)
		end },
	})
	page:Text(L["Bind both to keys in the game's Key Bindings, under PermanentPet."])
	page:Section(L["Minimap"])
	page:Check(L["Show the minimap button"], nil, function()
		return not ns.db.minimapHide
	end, function(v)
		ns.db.minimapHide = not v
		Settings.UpdateMinimap()
	end)
end

-- The Picks page: tick the pets "Random from my picks" chooses from.
local function BuildPicks(page)
	page:Section(L["My picks"])
	page:Text(L["Tick the pets to pick from. With none ticked, all your pets are in."])
	page:Buttons({
		{ L["Tick all"], 110, function()
			for _, p in ipairs(ns.Pets.Owned()) do
				ns.char.picks[p.guid] = true
			end
			Refresh()
		end },
		{ L["Untick all"], 110, function()
			wipe(ns.char.picks)
			Refresh()
		end },
	})
	PicksList(page)
end

-- The When page: what stops it, and new pets on a timer.
local function BuildWhen(page)
	page:Section(L["Hold back"], L["never in combat"])
	page:Toggle("respectDismiss", L["Respect a pet I put away"],
		L["It stays away until you change zones or summon one."])
	page:Toggle("hideStealth", L["Hide my pet while I'm stealthed"], L["It comes back when you step out."])
	page:Toggle("skipPvP", L["Not in battlegrounds or arenas"])
	page:Toggle("skipInstance", L["Not in dungeons or raids"])
	local function Random()
		return RANDOM[ns.char.mode] == true
	end
	page:Section(L["Variety"], L["random modes only"])
	page:Cycler(L["New pet every"], nil, function()
		return {
			{ 0, L["Never"] },
			{ 10, L["10 minutes"] },
			{ 30, L["30 minutes"] },
			{ 60, L["1 hour"] },
		}
	end, function()
		return ns.char.rotate
	end, function(v)
		ns.char.rotate = v
		ns.Keeper.state.lastNew = 0
	end, 140, Random)
	page:Toggle("newOnZone", L["New pet in each new zone"], nil, nil, Random)
end

-- The Commands page.
local function BuildHelp(page)
	page:Section(L["Commands"])
	for _, line in ipairs(ns.Help()) do
		page:Text(line)
	end
end

local PAGES = {
	{ group = "PermanentPet", power = {
		get = function()
			return ns.char.enabled ~= false
		end,
		set = function(on)
			ns.SetEnabled(on)
		end,
	} },
	{ key = "pet", label = L["Pet"], subtitle = L["Your companion, always at your side."], build = BuildPet },
	{ key = "picks", label = L["Picks"], subtitle = L["The few pets to pick from."], build = BuildPicks,
		reset = false },
	{ key = "when", label = L["When"], subtitle = L["When it holds back, and new pets now and then."],
		build = BuildWhen },
	{ key = "help", label = L["Commands"], subtitle = L["Every command."], build = BuildHelp, reset = false },
}

-- ----------------------------------------------------------------- the window

-- The window, made on first use.
function Settings.Window()
	if not win then
		win = Kit.NewSettings({
			name = "PermanentPetSettings",
			db = function()
				return ns.char
			end,
			defaults = ns.CHAR_DEFAULTS,
			onReset = function()
				ns.Keeper.Changed()
			end,
			header = { texture = ns.MEDIA .. "banner", width = BANNER_W, height = BANNER_H, texWidth = 1024,
				texHeight = 512, margin = 4, x = 8, fadeFrom = 0.7 },
			pages = PAGES,
			onError = ns.Fault,
			version = Kit.Version(ns.ADDON),
			suite = "PermanentPet",
		})
		Settings.pages = win.pages -- for tests
	end
	return win
end

-- Opens the window on page key (or the last page shown).
function Settings.Open(key)
	Settings.Window():Open(key)
end

-- True while the window is open.
function Settings.IsShown()
	return win ~= nil and win:IsShown()
end

-- Opens or closes the window.
function Settings.Toggle()
	if Settings.IsShown() then
		win:Close()
	else
		Settings.Open()
	end
end

-- ----------------------------------------------------------------- minimap button

-- The minimap tooltip.
local function FillTooltip(tooltip)
	tooltip:AddLine("PermanentPet")
	if not ns.char.enabled then
		tooltip:AddLine(L["Off for this character."], 0.8, 0.4, 0.4)
	end
	tooltip:AddLine(L["Left-click: settings"], 0.7, 0.7, 0.7)
	tooltip:AddLine(L["Right-click: summon another pet"], 0.7, 0.7, 0.7)
end

-- Left-click opens or closes settings, right-click brings out another pet.
function Settings.Click(button)
	if button == "RightButton" then
		ns.Keeper.Next()
	else
		Settings.Toggle()
	end
end

-- Shows or hides the minimap button per the setting.
function Settings.UpdateMinimap()
	if Settings.minimap then
		Settings.minimap:Update()
	end
end

-- At login: the switcher entry and the minimap button.
function Settings.Setup()
	Kit.RegisterSuite({ key = "PermanentPet", title = "PermanentPet", icon = ns.ICON, badge = "PET",
		open = function()
			Settings.Open()
		end, window = function()
			return Settings.Window()
		end })
	Settings.minimap = Kit.NewMinimapButton({
		name = "PermanentPet",
		icon = ns.BUTTON,
		db = function()
			return ns.db
		end,
		onClick = Settings.Click,
		tooltip = FillTooltip,
	})
end
