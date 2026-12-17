-- A small stand-in for the WoW: Forever client, enough to load PermaPet and drive it.
-- Tests describe the game in a state table (Mock.DefaultState), call Mock.Login(state), then
-- change the state, fire events and run the poll (Mock.Tick).

local Mock = {}

local frames = {}

local function NewFrame(kind, name)
	local f = { kind = kind, name = name, scripts = {}, events = {}, shown = false, text = "" }
	function f:RegisterEvent(event)
		self.events[event] = true
	end
	function f:UnregisterEvent(event)
		self.events[event] = nil
	end
	function f:SetScript(script, fn)
		self.scripts[script] = fn
		-- As in the game: a key script turns keyboard input on, and keys stop at the frame.
		if fn and (script == "OnKeyDown" or script == "OnKeyUp") then
			self.keyboard = true
		end
	end
	function f:EnableKeyboard(on)
		self.keyboard = on and true or false
	end
	function f:SetPropagateKeyboardInput(on) -- restricted-ok: mock
		self.propagate = on and true or false
	end
	function f:GetScript(script)
		return self.scripts[script]
	end
	-- Anchors, kept so tests can see where a window was placed.
	function f:SetPoint(...)
		local anchors = rawget(self, "anchors") or {}
		anchors[#anchors + 1] = { ... }
		rawset(self, "anchors", anchors)
	end
	function f:ClearAllPoints()
		rawset(self, "anchors", {})
	end
	function f:Show()
		self.shown = true
	end
	function f:Hide()
		self.shown = false
		if self.scripts.OnHide then
			self.scripts.OnHide(self)
		end
	end
	function f:IsShown()
		return self.shown
	end
	function f:SetText(text)
		self.text = text
	end
	function f:GetText()
		return self.text
	end
	function f:SetTitle(title)
		self.title = title
	end
	function f:HighlightText()
		self.highlighted = true
	end
	function f:CreateFontString()
		return NewFrame("FontString")
	end
	function f:CreateTexture()
		return NewFrame("Texture")
	end
	function f:GetStringHeight()
		return 12
	end
	function f:GetWidth()
		return 140
	end
	function f:IsVisible()
		return self.shown
	end
	function f:SetAlpha(a)
		self.alpha = a
	end
	function f:SetShown(on)
		if on then
			self:Show()
		else
			self.shown = false
		end
	end
	function f:SetEnabled(on)
		self.enabled = on and true or false
	end
	function f:IsEnabled()
		return rawget(self, "enabled") ~= false
	end
	function f:SetChecked(v)
		self.checked = v and true or false
	end
	function f:GetChecked()
		return self.checked == true
	end
	function f:GetFrameLevel()
		return 1
	end
	f.attributes = {}
	function f:SetAttribute(key, value)
		self.attributes[key] = value
	end
	function f:GetAttribute(key)
		return self.attributes[key]
	end
	setmetatable(f, {
		-- Any game method the mock does not model is a no-op. Refresh and Paint are the kit's own
		-- optional fields on its controls (never game methods), so those stay nil when unset.
		__index = function(_, key)
			if key == "Refresh" or key == "Paint" then
				return nil
			end
			return function() end
		end,
	})
	frames[#frames + 1] = f
	if name then
		_G[name] = f
	end
	return f
end


function Mock.Fire(event, ...)
	for _, f in ipairs(frames) do
		if f.events[event] and f.scripts.OnEvent then
			f.scripts.OnEvent(f, event, ...)
		end
	end
end

-- Runs every OnUpdate script once, as if 0.2 seconds went by.
function Mock.Tick()
	for _, f in ipairs(frames) do
		if f.scripts.OnUpdate then
			f.scripts.OnUpdate(f, 0.2)
		end
	end
end

local timers = {}

-- Runs the waiting C_Timer callbacks (and any they schedule).
function Mock.RunTimers()
	local guard = 0
	while #timers > 0 do
		guard = guard + 1
		assert(guard < 100, "timers keep scheduling timers")
		local batch = timers
		timers = {}
		for _, fn in ipairs(batch) do
			fn()
		end
	end
end


local tickers = {}

-- Runs every C_Timer ticker once (one poll).
function Mock.Poll()
	for _, fn in ipairs(tickers) do
		fn()
	end
end

-- Five pets: [guid] = { species, name, starred }.
function Mock.DefaultState()
	return {
		now = 100,
		combat = false,
		dead = false,
		taxi = false,
		vehicle = false,
		mounted = false,
		stealth = false,
		casting = false,
		buffs = {}, -- names of the buffs on you
		instance = "none",
		out = nil, -- GUID of the pet out
		summonFails = false, -- summons do nothing (a stun, the global cooldown)
		stuck = {}, -- [GUID] = true: this pet never comes out (a cooldown, a holiday pet)
		targetSpecies = nil, -- species of the companion pet you target
		pets = {
			{ guid = "BattlePet-0-A", species = 1, name = "Ancona Chicken" },
			{ guid = "BattlePet-0-B", species = 2, name = "Bombay Cat", starred = true },
			{ guid = "BattlePet-0-C", species = 3, name = "Cockroach" },
			{ guid = "BattlePet-0-D", species = 4, name = "Dragonhawk Hatchling", starred = true },
			{ guid = "BattlePet-0-E", species = 5, name = "Emerald Whelpling" },
		},
	}
end

-- Installs the game functions PermaPet uses, reading state.
local function Install(state)
	frames, timers, tickers = {}, {}, {}
	Mock.chat = {}
	Mock.summons = {} -- GUIDs summoned, in order
	Mock.dismissals = 0
	_G.issecretvalue = function()
		return false
	end
	_G.DEFAULT_CHAT_FRAME = { AddMessage = function(_, text)
		Mock.chat[#Mock.chat + 1] = text
	end }
	_G.CreateFrame = function(kind, name, parent)
		local f = NewFrame(kind, name)
		rawset(f, "mockParent", parent)
		return f
	end
	_G.UIParent = NewFrame("Frame", "UIParent")
	_G.IsShiftKeyDown = function()
		return state.shift == true
	end
	_G.IsControlKeyDown = function()
		return false
	end
	_G.IsAltKeyDown = function()
		return false
	end
	_G.UISpecialFrames = {}
	_G.SlashCmdList = {}
	_G.GameTooltip = NewFrame("GameTooltip", "GameTooltip")
	_G.Minimap = NewFrame("Minimap", "Minimap")
	_G.InCombatLockdown = function()
		return state.combat
	end
	_G.UnitAffectingCombat = function()
		return state.combat
	end
	_G.GetLocale = function() return "enUS" end
	_G.GetTime = function() return state.now end
	_G.C_Timer = {
		After = function(_, fn)
			timers[#timers + 1] = fn
		end,
		NewTicker = function(_, fn)
			tickers[#tickers + 1] = fn
			return { Cancel = function() end }
		end,
	}
	Mock.disabled = {}
	Mock.bindings = state.bindings or {}
	Mock.savedBindings = nil
	_G.GetBindingKey = function(command)
		local keys = {}
		for key, cmd in pairs(Mock.bindings) do
			if cmd == command then
				keys[#keys + 1] = key
			end
		end
		table.sort(keys)
		return keys[1], keys[2]
	end
	_G.SetBinding = function(key, command) Mock.bindings[key] = command; return true end
	_G.GetCurrentBindingSet = function() return 1 end
	_G.SaveBindings = function(set) Mock.savedBindings = set end
	_G.InCombatLockdown = function() return state.combat == true end
	_G.C_AddOns = {
		GetAddOnMetadata = function() return "@project-version@" end,
		IsAddOnLoaded = function(name) return (state.loadedAddons or {})[name] == true end,
		DisableAddOn = function(name, character) Mock.disabled[#Mock.disabled + 1] = { name, character } end,
		SaveAddOns = function() Mock.addonsSaved = true end,
	}
	_G.UnitName = function() return "Tester" end
	_G.UnitGUID = function() return "Player-1-0000ABCD" end
	_G.UnitFullName = function() return "Tester", "Realm" end
	_G.GetRealmName = function() return "Realm" end
	_G.GetNormalizedRealmName = function() return "Realm" end
	_G.UnitIsDeadOrGhost = function() return state.dead end
	_G.UnitBattlePetSpeciesID = function(unit)
		return unit == "target" and state.targetSpecies or nil
	end
	_G.UnitIsFeignDeath = function() return false end
	_G.UnitOnTaxi = function() return state.taxi end
	_G.UnitInVehicle = function() return state.vehicle end
	_G.IsMounted = function() return state.mounted end
	_G.IsStealthed = function() return state.stealth end
	_G.UnitCastingInfo = function() return state.casting and "Fireball" or nil end
	_G.UnitChannelInfo = function() return nil end
	_G.IsInInstance = function() return state.instance ~= "none", state.instance end
	_G.C_UnitAuras = { GetAuraDataByIndex = function(_, i)
		local b = state.buffs[i]
		if type(b) == "table" then
			return b
		end
		return b and { name = b } or nil
	end }
	-- Class pets: state.class, state.spells = { [name] = spellID } known, state.demon = family of the
	-- pet out (nil: none), state.shards.
	local SPELL_NAMES = {
		[688] = "Summon Imp", [697] = "Summon Voidwalker", [712] = "Summon Succubus", [691] = "Summon Felhunter",
		[18788] = "Demonic Sacrifice", [18708] = "Fel Domination", [883] = "Call Pet", [982] = "Revive Pet",
		[136] = "Mend Pet",
	}
	_G.UnitClass = function()
		return "Class", state.class or "PRIEST"
	end
	_G.C_Spell = {
		GetSpellName = function(id)
			return SPELL_NAMES[id]
		end,
		GetSpellInfo = function(name)
			local id = (state.spells or {})[name]
			return id and { name = name, spellID = id, iconID = 2000 + id } or nil
		end,
		GetSpellTexture = function(id)
			return 3000 + id
		end,
	}
	_G.UnitExists = function(unit)
		return unit == "pet" and (state.demon ~= nil or state.petOut == true)
	end
	_G.UnitIsDead = function(unit)
		return unit == "pet" and state.petDead == true
	end
	_G.UnitCreatureFamily = function()
		return state.demon
	end
	-- state.bag = { { itemID, name, level, count, price, classID, buff } } in bag 0 (classID 0 food
	-- and drink, 7 raw; buff: its tooltip says Well Fed); state.edible = { [itemID] = true };
	-- state.petLevel = the pet's level.
	local function BagItem(id)
		for _, it in ipairs(state.bag or {}) do
			if it[1] == id then
				return it
			end
		end
	end
	_G.C_Item = {
		GetItemCount = function(id)
			if id == 6265 then
				return state.shards or 0
			end
			local it = BagItem(id)
			return it and it[4] or 0
		end,
		GetItemNameByID = function(id)
			local it = BagItem(id)
			return it and it[2]
		end,
		GetItemInfo = function(id)
			local it = BagItem(id)
			if it then
				return it[2], nil, 1, it[3], nil, nil, nil, 20, nil, nil, it[5], it[6]
			end
		end,
	}
	_G.C_TooltipInfo = {
		GetItemByID = function(id)
			local it = BagItem(id)
			return it and { lines = { { leftText = it[2] },
				it[7] and { leftText = "Use: Restores health. If you eat for 10 seconds you will become well fed." } or nil } }
		end,
	}
	_G.UnitLevel = function(unit)
		return unit == "pet" and state.petLevel or 60
	end
	_G.C_Container = {
		GetContainerNumSlots = function(bag)
			return bag == 0 and #(state.bag or {}) or 0
		end,
		GetContainerItemInfo = function(bag, slot)
			local it = bag == 0 and (state.bag or {})[slot]
			return it and { itemID = it[1], stackCount = it[4], iconFileID = 4000 + it[1] } or nil
		end,
	}
	_G.C_PetInfo = {
		GetPetHappiness = function()
			return state.happiness, 100, state.loyaltyRate or 0
		end,
		CanPetEatItem = function(id)
			return (state.edible or {})[id] == true
		end,
	}
	_G.EllesmereUI = state.eui
	_G.time = function()
		return state.now
	end
	_G.UIParent = NewFrame("Frame", "UIParent")
	_G.wipe = function(t)
		for k in pairs(t) do
			t[k] = nil
		end
		return t
	end
	_G.hooksecurefunc = function(t, name, hook)
		local raw = t[name]
		t[name] = function(...)
			local a, b, c = raw(...)
			hook(...)
			return a, b, c
		end
	end
	local function Pet(guid)
		for _, p in ipairs(state.pets) do
			if p.guid == guid then
				return p
			end
		end
	end
	_G.C_PetJournal = {
		GetOwnedPetIDs = function()
			local ids = {}
			for _, p in ipairs(state.pets) do
				ids[#ids + 1] = p.guid
			end
			return ids
		end,
		GetPetInfoTableByPetID = function(guid)
			local p = Pet(guid)
			return p and { speciesID = p.species, name = p.name, icon = 1000 + p.species,
				isFavorite = p.starred == true } or nil
		end,
		PetIsSummonable = function(guid)
			return Pet(guid) ~= nil
		end,
		GetSummonedPetGUID = function()
			return state.out
		end,
		SummonPetByGUID = function(guid)
			if state.out == guid then
				state.out = nil
				Mock.dismissals = Mock.dismissals + 1
				return
			end
			Mock.summons[#Mock.summons + 1] = guid
			if not state.summonFails and not state.stuck[guid] then
				state.out = guid
			end
		end,
		DismissSummonedPet = function()
			state.out = nil
			Mock.dismissals = Mock.dismissals + 1
		end,
	}
	_G.LibStub = nil
	_G.PermaPetDB = state.savedDB
	_G.PermaPetCharDB = state.savedChar
	-- The addon under its first name, when a test has it installed.
	_G.PermanentPetDB = state.oldDB
	_G.PermanentPetCharDB = state.oldChar
end

-- The TOC's files, in order.
local function TocFiles(root)
	local files = {}
	for line in io.lines(root .. "PermaPet.toc") do
		line = line:gsub("\r", "")
		if line ~= "" and not line:match("^#") then
			files[#files + 1] = line
		end
	end
	return files
end

-- Loads the addon fresh into a new namespace and logs in.
function Mock.Login(state, root)
	root = root or "./"
	Install(state)
	local ns = {}
	for _, file in ipairs(TocFiles(root)) do
		local chunk, err = loadfile(root .. file:gsub("\\", "/"))
		assert(chunk, err)
		chunk("PermaPet", ns)
	end
	Mock.Fire("PLAYER_LOGIN")
	Mock.ns = ns
	Mock.state = state
	return ns
end

-- Moves the clock on and polls once.
function Mock.Later(seconds)
	Mock.state.now = Mock.state.now + (seconds or 1)
	Mock.Poll()
end

return Mock
