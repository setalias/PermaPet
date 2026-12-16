-- ForeverKit minimap button. When another addon has loaded LibDataBroker and LibDBIcon (Naowh,
-- ElvUI, Titan Panel and others bundle them), the button registers through them, so button
-- collectors and broker bars pick it up. Otherwise it draws its own round button that can be
-- dragged around the minimap. Nothing is bundled for this.
--
--   local B = Kit.NewMinimapButton({
--     name = "MyAddon",                  -- broker name; the own button is "<name>MinimapButton"
--     icon = path,
--     db = function() return db end,     -- saves minimapAngle, minimapHide, minimapIcon
--     onClick = fn(button), tooltip = fn(tooltip),
--   })
--   B:Update()  (shows or hides it per db.minimapHide)

local _, ns = ...
local Kit = ns.ForeverKitLoading
if not Kit then
	return
end

local Button = Kit.MinimapButton or {}
Kit.MinimapButton = Button
Button.__index = Button

-- Registers through LibDataBroker and LibDBIcon when both are loaded. Returns true when it did.
function Button:Broker()
	local stub = _G.LibStub
	local LDB = stub and stub("LibDataBroker-1.1", true)
	local DBI = stub and stub("LibDBIcon-1.0", true)
	if not (LDB and DBI) then
		return false
	end
	local obj = LDB:NewDataObject(self.name, {
		type = "launcher",
		text = self.name,
		label = self.name,
		icon = self.icon,
		OnClick = function(_, button)
			self.onClick(button)
		end,
		OnTooltipShow = function(tooltip)
			self.tooltip(tooltip)
		end,
	})
	if not obj then
		return false
	end
	local db = self.db()
	if type(db.minimapIcon) ~= "table" then
		db.minimapIcon = { minimapPos = db.minimapAngle }
	end
	db.minimapIcon.hide = db.minimapHide and true or false
	DBI:Register(self.name, obj, db.minimapIcon)
	self.dbicon = DBI
	return true
end

-- Puts the own button at its saved angle around the minimap.
function Button:Place()
	local b = self.button
	local angle = math.rad(tonumber(self.db().minimapAngle) or 200)
	local radius = (Minimap:GetWidth() / 2) + 5
	b:ClearAllPoints()
	b:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * radius, math.sin(angle) * radius)
end

-- Creates the own round button: click per onClick, drag to move around the minimap.
function Button:Create()
	local b = CreateFrame("Button", self.name .. "MinimapButton", Minimap)
	self.button = b
	b:SetSize(31, 31)
	b:SetFrameStrata("MEDIUM")
	b:SetFrameLevel(8)
	b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	b:RegisterForDrag("LeftButton")
	local border = b:CreateTexture(nil, "OVERLAY")
	border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
	border:SetSize(53, 53)
	border:SetPoint("TOPLEFT")
	local icon = b:CreateTexture(nil, "ARTWORK")
	icon:SetTexture(self.icon)
	-- Square art: sized and trimmed so its corners stay under the round border.
	icon:SetSize(18, 18)
	icon:SetPoint("TOPLEFT", 8, -7)
	icon:SetTexCoord(0.05, 0.95, 0.05, 0.95)
	b:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
	b:SetScript("OnClick", function(_, button)
		self.onClick(button)
	end)
	b:SetScript("OnEnter", function(f)
		GameTooltip:SetOwner(f, "ANCHOR_LEFT")
		self.tooltip(GameTooltip)
		GameTooltip:Show()
	end)
	b:SetScript("OnLeave", function()
		GameTooltip:Hide()
	end)
	b:SetScript("OnDragStart", function(f)
		f:SetScript("OnUpdate", function()
			local mx, my = Minimap:GetCenter()
			local px, py = GetCursorPosition()
			local scale = Minimap:GetEffectiveScale()
			self.db().minimapAngle = math.deg(math.atan2(py / scale - my, px / scale - mx))
			self:Place()
		end)
	end)
	b:SetScript("OnDragStop", function(f)
		f:SetScript("OnUpdate", nil)
	end)
end

-- Shows or hides the button per db.minimapHide.
function Button:Update()
	local hide = self.db().minimapHide and true or false
	if self.dbicon then
		local db = self.db()
		if type(db.minimapIcon) == "table" then
			db.minimapIcon.hide = hide
		end
		if hide then
			self.dbicon:Hide(self.name)
		else
			self.dbicon:Show(self.name)
		end
		return
	end
	if not self.button then
		return
	end
	if hide then
		self.button:Hide()
	else
		self:Place()
		self.button:Show()
	end
end

-- A minimap button (see the top of this file for opts), created now.
function Kit.NewMinimapButton(opts)
	local self = setmetatable({ name = opts.name, icon = opts.icon, db = opts.db, onClick = opts.onClick,
		tooltip = opts.tooltip }, Button)
	local ok, broker = pcall(self.Broker, self)
	if not (ok and broker) and type(Minimap) == "table" then
		self:Create()
	end
	self:Update()
	return self
end
