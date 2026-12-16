-- ForeverKit panel: a plain window in the settings window's look (dark leather, thin border,
-- gold line under the header, flat buttons), for everything that is not the settings window:
-- lists, cards, text windows. Loaded after Settings.lua, whose colors and drawing helpers it uses.
--
--   local P = Kit.NewPanel({
--     name = "MyAddonList",               -- global frame name (Escape closes it)
--     title = "Title",                    -- optional: gold text in the header
--     headerHeight = 30,                  -- optional: 0 for no header; the caller may fill P.header
--     width = 480, height = 300,
--     strata = "FULLSCREEN_DIALOG",       -- the default: above the settings window (DIALOG)
--     db = function() return db end,      -- optional, with pointKey / sizeKey: remembers them
--     pointKey = "listPoint", sizeKey = "listSize",
--     resize = { minW, minH, maxW, maxH },-- optional: a grip in the bottom right corner
--     buttons = { { "Label", width, onClick, primary = true }, ... },  -- footer, left to right:
--                                         -- quiet words with bars between; primary = the one gold button
--     close = true,                       -- Close on the right of the footer (default)
--     onSized = fn(panel),                -- after the player dragged the grip
--   })
--   P.frame  P.header  P.body  P.footer  P.buttons[i]  P.title
--   P:Show()  P:Hide()  P:IsShown()  P:SetTitle(text)
--
--   local scroll, content = Kit.ScrollArea(parent)   -- mouse wheel scrolling with a thin thumb

local _, ns = ...
local Kit = ns.ForeverKitLoading
if not Kit then
	return
end

local C = Kit.COLORS
local HEADER_H, FOOTER_H, PAD = 30, 30, 12

local Panel = Kit.Panel or {}
Kit.Panel = Panel
Panel.__index = Panel

-- A scroll frame filling parent, scrolled with the mouse wheel, with a thin thumb on its right
-- edge that shows only when there is something to scroll. Returns scroll, content. Call
-- scroll.Update() after the content's height changes.
function Kit.ScrollArea(parent)
	local scroll = CreateFrame("ScrollFrame", nil, parent)
	scroll:SetAllPoints()
	local content = CreateFrame("Frame", nil, scroll)
	content:SetSize(10, 10)
	scroll:SetScrollChild(content)
	local thumb = Kit.Tex(scroll, C.border, "OVERLAY")
	thumb:SetWidth(3)
	thumb:Hide()
	-- How far the content can scroll.
	local function Most()
		return math.max(0, (content:GetHeight() or 0) - (scroll:GetHeight() or 0))
	end
	-- Sizes and places the thumb, and pulls the scroll back when the content got shorter.
	function scroll.Update()
		local view, most = scroll:GetHeight() or 0, Most()
		local at = math.min(most, math.max(0, scroll:GetVerticalScroll() or 0))
		if at ~= (scroll:GetVerticalScroll() or 0) then
			scroll:SetVerticalScroll(at)
		end
		if most <= 0 or view <= 0 then
			thumb:Hide()
			return
		end
		local height = math.max(16, view * view / (view + most))
		thumb:SetHeight(height)
		thumb:ClearAllPoints()
		thumb:SetPoint("TOPRIGHT", scroll, "TOPRIGHT", 0, -(view - height) * (at / most))
		thumb:Show()
	end
	scroll:EnableMouseWheel(true)
	scroll:SetScript("OnMouseWheel", function(f, delta)
		f:SetVerticalScroll(math.min(Most(), math.max(0, (f:GetVerticalScroll() or 0) - delta * 40)))
		scroll.Update()
	end)
	scroll:SetScript("OnSizeChanged", function()
		scroll.Update()
	end)
	return scroll, content
end

-- Saves where the window is, when the panel remembers that.
function Panel:SavePoint()
	if self.db and self.pointKey then
		Kit.SavePoint(self.db(), self.frame, self.pointKey)
	end
end

-- Lets frame drag the window.
function Panel:DragBy(frame)
	local win = self.frame
	frame:EnableMouse(true)
	frame:RegisterForDrag("LeftButton")
	frame:SetScript("OnDragStart", function()
		win:StartMoving()
	end)
	frame:SetScript("OnDragStop", function()
		win:StopMovingOrSizing()
		self:SavePoint()
	end)
end

-- The header strip: a slightly lighter band with a gold line under it, the title in gold and a
-- quiet close X on the right.
function Panel:CreateHeader(height, title)
	local win = self.frame
	local header = CreateFrame("Frame", nil, win)
	header:SetPoint("TOPLEFT")
	header:SetPoint("TOPRIGHT")
	header:SetHeight(height)
	self:DragBy(header)
	Kit.Tex(header, C.panel):SetAllPoints()
	local line = Kit.Tex(header, C.gold, "ARTWORK")
	line:SetHeight(1)
	line:SetPoint("BOTTOMLEFT")
	line:SetPoint("BOTTOMRIGHT")
	line:SetAlpha(0.5)
	self.title = Kit.Text(header, 13, C.gold)
	self.title:SetPoint("LEFT", PAD, 0)
	self.title:SetText(title or "")
	local close = CreateFrame("Button", nil, header)
	close:SetSize(24, 24)
	close:SetPoint("RIGHT", -6, 0)
	local x = close:CreateTexture(nil, "ARTWORK")
	x:SetTexture(Kit.MEDIA .. "close")
	x:SetSize(14, 14)
	x:SetPoint("CENTER")
	x:SetVertexColor(C.dim[1], C.dim[2], C.dim[3], 0.45)
	close:SetScript("OnEnter", function()
		x:SetVertexColor(C.text[1], C.text[2], C.text[3], 0.8)
	end)
	close:SetScript("OnLeave", function()
		x:SetVertexColor(C.dim[1], C.dim[2], C.dim[3], 0.45)
	end)
	close:SetScript("OnClick", function()
		win:Hide()
	end)
	self.header, self.closeX = header, close
end

-- The footer, slim and with no line over it: the panel's own buttons from the left, Close on the
-- right. Every one is quiet words (Kit.TextLink) with a thin bar between neighbours, except a
-- primary one: the gold button for the window's main action. self.bars[i] is the bar before
-- button i, if any.
function Panel:CreateFooter(defs, withClose)
	local win = self.frame
	local footer = CreateFrame("Frame", nil, win)
	footer:SetPoint("BOTTOMLEFT")
	footer:SetPoint("BOTTOMRIGHT")
	footer:SetHeight(FOOTER_H)
	self.footer, self.buttons, self.bars = footer, {}, {}
	local previous, previousPrimary
	for i, d in ipairs(defs or {}) do
		local b
		if d.primary then
			b = Kit.PrimaryButton(footer, d[1], d[2], d[3])
			b:SetHeight(24)
		else
			b = Kit.TextLink(footer, d[1], d[3])
		end
		if not previous then
			b:SetPoint("LEFT", PAD, 0)
		elseif d.primary or previousPrimary then
			b:SetPoint("LEFT", previous, "RIGHT", 12, 0)
		else
			local bar = Kit.Bar(footer)
			bar:SetPoint("LEFT", previous, "RIGHT", 6, 0)
			b:SetPoint("LEFT", bar, "RIGHT", 6, 0)
			self.bars[i] = bar
		end
		self.buttons[i] = b
		previous, previousPrimary = b, d.primary
	end
	if withClose ~= false then
		local close = Kit.TextLink(footer, Kit.L["Close"], function()
			win:Hide()
		end)
		close:SetPoint("RIGHT", self.resize and -PAD - 10 or -PAD, 0)
		self.closeButton = close
	end
end

-- The resize grip, bottom right: three short diagonal lines, like the settings window's.
function Panel:CreateGrip()
	local win = self.frame
	local grip = CreateFrame("Button", nil, win)
	grip:SetSize(16, 16)
	grip:SetPoint("BOTTOMRIGHT", -3, 3)
	grip:SetFrameLevel((self.footer:GetFrameLevel() or 1) + 5)
	local lines = {}
	for i = 1, 3 do
		local l = Kit.Tex(grip, C.dim, "OVERLAY")
		l:SetSize(i * 5, 1)
		l:SetPoint("BOTTOMRIGHT", -1, i * 4 - 3)
		lines[i] = l
	end
	-- Colors the three lines.
	local function Paint(c)
		for _, l in ipairs(lines) do
			l:SetColorTexture(c[1], c[2], c[3], c[4] or 1)
		end
	end
	grip:SetScript("OnEnter", function()
		Paint(C.gold)
	end)
	grip:SetScript("OnLeave", function()
		Paint(C.dim)
	end)
	grip:SetScript("OnMouseDown", function()
		self.sizing = true
		win:StartSizing("BOTTOMRIGHT")
	end)
	grip:SetScript("OnMouseUp", function()
		win:StopMovingOrSizing()
		self.sizing = nil
		if self.db and self.sizeKey then
			self.db()[self.sizeKey] = { math.floor((win:GetWidth() or 0) + 0.5), math.floor((win:GetHeight() or 0) + 0.5) }
		end
		self:SavePoint()
		if self.onSized then
			self.onSized(self)
		end
	end)
	self.grip = grip
end

-- Builds the window (hidden) at its saved size and spot.
function Panel:Create(opts)
	local win = CreateFrame("Frame", self.name, UIParent)
	self.frame = win
	win:SetSize(opts.width or 480, opts.height or 300)
	win:SetFrameStrata(opts.strata or "FULLSCREEN_DIALOG")
	win:SetToplevel(true)
	win:SetClampedToScreen(true)
	win:SetMovable(true)
	win:EnableMouse(true)
	local r = self.resize
	if r then
		win:SetResizable(true)
		if win.SetResizeBounds then
			win:SetResizeBounds(r[1], r[2], r[3], r[4])
		end
		local size = self.db and self.sizeKey and self.db()[self.sizeKey]
		if type(size) == "table" and tonumber(size[1]) and tonumber(size[2]) then
			win:SetSize(math.min(r[3], math.max(r[1], size[1])), math.min(r[4], math.max(r[2], size[2])))
		end
	end
	if not (self.db and self.pointKey and Kit.RestorePoint(self.db(), win, self.pointKey)) then
		win:SetPoint("CENTER", 0, opts.y or 0)
	end
	if self.name then
		table.insert(UISpecialFrames, self.name) -- Escape closes it
	end
	Kit.Tex(win, C.bg):SetAllPoints()
	Kit.Outline(win, C.border)
	self:DragBy(win)
	local headerH = opts.headerHeight or HEADER_H
	if headerH > 0 then
		self:CreateHeader(headerH, opts.title)
	end
	self:CreateFooter(opts.buttons, opts.close)
	if r then
		self:CreateGrip()
	end
	local body = CreateFrame("Frame", nil, win)
	body:SetPoint("TOPLEFT", PAD, -headerH - 8)
	body:SetPoint("BOTTOMRIGHT", -PAD, FOOTER_H + 4)
	self.body = body
	win:Hide()
end

-- Shows the window, in front.
function Panel:Show()
	self.frame:Show()
	self.frame:Raise()
end

-- Closes the window.
function Panel:Hide()
	self.frame:Hide()
end

-- True while the window is open.
function Panel:IsShown()
	return self.frame:IsShown() and true or false
end

-- Sets the header's title.
function Panel:SetTitle(text)
	if self.title then
		self.title:SetText(text or "")
	end
end

-- A panel (see the top of this file for opts), built now and hidden.
function Kit.NewPanel(opts)
	local self = setmetatable({ name = opts.name, db = opts.db, pointKey = opts.pointKey,
		sizeKey = opts.sizeKey, resize = opts.resize, onSized = opts.onSized }, Panel)
	self:Create(opts)
	return self
end

-- The panel's layout numbers, for callers that size themselves around it.
Panel.HEADER_H, Panel.FOOTER_H, Panel.PAD = HEADER_H, FOOTER_H, PAD
