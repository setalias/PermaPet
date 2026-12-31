-- PermaPet's settings window (the kit's), its minimap button, its place in the other Forever
-- addons' switcher, and the labels of its keys in the game's Key Bindings window.
-- Settings are per character (ns.char); only the minimap button's place is account-wide.

local _, ns = ...
local L = ns.L
local Kit = LibStub("ForeverKit-1")

local Settings = {}
ns.Settings = Settings

-- The part of media/banner.tga (1024x256) the art uses; cut by ForeverKit's tools/make-banner.py.
local BANNER_W, BANNER_H = 760, 256

BINDING_HEADER_PERMAPET = "PermaPet"
BINDING_NAME_PERMAPET_NEXT = L["Summon another pet"]
BINDING_NAME_PERMAPET_BACK = L["Previous pet"]
BINDING_NAME_PERMAPET_TARGET = L["Summon your target's pet"]
BINDING_NAME_PERMAPET_TOGGLE = L["Keep pets out on or off"]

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

-- The When section of the Pet page: what stops it, and new pets on a timer.
local function AddWhen(page)
	page:Section(L["When"], L["never in combat"])
	page:Toggle("respectDismiss", L["Respect a pet I put away"],
		L["It stays away until you change zones or summon one."])
	page:Toggle("hideStealth", L["Hide my pet while I'm stealthed"], L["It comes back when you step out."])
	page:Toggle("skipPvP", L["Not in battlegrounds or arenas"])
	page:Toggle("skipInstance", L["Not in dungeons or raids"])
	local function Random()
		return RANDOM[ns.char.mode] == true
	end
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

-- The Pet page: which pet, what comes back now, the buttons, the picks for "Random from my picks",
-- and when it holds back.
local function BuildPet(page)
	page:Section(L["Which pet"])
	page:Dropdown(L["Pet"], L["Which pet comes back after a login, death, zone change, mount or flight."],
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
	page:Dropdown(L["Favorite pet"], L["Picking one switches to My favorite."], PetChoices, function()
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
	page:Text(L["Set keybinds for these and more in the game's Key Bindings, under PermaPet."])
	-- Shows in the nav under Pet with the page's other sections.
	page:Section(L["My picks"])
	page:Text(L["Select the pets to pick from. With none selected, all your pets are in."])
	page:Buttons({
		{ L["Select all"], 110, function()
			for _, p in ipairs(ns.Pets.Owned()) do
				ns.char.picks[p.guid] = true
			end
			Refresh()
		end },
		{ L["Select none"], 110, function()
			wipe(ns.char.picks)
			Refresh()
		end },
	})
	PicksList(page)
	AddWhen(page)
	page:Section(L["Minimap"])
	page:Check(L["Show the minimap button"], nil, function()
		return not ns.db.minimapHide
	end, function(v)
		ns.db.minimapHide = not v
		Settings.UpdateMinimap()
	end)
	page:Check(L["Swap the minimap button's clicks"], nil, function()
		return ns.db.minimapSwap == true
	end, function(v)
		ns.db.minimapSwap = v and true or false
	end)
end

-- ----------------------------------------------------------------- the Warlock and Hunter pages

-- The four demons as pictures in a row: the summon icon, the name, the buff. A click picks it for
-- db().demon (the main pair or the dungeon pair).
local function DemonPicker(page, db)
	local C = Kit.COLORS
	local tiles = {}
	local function Paint()
		local chosen = db().demon
		for _, t in ipairs(tiles) do
			local on = t.demon.key == chosen
			t.outline(on and C.gold or C.line)
			t.name:SetTextColor(unpack(on and C.gold or C.text))
			t.icon:SetDesaturated(ns.ClassPet.Summon(t.demon) == nil)
		end
	end
	for i, demon in ipairs(ns.ClassPet.DEMONS) do
		local t = CreateFrame("Button", nil, page.content)
		t.demon = demon
		t:SetHeight(92)
		Kit.Tex(t, C.row):SetAllPoints()
		t.outline = Kit.Outline(t, C.line)
		t.icon = t:CreateTexture(nil, "ARTWORK")
		t.icon:SetSize(36, 36)
		t.icon:SetPoint("TOP", 0, -8)
		t.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
		t.name = Kit.Text(t, 12, C.text)
		t.name:SetPoint("TOPLEFT", 4, -48)
		t.name:SetPoint("TOPRIGHT", -4, -48)
		t.name:SetJustifyH("CENTER")
		t.name:SetText(demon.name)
		t.buff = Kit.Text(t, 11, C.dim)
		t.buff:SetPoint("TOPLEFT", t.name, "BOTTOMLEFT", 0, -3)
		t.buff:SetPoint("TOPRIGHT", t.name, "BOTTOMRIGHT", 0, -3)
		t.buff:SetJustifyH("CENTER")
		t.buff:SetWordWrap(true)
		t.buff:SetText(demon.buff)
		t:SetScript("OnClick", function()
			db().demon = demon.key
			ns.ClassPet.Update()
			Paint()
		end)
		tiles[i] = t
	end
	return page:Add({
		tiles = tiles, -- for tests
		refresh = function()
			for _, t in ipairs(tiles) do
				t.icon:SetTexture(ns.ClassPet.Icon(t.demon))
			end
			Paint()
		end,
		place = function(y, width)
			local gap = 8
			local w = math.floor((width - 20 - gap * 3) / 4)
			for i, t in ipairs(tiles) do
				t:ClearAllPoints()
				t:SetPoint("TOPLEFT", 10 + (i - 1) * (w + gap), -(y + 6))
				t:SetWidth(w)
				t:Show()
			end
			return y + 6 + 92 + 8
		end,
	})
end

-- The "Then keep out" dropdown for db().keep (Demonic Pact), greyed out while enabled() is false.
local function KeepDropdown(page, db, enabled)
	page:Dropdown(L["Then keep out"], L["Needs Demonic Pact: a third press summons this demon and the buff stays."],
		function()
			local out = { { "", L["None"] } }
			for _, d in ipairs(ns.ClassPet.DEMONS) do
				out[#out + 1] = { d.key, d.name }
			end
			return out
		end, function()
			return db().keep
		end, function(v)
			db().keep = v
			ns.ClassPet.Update()
		end, nil, enabled)
end

-- A checkbox for ns.char[name][key]. onChange (optional) runs after a change.
local function Flag(page, name, key, label, note, onChange)
	return page:Check(label, note, function()
		return ns.char[name][key] == true
	end, function(v)
		ns.char[name][key] = v and true or false
		if onChange then
			onChange()
		end
	end)
end

-- Keys that only change another key ("SHIFT"), never bound on their own.
local MODIFIERS = { LSHIFT = true, RSHIFT = true, LCTRL = true, RCTRL = true, LALT = true, RALT = true,
	LMETA = true, RMETA = true }

-- A key as the game shows it ("Shift-F"), or "None".
local function KeyText(key)
	if not key then
		return L["None"]
	end
	local ok, text = pcall(_G.GetBindingText, key)
	return ok and type(text) == "string" and text ~= "" and text or key
end

-- The key pressed with the modifiers held now in front ("SHIFT-F").
local function WithModifiers(key)
	local out = key
	if IsShiftKeyDown() then
		out = "SHIFT-" .. out
	end
	if IsControlKeyDown() then
		out = "CTRL-" .. out
	end
	if IsAltKeyDown() then
		out = "ALT-" .. out
	end
	return out
end

-- The button on the Keybind row: click it, press a key (Escape cancels); right-click clears it.
-- The same keybind as in the game's Key Bindings, so a change shows in both.
local function KeyButton(row)
	local b = Kit.FlatButton(row, "", 140, nil)
	b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	local listening = false
	local function Paint()
		b.label:SetText(listening and L["Press a key..."] or KeyText(ns.ClassPet.BoundKey()))
	end
	local function Stop()
		listening = false
		b:SetScript("OnKeyDown", nil)
		b:EnableKeyboard(false) -- a key script turns the keyboard on for the frame: off again
		Paint()
	end
	b:SetScript("OnClick", function(_, mouse)
		if listening then
			Stop()
			return
		end
		if Kit.InCombat() then
			return
		end
		if mouse == "RightButton" then
			ns.ClassPet.SetKey(nil)
			Paint()
			return
		end
		listening = true
		Paint()
		b:SetScript("OnKeyDown", function(_, key)
			if MODIFIERS[key] then
				return
			end
			if key ~= "ESCAPE" then
				ns.ClassPet.SetKey(WithModifiers(key))
			end
			Stop()
		end)
		b:EnableKeyboard(true)
	end)
	b:SetScript("OnHide", function()
		if listening then
			Stop()
		end
	end)
	b.Refresh = Paint
	Paint()
	return b
end

-- The Keybind section: set it right here, and the macro line for an action bar.
local function AddKey(page)
	page:Section(L["Keybind"])
	page:Row(L["Keybind"], L["Click, then press a key. Right-click clears it. Also in the game's Key Bindings."],
		KeyButton)
	page:Text(L["For an action bar button, make a macro with this line: /click PermaPetClassPet"])
end

-- The Unlock buttons at the top of the Warlock and Hunter pages: they read Lock while unlocked.
local lockButtons = {}
local function LockLabel()
	return ns.ClassPet.IsUnlocked() and L["Lock"] or L["Unlock"]
end

-- Brings every Unlock button's label up to date (the icon was locked or unlocked).
function Settings.SyncLock()
	for _, b in ipairs(lockButtons) do
		b.label:SetText(LockLabel())
	end
end

-- Unlock and Reset spot, first on the page, like every movable piece in the family.
local function AddLock(page)
	local row = page:Buttons({
		{ L["Unlock"], 100, function()
			ns.ClassPet.SetUnlocked(not ns.ClassPet.IsUnlocked())
		end },
		{ L["Reset spot"], 100, function()
			ns.ClassPet.ResetSpot()
		end },
	})
	local b = row and rawget(row, "buttons") and row.buttons[1]
	if b and rawget(b, "label") then
		lockButtons[#lockButtons + 1] = b
		b.label:SetText(LockLabel())
	end
end

-- Size, grid and EllesmereUI's unlock mode for the icon (ns.char[name]).
local function AddMoving(page, name)
	page:Slider(L["Size"], nil, 0.5, 2.5, 0.05, function()
		return ns.char[name].scale or 1
	end, function(v)
		ns.char[name].scale = math.floor(v * 100 + 0.5) / 100
		ns.ClassPet.Update()
	end, function(v)
		return ("%d%%"):format(math.floor(v * 100 + 0.5))
	end)
	Flag(page, name, "snap", L["Snap to grid"], L["The icon lines up on an invisible grid when you drop it."])
	page:Slider(L["Grid size"], nil, 2, 32, 1, function()
		return ns.char[name].grid or 8
	end, function(v)
		ns.char[name].grid = math.floor(v + 0.5)
	end, function(v)
		return tostring(math.floor(v + 0.5))
	end)
	Flag(page, name, "eui", L["Unlock with EllesmereUI"],
		L["The icon unlocks and locks along with EllesmereUI's unlock mode."])
end

-- The Warlock page: Demonic Sacrifice (the demon, the one to keep out, Fel Domination), a second
-- pair for dungeons and raids, the icon, the key.
local function BuildWarlock(page)
	local main = function()
		return ns.char.warlock
	end
	local dungeon = function()
		return ns.char.warlockDungeon
	end
	AddLock(page)
	page:Section(L["Demonic Sacrifice"])
	page:Text(L["Pick the buff. First keypress summons, second sacrifices."])
	DemonPicker(page, main)
	local noTalent = page:Text("")
	noTalent.refresh = function()
		noTalent.fs:SetText(ns.ClassPet.Known("sacrifice") and ""
			or L["You don't have Demonic Sacrifice, so keypress only summons your demon."])
	end
	KeepDropdown(page, main)
	Flag(page, "warlock", "felDom", L["Fel Domination first in a fight"],
		L["The summon is much faster. Out of a fight it takes its normal time."], ns.ClassPet.Update)
	Flag(page, "warlock", "reserveOn", L["Keep Soul Shards for other spells"],
		L["For Soulstones, Healthstones and summoning players. The Imp needs none."], ns.ClassPet.Update)
	page:Slider(L["Keep at least"], nil, 1, 10, 1, function()
		return ns.char.warlock.reserve or 2
	end, function(v)
		ns.char.warlock.reserve = math.floor(v + 0.5)
		ns.ClassPet.Update()
	end, function(v)
		local n = math.floor(v + 0.5)
		return n == 1 and L["1 shard"] or L["%d shards"]:format(n)
	end, function()
		return ns.char.warlock.reserveOn == true
	end)

	page:Section(L["Dungeons and raids"])
	local function On()
		return dungeon().on == true
	end
	Flag(page, "warlockDungeon", "on", L["Use another pair in dungeons and raids"],
		L["Back to your usual pair when you leave."], ns.ClassPet.Update)
	DemonPicker(page, dungeon)
	KeepDropdown(page, dungeon, On)

	page:Section(L["Icon"])
	Flag(page, "warlockIcon", "on", L["Show an icon while the buff is gone"],
		L["Out of combat only. Click it to summon or sacrifice."], ns.ClassPet.Update)
	Flag(page, "warlockIcon", "shards", L["Show my Soul Shard count on it"], nil, ns.ClassPet.Update)
	AddMoving(page, "warlockIcon")
	AddKey(page)
end

-- The Hunter page: what the key does, feeding, the icon, the key.
local function BuildHunter(page)
	AddLock(page)
	page:Section(L["Your pet"])
	page:Text(L["One keybind calls your pet, revives it when it's dead, and mends it when it's out."])
	Flag(page, "hunter", "feed", L["Feed my pet when it's not happy"],
		L["Out of combat, the keybind feeds it food from your bags that it eats."], ns.ClassPet.Update)
	local fed = function()
		return ns.char.hunter.feed ~= false
	end
	local nextFood = page:Text("", 12, Kit.COLORS.text)
	nextFood.refresh = function()
		local food = ns.ClassPet.Food()
		nextFood.fs:SetText(food and L["Next feeding: %s"]:format(food.name)
			or L["Next feeding: no food in your bags that it eats."])
	end

	page:Section(L["Food"])
	page:Dropdown(L["Which food first"], L["Food far below your pet's level makes it less happy, so that goes last."],
		function()
			return {
				{ "cheap", L["Cheapest that keeps it happy"] },
				{ "level", L["Highest level"] },
				{ "stack", L["Biggest stack"] },
			}
		end, function()
			return ns.char.hunter.order or "cheap"
		end, function(v)
			ns.char.hunter.order = v
			ns.ClassPet.Update()
			page:Refresh()
		end, nil, fed)
	page:Check(L["Keep food that makes you Well Fed"], L["The buff is for you, not your pet."], function()
		return ns.char.hunter.keepBuff ~= false
	end, function(v)
		ns.char.hunter.keepBuff = v and true or false
		ns.ClassPet.Update()
		page:Refresh()
	end, fed)
	page:Check(L["Keep food I can eat myself"], L["Then it only gets raw meat, fish and the like."], function()
		return ns.char.hunter.keepOwn == true
	end, function(v)
		ns.char.hunter.keepOwn = v and true or false
		ns.ClassPet.Update()
		page:Refresh()
	end, fed)

	page:Section(L["Never feed"])
	page:Dropdown(L["Add a food"], L["Food in your bags that your pet eats."], function()
		local out = { { "", "" } }
		for _, f in ipairs(ns.ClassPet.EdibleInBags()) do
			if not ns.char.hunterNever[f.itemID] then
				out[#out + 1] = { f.itemID, f.name }
			end
		end
		out[1][2] = #out > 1 and L["Pick a food"] or L["No food it eats in your bags"]
		return out
	end, function()
		return ""
	end, function(id)
		if type(id) ~= "number" then
			return
		end
		local name = Kit.String(C_Item.GetItemNameByID(id))
		ns.char.hunterNever[id] = { name = name }
		ns.ClassPet.Update()
		page:Refresh()
	end)
	page:ItemList({
		map = function()
			return ns.char.hunterNever
		end,
		name = function(id, m)
			return Kit.ItemName(id, m.name)
		end,
		summary = function(n)
			return n == 0 and L["Nothing here. Add a food to keep it from your pet."]
				or (n == 1 and L["%d food your pet never gets."] or L["%d foods your pet never gets."]):format(n)
		end,
		changed = function()
			ns.ClassPet.Update()
			page:Refresh()
		end,
	})

	page:Section(L["Icon"])
	Flag(page, "hunterIcon", "on", L["Show an icon when my pet needs me"],
		L["Out of combat, when it's hungry, gone or dead. Click it to feed, call or revive."], ns.ClassPet.Update)
	Flag(page, "hunterIcon", "loyalty", L["Say when my pet is losing loyalty"], L["A line on the icon's tooltip."])
	AddMoving(page, "hunterIcon")
	AddKey(page)
end

-- "Reset page" for the saved tables ns.char[name] of each name, and only those.
local function Resets(...)
	local out = {}
	for i, name in ipairs({ ... }) do
		out[i] = {
			db = function()
				return ns.char[name]
			end,
			defaults = function()
				return ns.ClassPet.TABLES[name]
			end,
		}
	end
	return out
end

-- A power button for ns.char.classPower[key]. On a character of another class it stays off and
-- greyed out, and says which class it is for.
local function ClassPower(key, class, only)
	return {
		get = function()
			return ns.char.classPower[key] ~= false
		end,
		set = function(on)
			ns.char.classPower[key] = on and true or false
			ns.ClassPet.Update()
		end,
		unavailable = function()
			return ns.ClassPet.Class() ~= class and only or nil
		end,
	}
end

-- The pages: Companions, Warlock, Hunter, each its own heading with a power button and its
-- sections under it (Warlock and Hunter start folded; greyed out on other classes).
local function Pages()
	return {
		{ group = "PermaPet" }, -- the window's own heading, not shown
		{ key = "pet", icon = ns.MEDIA .. "page-paw",
		label = L["Companions"], build = BuildPet, aliases = { "companion", "picks", "when" },
			power = {
				get = function()
					return ns.char.enabled ~= false
				end,
				set = function(on)
					ns.SetEnabled(on)
				end,
			} },
		{ key = "warlock", icon = ns.MEDIA .. "page-flame",
		label = L["Warlock"], tag = L["beta"], build = BuildWarlock, collapsed = true,
			power = ClassPower("warlock", "WARLOCK", L["Only for Warlocks."]),
			reset = Resets("warlock", "warlockDungeon", "warlockIcon"),
			aliases = { "classpet", "demon", "sacrifice", "dungeons", "warlockicon" } },
		{ key = "hunter", icon = ns.MEDIA .. "page-bow",
		label = L["Hunter"], tag = L["beta"], build = BuildHunter, collapsed = true,
			power = ClassPower("hunter", "HUNTER", L["Only for Hunters."]),
			reset = Resets("hunter", "hunterIcon"), aliases = { "huntericon" } },
	}
end

-- ----------------------------------------------------------------- the window

-- The window, made on first use.
function Settings.Window()
	if not win then
		win = Kit.NewSettings({
			name = "PermaPetSettings",
			boxes = true,
			db = function()
				return ns.char
			end,
			defaults = ns.CHAR_DEFAULTS,
			onReset = function()
				ns.Keeper.Changed()
				ns.ClassPet.Update()
			end,
			header = { texture = ns.MEDIA .. "banner", width = BANNER_W, height = BANNER_H, texWidth = 1024,
				texHeight = 256 },
			pages = Pages(),
			onError = ns.Fault,
			version = Kit.Version(ns.ADDON),
			suite = "PermaPet",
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
	tooltip:AddLine("PermaPet")
	if not ns.char.enabled then
		tooltip:AddLine(L["Off for this character."], 0.8, 0.4, 0.4)
	end
	local swap = ns.db.minimapSwap == true
	tooltip:AddLine(swap and L["Left-click: summon another pet"] or L["Left-click: settings"], 0.7, 0.7, 0.7)
	tooltip:AddLine(swap and L["Right-click: settings"] or L["Right-click: summon another pet"], 0.7, 0.7, 0.7)
end

-- Left-click opens or closes settings, right-click brings out another pet ("Swap the minimap
-- button's clicks" turns them around).
function Settings.Click(button)
	if (button == "RightButton") ~= (ns.db.minimapSwap == true) then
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
	Kit.RegisterSuite({ key = "PermaPet", title = "PermaPet", icon = ns.ICON, badge = "PET",
		open = function()
			Settings.Open()
		end, window = function()
			return Settings.Window()
		end })
	Settings.minimap = Kit.NewMinimapButton({
		name = "PermaPet",
		icon = ns.BUTTON,
		db = function()
			return ns.db
		end,
		onClick = Settings.Click,
		tooltip = FillTooltip,
	})
end
