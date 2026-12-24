-- ForeverKit text window: a movable window with a copyable, scrollable edit box, in the kit's
-- panel look (Panel.lua, loaded before this file). The text is selected when shown, so Ctrl+C
-- copies it at once; Ctrl+A selects it again and Escape closes it.
--
--   local W = Kit.NewTextWindow("MyAddonTextWindow")
--   W:Show(title, text)  W:Hide()  W:IsShown()

local _, ns = ...
local Kit = ns.ForeverKitLoading
if not Kit then
	return
end

local WIDTH, HEIGHT = 640, 460

local TextWindow = Kit.TextWindow or {}
Kit.TextWindow = TextWindow
TextWindow.__index = TextWindow

-- Creates the window: a panel with a hint line over a scrolling, selectable edit box.
function TextWindow:Build()
	local C = Kit.COLORS
	local panel = Kit.NewPanel({ name = self.name, title = "", width = WIDTH, height = HEIGHT })
	local frame = panel.frame
	self.panel, self.frame = panel, frame

	local hint = Kit.Text(panel.body, 10, C.dim)
	hint:SetPoint("TOPLEFT")
	hint:SetText(Kit.L["Ctrl+C copies the selected text. Ctrl+A selects all. Escape closes."])
	frame.hint = hint

	-- The text sits in a darker box, like the settings window's edit boxes.
	local well = CreateFrame("Frame", nil, panel.body)
	well:SetPoint("TOPLEFT", 0, -18)
	well:SetPoint("BOTTOMRIGHT")
	Kit.Tex(well, C.box):SetAllPoints()
	Kit.Outline(well, C.border)
	local inner = CreateFrame("Frame", nil, well)
	inner:SetPoint("TOPLEFT", 8, -6)
	inner:SetPoint("BOTTOMRIGHT", -8, 6)
	local scroll, content = Kit.ScrollArea(inner)
	frame.scroll = scroll

	local box = CreateFrame("EditBox", self.name .. "Text", scroll)
	box:SetMultiLine(true)
	box:SetAutoFocus(false)
	box:SetFont(_G.STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", 12, "")
	-- Gives the text the color of the look in use.
	local function Ink()
		box:SetTextColor(C.text[1], C.text[2], C.text[3], 1)
	end
	Ink()
	Kit.OnLook(box, Ink) -- the look of the menus changed
	box:SetWidth(WIDTH - 60)
	box:SetMaxLetters(0)
	box:SetScript("OnEscapePressed", function()
		frame:Hide()
	end)
	box:SetScript("OnKeyDown", function(b, key)
		if key == "A" and IsControlKeyDown() then
			b:HighlightText()
		end
	end)
	-- The text is a report, not a form: typing puts the report back.
	box:SetScript("OnTextChanged", function(b, userInput)
		if userInput and frame.text then
			b:SetText(frame.text)
			b:HighlightText()
		end
		scroll.Update()
	end)
	-- The edit box is the scrolled content (the area's own content frame stays unused).
	content:Hide()
	scroll:SetScrollChild(box)
	scroll.Update = (function(update)
		return function()
			content:SetHeight(box:GetHeight() or 0)
			update()
		end
	end)(scroll.Update)
	frame.box = box
end

-- Shows text under a title, selected so Ctrl+C copies it.
function TextWindow:Show(title, text)
	if not self.frame then
		self:Build()
	end
	local frame = self.frame
	self.panel:SetTitle(title)
	frame.text = text
	frame.box:SetText(text)
	frame:Show()
	frame:Raise()
	frame.box:SetFocus()
	frame.box:SetCursorPosition(0)
	frame.box:HighlightText()
	frame.scroll:SetVerticalScroll(0)
	frame.scroll.Update()
end

-- Closes the window.
function TextWindow:Hide()
	if self.frame then
		self.frame:Hide()
	end
end

-- True while the window is open.
function TextWindow:IsShown()
	return self.frame ~= nil and self.frame:IsShown()
end

-- A text window named name (a global frame name), built the first time it is shown.
function Kit.NewTextWindow(name)
	return setmetatable({ name = name }, TextWindow)
end
