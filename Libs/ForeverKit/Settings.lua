-- ForeverKit settings window: a full-width header (the addon's painted banner at the left, the game
-- showing through at the far left, solid to the right), under it a left column (nav) and a right side with the
-- page's title and subtitle, the page and a footer, drawn
-- with flat textures (check mark, chevron, close X, slider dot and fade in the kit's media).
--
--   local S = Kit.NewSettings({
--     name = "MyAddonSettings",           -- global frame name (Escape closes it)
--     db = function() return db end,      -- where size, spot and last page are saved
--     header = { texture = path, width = 512, height = 128 } or { text = "MyAddon" }, -- as tall as the header
--                                         -- header.fadeFrom: header opacity at the left edge (0.7)
--     pages = { { group = "Label", power = { get, set } }, { key, label, subtitle, build, db }, ... },
--     footer = { { "Label", width, onClick, group = groupDef }, ... },  -- off with its group
--     headerHeight = 96,                  -- optional
--     onError = fn(text),                 -- a page that fails to build
--     colors = { bg = {r,g,b,a}, ... },   -- optional: this window's own palette (see BASE below)
--     onShow = fn(), onHide = fn(),       -- optional: the window opened / closed
--     version = "v1.2.3",                 -- optional: shown quietly at the foot of the left column
--     suite = "MyAddon",                  -- optional: this window's Kit.RegisterSuite key (see below)
--     search = false,                     -- optional: no search box (it is there by default)
--     lookPage = "key" or false,          -- optional: where the "Menu look" choice goes (first page)
--     defaults = DEFAULTS,                -- optional: the saved settings' defaults; adds "Reset page"
--     boxes = true,                       -- optional: every section's rows sit in a box of their own
--     sectionList = true,                 -- optional: the nav lists the open page's sections under it
--     onReset = fn(pageKey),              -- optional: settings changed under you (reset or undo): apply them
--   })
--
-- A page def may also carry: shown(page) and hidden(page) (the page came up / went away, also
-- with the window), tick(page) (once a second while it shows), and pinned = { height, build =
-- fn(frame, page) } for an area that stays at the top of the page and does not scroll, and
-- aliases = { "oldkey" } for keys that used to name a page of their own. "Reset page": a page
-- with its own db brings its own defaults (and onReset); reset = { db = fn, defaults = table }
-- names another saved table to reset in; reset = false leaves the button out.
-- icon = path: the page's own picture, before its name in the nav and in the header card (WoW Forever look).
--   S:Open(key)  S:Toggle()  S:IsShown()  S:Refresh()  S.pages[key]  S.frame
--
-- A page is a list of items stacked top to bottom. Each item has place(y, width), which
-- positions it and returns the next y, and an optional refresh(), which reloads its value.
-- Widgets are added with Page methods (page:Toggle, page:Slider, page:ItemList...). A page is
-- built the first time it is shown, refreshed every time it is shown or a setting changes, and
-- laid out again when the window is resized. A page def may bring its own db(); page:Toggle
-- and friends save there instead of the window's db.
--
-- A group with power = { get = fn() -> on, set = fn(on) } gets a power button on its heading.
-- While it is off, the group's nav entries and pages are greyed out and its pages take no clicks.
-- power.unavailable = fn() -> text or nil (optional): while it returns text (for example "Only
-- for Warlocks."), the group stays off, its power button does nothing, and the text shows in the
-- button's tooltip and as the page's subtitle.
-- power.name = "Chat filtering" (optional): what "%s is off" names; else the group or page label.
--
-- A page def may carry power itself (same fields): then the page is its own heading in the nav,
-- gold, with the power button beside it, and the page's sections listed under it. A click opens
-- the page; a click on the open one folds its sections away or brings them back. collapsed = true
-- starts it folded; the window remembers each fold. tag = "beta" (any page) shows a quiet grey word
-- beside the name in the nav. reset = { { db = fn, defaults = table }, ... }
-- lets one page reset several saved tables. power.plain = true: the page stays an ordinary entry
-- among the others, with just the power button beside its name.
--
-- Finding things. The search box over the nav looks through every page's rows, headings, buttons
-- and tables; a click on a result opens its page, scrolls to the row and flashes it. Under the
-- page that is open, the nav lists that page's sections when it is long enough to scroll: a
-- click jumps there, and the one in view is marked. A long page gets a thumb on its right edge
-- that can be dragged.
--
-- The family. Kit.RegisterSuite({ key, title, icon, open = fn(), window = fn() -> window }) names
-- an addon's settings window. Every kit window shows the other registered addons as small icons
-- at the foot of its left column; a click opens that addon's window in the same spot.
--
-- One menu for several addons. An entry may also name host = "OtherAddon", pages = { group def,
-- page defs... } (or a function returning them) and db = fn() -> its saved settings. While the
-- host addon is running, the host's window lists those pages under the guest's own heading (with
-- its power button), and the guest opens the host's window instead of its own:
--   if Kit.OpenHosted("MyAddon", pageKey) then return end   -- else open my own window
--   Kit.ToggleHosted("MyAddon")  Kit.HostOf("MyAddon") -> the host's window, or nil
-- In such a window each heading is a menu item of its own: a click opens it and folds the others.
--
-- Two looks. The menus come as "WoW Forever" (the default) or as "Night violet" (as described above).
-- WoW Forever is the game's own art: a metal frame, brown panels, red buttons, a title bar with the red X,
-- a card with the addon's icon over the page, and the other addons as icon tabs down the window's
-- right edge. The kit adds the choice itself: a "Menu look" button in the footer of every page, and a
-- small "Menu" section at the end of the window's own first page (opts.lookPage = "key" puts the
-- section on another page, lookPage = false leaves both out).
-- Kit.SetLook(id) in Kit.lua keeps the choice; here Kit.ApplyLook repaints. The colors in
-- Kit.COLORS (and in a window's own palette) change in place. A settings window is taken down and
-- built again, on the same page and spot; everything else made with Kit.Tex, Kit.Text,
-- Kit.Outline, the buttons and the panels redraws itself where it stands.

local _, ns = ...
local Kit = ns.ForeverKitLoading
if not Kit then
	return
end

local W, H = 780, 600
local MIN_W, MIN_H, MAX_W, MAX_H = 660, 500, 1200, 900
local HEADER_H, NAV_W, FOOTER_H = 96, 220, 46 -- HEADER_H: the default; opts.headerHeight changes it
local ROW_H, PAD = 30, 20
local TITLE_H = 42 -- the page's title strip, over the page
local SEARCH_H, FOOT_H, OUTLINE_H = 44, 32, 20 -- the search box strip, the nav's foot, a section entry
local SUITE_SIZE, REST = 24, 0.8 -- a switcher button in the nav's foot; how bright it sits until hovered
local VERSION_ROOM = 70 -- the least width the version keeps beside the icons before it moves to its own line
local MAX_HITS = 60
-- The WoW Forever look's own measures: the title bar, the header card over a page, and where the
-- two brown panels and the footer sit. They leave every page at least the room it has at night.
local BAR_H, CARD_H, SIDE_X, SIDE_W, BODY_X, EDGE_X = 32, 60, 6, 214, 226, 6
local TAB_SIZE, TAB_TOP = 50, 42 -- a side tab at its largest; where the first one starts
local POWER_ICON, POWER_BOX = 14, 30 -- a heading's power button: the icon drawn, and the square that takes the click
local ICON_ALPHA = 0.7 -- the pictures in the nav, quieter than the names beside them
local AWAY_ALPHA, AWAY_ICON = 0.4, 0.25 -- names and pictures of the other addons while a guest's page is open
local HEAD_ICON = 18 -- an addon's icon beside its heading, in a window that lists several addons
local PAGE_ICON, ICON_INSET = 18, 40 -- a page's own picture in the nav; where the names start in a nav with pictures
local GRID_H, GRID_GAP = 28, 4 -- a tile of page:CheckGrid, and the room between two
local BOX_GAP = 8 -- a section box: the room it leaves for the page's scroll thumb
-- Font sizes, close to EllesmereUI's scale (ours read too large).
local F = { title = 18, subtitle = 11, nav = 12, heading = 12, label = 12, note = 10, section = 10, button = 11 }

-- Colors: night violet and gold, the palette TransmuteReminder's window was first drawn in
-- (every addon's window looks like that one). Cool and nearly black, so the painted
-- banners and the gold stand out. accent is each addon's to use for its own marks; the kit's own
-- controls are gold.
-- The table an older copy of the kit made is kept and refilled: an addon that loaded before this
-- copy already holds it ("local C = Kit.COLORS"), and its windows change with everyone else's.
local BASE = type(Kit.COLORS) == "table" and Kit.COLORS or {}
local NIGHT = {
	bg = { 0.067, 0.055, 0.094, 0.97 },
	panel = { 0.098, 0.082, 0.137, 1 },
	box = { 0.04, 0.03, 0.06, 1 },
	row = { 1, 1, 1, 0.03 },
	line = { 1, 1, 1, 0.08 },
	border = { 0.32, 0.27, 0.40, 1 },
	gold = { 1, 0.80, 0.30, 1 },
	accent = { 0.36, 0.62, 0.30, 1 },
	text = { 0.92, 0.90, 0.95, 1 },
	dim = { 0.60, 0.57, 0.66, 1 },
}
-- The same names in the WoW Forever look: the game's gold and white on warm dark brown.
local FOREVER = {
	bg = { 0.095, 0.072, 0.050, 0.97 },
	panel = { 0.165, 0.128, 0.090, 1 },
	box = { 0.030, 0.026, 0.022, 1 },
	row = { 1, 0.86, 0.62, 0.045 },
	line = { 1, 0.86, 0.62, 0.10 },
	border = { 0.56, 0.42, 0.22, 1 },
	gold = { 1, 0.82, 0, 1 },
	accent = { 0.38, 0.64, 0.28, 1 },
	text = { 0.97, 0.95, 0.91, 1 },
	dim = { 0.66, 0.61, 0.54, 1 },
}
for name, color in pairs(NIGHT) do
	BASE[name] = { color[1], color[2], color[3], color[4] }
end
Kit.COLORS = BASE
-- Every palette in use and the colors it has in the night look: [palette] = { [name] = color }.
-- The kit's own, and those a window brought (opts.colors).
Kit.palettes = Kit.palettes or setmetatable({}, { __mode = "k" })
Kit.palettes[BASE] = NIGHT

-- True while the WoW Forever look is on.
local function Forever()
	return Kit.Look() == "forever"
end

-- A copy of palette's named colors.
local function Snapshot(palette)
	local out = {}
	for name in pairs(NIGHT) do
		local c = rawget(palette, name)
		if type(c) == "table" then
			out[name] = { c[1], c[2], c[3], c[4] }
		end
	end
	return out
end

-- Gives palette the colors of the look in use. Its color tables are refilled, not replaced: the
-- addons and every control hold on to them. Colors the kit has no name for are left alone.
local function FillPalette(palette)
	for name, night in pairs(Kit.palettes[palette] or {}) do
		local from, to = Forever() and FOREVER[name] or night, rawget(palette, name)
		if from and type(to) == "table" then
			to[1], to[2], to[3], to[4] = from[1], from[2], from[3], from[4]
		end
	end
end

-- Takes in the palette a window brought, once, and paints it in the look in use.
local function AdoptPalette(palette)
	if palette ~= BASE and not Kit.palettes[palette] then
		Kit.palettes[palette] = Snapshot(palette)
		FillPalette(palette)
	end
end
FillPalette(BASE)

-- While the look changes: every palette as it was before, [palette] = Snapshot.
Kit.lookBefore = {}

-- The color that takes color's place after a change of look, or nil when color belongs to no
-- palette (an addon's own red stays red). A palette's own table is up to date already; a copy
-- of one of its colors, perhaps with another opacity, gets the new color and keeps its opacity.
-- palette: where to look first.
local function NewColor(color, palette)
	for p in pairs(Kit.palettes) do
		for name in pairs(NIGHT) do
			if rawget(p, name) == color then
				return color
			end
		end
	end
	-- Looks color up in one palette's earlier colors.
	local function In(p)
		for name, old in pairs(Kit.lookBefore[p] or {}) do
			if math.abs(old[1] - color[1]) < 0.004 and math.abs(old[2] - color[2]) < 0.004
				and math.abs(old[3] - color[3]) < 0.004
				-- Plain white is only a palette color at that color's own faint opacity.
				and ((name ~= "row" and name ~= "line") or math.abs((old[4] or 1) - (color[4] or 1)) < 0.004) then
				local c = p[name]
				return { c[1], c[2], c[3], color[4] or 1 }
			end
		end
		return nil
	end
	local found = palette and In(palette)
	if found then
		return found
	end
	for p in pairs(Kit.lookBefore) do
		found = In(p)
		if found then
			return found
		end
	end
	return nil
end

-- The palette in use. A window may bring its own (opts.colors); it is the theme while that
-- window is built, shown or refreshed. Every function below reads its colors once, on entry
-- ("local C = theme"), so a control keeps the palette of the window it was made for.
local theme = BASE

-- Runs fn(...) with window's palette as the theme, then puts the earlier one back.
local function Themed(window, fn, ...)
	local was = theme
	theme = (window and window.colors) or BASE
	local ok, err = pcall(fn, ...)
	theme = was
	if not ok then
		error(err, 0)
	end
end
-- For an addon's own frames built outside a page (a card, a list window): Kit.Themed(window, fn, ...)
-- runs fn with that settings window's palette, so Kit.FlatButton and friends match it.
Kit.Themed = Themed

-- ----------------------------------------------------------------- drawing helpers

-- After a change of look: a flat texture made with a palette color gets the new one.
local function Retint(t, color, palette, part)
	local c = NewColor(color, palette)
	if c then
		part[3] = c -- what the next change starts from
		t:SetColorTexture(c[1], c[2], c[3], c[4] or 1)
	end
end

-- A flat color texture.
local function Tex(parent, color, layer)
	local t = parent:CreateTexture(nil, layer or "BACKGROUND")
	t:SetColorTexture(color[1], color[2], color[3], color[4] or 1)
	Kit.OnLook(t, Retint, color, theme)
	return t
end
Kit.Tex = Tex

-- Shows or hides a list of textures.
local function ShowAll(list, on)
	for _, t in ipairs(list) do
		t:SetShown(on)
	end
end

-- Draws object in the look in use, and again whenever the look changes. night() and forever()
-- each make their drawing the first time it is needed and return Show(on), which shows or hides
-- it. The drawing that is not in use stays hidden.
local function Dress(object, night, forever)
	local made, shown = {}, nil
	-- Places the pieces for the look in use.
	local function Put()
		local id = Kit.Look()
		if shown then
			shown(false)
		end
		made[id] = made[id] or (id == "forever" and forever or night)()
		shown = made[id]
		shown(true)
	end
	Put()
	Kit.OnLook(object, Put)
end

-- ----------------------------------------------------------------- the game's art

-- The WoW Forever look draws with the game's own files. All of these, and the atlases named
-- further down, are used by the game's own windows on Forever (Blizzard_SharedXML).
local TOOLTIP_EDGE = "Interface\\Tooltips\\UI-Tooltip-Border"
local WHITE = "Interface\\Buttons\\WHITE8X8"
local BOX = { -- a panel or text box: a fill with a thin rounded edge
	bgFile = WHITE, edgeFile = TOOLTIP_EDGE, tile = true, tileEdge = true, tileSize = 8, edgeSize = 12,
	insets = { left = 2, right = 2, top = 2, bottom = 2 },
}
local EDGE = { edgeFile = TOOLTIP_EDGE, tileEdge = true, edgeSize = 10 } -- only the edge
local METAL = { edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border", tileEdge = true, edgeSize = 24 }
local METAL_OUT = 9 -- how far the metal frame reaches out, so that its inner side meets the window's edge
local CARD, BAR = { 0.228, 0.180, 0.122, 1 }, { 0.138, 0.100, 0.056, 1 } -- a raised card; the title bar
local GROOVE = { -- a slider's track
	bgFile = "Interface\\Buttons\\UI-SliderBar-Background",
	edgeFile = "Interface\\Buttons\\UI-SliderBar-Border",
	tile = true, tileEdge = true, tileSize = 8, edgeSize = 8, insets = { left = 3, right = 3, top = 6, bottom = 6 },
}
local BUTTON = "Interface\\Buttons\\UI-Panel-Button-" -- Up, Down, Disabled, Highlight

-- A frame behind f's own pieces, as large as f and out to `out` pixels around it, that wears one
-- of the borders above. fill and edge are its colors.
local function Backdrop(f, info, fill, edge, out)
	local b = CreateFrame("Frame", nil, f, _G.BackdropTemplateMixin and "BackdropTemplate" or nil)
	b:SetPoint("TOPLEFT", -(out or 0), out or 0)
	b:SetPoint("BOTTOMRIGHT", out or 0, -(out or 0))
	-- On f's own level, like the borders of the game's panels: f's texts and icons stay on top.
	if b.SetUsingParentLevel then
		b:SetUsingParentLevel(true)
	else
		b:SetFrameLevel(f:GetFrameLevel() or 1)
	end
	if b.SetBackdrop then
		b:SetBackdrop(info)
		if fill then
			b:SetBackdropColor(fill[1], fill[2], fill[3], fill[4] or 1)
		end
		if edge then
			b:SetBackdropBorderColor(edge[1], edge[2], edge[3], edge[4] or 1)
		end
	end
	return b
end

-- A worn, uneven surface over f's fill, so a large brown area does not look like plain paint: the
-- aged parchment of the game's achievement window, darkened until its middle tone is color. inset
-- keeps it inside a rounded edge. The picture is cut to f's shape, so it is never squeezed. Returns the texture.
local GRAIN = "Interface\\AchievementFrame\\UI-Achievement-AchievementBackground"
-- The picture's middle tone; the size of its upper half, the part used, in a file 1024 high.
local GRAIN_TONE, GRAIN_W, GRAIN_H, GRAIN_FILE_H = { 0.60, 0.46, 0.20 }, 512, 508, 1024
local function Grain(f, color, inset)
	local t = f:CreateTexture(nil, "BACKGROUND", nil, 1)
	t:SetTexture(GRAIN)
	t:SetVertexColor(math.min(1, color[1] / GRAIN_TONE[1]), math.min(1, color[2] / GRAIN_TONE[2]),
		math.min(1, color[3] / GRAIN_TONE[3]))
	t:SetPoint("TOPLEFT", inset, -inset)
	t:SetPoint("BOTTOMRIGHT", -inset, inset)
	-- Shows as much of the picture as f is large, at its own size, or enlarged when f is larger.
	local function Cut()
		local w, h = f:GetWidth(), f:GetHeight()
		if type(w) == "number" and type(h) == "number" and w > 0 and h > 0 then
			local scale = math.max(1, w / GRAIN_W, h / GRAIN_H)
			local tall = h / scale
			local top = (GRAIN_H - tall) / 2 -- from the middle: its edges are darker
			t:SetTexCoord(0, w / GRAIN_W / scale, top / GRAIN_FILE_H, (top + tall) / GRAIN_FILE_H)
		end
	end
	Cut()
	f:HookScript("OnSizeChanged", Cut)
	return t
end

-- Puts an atlas on a texture. False when the client does not have it.
local function Atlas(t, name)
	local A = _G.C_Texture
	if type(A) ~= "table" or type(A.GetAtlasInfo) ~= "function" or not A.GetAtlasInfo(name) then
		return false
	end
	t:SetAtlas(name)
	return true
end

-- The game's red button on b: three pieces of one picture, as its own button template cuts it.
-- Grey while b is off, pressed in while it is held. repaint(kind) hears "Up", "Down" or
-- "Disabled". Returns Show(on).
local function RedButton(b, repaint)
	local pieces = {}
	for i, cut in ipairs({ { 0, 0.09375 }, { 0.09375, 0.53125 }, { 0.53125, 0.625 } }) do
		local t = b:CreateTexture(nil, "BACKGROUND")
		t:SetTexCoord(cut[1], cut[2], 0, 0.6875)
		t:SetWidth(12)
		pieces[i] = t
	end
	pieces[1]:SetPoint("TOPLEFT")
	pieces[1]:SetPoint("BOTTOMLEFT")
	pieces[3]:SetPoint("TOPRIGHT")
	pieces[3]:SetPoint("BOTTOMRIGHT")
	pieces[2]:SetPoint("TOPLEFT", pieces[1], "TOPRIGHT")
	pieces[2]:SetPoint("BOTTOMRIGHT", pieces[3], "BOTTOMLEFT")
	local glow = b:CreateTexture(nil, "HIGHLIGHT")
	glow:SetTexture(BUTTON .. "Highlight")
	glow:SetTexCoord(0, 0.625, 0, 0.6875)
	glow:SetBlendMode("ADD")
	glow:SetAllPoints()
	pieces[4] = glow
	local on = false
	-- Paints the three pieces as kind.
	local function Paint(kind)
		if not on then
			return
		end
		for i = 1, 3 do
			pieces[i]:SetTexture(BUTTON .. kind)
		end
		if repaint then
			repaint(kind)
		end
	end
	-- The button at rest: red, or grey while it is off.
	local function Rest()
		Paint(b:IsEnabled() and "Up" or "Disabled")
	end
	b:HookScript("OnMouseDown", function()
		if b:IsEnabled() then
			Paint("Down")
		end
	end)
	for _, script in ipairs({ "OnMouseUp", "OnShow", "OnEnable", "OnDisable" }) do
		b:HookScript(script, Rest)
	end
	return function(show)
		on = show
		ShowAll(pieces, show)
		if show then
			Rest()
		end
	end
end

-- A texture that fades from color on the left to clear on the right along a soft curve.
local function Fade(parent, color, layer)
	local t = parent:CreateTexture(nil, layer or "BACKGROUND")
	t:SetTexture(Kit.MEDIA .. "fade")
	t:SetVertexColor(color[1], color[2], color[3], color[4] or 1)
	return t
end

-- A texture that runs from one color to another: dir "HORIZONTAL" (from on the left) or
-- "VERTICAL" (from at the bottom). A client without gradients gets the stronger color, flat.
local function Gradient(parent, dir, from, to, layer, sub)
	local t = parent:CreateTexture(nil, layer or "BACKGROUND", nil, sub)
	if t.SetGradient and _G.CreateColor then
		t:SetColorTexture(1, 1, 1, 1)
		t:SetGradient(dir, _G.CreateColor(from[1], from[2], from[3], from[4] or 1),
			_G.CreateColor(to[1], to[2], to[3], to[4] or 1))
	else
		local c = (from[4] or 1) >= (to[4] or 1) and from or to
		t:SetColorTexture(c[1], c[2], c[3], (c[4] or 1) * 0.5)
	end
	return t
end
Kit.Gradient = Gradient

-- A 1px outline drawn with four textures. Returns a function that recolors it, and the textures.
local function ThinOutline(f, color)
	local edges = {}
	for i = 1, 4 do
		edges[i] = Tex(f, color, "BORDER")
	end
	edges[1]:SetPoint("TOPLEFT")
	edges[1]:SetPoint("TOPRIGHT")
	edges[1]:SetHeight(1)
	edges[2]:SetPoint("BOTTOMLEFT")
	edges[2]:SetPoint("BOTTOMRIGHT")
	edges[2]:SetHeight(1)
	edges[3]:SetPoint("TOPLEFT")
	edges[3]:SetPoint("BOTTOMLEFT")
	edges[3]:SetWidth(1)
	edges[4]:SetPoint("TOPRIGHT")
	edges[4]:SetPoint("BOTTOMRIGHT")
	edges[4]:SetWidth(1)
	return function(c)
		for _, e in ipairs(edges) do
			e:SetColorTexture(c[1], c[2], c[3], c[4] or 1)
		end
	end, { edges[1], edges[2], edges[3], edges[4] } -- the caller may add its own pieces to this list
end

-- An outline: 1px in the night look, the game's thin rounded edge in the WoW Forever look.
-- Returns a function that recolors it.
local function Outline(f, color)
	local C = theme
	local last = color -- the color it has now
	local thin, edge
	-- Draws it in color c.
	local function Paint(c)
		last = c
		if Forever() then
			if edge.SetBackdropBorderColor then
				edge:SetBackdropBorderColor(c[1], c[2], c[3], c[4] or 1)
			end
		else
			thin(c)
		end
	end
	local first = true
	Dress(f, function()
		local paint, edges = ThinOutline(f, color)
		thin = paint
		return function(on)
			ShowAll(edges, on)
			if on and not first then
				Paint(NewColor(last, C) or last)
			end
			first = false
		end
	end, function()
		edge = Backdrop(f, EDGE, nil, color)
		return function(on)
			edge:SetShown(on)
			if on and not first then
				Paint(NewColor(last, C) or last)
			end
			first = false
		end
	end)
	return Paint
end
Kit.Outline = Outline

-- The box a text field or color swatch sits in: dark, with an outline in color (the border color
-- unless given). Returns a function that recolors the outline.
local function Well(f, C, color)
	if Forever() then
		local b = Backdrop(f, BOX, C.box, color or C.border)
		return function(c)
			if b.SetBackdropBorderColor then
				b:SetBackdropBorderColor(c[1], c[2], c[3], c[4] or 1)
			end
		end
	end
	Tex(f, C.box):SetAllPoints()
	return Outline(f, color or C.border)
end

-- The soft black shadow under the game's own texts, for the WoW Forever look.
local function Shadow(fs, on)
	fs:SetShadowOffset(on and 1 or 0, on and -1 or 0)
	fs:SetShadowColor(0, 0, 0, on and 1 or 0)
end

-- After a change of look: a text in a palette color gets the new one, whichever it wears now.
local function Rewrite(fs, color, palette)
	local r, g, b, a = fs:GetTextColor()
	local now = type(r) == "number" and type(g) == "number" and type(b) == "number" and { r, g, b, a or 1 } or color
	local c = NewColor(now, palette)
	if c then
		fs:SetTextColor(c[1], c[2], c[3], c[4] or 1)
	end
	Shadow(fs, Forever())
end

-- A left-aligned font string in the game's standard font.
local function Text(parent, size, color)
	local fs = parent:CreateFontString(nil, "OVERLAY")
	fs:SetFont(_G.STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", size, "")
	fs:SetTextColor(color[1], color[2], color[3], color[4] or 1)
	fs:SetJustifyH("LEFT")
	if Forever() then
		Shadow(fs, true)
	end
	Kit.OnLook(fs, Rewrite, color, theme)
	return fs
end
Kit.Text = Text

-- A frame's width, or fallback before the game has sized it.
local function WidthOf(frame, fallback)
	local w = frame:GetWidth()
	return (type(w) == "number" and w > 0) and w or fallback
end

-- A font string's height once wrapped.
local function HeightOf(fs)
	return math.ceil(fs:GetStringHeight() or 12)
end

-- value when it is a number, else fallback.
local function Num(value, fallback)
	return type(value) == "number" and value or fallback
end

-- Text without color codes, pictures and links, in lower case: what the search compares.
local function Plain(text)
	if type(text) ~= "string" then
		return ""
	end
	text = text:gsub("|T.-|t", ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|H.-|h", ""):gsub("|h", "")
	return text:lower()
end

-- How far content can scroll inside scroll.
local function MostScroll(scroll, content)
	return math.max(0, Num(content:GetHeight(), 0) - Num(scroll:GetHeight(), 0))
end

-- Scrolls a wheel-scrolled frame by delta notches.
local function WheelScroll(scroll, content, delta)
	local at = Num(scroll:GetVerticalScroll(), 0) - Num(delta, 0) * 40
	scroll:SetVerticalScroll(math.min(MostScroll(scroll, content), math.max(0, at)))
end

-- The game's own menu sounds on our controls, so the window answers a click the way the game's
-- menus do: a checkbox going on or off, a page picked in the menu.
local SOUNDS = { on = "IG_MAINMENU_OPTION_CHECKBOX_ON", off = "IG_MAINMENU_OPTION_CHECKBOX_OFF",
	tab = "IG_CHARACTER_INFO_TAB" }
local function Sound(kind)
	local id = type(SOUNDKIT) == "table" and SOUNDKIT[SOUNDS[kind]]
	if id and type(PlaySound) == "function" then
		pcall(PlaySound, id)
	end
end

-- Fades frame in from alpha `from` to 1 over `seconds`. One hidden frame drives every fade and
-- rests when there is none; a frame hidden meanwhile is left at full alpha.
local fading, fader = {}, nil
local function FadeIn(frame, seconds, from)
	if not fader then
		fader = CreateFrame("Frame")
		fader:SetScript("OnUpdate", function(_, dt)
			local any = false
			for f, st in pairs(fading) do
				st.t = st.t + (dt or 0)
				if st.t >= st.len or not f:IsShown() then
					f:SetAlpha(1)
					fading[f] = nil
				else
					f:SetAlpha(st.from + (1 - st.from) * st.t / st.len)
					any = true
				end
			end
			if not any then
				fader:Hide()
			end
		end)
	end
	fading[frame] = { t = 0, len = seconds, from = from }
	frame:SetAlpha(from)
	fader:Show()
end

-- ----------------------------------------------------------------- controls

-- Footers whose words are red buttons in the WoW Forever look: [frame] = true.
Kit.footers = Kit.footers or setmetatable({}, { __mode = "k" })

-- A button with a centered label (b.label). In the night look flat with a thin border that turns
-- gold on hover; in the WoW Forever look the game's red button, or what forever(b) draws (it
-- returns Show(on)). b.keepLabel = true leaves the label's color alone.
local function NewButton(parent, label, width, onClick, forever)
	local C = theme
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(width, 26)
	local paint -- colors the thin border (night)
	Dress(b, function()
		local fill = Tex(b, C.panel)
		fill:SetAllPoints()
		local shade = Gradient(b, "VERTICAL", { 0, 0, 0, 0.35 }, { 1, 1, 1, 0.04 }, "BACKGROUND", 1)
		shade:SetAllPoints()
		local edges
		paint, edges = ThinOutline(b, C.border)
		edges[5], edges[6] = fill, shade
		return function(on)
			ShowAll(edges, on)
			if on and b.label then
				paint(C.border)
			end
		end
	end, function()
		if forever then
			return forever(b)
		end
		return RedButton(b, function(kind)
			if b.label and not b.keepLabel then
				local c = kind == "Disabled" and C.dim or C.gold
				b.label:SetTextColor(c[1], c[2], c[3], 1)
			end
		end)
	end)
	b.label = Text(b, F.button, Forever() and C.gold or C.text)
	b.label:SetPoint("CENTER")
	b.label:SetText(label)
	-- Colors the label at rest or under the mouse. Gold on hover at night; on a red button the
	-- label is gold and turns white, like the game's.
	local function Label(hot)
		if b.keepLabel then
			return
		end
		local c = hot ~= Forever() and C.gold or C.text
		if Forever() and not b:IsEnabled() then
			c = C.dim
		end
		b.label:SetTextColor(c[1], c[2], c[3], 1)
	end
	Kit.OnLook(b, function()
		Label(false)
	end)
	b:SetScript("OnEnter", function()
		if not Forever() then
			paint(C.gold)
		end
		Label(true)
	end)
	b:SetScript("OnLeave", function()
		if not Forever() then
			paint(C.border)
		end
		Label(false)
	end)
	b:SetScript("OnClick", onClick)
	return b
end

-- A flat button with a thin border that turns gold on hover (red and gold in the WoW Forever look).
local function FlatButton(parent, label, width, onClick)
	return NewButton(parent, label, width, onClick)
end
Kit.FlatButton = FlatButton

-- The one button a footer may hold, for its main action: a flat button tinted gold. In the WoW
-- Forever look a red button that is lit up.
local function PrimaryButton(parent, label, width, onClick)
	local C = theme
	local b = FlatButton(parent, label, width, onClick)
	Dress(b, function()
		local fill = b:CreateTexture(nil, "BACKGROUND", nil, 1)
		fill:SetColorTexture(C.gold[1], C.gold[2], C.gold[3], 0.14)
		fill:SetAllPoints()
		return function(on)
			fill:SetShown(on)
		end
	end, function()
		local lit = b:CreateTexture(nil, "BORDER")
		lit:SetTexture(BUTTON .. "Highlight")
		lit:SetTexCoord(0, 0.625, 0, 0.6875)
		lit:SetBlendMode("ADD")
		lit:SetAlpha(0.6)
		lit:SetAllPoints()
		return function(on)
			lit:SetShown(on)
		end
	end)
	b.label:SetTextColor(C.gold[1], C.gold[2], C.gold[3], 1)
	Kit.OnLook(b, function()
		b.label:SetTextColor(C.gold[1], C.gold[2], C.gold[3], 1)
	end)
	b.keepLabel = true -- gold already
	return b
end
Kit.PrimaryButton = PrimaryButton

-- Clickable words, for everything in a footer but the main action: dim, gold under the mouse,
-- sized to the text (also after label:SetText). b:SetRest(color) changes the resting color.
-- In a kit footer in the WoW Forever look they are small red buttons.
local function TextLink(parent, label, onClick)
	local C = theme
	local b = CreateFrame("Button", nil, parent)
	b.label = Text(b, F.button, C.dim)
	b.label:SetPoint("CENTER")
	local rest = C.dim
	-- True while it is drawn as a red button.
	local function Red()
		return Kit.footers[parent] == true and Forever()
	end
	local setText = b.label.SetText
	-- Makes the button as wide as its text.
	local function Fit()
		b:SetSize(math.ceil(b.label:GetStringWidth() or 0) + (Red() and 26 or 8), 22)
	end
	b.label.SetText = function(fs, text)
		setText(fs, text)
		Fit()
	end
	b.label:SetText(label)
	-- Colors the words at rest or under the mouse.
	local function Label(hot)
		local c = hot and C.gold or rest
		if Red() then
			c = not b:IsEnabled() and C.dim or (hot and C.text or C.gold)
		end
		b.label:SetTextColor(c[1], c[2], c[3], 1)
	end
	function b.SetRest(_, color)
		rest = color
		Label(false)
	end
	b:SetScript("OnEnter", function()
		Label(true)
	end)
	b:SetScript("OnLeave", function()
		Label(false)
	end)
	b:SetScript("OnClick", onClick)
	if Kit.footers[parent] then
		Dress(b, function()
			return function() end
		end, function()
			return RedButton(b, function(kind)
				if kind ~= "Down" then
					Label(false)
				end
			end)
		end)
		Label(false)
		Kit.OnLook(b, function()
			Label(false)
			Fit()
		end)
	end
	return b
end
Kit.TextLink = TextLink

-- A thin upright divider between footer words.
local function Bar(parent)
	local t = Tex(parent, theme.border, "ARTWORK")
	t:SetSize(1, 12)
	-- Between two red buttons there is no bar, only its room.
	if Kit.footers[parent] then
		local function Quiet()
			t:SetAlpha(Forever() and 0 or 1)
		end
		if Forever() then
			Quiet()
		end
		Kit.OnLook(t, Quiet)
	end
	return t
end
Kit.Bar = Bar

-- A clean square checkbox: dark box; a gold edge, a faint gold fill and a gold check when on. enabled() (optional)
-- greys it out when it returns false. b.get() reads the setting.
local function Checkbox(parent, get, set, enabled)
	local C = theme
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(18, 18)
	local over = false
	local art -- paints the drawing in use: art(on, active)
	Dress(b, function()
		local back = Tex(b, C.box)
		back:SetAllPoints()
		local fill = Tex(b, { C.gold[1], C.gold[2], C.gold[3], 0.12 }, "ARTWORK")
		fill:SetPoint("TOPLEFT", 1, -1)
		fill:SetPoint("BOTTOMRIGHT", -1, 1)
		local mark = b:CreateTexture(nil, "OVERLAY")
		mark:SetTexture(Kit.MEDIA .. "check")
		mark:SetPoint("TOPLEFT", 1, -1)
		mark:SetPoint("BOTTOMRIGHT", -1, 1)
		mark:SetVertexColor(C.gold[1], C.gold[2], C.gold[3], 1)
		local paint, edges = ThinOutline(b, C.border)
		edges[5] = back
		-- A gold edge, a faint gold fill and the check while on.
		local function Paint(on)
			fill:SetShown(on)
			mark:SetShown(on)
			paint(over and C.gold or (on and { C.gold[1] * 0.75, C.gold[2] * 0.75, C.gold[3] * 0.75, 1 } or C.border))
		end
		return function(shown)
			ShowAll(edges, shown)
			if shown then
				art = Paint
				mark:SetVertexColor(C.gold[1], C.gold[2], C.gold[3], 1)
			else
				fill:Hide()
				mark:Hide()
			end
		end
	end, function()
		-- The game's checkbox. Its picture has an empty margin, so it is drawn larger than b.
		local pieces = {}
		for i, piece in ipairs({ { "Up", "ARTWORK" }, { "Highlight", "HIGHLIGHT" }, { "Check", "OVERLAY" } }) do
			local t = b:CreateTexture(nil, piece[2])
			t:SetTexture("Interface\\Buttons\\UI-CheckBox-" .. piece[1])
			t:SetSize(26, 26)
			t:SetPoint("CENTER")
			pieces[i] = t
		end
		pieces[2]:SetBlendMode("ADD")
		-- The check while on, grey while the setting cannot be changed.
		local function Paint(on, active)
			pieces[3]:SetTexture("Interface\\Buttons\\UI-CheckBox-Check" .. (active and "" or "-Disabled"))
			pieces[3]:SetShown(on)
		end
		return function(shown)
			ShowAll(pieces, shown)
			if shown then
				art = Paint
			end
		end
	end)
	b.Paint = function()
		local on = get() and true or false
		local active = not enabled or enabled()
		art(on, active)
		b:SetAlpha(active and 1 or 0.35)
		b:SetEnabled(active)
	end
	Kit.OnLook(b, b.Paint)
	b:SetScript("OnClick", function()
		set(not get())
		b.Paint()
		Sound(get() and "on" or "off")
	end)
	b:SetScript("OnEnter", function()
		over = true
		b.Paint()
	end)
	b:SetScript("OnLeave", function()
		over = false
		b.Paint()
	end)
	b.get = get -- for tests
	b.isCheck = true
	b.Value = get -- what the setting is now (for "Reset page")
	return b
end
Kit.Checkbox = Checkbox

-- A slider with a box showing the value (format(value)); a number typed in the box sets it too.
local function SliderControl(parent, min, max, step, get, set, format)
	local C = theme
	local holder = CreateFrame("Frame", nil, parent)
	holder:SetSize(240, 22)
	local sl = CreateFrame("Slider", nil, holder)
	sl:SetOrientation("HORIZONTAL")
	sl:SetSize(170, 14)
	sl:SetPoint("LEFT")
	sl:SetMinMaxValues(min, max)
	sl:SetValueStep(step)
	sl:SetObeyStepOnDrag(true)
	if Forever() then
		sl:SetHeight(17)
		Backdrop(sl, GROOVE)
		sl:SetThumbTexture("Interface\\Buttons\\UI-SliderBar-Button-Horizontal")
		local thumb = sl:GetThumbTexture()
		if thumb then
			thumb:SetSize(32, 32)
		end
	else
		local track = Tex(sl, { 1, 1, 1, 0.12 })
		track:SetHeight(4)
		track:SetPoint("LEFT")
		track:SetPoint("RIGHT")
		sl:SetThumbTexture(Kit.MEDIA .. "dot")
		local thumb = sl:GetThumbTexture()
		if thumb then
			thumb:SetSize(14, 14)
			thumb:SetVertexColor(C.gold[1], C.gold[2], C.gold[3])
		end
	end
	local box = CreateFrame("EditBox", nil, holder)
	box:SetSize(56, 22)
	box:SetPoint("RIGHT")
	box:SetAutoFocus(false)
	box:SetFontObject("GameFontHighlightSmall")
	box:SetJustifyH("CENTER")
	Well(box, C)
	local quiet = false
	holder.Refresh = function()
		quiet = true
		sl:SetValue(get())
		quiet = false
		if not box:HasFocus() then
			box:SetText(format(get()))
		end
	end
	sl:SetScript("OnValueChanged", function(_, value)
		value = math.floor(value / step + 0.5) * step
		box:SetText(format(value))
		if not quiet then
			set(value)
		end
	end)
	box:SetScript("OnEnterPressed", function(self)
		local n = tonumber((self:GetText() or ""):match("[%d%.]+"))
		if n then
			set(math.min(max, math.max(min, math.floor(n / step + 0.5) * step)))
		end
		self:ClearFocus()
		holder.Refresh()
	end)
	box:SetScript("OnEscapePressed", function(self)
		self:ClearFocus()
		holder.Refresh()
	end)
	holder.slider = sl
	holder.Value = get -- what the setting is now (for "Reset page")
	return holder
end

-- A dropdown: a flat button showing the current choice; a click opens a menu of the choices.
-- list() returns { { value, label } } and is read again each time; with no choices the button
-- shows emptyText and does nothing. In the WoW Forever look a dark box with the game's gold arrow,
-- or with red = true (between the arrows of a cycler) the red button.
local function DropdownControl(parent, list, get, set, emptyText, width, red)
	local C = theme
	local b = NewButton(parent, "", width or 220, nil, not red and function(button)
		local box = Backdrop(button, BOX, { 0.075, 0.068, 0.060, 1 }, C.border)
		return function(on)
			box:SetShown(on)
		end
	end or nil)
	b.label:ClearAllPoints()
	b.label:SetPoint("LEFT", Forever() and red and 26 or 10, 0)
	b.label:SetPoint("RIGHT", -26, 0)
	b.label:SetWordWrap(false)
	local chevron = b:CreateTexture(nil, "OVERLAY")
	if Forever() then
		b.label:SetJustifyH("CENTER")
		chevron:SetTexture("Interface\\Buttons\\Arrow-Down-Up")
		chevron:SetSize(14, 14)
		chevron:SetPoint("RIGHT", -8, -3) -- the arrow fills the upper part of its picture
	else
		chevron:SetTexture(Kit.MEDIA .. "chevron")
		chevron:SetSize(14, 14)
		chevron:SetPoint("RIGHT", -8, 0)
		chevron:SetVertexColor(C.dim[1], C.dim[2], C.dim[3])
	end
	b.Refresh = function()
		local entries = list()
		local name
		for _, e in ipairs(entries) do
			if e[1] == get() then
				name = e[2]
			end
		end
		b.label:SetText(name or (entries[1] and entries[1][2]) or emptyText or "")
		b:SetAlpha(#entries > 0 and 1 or 0.5)
	end
	b:SetScript("OnClick", function(self)
		if #list() == 0 then
			return
		end
		Kit.ContextMenu(self, function(_, root)
			-- A long list scrolls instead of filling the screen.
			if root.SetScrollMode then
				root:SetScrollMode(300)
			end
			for _, e in ipairs(list()) do
				root:CreateRadio(e[2], function()
					return get() == e[1]
				end, function()
					set(e[1])
					b.Refresh()
				end)
			end
		end)
	end)
	b.Value = get -- what the setting is now (for "Reset page")
	return b
end

-- A one-line text box. Enter calls apply(text), Escape puts back get().
local function EditControl(parent, width, maxLetters, get, apply)
	local C = theme
	local box = CreateFrame("EditBox", nil, parent)
	box:SetSize(width, 24)
	box:SetAutoFocus(false)
	box:SetFontObject("GameFontHighlight")
	box:SetTextInsets(8, 8, 0, 0)
	box:SetMaxLetters(maxLetters)
	local paint = Well(box, C)
	box:SetScript("OnEditFocusGained", function()
		paint(C.gold)
	end)
	box:SetScript("OnEditFocusLost", function()
		paint(C.border)
	end)
	box:SetScript("OnEnterPressed", function(self)
		apply(self:GetText() or "")
		self:SetText(get())
		self:ClearFocus()
	end)
	box:SetScript("OnEscapePressed", function(self)
		self:SetText(get())
		self:ClearFocus()
	end)
	box.Refresh = function()
		if not box:HasFocus() then
			box:SetText(get())
		end
	end
	box.Value = get -- what the setting is now (for "Reset page")
	return box
end

-- What draws a cycler's < (dir -1) or > (1) button in the WoW Forever look: the game's small
-- square button with a gold arrow.
local function ArrowButton(dir)
	return function(b)
		local file = "Interface\\Buttons\\UI-SpellbookIcon-" .. (dir < 0 and "PrevPage-" or "NextPage-")
		local arrow = b:CreateTexture(nil, "ARTWORK")
		arrow:SetTexture(file .. "Up")
		arrow:SetSize(32, 32)
		arrow:SetPoint("CENTER")
		local glow = b:CreateTexture(nil, "HIGHLIGHT")
		glow:SetTexture("Interface\\Buttons\\UI-Common-MouseHilight")
		glow:SetBlendMode("ADD")
		glow:SetSize(32, 32)
		glow:SetPoint("CENTER")
		b:HookScript("OnMouseDown", function()
			arrow:SetTexture(file .. "Down")
		end)
		b:HookScript("OnMouseUp", function()
			arrow:SetTexture(file .. "Up")
		end)
		return function(on)
			arrow:SetShown(on)
			glow:SetShown(on)
		end
	end
end

-- A dropdown with < and > buttons either side, to step through the choices one click at a time
-- and see each take effect straight away. Same list(), get, set as DropdownControl.
local function CyclerControl(parent, list, get, set, width)
	local C = theme
	width = width or 180
	local box = CreateFrame("Frame", nil, parent)
	box:SetSize(width + 2 * 30, 26)
	local dd = DropdownControl(box, list, get, set, nil, width, true)
	dd:SetPoint("CENTER")
	-- Moves dir choices along the list, wrapping at the ends.
	local function Step(dir)
		local entries, at = list(), 1
		if #entries == 0 then
			return
		end
		for i, e in ipairs(entries) do
			if e[1] == get() then
				at = i
			end
		end
		set(entries[(at - 1 + dir) % #entries + 1][1])
		dd.Refresh()
	end
	box.steps = {} -- for tests: [1] back, [2] forward
	for i, side in ipairs({ { -1, "LEFT", -math.pi / 2 }, { 1, "RIGHT", math.pi / 2 } }) do
		local dir = side[1]
		local b = NewButton(box, "", 26, function()
			Step(dir)
		end, ArrowButton(dir))
		b:SetPoint(side[2])
		box.steps[i] = b
		local arrow = b:CreateTexture(nil, "OVERLAY")
		arrow:SetTexture(Kit.MEDIA .. "chevron")
		arrow:SetSize(14, 14)
		arrow:SetPoint("CENTER")
		arrow:SetRotation(side[3])
		arrow:SetVertexColor(C.dim[1], C.dim[2], C.dim[3])
		arrow:SetShown(not Forever()) -- the game's button brings its own
	end
	box.Refresh = dd.Refresh
	box.dropdown = dd
	box.Value = get -- what the setting is now (for "Reset page")
	return box
end

-- A color swatch: shows get() ({ r, g, b }); a click opens the game's color picker and each
-- pick calls set({ r, g, b }). Cancel in the picker puts the earlier color back.
local function ColorControl(parent, get, set)
	local C = theme
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(40, 22)
	local swatch = Tex(b, { 1, 1, 1, 1 }, "ARTWORK")
	local rim = Forever() and 3 or 2 -- inside the outline
	swatch:SetPoint("TOPLEFT", rim, -rim)
	swatch:SetPoint("BOTTOMRIGHT", -rim, rim)
	local paint = Outline(b, C.border)
	b.Refresh = function()
		local c = get()
		swatch:SetColorTexture(c[1], c[2], c[3], 1)
	end
	b:SetScript("OnEnter", function()
		paint(C.gold)
	end)
	b:SetScript("OnLeave", function()
		paint(C.border)
	end)
	b:SetScript("OnClick", function()
		local picker = _G.ColorPickerFrame
		if not (picker and picker.SetupColorPickerAndShow) then
			return
		end
		local c = get()
		picker:SetupColorPickerAndShow({
			r = c[1],
			g = c[2],
			b = c[3],
			hasOpacity = false,
			swatchFunc = function()
				local r, g, bl = picker:GetColorRGB()
				set({ r, g, bl })
				b.Refresh()
			end,
			cancelFunc = function(prev)
				if type(prev) == "table" and prev.r then
					set({ prev.r, prev.g, prev.b })
					b.Refresh()
				end
			end,
		})
	end)
	b.Value = get -- what the setting is now (for "Reset page")
	return b
end

-- ----------------------------------------------------------------- pages

local Page = Kit.Page or {}
Kit.Page = Page
Page.__index = Page

-- Adds an item ({ place = fn(y, width) -> next y, refresh = fn or nil }) and returns it.
function Page:Add(item)
	self.items[#self.items + 1] = item
	return item
end

-- Box i of a page whose sections are boxed, made the first time it is needed. It draws on the
-- content's own level, so the page's texts stay over it.
function Page:Box(i)
	self.boxes = self.boxes or {}
	local box = self.boxes[i]
	if not box then
		local C = theme
		local info = Forever() and BOX or { bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 }
		box = Backdrop(self.content, info, { 0, 0, 0, 0.30 }, { C.border[1], C.border[2], C.border[3], 0.55 })
		self.boxes[i] = box
	end
	return box
end

-- Places every item top to bottom and sizes the scroll content to fit. Each item remembers
-- where it starts (item.y), for jumps from the search and the nav's section list.
function Page:Layout()
	local width = WidthOf(self.content, W - NAV_W - 2 * PAD)
	local y, boxes, from = 0, 0, nil
	local boxed, headed = self.window.boxes, false
	-- Draws the box around everything since the last heading, if anything is there.
	local function Close()
		if from and y > from then
			boxes = boxes + 1
			local box = self:Box(boxes)
			box:ClearAllPoints()
			box:SetPoint("TOPLEFT", 0, -from)
			box:SetPoint("TOPRIGHT", 0, -from)
			box:SetHeight(y + 4 - from)
			box:Show()
			y = y + 4
		end
		from = nil
	end
	for _, it in ipairs(self.items) do
		if it.heading and boxed then
			Close()
			headed = true
		end
		it.y = y
		local start = y
		y = it.place(y, width)
		if it.heading and boxed and y > start then
			from = y + 2
			y = from + 4
		elseif boxed and not headed and not from and not it.buttons and y > start then
			-- What a page says before its first heading gets a box too; its buttons stand free.
			from, it.y = start + 2, start + 6
			y = it.place(from + 4, width)
		end
	end
	Close()
	for i = boxes + 1, #(self.boxes or {}) do
		self.boxes[i]:Hide()
	end
	self.content:SetHeight(y + 12)
	if self.UpdateThumb then
		self.UpdateThumb()
	end
end

-- Notes label (and note) as something the search can find; a click on the result goes to item.
function Page:Index(label, note, item)
	if self.index and type(label) == "string" and label ~= "" then
		self.index[#self.index + 1] = { label = label, note = type(note) == "string" and note or nil,
			section = self.section, item = item }
	end
end

-- Scrolls so that y (pixels from the top of the page) is at the top, as far as the page goes.
function Page:ScrollTo(y)
	self.scroll:SetVerticalScroll(math.min(MostScroll(self.scroll, self.content), math.max(0, Num(y, 0))))
	self:Scrolled()
end

-- After the page moved: the thumb and the nav's section list follow.
function Page:Scrolled()
	if self.UpdateThumb then
		self.UpdateThumb()
	end
	if self.window.current == self.def.key then
		self.window:PaintOutline()
	end
end

-- Reloads every item's value, then lays the page out again. Wrapped text measures right only
-- after the game draws it, so the layout runs once more on the next frame.
function Page:Refresh()
	for _, it in ipairs(self.items) do
		if it.refresh then
			it.refresh()
		end
	end
	self:Layout()
	C_Timer.After(0, function()
		if self.scroll:IsVisible() then
			self:Layout()
			if self.window.current == self.def.key then
				self.window:LayoutNav() -- the section list depends on how tall the page came out
			end
		end
	end)
end

-- A section heading: small gold capitals (larger and in mixed case in the WoW Forever look), then a
-- thin gold line that fades out to the right.
-- aside (optional) is a quiet grey hint beside the heading.
-- shown() (optional): the heading, and its line in the nav, are left out while it returns false.
function Page:Section(label, aside, shown)
	local C = theme
	local fs = Text(self.content, Forever() and 13 or F.section, C.gold)
	fs:SetText(Forever() and label or label:upper()) -- the game's headings are in mixed case
	local last = fs -- what the line starts after
	local hint
	if aside then
		hint = Text(self.content, F.note, C.dim)
		hint:SetPoint("BOTTOMLEFT", fs, "BOTTOMRIGHT", 10, 0)
		hint:SetText(aside)
		last = hint
	end
	local line = Gradient(self.content, "HORIZONTAL", { C.gold[1], C.gold[2], C.gold[3], 0.38 },
		{ C.gold[1], C.gold[2], C.gold[3], 0 }, "ARTWORK")
	line:SetHeight(1)
	line:SetAlpha(self.window.boxes and 0 or 1) -- a box needs no line
	local first = #self.items == 0
	self.section = label
	local item = self:Add({
		heading = true,
		place = function(y)
			if shown then
				local on = shown() and true or false
				fs:SetShown(on)
				line:SetShown(on)
				if hint then
					hint:SetShown(on)
				end
				if not on then
					return y
				end
			end
			local top = first and 2 or 16
			fs:ClearAllPoints()
			fs:SetPoint("TOPLEFT", 4, -(y + top))
			line:ClearAllPoints()
			line:SetPoint("LEFT", last, "RIGHT", 10, 0)
			line:SetPoint("RIGHT", self.content, "RIGHT", 0, 0)
			return y + top + 18
		end,
	})
	if self.sections then
		self.sections[#self.sections + 1] = { label = label, item = item, shown = shown }
	end
	self:Index(label, aside, item)
	return item
end

-- A row: label (and a grey note under it) on the left, the control made by make(row) on the
-- right. Text wraps before the control instead of running under it. Clicking anywhere on a
-- checkbox row toggles it. enabled() (optional) greys the row out and blocks its control while it
-- returns false. Returns the item; item.control is the control.
function Page:Row(label, note, make, enabled)
	local C = theme
	local r = CreateFrame("Frame", nil, self.content)
	r:SetHeight(ROW_H)
	r:EnableMouse(true) -- no band under the mouse: it flickered between the row and its controls
	r.label = Text(r, F.label, C.text)
	r.label:SetWordWrap(true)
	r.label:SetText(label)
	r.note = false
	if note then
		r.note = Text(r, F.note, C.dim)
		r.note:SetWordWrap(true)
		r.note:SetText(note)
	end
	local control = make and make(r)
	if control then
		control:ClearAllPoints()
		control:SetPoint("RIGHT", r, "RIGHT", -10, 0)
		if control.isCheck then
			r:SetScript("OnMouseUp", function()
				if control:IsEnabled() then
					control:Click()
				end
			end)
		end
	end
	-- Over the control while the row is greyed out, so it takes no clicks.
	local blocker
	if enabled and control and not control.isCheck then
		blocker = CreateFrame("Frame", nil, r)
		blocker:SetAllPoints(control)
		blocker:SetFrameLevel((control:GetFrameLevel() or 1) + 10)
		blocker:EnableMouse(true)
		blocker:Hide()
	end
	local load = control and (control.Refresh or control.Paint) or nil
	if control and type(control.Value) == "function" then
		self.probes[#self.probes + 1] = control.Value
	end
	-- A gold wash that pulses twice: how a row found by the search says "here".
	local glow
	local function Flash()
		if not glow then
			glow = Tex(r, { C.gold[1], C.gold[2], C.gold[3], 0.22 })
			glow:SetAllPoints()
		end
		glow:Show()
		local t = 0
		r:SetScript("OnUpdate", function(_, dt)
			t = t + (dt or 0)
			if t >= 1.6 then
				glow:Hide()
				r:SetScript("OnUpdate", nil)
				return
			end
			glow:SetAlpha(0.5 - 0.5 * math.cos(t * math.pi * 2 / 0.8))
		end)
	end
	local item = self:Add({
		frame = r,
		control = control,
		flash = Flash,
		place = function(y, width)
			local textW = math.max(80, width - 32 - (control and WidthOf(control, 0) or 0))
			r.label:SetWidth(textW)
			local block = HeightOf(r.label)
			if r.note then
				r.note:SetWidth(textW)
				block = block + 2 + HeightOf(r.note)
			end
			local h = math.max(ROW_H, block + 10)
			r:SetHeight(h)
			local top = math.floor((h - block) / 2)
			r.label:ClearAllPoints()
			r.label:SetPoint("TOPLEFT", 10, -top)
			if r.note then
				r.note:ClearAllPoints()
				r.note:SetPoint("TOPLEFT", r.label, "BOTTOMLEFT", 0, -2)
			end
			r:ClearAllPoints()
			r:SetPoint("TOPLEFT", 0, -y)
			r:SetPoint("TOPRIGHT", 0, -y)
			return y + h + 2
		end,
		refresh = (load or enabled) and function()
			if load then
				load()
			end
			if enabled then
				local active = enabled() and true or false
				r.label:SetAlpha(active and 1 or 0.45)
				if r.note then
					r.note:SetAlpha(active and 1 or 0.45)
				end
				if blocker then
					control:SetAlpha(active and 1 or 0.35)
					blocker:SetShown(not active)
				end
			end
		end or nil,
	})
	self:Index(label, note, item)
	return item
end

-- A checkbox row for any setting. After set(value), the open page refreshes (so settings that
-- depend on it grey out or come back).
function Page:Check(label, note, get, set, enabled)
	local window = self.window
	local item = self:Row(label, note, function(r)
		return Checkbox(r, get, function(v)
			set(v)
			window:Refresh()
		end, enabled)
	end, enabled)
	item.check = item.control -- for tests
	return item
end

-- A checkbox row for an on/off saved setting in the page's db (on unless set to false).
-- onChange(value) runs after the setting is saved.
function Page:Toggle(key, label, note, onChange, enabled)
	local db = self.db
	self.toggleKeys[key] = true
	return self:Check(label, note, function()
		return db()[key] ~= false
	end, function(v)
		db()[key] = v
		if onChange then
			onChange(v)
		end
	end, enabled)
end

-- A row of small labelled checkboxes for related on/off settings. items = { { key, text } };
-- text may carry a color code. item.checks = { { check, key } }.
function Page:ToggleRow(label, note, items)
	local C = theme
	local db = self.db
	local window = self.window
	local boxes = {}
	local item = self:Row(label, note, function(r)
		local holder = CreateFrame("Frame", nil, r)
		local step = 74
		holder:SetSize(#items * step - 14, 20)
		for i, it in ipairs(items) do
			local key = it[1]
			local cb = Checkbox(holder, function()
				return db()[key] ~= false
			end, function(v)
				db()[key] = v
				window:Refresh() -- rows that depend on these grey out or come back
			end)
			cb:SetPoint("LEFT", (i - 1) * step, 0)
			local fs = Text(holder, 12, C.text)
			fs:SetText(it[2])
			fs:SetPoint("LEFT", cb, "RIGHT", 6, 0)
			boxes[i] = { check = cb, key = key }
		end
		holder.Refresh = function()
			for _, b in ipairs(boxes) do
				b.check.Paint()
			end
		end
		holder.Value = function()
			local states = {}
			for i, b in ipairs(boxes) do
				states[i] = db()[b.key] ~= false
			end
			return states
		end
		for _, it in ipairs(items) do
			self.toggleKeys[it[1]] = true
		end
		return holder
	end)
	item.checks = boxes -- for tests
	return item
end

-- Many checkboxes in little room: tiles in two columns (three on a wide page), each with an optional
-- picture, a name and its checkbox. A click anywhere on a tile switches it.
-- items = { { label, icon = path or nil, get = fn() -> on, set = fn(on), note = tooltip text or nil }, ... }
function Page:CheckGrid(items)
	local C = theme
	local tiles = {}
	for i, def in ipairs(items) do
		local tile = CreateFrame("Button", nil, self.content)
		tile:SetHeight(GRID_H)
		Tex(tile, C.row):SetAllPoints()
		local hot = tile:CreateTexture(nil, "HIGHLIGHT")
		hot:SetColorTexture(1, 0.9, 0.7, 0.07)
		hot:SetAllPoints()
		tile.check = Checkbox(tile, def.get, function(on)
			def.set(on)
			self.window:Refresh()
		end)
		tile.check:SetPoint("RIGHT", -6, 0)
		tile.check:EnableMouse(false) -- the tile takes the mouse: no flicker between it and its checkbox
		if def.icon then
			tile.icon = tile:CreateTexture(nil, "ARTWORK")
			tile.icon:SetTexture(def.icon)
			tile.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
			tile.icon:SetSize(20, 20)
			tile.icon:SetPoint("LEFT", 5, 0)
		end
		tile.label = Text(tile, F.label, C.text)
		tile.label:SetPoint("LEFT", def.icon and 32 or 8, 0)
		tile.label:SetPoint("RIGHT", tile.check, "LEFT", -6, 0)
		tile.label:SetJustifyH("LEFT")
		tile.label:SetWordWrap(false)
		tile.label:SetText(def[1])
		tile:SetScript("OnClick", function()
			if tile.check:IsEnabled() then
				tile.check:GetScript("OnClick")(tile.check)
			end
		end)
		-- The tooltip: the note, or the whole name when the tile is too narrow to write it.
		tile:SetScript("OnEnter", function()
			local cut = tile.label.IsTruncated and tile.label:IsTruncated()
			if def.note or cut then
				GameTooltip:SetOwner(tile, "ANCHOR_TOP")
				GameTooltip:AddLine(def[1])
				if def.note then
					GameTooltip:AddLine(def.note, 1, 1, 1, true)
				end
				GameTooltip:Show()
			end
		end)
		tile:SetScript("OnLeave", function()
			GameTooltip:Hide()
		end)
		self.probes[#self.probes + 1] = def.get
		tiles[i] = tile
	end
	local item = self:Add({
		tiles = tiles, -- for tests
		refresh = function()
			for i, tile in ipairs(tiles) do
				tile.check.Paint()
				local on = items[i].get() and true or false
				tile.label:SetAlpha(on and 1 or 0.6)
				if tile.icon then
					tile.icon:SetAlpha(on and 1 or 0.45)
					tile.icon:SetDesaturated(not on)
				end
			end
		end,
		place = function(y, width)
			local columns = width >= 660 and 3 or 2
			local w = math.floor((width - 16 - GRID_GAP * (columns - 1)) / columns)
			for i, tile in ipairs(tiles) do
				local column, row = (i - 1) % columns, math.floor((i - 1) / columns)
				tile:ClearAllPoints()
				tile:SetPoint("TOPLEFT", 8 + column * (w + GRID_GAP), -(y + 4 + row * (GRID_H + GRID_GAP)))
				tile:SetWidth(w)
			end
			return y + 4 + math.ceil(#tiles / columns) * (GRID_H + GRID_GAP) + 2
		end,
	})
	for _, def in ipairs(items) do
		self:Index(def[1], def.note, item)
	end
	return item
end

-- A slider row from min to max in steps; format(value) is the text in its value box.
function Page:Slider(label, note, min, max, step, get, set, format, enabled)
	local item = self:Row(label, note, function(r)
		return SliderControl(r, min, max, step, get, set, format)
	end, enabled)
	item.slider = item.control.slider -- for tests
	return item
end

-- A dropdown row: list() returns { { value, label } }, get() the current value. emptyText
-- shows on the button when there are no choices. A label may carry a picture ("|T...|t Name").
function Page:Dropdown(label, note, list, get, set, emptyText, enabled)
	local item = self:Row(label, note, function(r)
		return DropdownControl(r, list, get, set, emptyText)
	end, enabled)
	item.list, item.set = list, set -- for tests
	return item
end

-- A dropdown row with < and > step buttons either side (see CyclerControl). width is the
-- dropdown's width (180).
function Page:Cycler(label, note, list, get, set, width, enabled)
	local item = self:Row(label, note, function(r)
		return CyclerControl(r, list, get, set, width)
	end, enabled)
	item.list, item.set, item.steps = list, set, item.control.steps -- for tests
	return item
end

-- A color swatch row: get() -> { r, g, b }, set({ r, g, b }).
function Page:Color(label, note, get, set, enabled)
	return self:Row(label, note, function(r)
		return ColorControl(r, get, set)
	end, enabled)
end

-- A text box row. Enter calls apply(text). width (170) and maxLetters (24) are optional.
function Page:Edit(label, note, get, apply, width, maxLetters, enabled)
	return self:Row(label, note, function(r)
		return EditControl(r, width or 170, maxLetters or 24, get, apply)
	end, enabled)
end

-- Text that wraps to the page width. Returns the item; item.fs is the font string.
function Page:Text(value, size, color)
	local C = theme
	local fs = Text(self.content, size or 12, color or C.dim)
	fs:SetWordWrap(true)
	fs:SetText(value)
	return self:Add({
		fs = fs,
		place = function(y, width)
			if self.window.boxes and (fs:GetText() or "") == "" then
				return y -- a line with nothing to say leaves no gap in its box
			end
			fs:SetWidth(width - 20)
			fs:ClearAllPoints()
			fs:SetPoint("TOPLEFT", 10, -(y + 6))
			return y + 6 + HeightOf(fs) + 8
		end,
	})
end

-- Text for page:Text that opens page key when clicked, in gold. Plain label when this window has
-- no such page.
function Page:PageLink(key, label)
	local C = theme
	if not self.window:PageDef(key) then
		return label
	end
	local g = C.gold
	return ("|Hforeverkit:%s|h|cff%02x%02x%02x%s|r|h"):format(key, g[1] * 255, g[2] * 255, g[3] * 255, label)
end

-- A row of flat buttons, wrapping to a second line when the page is narrow.
-- defs = { { label, width, onClick }, ... }.
function Page:Buttons(defs)
	local buttons = {}
	for i, d in ipairs(defs) do
		buttons[i] = FlatButton(self.content, d[1], d[2], d[3])
	end
	local item = self:Add({
		buttons = buttons, -- for tests
		place = function(y, width)
			local x, top = 10, y + 8
			for i, b in ipairs(buttons) do
				local bw = defs[i][2]
				if x > 10 and x + bw > width then
					x, top = 10, top + 34
				end
				b:ClearAllPoints()
				b:SetPoint("TOPLEFT", x, -top)
				x = x + bw + 8
			end
			return top + 26 + 10
		end,
	})
	for _, d in ipairs(defs) do
		self:Index(d[1], nil, item)
	end
	return item
end

-- Two lined-up columns: { { left, right }, ... }, gold on the left, wrapping text on the right.
-- A false entry leaves a small gap between groups.
function Page:Table(rows)
	local C = theme
	local cells = {}
	for i, r in ipairs(rows) do
		if r then
			local key = Text(self.content, 12, C.gold)
			key:SetText(r[1])
			local value = Text(self.content, 12, C.text)
			value:SetWordWrap(true)
			value:SetText(r[2])
			cells[i] = { key = key, value = value }
		else
			cells[i] = false
		end
	end
	local item = self:Add({
		place = function(y, width)
			local keyW = 0
			for _, c in ipairs(cells) do
				if c then
					keyW = math.max(keyW, c.key:GetStringWidth() or 0)
				end
			end
			keyW = math.ceil(keyW) + 16
			y = y + 8
			for _, c in ipairs(cells) do
				if c then
					c.value:SetWidth(math.max(80, width - 20 - keyW))
					c.key:ClearAllPoints()
					c.key:SetPoint("TOPLEFT", 10, -y)
					c.value:ClearAllPoints()
					c.value:SetPoint("TOPLEFT", 10 + keyW, -y)
					y = y + math.max(HeightOf(c.key), HeightOf(c.value)) + 5
				else
					y = y + 8
				end
			end
			return y + 6
		end,
	})
	for _, r in ipairs(rows) do
		if r then
			self:Index(r[1], r[2], item)
		end
	end
	return item
end

-- A list of items with a Remove button each and a Clear all button (two clicks within a few
-- seconds, so one stray click cannot wipe the list). opts: map() -> { [itemID] = entry },
-- name(id, entry), note(entry) -> grey text or nil, summary(n) -> text, changed().
-- Returns the row frames (row.itemID, row.was, row.remove).
function Page:ItemList(opts)
	local C = theme
	local page = self
	local summary = page:Text("", 12, C.text)
	local rows, ids = {}, {}
	-- Row i, made the first time it is needed.
	local function Row(i)
		if rows[i] then
			return rows[i]
		end
		local r = CreateFrame("Frame", nil, page.content)
		r:SetHeight(28)
		Tex(r, C.row):SetAllPoints()
		r.icon = r:CreateTexture(nil, "ARTWORK")
		r.icon:SetSize(20, 20)
		r.icon:SetPoint("LEFT", 8, 0)
		r.name = Text(r, F.label, C.text)
		r.name:SetPoint("LEFT", r.icon, "RIGHT", 8, 0)
		r.name:SetWordWrap(false)
		r.remove = FlatButton(r, Kit.L["Remove"], 76, function()
			local id = r.itemID
			if id then
				opts.map()[id] = nil
				opts.changed()
				page:Refresh()
			end
		end)
		r.remove:SetHeight(22)
		r.remove:SetPoint("RIGHT", -6, 0)
		r.was = Text(r, F.note, C.dim)
		r.was:SetJustifyH("RIGHT")
		r.was:SetPoint("RIGHT", r.remove, "LEFT", -10, 0)
		r.was:SetWordWrap(false)
		rows[i] = r
		return r
	end
	local clearAll = FlatButton(page.content, Kit.L["Clear all"], 110, nil)
	clearAll:SetScript("OnClick", function(button)
		if not button.armed then
			button.armed = true
			button.label:SetText(Kit.L["Click again"])
			C_Timer.After(3, function()
				button.armed = nil
				button.label:SetText(Kit.L["Clear all"])
			end)
			return
		end
		button.armed = nil
		button.label:SetText(Kit.L["Clear all"])
		wipe(opts.map())
		opts.changed()
		page:Refresh()
	end)
	page:Add({
		refresh = function()
			local map = opts.map()
			wipe(ids)
			for id in pairs(map) do
				ids[#ids + 1] = id
			end
			table.sort(ids, function(a, b)
				return opts.name(a, map[a]) < opts.name(b, map[b])
			end)
			summary.fs:SetText(opts.summary(#ids))
			for i, id in ipairs(ids) do
				local r = Row(i)
				r.itemID = id
				r.name:SetText(Kit.EscapeText(opts.name(id, map[id])))
				r.icon:SetTexture(Kit.ItemIcon(id))
				r.was:SetText(opts.note and opts.note(map[id]) or "")
			end
			for i = #ids + 1, #rows do
				rows[i]:Hide()
				rows[i].itemID = nil
			end
		end,
		place = function(y, width)
			for i = 1, #ids do
				local r = rows[i]
				r.name:SetWidth(math.max(80, width * 0.5 - 40))
				r:ClearAllPoints()
				local side = page.window.boxes and 6 or 0 -- clear of the box's edge
				r:SetPoint("TOPLEFT", side, -y)
				r:SetPoint("TOPRIGHT", -side, -y)
				r:Show()
				y = y + 30
			end
			if #ids > 0 then
				clearAll:ClearAllPoints()
				clearAll:SetPoint("TOPLEFT", 10, -(y + 6))
				clearAll:Show()
				y = y + 40
			else
				clearAll:Hide()
			end
			return y
		end,
	})
	return rows
end

-- ----------------------------------------------------------------- the window

local Window = Kit.SettingsWindow or {}
Kit.SettingsWindow = Window
Window.__index = Window

-- The page definition for key, or nil.
function Window:PageDef(key)
	for _, def in ipairs(self.defs) do
		if def.key and def.key == key then
			return def
		end
	end
	for _, def in ipairs(self.defs) do
		for _, old in ipairs(def.key and type(def.aliases) == "table" and def.aliases or {}) do
			if old == key then
				return def
			end
		end
	end
	return nil
end

-- The group def a page def sits under, or nil.
function Window:GroupOf(def)
	local group
	for _, d in ipairs(self.defs) do
		if d.group then
			group = d
		elseif d == def then
			return group
		end
	end
	return nil
end

-- The text a group's power button gives while the group cannot be turned on, or nil.
local function Unavailable(group)
	local fn = group and group.power and group.power.unavailable
	if type(fn) ~= "function" then
		return nil
	end
	local ok, text = pcall(fn)
	return ok and type(text) == "string" and text ~= "" and text or nil
end

-- True when a group with a power button is on (and can be).
local function PowerOn(group)
	return group.power.get() and Unavailable(group) == nil and true or false
end

-- True for a page that is its own heading in the nav: it has a power button of its own, not a plain one.
local function Headed(def)
	return def.power ~= nil and not def.power.plain
end

-- The sections of a page that show now.
local function ShownSections(page)
	local list = {}
	for _, section in ipairs(page.sections) do
		if not section.shown or section.shown() then
			list[#list + 1] = section
		end
	end
	return list
end

-- The def whose power button rules page def: the page's own, else its group's, else nil.
function Window:PowerOf(def)
	if def.power then
		return def
	end
	local group = self:GroupOf(def)
	return group and group.power and group or nil
end

-- True when the power button over the page (its own or its group's) is off.
function Window:IsOff(def)
	local owner = self:PowerOf(def)
	return owner ~= nil and not PowerOn(owner)
end

-- Brings the nav, subtitle and footer up to date for groups that are switched off: dim
-- headings and nav labels, the page greyed out behind a click blocker, its footer buttons off.
function Window:PaintPower()
	for k, b in pairs(self.navButtons) do
		b.SetSelected(k == self.current)
	end
	for def, b in pairs(self.powerButtons) do
		b.Paint()
		if b.heading then
			b.heading:SetAlpha(PowerOn(def) and 1 or 0.45)
		end
	end
	self:PaintHeads()
	local page = self.current and self.pages[self.current]
	if page then
		local off = self:IsOff(page.def)
		page.content:SetAlpha(off and 0.35 or 1)
		page.blocker:SetShown(off)
		local owner = off and self:PowerOf(page.def)
		self.frame.subtitle:SetText(off
			and (Unavailable(owner) or Kit.L["%s is off. Turn it on with the power button in the menu."]:format(
				owner.power.name or owner.group or owner.label))
			or (page.def.subtitle or ""))
	end
	for i, d in ipairs(self.footer or {}) do
		local b = self.frame.footerButtons[i]
		local on = not d.group or not d.group.power or PowerOn(d.group)
		b:SetEnabled(on)
		b:SetAlpha(on and 1 or 0.4)
	end
end

-- The first page in the nav.
function Window:FirstPage()
	for _, def in ipairs(self.defs) do
		if def.key then
			return def
		end
	end
	return nil
end

-- Where a page sits in the window's body: from its sides, its top and its bottom.
local function PageInsets()
	if Forever() then
		return 12, 8 + CARD_H + 8, 9
	end
	return PAD, TITLE_H, 8
end

-- A new, empty page: a scroll frame in the window body.
function Window:NewPage(def)
	local scroll = CreateFrame("ScrollFrame", nil, self.frame.body)
	-- A pinned area stays at the top of the page; the scrolling part starts under it.
	local pin = type(def.pinned) == "table" and def.pinned or nil
	local pinH = pin and (tonumber(pin.height) or 80) or 0
	local side, top, bottom = PageInsets()
	scroll:SetPoint("TOPLEFT", side, -(top + pinH + (pin and 6 or 0)))
	scroll:SetPoint("BOTTOMRIGHT", -side, bottom)
	local content = CreateFrame("Frame", nil, scroll)
	content:SetSize(W - NAV_W - 2 * PAD, 10)
	scroll:SetScrollChild(content)
	-- Links made by page:PageLink open their page.
	content:EnableMouse(true)
	content:SetHyperlinksEnabled(true)
	content:SetScript("OnHyperlinkClick", function(_, link)
		local key = type(link) == "string" and link:match("^foreverkit:(.+)$")
		if key and self:PageDef(key) then
			self:Select(key)
		end
	end)
	local page = setmetatable({ def = def, items = {}, sections = {}, index = {}, probes = {},
		toggleKeys = {}, scroll = scroll, content = content, window = self, db = def.db or self.db }, Page)
	scroll:SetScript("OnSizeChanged", function(_, width)
		if width and width > 0 then
			content:SetWidth(width - (self.boxes and BOX_GAP or 0))
			page:Layout()
		end
	end)
	scroll:EnableMouseWheel(true)
	scroll:SetScript("OnMouseWheel", function(f, delta)
		WheelScroll(f, content, delta)
		page:Scrolled()
	end)
	self:AddThumb(page)
	-- Over the page while its group is switched off: takes the clicks, so nothing changes.
	local blocker = CreateFrame("Frame", nil, scroll)
	blocker:SetAllPoints()
	blocker:SetFrameLevel((content:GetFrameLevel() or 1) + 20)
	blocker:EnableMouse(true)
	blocker:Hide()
	page.blocker = blocker
	if pin then
		-- A child of the body, not of the scroll frame, which would clip it.
		local pinned = CreateFrame("Frame", nil, self.frame.body)
		pinned:SetPoint("TOPLEFT", side, -top)
		pinned:SetPoint("TOPRIGHT", -side, -top)
		pinned:SetHeight(pinH)
		pinned:Hide()
		scroll:SetScript("OnShow", function()
			pinned:Show()
		end)
		scroll:SetScript("OnHide", function()
			pinned:Hide()
		end)
		page.pinned = pinned
		if pin.build then
			pin.build(pinned, page)
		end
	end
	-- def.tick(page) runs once a second while the page shows (countdowns, live previews).
	if def.tick then
		local waited = 0
		scroll:SetScript("OnUpdate", function(_, dt)
			waited = waited + (dt or 0)
			if waited >= 1 then
				waited = 0
				Themed(self, def.tick, page)
			end
		end)
	end
	scroll:Hide()
	self.pages[def.key] = page
	return page
end

-- Shows page key (building it the first time) and remembers it for next time. A page that
-- fails to build is reported to onError and left blank, never thrown.
function Window:Select(key)
	if not self.frame then
		self:Create() -- taken down by a change of look while it was closed
	end
	local def = self:PageDef(key) or self:FirstPage()
	local pages = self.pages
	local old = self.current and pages[self.current]
	-- Coming back from the search: the old page already heard that it went away.
	local fromSearch = self.searching
	if fromSearch then
		self:EndSearch(true)
	end
	if old then
		old.scroll:Hide()
		if old.def ~= def and old.def.hidden and not fromSearch then
			old.def.hidden(old)
		end
	end
	self:Built(def)
	self.current = def.key
	self.db().settingsPage = def.key
	local page = pages[def.key]
	page.scroll:Show()
	page.scroll:SetVerticalScroll(0)
	if (page ~= old or fromSearch) and not self.rebuilding then
		FadeIn(page.scroll, 0.15, 0.25) -- a new page eases in
	end
	self.frame.title:SetText(def.title or def.label)
	self.frame.subtitle:SetText(def.subtitle or "")
	if self.PaintCard then
		self.PaintCard(def)
	end
	self.FitHead()
	for k, b in pairs(self.navButtons) do
		b.SetSelected(k == def.key)
	end
	page:Refresh()
	self:PaintPower()
	self:LayoutNav()
	self:PaintReset(true)
	if def.shown then
		def.shown(page)
	end
end

-- The page for def, built the first time it is asked for. A page that fails to build is
-- reported to onError and left as far as it got.
function Window:Built(def)
	local page = self.pages[def.key]
	if not page then
		page = self:NewPage(def)
		local ok, err = pcall(def.build, page)
		if not ok and self.onError then
			self.onError("settings page " .. def.key .. ": " .. tostring(err))
		end
		if def == self:LookPage() then
			self:AddLookRow(page)
		end
	end
	return page
end

-- The page that carries the "Menu look" choice: the window's own first page (never a guest's),
-- the one opts.lookPage names, or nil with opts.lookPage = false.
function Window:LookPage()
	if self.lookPage == false then
		return nil
	elseif type(self.lookPage) == "string" then
		return self:PageDef(self.lookPage)
	end
	for _, def in ipairs(self.defs) do
		if def.key and not def.guest then
			return def
		end
	end
	return nil
end

-- The player picked a look in a window. The window is built again for it, so that waits for the next
-- frame, when the click is over; of several quick clicks only the last one counts.
local function PickLook(id)
	Kit.lookPick = id
	C_Timer.After(0, function()
		local pick = Kit.lookPick
		Kit.lookPick = nil
		if pick then
			Kit.SetLook(pick)
		end
	end)
end

-- Adds the "Menu" section with the choice of look at the end of page. "Reset page" leaves it
-- alone: it belongs to the whole family, not to this page.
function Window.AddLookRow(_, page)
	local L = Kit.L
	page:Section(L["Menu"])
	table.remove(page.sections) -- the nav lists the addon's own sections, not this one
	local item = page:Row(L["Menu look"], L["Changes the menus of all these addons at once."], function(r)
		local control = CyclerControl(r, function()
			return { { "forever", "WoW Forever" }, { "night", L["Night violet"] } }
		end, function()
			return Kit.lookPick or Kit.Look()
		end, PickLook, 150)
		control.Value = nil -- not one of the page's settings for "Reset page"
		return control
	end)
	item.steps = item.control.steps -- for tests
	page.lookRow = item
end

-- A thin thumb on the page's right edge, shown only when there is something to scroll. It
-- follows the wheel and can be dragged.
function Window.AddThumb(_, page)
	local C = theme
	local scroll, content = page.scroll, page.content
	local bar = CreateFrame("Button", nil, scroll)
	bar:SetWidth(8)
	bar:SetFrameLevel((content:GetFrameLevel() or 1) + 5)
	local thumb = Tex(bar, C.border, "OVERLAY")
	thumb:SetPoint("TOPRIGHT")
	thumb:SetPoint("BOTTOMRIGHT")
	thumb:SetWidth(3)
	bar:Hide()
	local dragging = false
	-- Colors the thumb: gold under the mouse or while dragged.
	local function Paint(hot)
		local c = (hot or dragging) and C.gold or C.border
		thumb:SetColorTexture(c[1], c[2], c[3], c[4] or 1)
	end
	page.UpdateThumb = function()
		local view, most = Num(scroll:GetHeight(), 0), MostScroll(scroll, content)
		local at = math.min(most, math.max(0, Num(scroll:GetVerticalScroll(), 0)))
		if at ~= scroll:GetVerticalScroll() then
			scroll:SetVerticalScroll(at) -- the page got shorter
		end
		if most <= 0 or view <= 0 then
			bar:Hide()
			return
		end
		local height = math.max(24, view * view / (view + most))
		bar:SetHeight(height)
		bar:ClearAllPoints()
		bar:SetPoint("TOPRIGHT", scroll, "TOPRIGHT", 0, -(view - height) * (at / most))
		bar:Show()
	end
	-- Lets go of the thumb.
	local function Drop()
		dragging = false
		bar:SetScript("OnUpdate", nil)
		Paint(false)
	end
	bar:SetScript("OnMouseDown", function()
		local scale = Num(bar:GetEffectiveScale(), 1)
		local _, startY = GetCursorPosition()
		local startAt = Num(scroll:GetVerticalScroll(), 0)
		startY = Num(startY, 0) / scale
		dragging = true
		Paint(true)
		bar:SetScript("OnUpdate", function()
			local _, y = GetCursorPosition()
			local most = MostScroll(scroll, content)
			local track = Num(scroll:GetHeight(), 0) - Num(bar:GetHeight(), 0)
			if track > 0 and most > 0 then
				local at = startAt + (startY - Num(y, 0) / scale) * most / track
				scroll:SetVerticalScroll(math.min(most, math.max(0, at)))
				page:Scrolled()
			end
		end)
	end)
	bar:SetScript("OnMouseUp", Drop)
	bar:SetScript("OnHide", Drop)
	bar:SetScript("OnEnter", function()
		Paint(true)
	end)
	bar:SetScript("OnLeave", function()
		Paint(false)
	end)
end

-- Puts a page's picture on texture t; the frame painted into the game's own icons is cut off.
local function PageIcon(t, path)
	t:SetTexture(path)
	if path:lower():find("^interface\\icons\\") then
		t:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	else
		t:SetTexCoord(0, 1, 0, 1)
	end
end

-- Where the page names start in the nav: further in when any page has a picture, so they all line up.
function Window:NavInset()
	for _, def in ipairs(self.defs) do
		if def.icon then
			return ICON_INSET
		end
	end
	return 18
end

-- One nav button. Window:LayoutNav places it.
function Window:NavButton(nav, def)
	local C = theme
	local b = CreateFrame("Button", nil, nav)
	b:SetHeight(30)
	local card -- the selected page in the WoW Forever look: a lighter box like the header card
	if Forever() then
		card = Backdrop(b, BOX, CARD, C.border)
		card:SetPoint("TOPLEFT", 4, 0)
		card:SetPoint("BOTTOMRIGHT", -4, 0)
	end
	local sel = Fade(b, { C.gold[1], C.gold[2], C.gold[3], 0.26 })
	sel:SetPoint("TOPLEFT")
	sel:SetPoint("BOTTOMLEFT")
	local bar = Tex(b, C.gold, "ARTWORK")
	bar:SetWidth(2)
	bar:SetPoint("TOPLEFT")
	bar:SetPoint("BOTTOMLEFT")
	local hover = Fade(b, { 1, 1, 1, 0.06 })
	hover:SetPoint("TOPLEFT")
	hover:SetPoint("BOTTOMLEFT")
	hover:Hide()
	-- The fades end two thirds of the way across the row.
	local function Fit()
		local w = WidthOf(b, NAV_W - 1) * 2 / 3
		sel:SetWidth(w)
		hover:SetWidth(w)
	end
	Fit()
	b:SetScript("OnSizeChanged", Fit)
	local headed = Headed(def)
	local label = Text(b, headed and F.heading or F.nav, headed and C.gold or C.text)
	label:SetPoint("LEFT", self:NavInset(), 0)
	local icon
	if def.icon then
		icon = b:CreateTexture(nil, "ARTWORK")
		PageIcon(icon, def.icon)
		icon:SetSize(PAGE_ICON, PAGE_ICON)
		icon:SetPoint("LEFT", self:NavInset() - 25, 0)
	end
	label:SetText(def.label)
	if def.power and not headed then
		label:SetPoint("RIGHT", -POWER_BOX - 8, 0) -- a long name stops before the power button
		label:SetJustifyH("LEFT")
		label:SetWordWrap(false)
	end
	local after = label -- what the next piece beside the name sits after
	if type(def.tag) == "string" and def.tag ~= "" then
		-- A quiet grey word beside the name ("beta").
		local tag = Text(b, F.note, C.dim)
		tag:SetPoint("LEFT", label, "RIGHT", 6, 0)
		tag:SetText(def.tag)
		after = tag
	end
	local chevron
	if headed and self.sectionList then
		-- Beside the name: down while the sections show, right while they are folded away.
		chevron = b:CreateTexture(nil, "ARTWORK")
		chevron:SetTexture(Kit.MEDIA .. "chevron")
		chevron:SetSize(12, 12)
		chevron:SetPoint("LEFT", after, "RIGHT", 6, 0)
	end
	-- Selected: gold fade, bar and gold text. A page whose group is off reads dim. A page that is
	-- its own heading is gold always, dim while off.
	b.SetSelected = function(on)
		local off = self:IsOff(def)
		sel:SetShown(on and not card)
		bar:SetShown(on and not card)
		if card then
			card:SetShown(on)
		end
		-- With a guest addon's page open, the pages of the others step back: grey and faint.
		local away = self:Outside(def)
		local c = (on or headed) and C.gold or ((off or away) and C.dim or C.text)
		label:SetTextColor(c[1], c[2], c[3], away and AWAY_ALPHA or headed and (off and 0.45 or 1) or (off and 0.6 or 1))
		if icon then
			-- The open page's is as bright as its name.
			icon:SetAlpha(away and AWAY_ICON or off and 0.3 or (on and 1 or ICON_ALPHA))
			icon:SetDesaturated((off or away) and true or false)
		end
		if chevron then
			chevron:SetVertexColor(C.dim[1], C.dim[2], C.dim[3], off and 0.5 or 0.9)
			chevron:SetRotation(self:Folded(def) and math.pi / 2 or 0)
		end
	end
	b:SetScript("OnEnter", function()
		hover:Show()
	end)
	b:SetScript("OnLeave", function()
		hover:Hide()
	end)
	b:SetScript("OnClick", function()
		Sound("tab")
		if headed and self.sectionList and self.current == def.key and not self.searching then
			self:SetFolded(def, not self:Folded(def))
			b.SetSelected(true)
			self:LayoutNav()
			return
		end
		if headed then
			self:SetFolded(def, false)
		end
		self:Select(def.key)
	end)
	self.navButtons[def.key] = b
	return b
end

-- True while a page that is its own heading has its sections folded away in the nav.
function Window:Folded(def)
	local saved = self.db().navFolded
	if type(saved) == "table" and saved[def.key] ~= nil then
		return saved[def.key] == true
	end
	return def.collapsed == true
end

-- Folds a heading page's sections away (true) or brings them back, and remembers it.
function Window:SetFolded(def, folded)
	local db = self.db()
	if type(db.navFolded) ~= "table" then
		db.navFolded = {}
	end
	db.navFolded[def.key] = folded and true or false
end

-- Moves the window by dragging frame, saving where it ends up.
function Window:DragBy(frame)
	local win = self.frame
	frame:EnableMouse(true)
	frame:RegisterForDrag("LeftButton")
	frame:SetScript("OnDragStart", function()
		win:StartMoving()
	end)
	frame:SetScript("OnDragStop", function()
		win:StopMovingOrSizing()
		Kit.SavePoint(self.db(), win, "settingsPoint")
	end)
end

-- The header, across the top of the window: drag handle, the banner at the left as tall as the
-- header (or the addon's name), a background that lets the game show through at the far left
-- and is solid from the banner's right edge on, and a gold hairline that fades out to the right.
function Window:CreateLogo()
	local C = theme
	local win = self.frame
	local h = self.header or {}
	local hero = CreateFrame("Frame", nil, win)
	hero:SetPoint("TOPLEFT")
	hero:SetPoint("TOPRIGHT")
	hero:SetHeight(Forever() and BAR_H or self.headerH)
	self:DragBy(hero)
	win.hero = hero
	if Forever() then
		return self:CreateTitleBar(hero)
	end
	-- How wide the banner comes out: the picture's shape at the header's height.
	local bw = NAV_W
	if h.texture then
		local bh = math.min(self.headerH, h.height)
		bw = math.min(bh * h.width / h.height, MIN_W - 80)
	end
	-- header.fadeFrom (70% by default) at the left edge, solid where the banner ends.
	local p = C.panel
	local from = tonumber(h.fadeFrom) or 0.7
	local fade = Gradient(hero, "HORIZONTAL", { p[1], p[2], p[3], from }, { p[1], p[2], p[3], 1 })
	fade:SetPoint("TOPLEFT")
	fade:SetPoint("BOTTOMLEFT")
	fade:SetWidth(bw)
	local solid = Tex(hero, C.panel)
	solid:SetPoint("TOPLEFT", bw, 0)
	solid:SetPoint("BOTTOMRIGHT")
	local line = Gradient(hero, "HORIZONTAL", { C.gold[1], C.gold[2], C.gold[3], 0.75 },
		{ C.gold[1], C.gold[2], C.gold[3], 0.08 }, "ARTWORK")
	line:SetHeight(1)
	line:SetPoint("BOTTOMLEFT")
	line:SetPoint("BOTTOMRIGHT")
	if h.texture then
		-- The picture sits in the top-left width x height of a texW x texH texture.
		local tw, th = h.texWidth or 512, h.texHeight or 256
		local banner = hero:CreateTexture(nil, "ARTWORK")
		banner:SetTexture(h.texture)
		banner:SetTexCoord(0, h.width / tw, 0, h.height / th)
		banner:SetSize(bw, bw * h.height / h.width)
		banner:SetPoint("LEFT", 0, 0)
		win.banner = banner
	else
		local name = Text(hero, 24, C.gold)
		name:SetPoint("LEFT", PAD, 0)
		name:SetText(h.text or "")
		win.banner = name
	end
end

-- The WoW Forever look's title bar in place of the banner: dark brown between two gold-brown
-- lines, with the addon's name in gold in the middle.
function Window:CreateTitleBar(hero)
	local C = theme
	Tex(hero, BAR):SetAllPoints()
	Grain(hero, BAR, 0)
	for _, side in ipairs({ "TOP", "BOTTOM" }) do
		local line = Tex(hero, { C.border[1], C.border[2], C.border[3], 0.8 }, "ARTWORK")
		line:SetHeight(1)
		line:SetPoint(side .. "LEFT")
		line:SetPoint(side .. "RIGHT")
	end
	local entry = self.suite and Kit.SuiteEntry(self.suite) or nil
	local name = Text(hero, 16, C.gold)
	name:SetPoint("CENTER")
	name:SetText((self.header or {}).text or entry and entry.title or self.suite or "")
	self.frame.banner = name
end

-- The game's red X on b, or the kit's X in gold where the client lacks the art. Returns Show(on).
local function RedClose(b)
	local x = b:CreateTexture(nil, "ARTWORK")
	x:SetAllPoints()
	if not Atlas(x, "RedButton-Exit") then
		x:SetTexture(Kit.MEDIA .. "close")
		x:SetVertexColor(1, 0.82, 0)
	end
	local glow = b:CreateTexture(nil, "HIGHLIGHT")
	glow:SetAllPoints()
	glow:SetBlendMode("ADD")
	local lit = Atlas(glow, "RedButton-Highlight")
	b:HookScript("OnMouseDown", function()
		Atlas(x, "RedButton-exit-pressed")
	end)
	b:HookScript("OnMouseUp", function()
		Atlas(x, "RedButton-Exit")
	end)
	return function(on)
		x:SetShown(on)
		glow:SetShown(on and lit)
	end
end

-- A quiet close X at the top right of the header; the game's red X on the window's corner in the
-- WoW Forever look.
function Window:CreateHeader()
	local C = theme
	local win = self.frame
	if Forever() then
		local red = CreateFrame("Button", nil, win)
		red:SetSize(26, 26)
		red:SetPoint("TOPRIGHT", 5, 5)
		red:SetFrameLevel((win:GetFrameLevel() or 1) + 30)
		RedClose(red)(true)
		red:SetScript("OnClick", function()
			win:Hide()
		end)
		return
	end
	local close = CreateFrame("Button", nil, win.hero)
	close:SetSize(28, 28)
	close:SetPoint("TOPRIGHT", -8, -8)
	local x = close:CreateTexture(nil, "ARTWORK")
	x:SetTexture(Kit.MEDIA .. "close")
	x:SetSize(16, 16)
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
end

-- The page's title strip, at the top of the right side: the title, and the subtitle after it on
-- the same line (set by Select; cut short when the window is too narrow for it).
function Window:CreatePageHead()
	local C = theme
	local win = self.frame
	if Forever() then
		return self:CreateCard()
	end
	win.title = Text(win.body, F.title, C.text)
	win.title:SetPoint("TOPLEFT", PAD + 4, -12)
	win.subtitle = Text(win.body, F.subtitle, C.dim)
	win.subtitle:SetPoint("BOTTOMLEFT", win.title, "BOTTOMRIGHT", 12, 1)
	win.subtitle:SetWordWrap(false)
	-- The subtitle gets the room the title leaves (one anchor and a width: a second anchor
	-- would move its baseline).
	self.FitHead = function()
		local room = WidthOf(win.body, W - NAV_W) - 2 * PAD - 16 - Num(win.title:GetStringWidth(), 0)
		win.subtitle:SetWidth(math.max(40, room))
	end
	win.body:SetScript("OnSizeChanged", self.FitHead)
	self.FitHead()
end

-- The WoW Forever look's header card at the top of the page's panel: the addon's painted icon,
-- the page's name in large gold letters and its subtitle under it.
function Window:CreateCard()
	local C = theme
	local win = self.frame
	local card = CreateFrame("Frame", nil, win.body)
	card:SetPoint("TOPLEFT", 8, -8)
	card:SetPoint("TOPRIGHT", -8, -8)
	card:SetHeight(CARD_H)
	Grain(Backdrop(card, BOX, CARD, C.border), CARD, 3)
	local size = CARD_H - 16
	local icon = card:CreateTexture(nil, "ARTWORK")
	icon:SetSize(size, size)
	icon:SetPoint("LEFT", 9, 0)
	win.title = Text(card, F.title + 2, C.gold)
	win.title:SetWordWrap(false)
	win.subtitle = Text(card, F.subtitle, { C.text[1], C.text[2], C.text[3], 0.85 })
	win.subtitle:SetPoint("TOPLEFT", win.title, "BOTTOMLEFT", 0, -4)
	win.subtitle:SetWordWrap(true)
	win.subtitle:SetMaxLines(2)
	local left = 9
	-- The page's own picture, or the icon of the addon it belongs to: a guest's page wears the guest's.
	self.PaintCard = function(def)
		local key = def and def.guest or self.suite
		local entry = key and Kit.SuiteEntry(key)
		local texture = def and def.icon or key and Kit.BadgeIcon(key) or entry and entry.icon or nil
		icon:SetShown(texture ~= nil)
		if texture then
			PageIcon(icon, texture)
		end
		left = texture and 9 + size + 12 or 12
	end
	-- Name and subtitle share the height; the subtitle may take two lines.
	self.FitHead = function()
		local room = math.max(80, WidthOf(win.body, W - BODY_X - EDGE_X) - 16 - left - 12)
		win.title:SetWidth(room)
		win.subtitle:SetWidth(room)
		local block = HeightOf(win.title) + 4 + HeightOf(win.subtitle)
		win.title:ClearAllPoints()
		win.title:SetPoint("TOPLEFT", left, -math.max(5, math.floor((CARD_H - block) / 2)))
	end
	self.PaintCard(nil)
	win.body:SetScript("OnSizeChanged", self.FitHead)
	self.FitHead()
end

-- The power button on a group heading: on or off for the whole group. A click saves it, then
-- the nav and the page showing reload (greyed out while off).
function Window:PowerButton(nav, def)
	local C = theme
	local b = CreateFrame("Button", nil, nav)
	-- A small icon in a click box as tall as the heading row (easy to hit, quiet to look at).
	b:SetSize(POWER_BOX, POWER_BOX)
	b:SetFrameLevel((nav:GetFrameLevel() or 1) + 5) -- over the heading's own click area
	local icon = b:CreateTexture(nil, "ARTWORK")
	icon:SetTexture(Kit.MEDIA .. "power")
	icon:SetSize(POWER_ICON, POWER_ICON)
	icon:SetPoint("CENTER")
	b.icon = icon -- for tests
	local hover = false
	local name = def.group or def.label
	b.Paint = function()
		local on = PowerOn(def)
		local c = on and C.text or C.dim
		icon:SetVertexColor(c[1], c[2], c[3], on and (hover and 1 or 0.9) or (hover and 0.75 or 0.5))
		b.on = on -- for tests
	end
	b:SetScript("OnEnter", function()
		hover = true
		b.Paint()
		GameTooltip:SetOwner(b, "ANCHOR_RIGHT")
		local why = Unavailable(def)
		if why then
			GameTooltip:AddLine(name)
			GameTooltip:AddLine(why, 1, 1, 1)
		else
			GameTooltip:AddLine((def.power.get() and Kit.L["%s is on"] or Kit.L["%s is off"]):format(name))
			GameTooltip:AddLine(def.power.get() and Kit.L["Click to turn it off."] or Kit.L["Click to turn it on."], 1, 1, 1)
		end
		GameTooltip:Show()
	end)
	b:SetScript("OnLeave", function()
		hover = false
		b.Paint()
		GameTooltip:Hide()
	end)
	b:SetScript("OnClick", function()
		if Unavailable(def) then
			return
		end
		def.power.set(not def.power.get())
		GameTooltip:Hide()
		self:Refresh()
	end)
	b.Paint()
	self.powerButtons[def] = b
	return b
end

-- The first page def under group def, or nil.
function Window:FirstOf(group)
	local inside = false
	for _, d in ipairs(self.defs) do
		if d.group then
			inside = d == group
		elseif inside and d.key then
			return d
		end
	end
	return nil
end

-- The group whose pages the nav shows in a window that lists several addons: the open page's.
function Window:OpenGroup()
	local def = self.current and self:PageDef(self.current) or self:FirstPage()
	return def and self:GroupOf(def) or nil
end

-- True while the open page belongs to a guest addon (PackYerBags in BagsNasty's window).
function Window:InGuest()
	local def = self.folding and self.current and self:PageDef(self.current)
	return def and def.guest ~= nil or false
end

-- True for a page that is not part of the guest addon whose page is open: the nav shows it stepped back,
-- so that it is plain which addon's pages you are in.
function Window:Outside(def)
	return self:InGuest() and self:GroupOf(def) ~= self:OpenGroup()
end

-- A group heading as a menu item of its own (a window that lists several addons): the addon's
-- icon, its name, and a click that opens its first page. Returns { button, icon, inset }.
function Window:HeadButton(nav, def)
	local b = CreateFrame("Button", nil, nav)
	b:SetHeight(30)
	local hover = Fade(b, { 1, 1, 1, 0.06 })
	hover:SetPoint("TOPLEFT")
	hover:SetPoint("BOTTOMLEFT")
	hover:Hide()
	local function Fit()
		hover:SetWidth(WidthOf(b, NAV_W - 1) * 2 / 3)
	end
	Fit()
	b:SetScript("OnSizeChanged", Fit)
	local head = { button = b, inset = 18 }
	local texture = Kit.MenuIcon(def.group)
	if texture then
		local icon = b:CreateTexture(nil, "ARTWORK")
		icon:SetTexture(texture)
		icon:SetSize(HEAD_ICON, HEAD_ICON)
		icon:SetPoint("LEFT", ICON_INSET - 25, 0)
		head.icon = icon
		head.inset = ICON_INSET
	end
	b:SetScript("OnEnter", function()
		hover:Show()
	end)
	b:SetScript("OnLeave", function()
		hover:Hide()
	end)
	b:SetScript("OnClick", function()
		local first = self:FirstOf(def)
		if first and self:OpenGroup() ~= def then
			Sound("tab")
			self:Select(first.key)
		end
	end)
	return head
end

-- In a window that lists several addons: the open addon's heading in gold, the others plain,
-- and an addon that is switched off with a dim icon.
function Window:PaintHeads()
	if not self.folding then
		return
	end
	local C = theme
	local open = self:OpenGroup()
	local guest = self:InGuest()
	for _, it in ipairs(self.navItems or {}) do
		if it.head then
			local c = it.group == open and C.gold or C.text
			it.heading:SetTextColor(c[1], c[2], c[3])
			local on = not it.group.power or PowerOn(it.group)
			-- With a guest addon's page open, its heading leads and the other addons' step back.
			local away = guest and it.group ~= open
			it.heading:SetAlpha(away and AWAY_ALPHA or on and 1 or 0.45)
			if it.head.icon then
				it.head.icon:SetAlpha(away and AWAY_ICON or on and (it.group == open and guest and 1 or ICON_ALPHA) or 0.3)
				it.head.icon:SetDesaturated(away or not on)
			end
		end
	end
end

-- The left nav, under the logo: the search box, then a group label over each group's pages
-- (scrolled with the wheel when the list is taller than the window), then the foot.
function Window:CreateNav()
	local C = theme
	local nav = CreateFrame("Frame", nil, self.frame)
	local rim = 0 -- what the scrolling list leaves free at the nav's edges
	if Forever() then
		nav:SetPoint("TOPLEFT", SIDE_X, -(BAR_H + 6))
		nav:SetPoint("BOTTOMLEFT", SIDE_X, 6)
		nav:SetWidth(SIDE_W)
		Grain(Backdrop(nav, BOX, C.panel, C.border), C.panel, 3)
		rim = 2
	else
		nav:SetPoint("TOPLEFT", 0, -self.headerH)
		nav:SetPoint("BOTTOMLEFT")
		nav:SetWidth(NAV_W)
		Tex(nav, { 0, 0, 0, 0.25 }):SetAllPoints() -- no edge line, for a smooth join
	end
	local top = self.noSearch and 0 or self:CreateSearch(nav)
	local foot = self:CreateNavFoot(nav)
	local scroll = CreateFrame("ScrollFrame", nil, nav)
	scroll:SetPoint("TOPLEFT", rim, -math.max(rim, top))
	scroll:SetPoint("BOTTOMRIGHT", -rim, math.max(rim, foot))
	local content = CreateFrame("Frame", nil, scroll)
	content:SetSize(Forever() and SIDE_W - 2 * rim or NAV_W, 10)
	scroll:SetScrollChild(content)
	scroll:EnableMouseWheel(true)
	-- A small arrow at the bottom while the list goes on below.
	local more = CreateFrame("Frame", nil, nav)
	more:SetPoint("BOTTOMLEFT", 2 * rim, math.max(2 * rim, foot))
	more:SetPoint("BOTTOMRIGHT", -2 * rim, math.max(2 * rim, foot))
	more:SetHeight(14)
	more:SetFrameLevel((scroll:GetFrameLevel() or 1) + 10)
	Tex(more, { 0, 0, 0, 0.55 }):SetAllPoints()
	local arrow = more:CreateTexture(nil, "ARTWORK")
	arrow:SetTexture(Kit.MEDIA .. "chevron")
	arrow:SetSize(12, 12)
	arrow:SetPoint("CENTER")
	arrow:SetVertexColor(C.dim[1], C.dim[2], C.dim[3])
	more:Hide()
	self.PaintNavMore = function()
		more:SetShown(MostScroll(scroll, content) - Num(scroll:GetVerticalScroll(), 0) > 1)
	end
	scroll:SetScript("OnMouseWheel", function(f, delta)
		WheelScroll(f, content, delta)
		self.PaintNavMore()
	end)
	scroll:SetScript("OnSizeChanged", function()
		self.PaintNavMore()
	end)
	self.navScroll, self.navContent = scroll, content
	self.navItems, self.outline = {}, {}
	for _, def in ipairs(self.defs) do
		if def.group then
			-- In a window that lists several addons the heading is a button of its own.
			local head = self.folding and self:HeadButton(content, def) or nil
			local fs = Text(head and head.button or content, F.heading, C.gold)
			fs:SetText(def.group)
			if head then
				fs:SetPoint("LEFT", head.inset, 0)
			end
			local power = def.power and self:PowerButton(content, def) or nil
			if power then
				power.heading = fs
			end
			self.navItems[#self.navItems + 1] = { group = def, heading = fs, power = power, head = head }
		else
			local button = self:NavButton(content, def)
			local power = def.power and self:PowerButton(content, def) or nil
			if power then
				power.heading = false -- the nav button paints its own name
			end
			self.navItems[#self.navItems + 1] = { def = def, button = button, power = power }
		end
	end
	self:LayoutNav()
end

-- True when the nav lists page's sections: only in a window that asks for it (opts.sectionList), for a
-- page that has several and is long enough to scroll. By default the nav lists pages only: the sections
-- of the open page are already in front of the player. The same goes for a page that is its own heading:
-- without opts.sectionList it has no fold arrow and lists nothing under it.
function Window:HasOutline(page)
	return self.sectionList == true and #page.sections >= 2 and MostScroll(page.scroll, page.content) > 0
end

-- The sections the nav lists under page: the ones that show, without a first one that only says the
-- page's own name again (the same words twice in a row).
local function ListedSections(page)
	local list = ShownSections(page)
	if list[1] and list[1].label == page.def.label then
		table.remove(list, 1)
	end
	return list
end

-- Entry i of the section list under the open page, made the first time it is needed:
-- { button, label, tick, section }.
function Window:OutlineEntry(i)
	local C = theme
	local e = self.outline[i]
	if e then
		return e
	end
	local b = CreateFrame("Button", nil, self.navContent)
	b:SetHeight(OUTLINE_H)
	local tick = Tex(b, C.gold, "ARTWORK")
	tick:SetSize(2, 10)
	local label = Text(b, F.note + 1, C.dim)
	label:SetWordWrap(false)
	e = { button = b, label = label, tick = tick, active = false }
	-- Dim, brighter under the mouse, bright with a gold tick for the section in view.
	e.Paint = function(hot)
		local c = (e.active or hot) and C.text or C.dim
		label:SetTextColor(c[1], c[2], c[3], e.active and 1 or (hot and 0.95 or 0.8))
		tick:SetShown(e.active)
	end
	b:SetScript("OnEnter", function()
		e.Paint(true)
	end)
	b:SetScript("OnLeave", function()
		e.Paint(false)
	end)
	b:SetScript("OnClick", function()
		local page = e.page
		if not (page and e.section) then
			return
		end
		if self.current ~= page.def.key or self.searching then
			self:Select(page.def.key)
		end
		page:ScrollTo(e.section.item.y)
	end)
	self.outline[i] = e
	return e
end

-- Places the nav top to bottom: headings, page buttons and, under the open page, its sections.
function Window:LayoutNav()
	if not self.navItems then
		return
	end
	local page = not self.searching and self.current and self.pages[self.current] or nil
	-- A window that lists several addons: the host's pages, and the open guest's under its heading.
	local openGroup = self.folding and self:OpenGroup() or nil
	local y, used, group = 4, 0, nil
	-- The window's first heading is the addon you are in: with a power button
	-- it goes under everything else, name beside the button; without one it is not shown at all.
	-- In a window that lists several addons the host's pages always show, and each guest's
	-- heading follows below them, with its pages under it while it is the open one. Later
	-- headings of a one-addon window are labels over their pages.
	local foot, first, host = nil, true, nil
	for _, it in ipairs(self.navItems) do
		if it.group and first then
			group, first, host = it.group, false, it.group
			if it.power then
				foot = it
			else
				(it.head and it.head.button or it.heading):Hide()
			end
		elseif it.group then
			group = it.group
			y = y + (self.folding and 6 or 0)
			if it.head then
				it.head.button:ClearAllPoints()
				it.head.button:SetPoint("TOPLEFT", 0, -(y + 1))
				it.head.button:SetPoint("TOPRIGHT", -1, -(y + 1))
			else
				it.heading:ClearAllPoints()
				it.heading:SetPoint("TOPLEFT", 18, -(y + 12))
			end
			if it.power then
				it.power:ClearAllPoints()
				it.power:SetPoint("TOPRIGHT", -7, -(y + 3))
			end
			y = y + 32
		elseif self.folding and group ~= openGroup and group ~= host then
			it.button:Hide()
		else
			local headed = Headed(it.def)
			if headed and y > 4 then
				y = y + 6 -- a page that is its own heading gets a little room above, like a heading
			end
			it.button:Show()
			it.button:ClearAllPoints()
			it.button:SetPoint("TOPLEFT", 0, -y)
			it.button:SetPoint("TOPRIGHT", -1, -y)
			if it.power then
				it.power:ClearAllPoints()
				it.power:SetPoint("TOPRIGHT", -7, -y)
			end
			y = y + 31
			-- Under a heading page that is unfolded: its sections, built if need be. Under any
			-- other page: the open page's sections, when it is long enough to scroll.
			local listed
			if headed then
				-- Not while the window is still being made: a page built before the body exists
				-- would have no parent and never show. The first Select lists them.
				local ready = self.sectionList and rawget(self.frame, "body") ~= nil
				listed = ready and not self.searching and not self:Folded(it.def) and self:Built(it.def) or nil
				if listed and #listed.sections == 0 then
					listed = nil
				end
			elseif page and page.def == it.def and self:HasOutline(page) then
				listed = page
			end
			if listed then
				for _, section in ipairs(ListedSections(listed)) do
					used = used + 1
					local e = self:OutlineEntry(used)
					e.page = listed
					e.section = section
					e.label:SetText(section.label)
					local inset = self:NavInset()
					e.tick:SetPoint("LEFT", inset + 2, 0)
					e.label:SetPoint("LEFT", inset + 12, 0)
					e.label:SetPoint("RIGHT", -8, 0)
					e.button:ClearAllPoints()
					e.button:SetPoint("TOPLEFT", 0, -y)
					e.button:SetPoint("TOPRIGHT", -1, -y)
					e.button:Show()
					y = y + OUTLINE_H
				end
				y = y + 6
			end
		end
	end
	if foot then
		local it = foot
		y = y + 6
		if it.head then
			it.head.button:ClearAllPoints()
			it.head.button:SetPoint("TOPLEFT", 0, -(y + 1))
			it.head.button:SetPoint("TOPRIGHT", -1, -(y + 1))
		else
			it.heading:ClearAllPoints()
			it.heading:SetPoint("TOPLEFT", 18, -(y + 12))
		end
		it.power:ClearAllPoints()
		it.power:SetPoint("TOPRIGHT", -7, -(y + 3))
		y = y + 32
	end
	for i = used + 1, #self.outline do
		self.outline[i].button:Hide()
		self.outline[i].section = nil
		self.outline[i].page = nil
	end
	self.outlineUsed = used
	self.navContent:SetHeight(y + 8)
	WheelScroll(self.navScroll, self.navContent, 0) -- pulls the nav back when it got shorter
	self.PaintNavMore()
	self:PaintOutline()
end

-- Marks the section in view in the nav's section list.
function Window:PaintOutline()
	local used = self.outlineUsed or 0
	local page = self.current and self.pages[self.current]
	if used == 0 or not page then
		return
	end
	local at, most = Num(page.scroll:GetVerticalScroll(), 0), MostScroll(page.scroll, page.content)
	-- Only the open page's entries can be the one in view.
	local active, last
	for i = 1, used do
		local e = self.outline[i]
		if e.page == page and e.section then
			active = active or i
			last = i
			if Num(e.section.item.y, 0) <= at + 24 then
				active = i
			end
		end
	end
	if last and most > 0 and at >= most - 1 then
		active = last -- at the bottom, the last section may never reach the top
	end
	for i = 1, used do
		local e = self.outline[i]
		e.active = i == active
		e.Paint(false)
	end
end

-- ----------------------------------------------------------------- search

-- The search box over the nav. Returns the height it takes.
function Window:CreateSearch(nav)
	local C = theme
	local box = CreateFrame("EditBox", nil, nav)
	box:SetPoint("TOPLEFT", 12, -10)
	box:SetPoint("TOPRIGHT", -12, -10)
	box:SetHeight(24)
	box:SetAutoFocus(false)
	box:SetFontObject("GameFontHighlightSmall")
	box:SetTextInsets(26, 24, 0, 0)
	box:SetMaxLetters(40)
	local rest = { C.border[1], C.border[2], C.border[3], 0.55 } -- a quiet edge until the box has the keyboard
	local paint = Well(box, C, rest)
	local glass = box:CreateTexture(nil, "OVERLAY")
	glass:SetTexture("Interface\\Common\\UI-Searchbox-Icon")
	glass:SetSize(14, 14)
	glass:SetPoint("LEFT", 7, -2)
	glass:SetVertexColor(C.dim[1], C.dim[2], C.dim[3])
	local hint = Text(box, F.label - 1, C.dim)
	hint:SetPoint("LEFT", 26, 0)
	hint:SetText(Kit.L["Search"])
	local clear = CreateFrame("Button", nil, box)
	clear:SetSize(20, 20)
	clear:SetPoint("RIGHT", -2, 0)
	local x = clear:CreateTexture(nil, "ARTWORK")
	x:SetTexture(Kit.MEDIA .. "close")
	x:SetSize(10, 10)
	x:SetPoint("CENTER")
	x:SetVertexColor(C.dim[1], C.dim[2], C.dim[3], 0.7)
	clear:Hide()
	local quiet = false -- true while the box is emptied from code
	-- Empties the box without starting a search.
	local function Empty()
		quiet = true
		if (box:GetText() or "") ~= "" then
			box:SetText("")
		end
		quiet = false
		hint:Show()
		clear:Hide()
	end
	box:SetScript("OnTextChanged", function(f, typed)
		local text = f:GetText() or ""
		hint:SetShown(text == "")
		clear:SetShown(text ~= "")
		-- Only what the player typed searches, never text set from code.
		if not quiet and typed ~= false then
			self:Search(text)
		end
	end)
	box:SetScript("OnEscapePressed", function(f)
		self:EndSearch()
		f:ClearFocus()
	end)
	box:SetScript("OnEnterPressed", function(f)
		local first = self.hits and self.hits[1]
		f:ClearFocus()
		if self.searching and first then
			self:Jump(first.key, first.item)
		end
	end)
	box:SetScript("OnEditFocusGained", function()
		paint(C.gold)
	end)
	box:SetScript("OnEditFocusLost", function()
		paint(rest)
	end)
	clear:SetScript("OnClick", function()
		self:EndSearch()
		box:ClearFocus()
	end)
	self.searchBox, self.EmptySearch = box, Empty
	return SEARCH_H
end

-- The words of a search, lower case. Nothing for a single letter.
local function Words(text)
	local words, letters = {}, 0
	for word in Plain(text):gmatch("%S+") do
		words[#words + 1] = word
		letters = letters + #word
	end
	return letters >= 2 and words or {}
end

-- True when every word is somewhere in hay.
local function Matches(hay, words)
	for _, word in ipairs(words) do
		if not hay:find(word, 1, true) then
			return false
		end
	end
	return true
end

-- label with the first search word in gold, when the label is plain text.
local function Marked(label, words, gold)
	if label:find("|", 1, true) then
		return label
	end
	local from, to = label:lower():find(words[1], 1, true)
	if not from then
		return label
	end
	return ("%s|cff%02x%02x%02x%s|r%s"):format(label:sub(1, from - 1), gold[1] * 255, gold[2] * 255, gold[3] * 255,
		label:sub(from, to), label:sub(to + 1))
end

-- Everything on every page that matches text: { { key, def, label, note, section, item } },
-- in page order. A page whose own name matches comes first, with no item.
function Window:Find(text)
	local words = Words(text)
	local hits = {}
	if #words == 0 then
		return hits, words
	end
	for _, def in ipairs(self.defs) do
		if def.key and #hits < MAX_HITS then
			local page = self:Built(def)
			if Matches(Plain(def.label), words) then
				hits[#hits + 1] = { key = def.key, def = def, label = def.label, note = def.subtitle }
			end
			for _, e in ipairs(page.index) do
				e.hay = e.hay or (Plain(e.label) .. " " .. Plain(e.note) .. " " .. Plain(e.section))
				if #hits < MAX_HITS and Matches(e.hay, words) then
					hits[#hits + 1] = { key = def.key, def = def, label = e.label, note = e.note,
						section = e.section ~= e.label and e.section or nil, item = e.item }
				end
			end
		end
	end
	return hits, words
end

-- The results list, in place of the page, made the first time it is needed.
function Window:ResultsView()
	local C = theme
	if self.results then
		return self.results
	end
	local scroll = CreateFrame("ScrollFrame", nil, self.frame.body)
	local side, top, bottom = PageInsets()
	scroll:SetPoint("TOPLEFT", side, -top)
	scroll:SetPoint("BOTTOMRIGHT", -side, bottom)
	local content = CreateFrame("Frame", nil, scroll)
	content:SetSize(W - NAV_W - 2 * PAD, 10)
	scroll:SetScrollChild(content)
	scroll:SetScript("OnSizeChanged", function(_, width)
		if width and width > 0 then
			content:SetWidth(width)
		end
	end)
	scroll:EnableMouseWheel(true)
	scroll:SetScript("OnMouseWheel", function(f, delta)
		WheelScroll(f, content, delta)
	end)
	local none = Text(content, F.label, C.dim)
	none:SetPoint("TOPLEFT", 10, -10)
	none:SetPoint("TOPRIGHT", -10, -10)
	none:SetWordWrap(true)
	scroll:Hide()
	self.results = { scroll = scroll, content = content, none = none, rows = {}, heads = {} }
	return self.results
end

-- Result row i: a button with the setting's name, its note under it and its section on the right.
function Window:ResultRow(i)
	local C = theme
	local view = self:ResultsView()
	local row = view.rows[i]
	if row then
		return row
	end
	local b = CreateFrame("Button", nil, view.content)
	b:SetHeight(36)
	local hover = Tex(b, C.row)
	hover:SetAllPoints()
	hover:Hide()
	-- The section's name sits in the right 130 pixels; the texts stop before it.
	local where = Text(b, F.note, C.dim)
	where:SetPoint("RIGHT", -10, 0)
	where:SetWidth(120)
	where:SetJustifyH("RIGHT")
	where:SetWordWrap(false)
	local label = Text(b, F.label, C.text)
	label:SetPoint("TOPLEFT", 10, -5)
	label:SetPoint("TOPRIGHT", -140, -5)
	label:SetWordWrap(false)
	local note = Text(b, F.note, C.dim)
	note:SetPoint("TOPLEFT", label, "BOTTOMLEFT", 0, -2)
	note:SetPoint("TOPRIGHT", label, "BOTTOMRIGHT", 0, -2)
	note:SetWordWrap(false)
	row = { button = b, label = label, note = note, where = where }
	b:SetScript("OnEnter", function()
		hover:Show()
	end)
	b:SetScript("OnLeave", function()
		hover:Hide()
	end)
	b:SetScript("OnClick", function()
		if row.hit then
			self:Jump(row.hit.key, row.hit.item)
		end
	end)
	view.rows[i] = row
	return row
end

-- Page heading i of the results: small gold capitals over a thin line, like a section.
function Window:ResultHead(i)
	local C = theme
	local view = self:ResultsView()
	local head = view.heads[i]
	if not head then
		local fs = Text(view.content, F.section, C.gold)
		local line = Tex(view.content, C.line, "ARTWORK")
		line:SetHeight(1)
		head = { fs = fs, line = line }
		view.heads[i] = head
	end
	return head
end

-- Shows what matches text in place of the page. Fewer than two letters ends the search.
function Window:Search(text)
	if not self.frame then
		return
	end
	local hits, words = self:Find(text)
	if #words == 0 then
		self:EndSearch(false, true) -- too short to search: the page comes back, the letter stays
		return
	end
	local view = self:ResultsView()
	if not self.searching then
		self.searching = true
		self:PaintReset(true)
		FadeIn(view.scroll, 0.15, 0.25)
		local old = self.current and self.pages[self.current]
		if old then
			old.scroll:Hide()
			if old.def.hidden then
				old.def.hidden(old)
			end
		end
		for _, b in pairs(self.navButtons) do
			b.SetSelected(false)
		end
		self:LayoutNav()
	end
	self.hits = hits
	local C = theme
	local y, heads, last = 0, 0, nil
	for i, hit in ipairs(hits) do
		if hit.def ~= last then
			last = hit.def
			heads = heads + 1
			local head = self:ResultHead(heads)
			local top = heads == 1 and 0 or 14
			local group = self:GroupOf(hit.def)
			head.fs:SetText(((group and group.group .. "  \194\183  " or "") .. Plain(hit.def.label)):upper())
			head.fs:ClearAllPoints()
			head.fs:SetPoint("TOPLEFT", 4, -(y + top))
			head.line:ClearAllPoints()
			head.line:SetPoint("TOPLEFT", 0, -(y + top + 16))
			head.line:SetPoint("TOPRIGHT", 0, -(y + top + 16))
			head.fs:Show()
			head.line:Show()
			y = y + top + 22
		end
		local row = self:ResultRow(i)
		row.hit = hit
		row.label:SetText(Marked(hit.label, words, C.gold))
		row.note:SetText(hit.note or "")
		row.where:SetText(hit.section or "")
		row.button:ClearAllPoints()
		row.button:SetPoint("TOPLEFT", 0, -y)
		row.button:SetPoint("TOPRIGHT", 0, -y)
		row.button:Show()
		y = y + 38
	end
	for i = #hits + 1, #view.rows do
		view.rows[i].button:Hide()
		view.rows[i].hit = nil
	end
	for i = heads + 1, #view.heads do
		view.heads[i].fs:Hide()
		view.heads[i].line:Hide()
	end
	local shown = (text or ""):gsub("^%s+", ""):gsub("%s+$", "")
	view.none:SetText(Kit.L["Nothing found for \"%s\". Try another word."]:format(Kit.EscapeText(shown)))
	view.none:SetShown(#hits == 0)
	view.content:SetHeight(y + 12)
	view.scroll:SetVerticalScroll(0)
	view.scroll:Show()
	self.frame.title:SetText(Kit.L["Search"])
	self.frame.subtitle:SetText(#hits == 0 and "" or (#hits == 1 and Kit.L["1 setting found. Click it to go there."]
		or Kit.L["%d settings found. Click one to go there."]:format(#hits)))
	self.FitHead()
end

-- Leaves the search: empties the box (not with keepText) and brings the page back (not with
-- stay, for a caller that shows a page itself).
function Window:EndSearch(stay, keepText)
	if self.EmptySearch and not keepText then
		self.EmptySearch()
		self.searchBox:ClearFocus()
	end
	if not self.searching then
		return
	end
	self.searching = false
	self.hits = nil
	if self.results then
		self.results.scroll:Hide()
	end
	if not stay then
		self:Select(self.current)
	end
end

-- Opens page key and, with item, scrolls to it and flashes it (a search result was clicked).
function Window:Jump(key, item)
	self:Select(key)
	local page = self.pages[self.current]
	if not (page and item) then
		return
	end
	local function Go()
		page:ScrollTo(Num(item.y, 0) - 36) -- a little above, so its heading shows too
	end
	Go()
	-- The page lays out once more on the next frame; go again after it.
	C_Timer.After(0, function()
		if self.current == page.def.key and not self.searching and page.scroll:IsVisible() then
			Go()
		end
	end)
	if item.flash then
		item.flash()
	end
end

-- ----------------------------------------------------------------- the family

-- Names an addon's settings window, so the other addons' kit windows can offer it:
-- { key = "MyAddon", title = "MyAddon", icon = texture, open = fn(), window = fn() -> window }.
-- badge (optional): the letters shown on its button; by default the capitals of key ("MA").
-- window (optional) returns the Kit.NewSettings window, so it can open where the last one was.
function Kit.RegisterSuite(entry)
	Kit.suite = Kit.suite or {}
	if type(entry) ~= "table" or type(entry.key) ~= "string" or type(entry.open) ~= "function" then
		return
	end
	for i, e in ipairs(Kit.suite) do
		if e.key == entry.key then
			Kit.suite[i] = entry
			return
		end
	end
	Kit.suite[#Kit.suite + 1] = entry
end

-- The short name on an addon's switcher button: entry.badge, else the capitals of its key
-- (BagsNasty -> BN, PackYerBags -> PYB, FullSend -> FS), at most four letters; PermaPet -> PET.
-- Addons whose capitals would clash with another's: PermaPet would be PanicProtocol's PP.
-- PermanentPet is PermaPet's first name, for copies of that version still installed.
local SUITE_BADGES = { PermaPet = "PET", PermanentPet = "PET", Baleen = "BL" }
function Kit.SuiteBadge(entry)
	if type(entry.badge) == "string" and entry.badge ~= "" then
		return entry.badge
	end
	if SUITE_BADGES[entry.key] then
		return SUITE_BADGES[entry.key]
	end
	local caps = (entry.key or ""):gsub("[^A-Z]", "")
	if caps == "" then
		caps = (entry.key or "?"):sub(1, 2):upper()
	end
	return caps:sub(1, 4)
end

-- The family's icon for an addon key: its own painted art (media/badge_<initials>.tga, made from
-- art/<initials>.png by tools/make-icons.py), or nil when the kit has none. Addons use it for
-- their minimap button, and their TOC IconTexture points at the same file.
-- GS is FullSend's art under its first name, GetSent, for copies of that version still installed.
local BADGES = { BN = true, PYB = true, PP = true, TR = true, FS = true, GS = true, GF = true, PET = true, BL = true,
	MS = true, LS = true }
function Kit.BadgeIcon(key)
	local initials = Kit.SuiteBadge({ key = key })
	return BADGES[initials] and (Kit.MEDIA .. "badge_" .. initials) or nil
end

-- The same art without its black background (media/cut_<initials>.tga), for an addon listed in another
-- one's menu. An addon without a cut-out shows its icon as it is.
local CUTOUTS = { PYB = true, FS = true, LS = true }
function Kit.MenuIcon(key)
	local initials = Kit.SuiteBadge({ key = key })
	return CUTOUTS[initials] and (Kit.MEDIA .. "cut_" .. initials) or Kit.BadgeIcon(key)
end

-- The registered entry for an addon key, or nil.
function Kit.SuiteEntry(key)
	for _, e in ipairs(Kit.suite or {}) do
		if e.key == key then
			return e
		end
	end
	return nil
end

-- The name a guest's page goes by in its host's window ("MyAddon:pagekey"), so two addons may
-- both have a "help" page.
function Kit.GuestKey(key, page)
	return key .. ":" .. page
end

-- The pages an entry brings to its host's window, or nil.
local function GuestPages(entry)
	local pages = entry.pages
	if type(pages) == "function" then
		pages = pages()
	end
	return type(pages) == "table" and #pages > 0 and pages or nil
end

-- The host's settings window when addon key shows its pages there, else nil: its entry names a
-- host that is registered too, and that window has not been built without it.
function Kit.HostOf(key)
	local entry = Kit.SuiteEntry(key)
	local host = entry and type(entry.host) == "string" and entry.host ~= key and Kit.SuiteEntry(entry.host) or nil
	if not host or type(host.window) ~= "function" or not GuestPages(entry) then
		return nil
	end
	local window = host.window()
	if type(window) ~= "table" or getmetatable(window) ~= Window or window.suite ~= host.key then
		return nil
	end
	if window.frame and not (window.guests and window.guests[key]) then
		return nil -- built before this addon registered
	end
	return window
end

-- Opens addon key's page (or its first) in its host's window. False when it has no host: the
-- addon then opens its own window.
function Kit.OpenHosted(key, page)
	local window = Kit.HostOf(key)
	if not window then
		return false
	end
	if not window.frame then
		window:Create()
	end
	local def = page and window:PageDef(Kit.GuestKey(key, page)) or nil
	if not def then
		-- Its last page while it is the one showing, else its first.
		local current = window.current and window:PageDef(window.current)
		def = current and current.guest == key and current or window.guests[key]
	end
	window:Open(def and def.key or nil)
	return true
end

-- True while the host's window is open on one of addon key's pages.
function Kit.HostedShown(key)
	local window = Kit.HostOf(key)
	local def = window and window:IsShown() and window.current and window:PageDef(window.current) or nil
	return def ~= nil and def.guest == key
end

-- Opens addon key's pages in its host's window, or closes that window when they are showing.
-- False when it has no host.
function Kit.ToggleHosted(key)
	local window = Kit.HostOf(key)
	if not window then
		return false
	end
	if Kit.HostedShown(key) then
		window:Close()
	else
		Kit.OpenHosted(key)
	end
	return true
end

-- Before the nav is built: takes in the pages of every registered addon that names this window's
-- addon as its host. Each gets its own heading; page keys become "Addon:key", and a page without
-- a db of its own saves in the guest's. The window's own page list is left as the addon gave it.
function Window:AdoptGuests()
	self.guests = {}
	if not self.suite then
		return
	end
	local defs
	for _, e in ipairs(Kit.suite or {}) do
		local pages = e.host == self.suite and e.key ~= self.suite and GuestPages(e) or nil
		if pages then
			if not defs then
				defs = {}
				-- The window's own pages get a heading too, when the addon gave none.
				if self.defs[1] and not self.defs[1].group then
					defs[1] = { group = (Kit.SuiteEntry(self.suite) or {}).title or self.suite }
				end
				for _, d in ipairs(self.defs) do
					defs[#defs + 1] = d
				end
			end
			if not pages[1].group then
				defs[#defs + 1] = { group = e.title or e.key }
			end
			for _, d in ipairs(pages) do
				if d.group then
					defs[#defs + 1] = d
				elseif d.key then
					local copy = {}
					for k, v in pairs(d) do
						copy[k] = v
					end
					copy.key = Kit.GuestKey(e.key, d.key)
					copy.guest = e.key
					copy.db = d.db or e.db
					if type(d.aliases) == "table" then
						copy.aliases = {}
						for i, old in ipairs(d.aliases) do
							copy.aliases[i] = Kit.GuestKey(e.key, old)
						end
					end
					defs[#defs + 1] = copy
					self.guests[e.key] = self.guests[e.key] or copy -- its first page
				end
			end
		end
	end
	if defs then
		self.defs = defs
		self.folding = true
	end
end

-- Addons that get no icon at the foot of the other addons' menus yet
-- (PanicProtocol is not ready to be shown there). Take a name out to bring its icon back.
local NOT_YET = { PanicProtocol = true }

-- Closes this window and opens another addon's in the same spot.
function Window:SwitchTo(entry)
	local win = self.frame
	local left, top = win:GetLeft(), win:GetTop()
	self:Close()
	entry.open()
	local other = Kit.HostOf(entry.key) or (entry.window and entry.window())
	if type(other) == "table" and other.frame and other.frame:IsShown() and type(left) == "number"
		and type(top) == "number" then
		other.frame:ClearAllPoints()
		other.frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
		Kit.SavePoint(other.db(), other.frame, "settingsPoint")
	end
end

-- The other addons this window offers: every registered one but those whose pages it has already
-- and those that are kept out for now. With all = true this window's own addon is in the list too.
function Window:Family(all)
	local others = {}
	for _, e in ipairs(Kit.suite or {}) do
		-- Not itself, not an addon whose pages are in this window's menu already, and not one
		-- that is kept out of the other addons' menus for now (NOT_YET).
		if e.key == self.suite then
			others[#others + 1] = all and e or nil
		elseif not (self.guests and self.guests[e.key]) and not NOT_YET[e.key] then
			others[#others + 1] = e
		end
	end
	return others
end

-- The foot of the left column: the version on the left, the other registered addons' icons on
-- the right (in the WoW Forever look they are the tabs beside the window). Returns the height it
-- takes (0 with neither).
function Window:CreateNavFoot(nav)
	local C = theme
	local others = Forever() and {} or self:Family()
	if #others == 0 and not self.version then
		return 0
	end
	-- One line while the icons and the version fit side by side. With more addons the icons wrap
	-- into rows that fill the column, and the version gets its own line under them.
	local step = SUITE_SIZE + 4
	local room = NAV_W - 24 + 4 -- 12 px in from each side; the last icon needs no gap after it
	local perRow = math.max(1, math.floor(room / step))
	local oneLine = #others * step + (self.version and VERSION_ROOM or 0) <= room
	local rows = oneLine and 1 or math.ceil(#others / perRow)
	local height = FOOT_H
	if not oneLine then
		height = 8 + rows * step + (self.version and 18 or 4)
	end
	local foot = CreateFrame("Frame", nil, nav)
	foot:SetPoint("BOTTOMLEFT")
	foot:SetPoint("BOTTOMRIGHT")
	foot:SetHeight(height)
	local line = Tex(foot, C.line, "ARTWORK")
	line:SetHeight(1)
	line:SetPoint("TOPLEFT", 12, 0)
	line:SetPoint("TOPRIGHT", -12, 0)
	if self.version then
		local fs = Text(foot, F.note, C.dim)
		if oneLine then
			fs:SetPoint("LEFT", 18, 0)
			-- Stop short of the switcher buttons; a long test version is cut rather than overlapped.
			fs:SetPoint("RIGHT", -(12 + #others * step + 2), 0)
		else
			fs:SetPoint("BOTTOMLEFT", 18, 7)
			fs:SetPoint("BOTTOMRIGHT", -12, 7)
			fs:SetJustifyH("LEFT")
		end
		fs:SetWordWrap(false)
		fs:SetText(self.version)
		fs:SetAlpha(0.8)
	end
	if Forever() then
		return height -- CreateTabs makes the icons
	end
	self.suiteButtons = {} -- for tests
	for i, e in ipairs(others) do
		local b = CreateFrame("Button", nil, foot)
		b:SetSize(SUITE_SIZE, SUITE_SIZE)
		if oneLine then
			b:SetPoint("RIGHT", -(12 + (i - 1) * step), 0)
		else
			-- Rows from the top, filled right to left like the single line, so the icons keep
			-- their order and the column's right edge.
			local row, col = math.floor((i - 1) / perRow), (i - 1) % perRow
			b:SetPoint("TOPRIGHT", -(12 + col * step), -(8 + row * step))
		end
		-- The addon's painted icon (the same one its minimap button wears). An addon the kit has
		-- no icon for gets its initials in gold on a plain dark tile.
		local icon = b:CreateTexture(nil, "ARTWORK")
		icon:SetAllPoints()
		local texture = Kit.BadgeIcon(e.key)
		if texture then
			icon:SetTexture(texture)
		else
			icon:SetColorTexture(C.box[1], C.box[2], C.box[3], 1)
			local fs = b:CreateFontString(nil, "OVERLAY")
			fs:SetFont(_G.STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", 10, "OUTLINE")
			fs:SetPoint("CENTER", 1, 0)
			fs:SetTextColor(C.gold[1], C.gold[2], C.gold[3])
			fs:SetText(Kit.SuiteBadge(e))
			Outline(b, C.border)
		end
		icon:SetVertexColor(REST, REST, REST)
		b:SetScript("OnEnter", function()
			icon:SetVertexColor(1, 1, 1)
			GameTooltip:SetOwner(b, "ANCHOR_RIGHT")
			GameTooltip:AddLine(e.title or e.key)
			GameTooltip:AddLine(Kit.L["Click to open its settings."], 1, 1, 1)
			GameTooltip:Show()
		end)
		b:SetScript("OnLeave", function()
			icon:SetVertexColor(REST, REST, REST)
			GameTooltip:Hide()
		end)
		b:SetScript("OnClick", function()
			GameTooltip:Hide()
			self:SwitchTo(e)
		end)
		self.suiteButtons[i] = b
	end
	return height
end

-- One icon tab on the window's right outside edge, with the game's own side tab art: entry's
-- painted icon, lit up while it is this window's addon (here). size is its height.
function Window:SideTab(entry, size, here)
	local C = theme
	local b = CreateFrame("Button", nil, self.frame)
	b:SetSize(size, size)
	local icon = b:CreateTexture(nil, "ARTWORK")
	icon:SetTexture(Kit.BadgeIcon(entry.key) or entry.icon)
	local back = b:CreateTexture(nil, "BACKGROUND")
	local lit
	if Atlas(back, "common-sidetab") then
		-- The atlas pieces share one middle, as in the game's tab. They keep their proportions.
		local art = _G.C_Texture.GetAtlasInfo("common-sidetab")
		local tall = Num(art.height, 60)
		local scale = size / math.max(1, tall - 5) -- the art has 5 empty pixels under it
		-- Sizes one piece from its own atlas and puts it in the middle.
		local function Fit(t, name)
			local info = _G.C_Texture.GetAtlasInfo(name)
			t:SetSize(Num(info and info.width, tall) * scale, Num(info and info.height, tall) * scale)
			t:SetPoint("CENTER")
		end
		b:SetWidth(Num(art.width, tall) * scale)
		Fit(back, "common-sidetab")
		icon:SetSize(size * 0.86, size * 0.86)
		icon:SetPoint("CENTER", -4 * scale, 0)
		local mask = b.CreateMaskTexture and b:CreateMaskTexture()
		if mask and _G.C_Texture.GetAtlasInfo("common-sidetab-mask") then
			mask:SetAtlas("common-sidetab-mask")
			Fit(mask, "common-sidetab-mask")
			icon:AddMaskTexture(mask)
		end
		lit = b:CreateTexture(nil, "OVERLAY")
		if Atlas(lit, "common-sidetab-selected") then
			Fit(lit, "common-sidetab-selected")
		end
		-- The same art once more as light: the selected tab glows, like the profession book's.
		if here then
			local shine = b:CreateTexture(nil, "OVERLAY", nil, 1)
			if Atlas(shine, "common-sidetab-selected") then
				Fit(shine, "common-sidetab-selected")
				shine:SetBlendMode("ADD")
			end
		end
		local glow = b:CreateTexture(nil, "HIGHLIGHT")
		if Atlas(glow, "common-sidetab-hover") then
			Fit(glow, "common-sidetab-hover")
		end
	else
		-- No such art in this client: a plain box with the thin rounded edge.
		back:Hide()
		Backdrop(b, BOX, C.box, here and C.gold or C.border)
		icon:SetPoint("TOPLEFT", 3, -3)
		icon:SetPoint("BOTTOMRIGHT", -3, 3)
	end
	if lit then
		lit:SetShown(here)
	end
	b:SetScript("OnEnter", function()
		GameTooltip:SetOwner(b, "ANCHOR_RIGHT")
		GameTooltip:AddLine(entry.title or entry.key)
		if not here then
			GameTooltip:AddLine(Kit.L["Click to open its settings."], 1, 1, 1)
		end
		GameTooltip:Show()
	end)
	b:SetScript("OnLeave", function()
		GameTooltip:Hide()
	end)
	b:SetScript("OnClick", function()
		GameTooltip:Hide()
		if not here then
			Sound("tab")
			self:SwitchTo(entry)
		end
	end)
	return b
end

-- The family as icon tabs down the window's right outside edge (WoW Forever look), in the same
-- order in every window. None when there is no other addon. The window's clamp grows by them, so
-- they stay on the screen too.
function Window:CreateTabs()
	local win = self.frame
	local family = self:Family(true)
	local wide = 0
	self.suiteButtons, self.suiteHere = {}, nil -- for tests
	if #family > 1 then
		-- They all fit beside the smallest window.
		local step = math.min(TAB_SIZE + 4, (MIN_H - TAB_TOP - 8) / #family)
		for i, e in ipairs(family) do
			local here = e.key == self.suite
			local b = self:SideTab(e, step - 4, here)
			b:SetPoint("TOPLEFT", win, "TOPRIGHT", METAL_OUT - 4, -(TAB_TOP + (i - 1) * step))
			if here then
				self.suiteHere = b
			else
				self.suiteButtons[#self.suiteButtons + 1] = b
			end
			wide = math.max(wide, WidthOf(b, TAB_SIZE))
		end
	end
	-- left, right, top, bottom: the metal frame all around, the tabs on the right.
	win:SetClampRectInsets(-METAL_OUT, METAL_OUT + wide, METAL_OUT, -METAL_OUT)
end

-- "Menu look" in the footer, left of the button `before`: on every page, so nobody has to go looking
-- for the choice. A click changes to the other look at once. Returns the button.
function Window:CreateLookButton(footer, before)
	local L = Kit.L
	local b = TextLink(footer, L["Menu look"], function()
		GameTooltip:Hide()
		PickLook((Kit.lookPick or Kit.Look()) == "forever" and "night" or "forever")
	end)
	local bar = Bar(footer)
	bar:SetPoint("RIGHT", before, "LEFT", -6, 0)
	b:SetPoint("RIGHT", bar, "LEFT", -6, 0)
	b:HookScript("OnEnter", function()
		GameTooltip:SetOwner(b, "ANCHOR_TOP")
		GameTooltip:AddLine(Kit.Look() == "forever" and L["Night violet"] or "WoW Forever")
		GameTooltip:AddLine(L["Changes the menus of all these addons at once."], 1, 1, 1, true)
		GameTooltip:Show()
	end)
	b:HookScript("OnLeave", function()
		GameTooltip:Hide()
	end)
	self.lookButton = b
	return b
end

-- The footer: the window's own buttons, then Close on the right.
function Window:CreateFooter()
	local win = self.frame
	local footer = CreateFrame("Frame", nil, win)
	Kit.footers[footer] = true
	footer:SetPoint("BOTTOMLEFT", Forever() and BODY_X or NAV_W, 0)
	footer:SetPoint("BOTTOMRIGHT")
	footer:SetHeight(Forever() and FOOTER_H - 8 or FOOTER_H)
	-- Quiet words, "Test | Close", with no line over them (the family's footer style).
	local last = TextLink(footer, Kit.L["Close"], function()
		win:Hide()
	end)
	last:SetPoint("RIGHT", Forever() and -24 or -PAD, 0) -- clear of the grip
	win.footerButtons = {}
	for i = #(self.footer or {}), 1, -1 do
		local d = self.footer[i]
		local b = TextLink(footer, d[1], d[3])
		local bar = Bar(footer)
		bar:SetPoint("RIGHT", last, "LEFT", -6, 0)
		b:SetPoint("RIGHT", bar, "LEFT", -6, 0)
		win.footerButtons[i] = b
		last = b
	end
	if self.lookPage ~= false then
		last = self:CreateLookButton(footer, last)
	end
	self:CreateReset(footer, last)
	return footer
end

-- ------------------------------------------------------------ reset page
--
-- "Reset page" in the footer puts the settings shown on the open page back to their defaults.
-- It needs no list of keys: every saved value that differs from its default is tried in turn,
-- and it stays reset only when a control on this page then shows something else. Whatever the
-- page does not show (lists, saved spots, other pages) is left alone. The same button then
-- reads "Undo" until the page or the window goes away.

-- A deep copy of a saved value.
local function Copy(value)
	if type(value) ~= "table" then
		return value
	end
	local out = {}
	for k, v in pairs(value) do
		out[k] = Copy(v)
	end
	return out
end

-- True when two saved values are the same, tables compared by content.
local function Same(a, b)
	if type(a) ~= "table" or type(b) ~= "table" then
		return a == b
	end
	for k, v in pairs(a) do
		if not Same(v, b[k]) then
			return false
		end
	end
	for k in pairs(b) do
		if a[k] == nil then
			return false
		end
	end
	return true
end

-- Collects into out every saved value in db that differs from defaults: { t = table, k = key,
-- d = default }. Tables of named settings are walked; lists and empty tables count as one value.
local function Differing(defaults, db, out, depth)
	for k, d in pairs(defaults) do
		local v = db[k]
		if type(d) == "table" and next(d) ~= nil and d[1] == nil and depth < 4 then
			if type(v) == "table" then
				Differing(d, v, out, depth + 1)
			else
				out[#out + 1] = { t = db, k = k, d = d }
			end
		elseif not Same(v, d) then
			out[#out + 1] = { t = db, k = k, d = d }
		end
	end
end

-- The saved table "Reset page" works on and its defaults, or nil when the page cannot be
-- reset. A page def's reset = { db = fn, defaults = table } names both; reset = false turns it
-- off. Otherwise a page with its own db needs its own defaults (the window's are for the
-- window's db and would not fit), and any other page uses the window's.
function Page:ResetScope()
	local def, window = self.def, self.window
	local db, defaults
	if def.reset == false then
		return nil
	elseif type(def.reset) == "table" and def.reset[1] then
		local first = self:ResetScopes()[1]
		if first then
			return first.db, first.defaults
		end
		return nil
	elseif type(def.reset) == "table" then
		db, defaults = def.reset.db, def.reset.defaults
	elseif def.db then
		db, defaults = def.db, def.defaults
	else
		db, defaults = window.db, def.defaults or window.defaults
	end
	if type(defaults) == "function" then
		defaults = defaults()
	end
	if type(db) == "function" then
		db = db()
	end
	if type(db) ~= "table" or type(defaults) ~= "table" then
		return nil
	end
	return db, defaults
end

-- Every saved table "Reset page" works on: { { db = table, defaults = table } }. A page def's
-- reset may list several ({ { db = fn, defaults = table }, ... }); else it is ResetScope's one.
function Page:ResetScopes()
	local list = {}
	local reset = self.def.reset
	if type(reset) == "table" and reset[1] then
		for _, r in ipairs(reset) do
			local db, defaults = r.db, r.defaults
			if type(db) == "function" then
				db = db()
			end
			if type(defaults) == "function" then
				defaults = defaults()
			end
			if type(db) == "table" and type(defaults) == "table" then
				list[#list + 1] = { db = db, defaults = defaults }
			end
		end
		return list
	end
	local db, defaults = self:ResetScope()
	if db then
		list[1] = { db = db, defaults = defaults }
	end
	return list
end

-- True when this page can be reset: it has defaults and controls that show saved values.
function Page:CanReset()
	return #self.probes > 0 and #self:ResetScopes() > 0
end

-- What every control on the page shows now.
function Page:Values()
	local out = {}
	for i, probe in ipairs(self.probes) do
		local ok, value = pcall(probe)
		if ok then
			out[i] = Copy(value)
		end
	end
	return out
end

-- Puts the settings this page shows back to their defaults. Returns the undo list:
-- { { t = table, k = key, v = old value } }, empty when the page was at its defaults already.
function Page:ResetToDefaults()
	local undo = {}
	local tries = {}
	for _, scope in ipairs(self:ResetScopes()) do
		local db, defaults = scope.db, scope.defaults
		Differing(defaults, db, tries, 0)
		-- An on/off setting with no default listed is on until it is saved as off.
		if db == self.db() then
			for key in pairs(self.toggleKeys) do
				if defaults[key] == nil and rawget(db, key) == false then
					tries[#tries + 1] = { t = db, k = key }
				end
			end
		end
	end
	if #tries == 0 then
		return undo
	end
	local count = #self.probes
	local before = self:Values()
	-- Twice: a setting can be hidden behind another one until that one is back.
	for _ = 1, 2 do
		for _, try in ipairs(tries) do
			if not try.done then
				local old = rawget(try.t, try.k)
				try.t[try.k] = Copy(try.d)
				local after = self:Values()
				local changed = false
				for i = 1, count do
					if not Same(before[i], after[i]) then
						changed = true
						break
					end
				end
				if changed then
					try.done = true
					undo[#undo + 1] = { t = try.t, k = try.k, v = old }
					before = after
				else
					try.t[try.k] = old
				end
			end
		end
	end
	return undo
end

-- The footer's "Reset page" button and the quiet line beside it. before is the footer button
-- the line must stop short of.
function Window:CreateReset(footer, before)
	local C = theme
	local b = TextLink(footer, Kit.L["Reset page"], function()
		self:ResetPage()
	end)
	b:SetPoint("LEFT", Forever() and 2 or PAD, 0)
	b:HookScript("OnEnter", function()
		GameTooltip:SetOwner(b, "ANCHOR_TOP")
		if self.undo then
			GameTooltip:AddLine(Kit.L["Undo"])
			GameTooltip:AddLine(Kit.L["Brings back the settings you just reset."], 1, 1, 1, true)
		else
			GameTooltip:AddLine(Kit.L["Reset page"])
			GameTooltip:AddLine(Kit.L["Puts every setting on this page back to its default. Lists and positions stay."],
				1, 1, 1, true)
		end
		GameTooltip:Show()
	end)
	b:HookScript("OnLeave", function()
		GameTooltip:Hide()
	end)
	local said = Text(footer, F.note, C.dim)
	said:SetPoint("LEFT", b, "RIGHT", 10, 0)
	said:SetPoint("RIGHT", before, "LEFT", -10, 0)
	said:SetWordWrap(false)
	self.resetButton, self.resetSaid = b, said
end

-- Shows "Reset page" or "Undo", or neither on a page with nothing to reset. forget drops a
-- pending undo and the line beside the button (the page or the window went away).
function Window:PaintReset(forget)
	local b = self.resetButton
	if not b then
		return
	end
	local C = theme
	if forget then
		self.undo = nil
		self.resetSaid:SetText("")
	end
	local page = self.current and self.pages[self.current]
	b:SetShown(not self.searching and page ~= nil and page:CanReset())
	b.label:SetText(self.undo and Kit.L["Undo"] or Kit.L["Reset page"])
	b:SetRest(self.undo and C.gold or C.dim)
end

-- Tells the addon that saved settings changed under it, then shows them.
function Window:AfterReset(page)
	local changed = page.def.onReset or self.onReset
	if changed then
		local ok, err = pcall(changed, page.def.key)
		if not ok and self.onError then
			self.onError("settings reset " .. tostring(page.def.key) .. ": " .. tostring(err))
		end
	end
	self:Refresh()
end

-- The footer button was clicked: reset the open page, or undo the reset just made.
function Window:ResetPage()
	local page = self.current and self.pages[self.current]
	if not page or self.searching then
		return
	end
	Sound("on")
	if self.undo then
		for i = #self.undo, 1, -1 do
			local u = self.undo[i]
			u.t[u.k] = u.v
		end
		self.undo = nil
		self.resetSaid:SetText(Kit.L["Your settings are back."])
	else
		local undo = page:ResetToDefaults()
		if #undo == 0 then
			self.resetSaid:SetText(Kit.L["This page is already at its defaults."])
			self:PaintReset()
			return
		end
		self.undo = undo
		self.resetSaid:SetText(#undo == 1 and Kit.L["1 setting is back to its default."]
			or Kit.L["%d settings are back to their defaults."]:format(#undo))
	end
	FadeIn(self.resetSaid, 0.3, 0)
	self:AfterReset(page)
	self:PaintReset()
end

-- Draws a window's resize grip: three short diagonal lines, gold under the mouse, or the game's
-- own grip in the WoW Forever look. C is the palette.
function Kit.DressGrip(grip, C)
	local over = false
	local art -- colors the lines (night)
	Dress(grip, function()
		local lines = {}
		for i = 1, 3 do
			local l = Tex(grip, C.dim, "OVERLAY")
			l:SetSize(i * 5, 1)
			l:SetPoint("BOTTOMRIGHT", -1, i * 4 - 3)
			lines[i] = l
		end
		-- Colors the three lines.
		local function Paint()
			local c = over and C.gold or C.dim
			for _, l in ipairs(lines) do
				l:SetColorTexture(c[1], c[2], c[3], c[4] or 1)
			end
		end
		return function(on)
			ShowAll(lines, on)
			art = on and Paint or nil
		end
	end, function()
		local file = "Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-"
		local pieces = {}
		for i, piece in ipairs({ { "Up", "ARTWORK" }, { "Highlight", "HIGHLIGHT" } }) do
			local t = grip:CreateTexture(nil, piece[2])
			t:SetTexture(file .. piece[1])
			t:SetAllPoints()
			pieces[i] = t
		end
		return function(on)
			ShowAll(pieces, on)
		end
	end)
	grip:SetScript("OnEnter", function()
		over = true
		if art then
			art()
		end
	end)
	grip:SetScript("OnLeave", function()
		over = false
		if art then
			art()
		end
	end)
end

-- Draws a close button: a quiet X, brighter under the mouse, or the game's red X in the WoW
-- Forever look. C is the palette, size the quiet X's.
function Kit.DressClose(close, C, size)
	local x
	-- Colors the quiet X.
	local function Paint(hot)
		if x then
			local c = hot and C.text or C.dim
			x:SetVertexColor(c[1], c[2], c[3], hot and 0.8 or 0.45)
		end
	end
	Dress(close, function()
		x = close:CreateTexture(nil, "ARTWORK")
		x:SetTexture(Kit.MEDIA .. "close")
		x:SetSize(size, size)
		x:SetPoint("CENTER")
		return function(on)
			x:SetShown(on)
			Paint(false)
		end
	end, function()
		return RedClose(close)
	end)
	close:SetScript("OnEnter", function()
		Paint(true)
	end)
	close:SetScript("OnLeave", function()
		Paint(false)
	end)
end

-- Draws a window's ground: the palette's dark fill with a 1px border, or in the WoW Forever look
-- near-black inside the game's metal frame. C is the palette; top (optional) is how far down the
-- night fill starts.
function Kit.DressWindow(win, C, top)
	Dress(win, function()
		-- With a header that fades in at the left, the fill starts below it and the game shows behind.
		local bg = Tex(win, C.bg)
		if top then
			bg:SetPoint("TOPLEFT", 0, -top)
			bg:SetPoint("BOTTOMRIGHT")
		else
			bg:SetAllPoints()
		end
		local paint, edges = ThinOutline(win, C.border)
		edges[5] = bg
		return function(on)
			ShowAll(edges, on)
			if on then
				paint(C.border)
			end
		end
	end, function()
		local ground = win:CreateTexture(nil, "BACKGROUND", nil, -8)
		ground:SetColorTexture(0.012, 0.010, 0.008, 0.95)
		ground:SetAllPoints()
		local metal = Backdrop(win, METAL, nil, nil, METAL_OUT)
		return function(on)
			ground:SetShown(on)
			metal:SetShown(on)
		end
	end)
end

-- In the WoW Forever look: a brown panel with the thin rounded edge behind f, reaching out pixels
-- around it. Nothing at night.
function Kit.DressInset(f, C, out)
	Dress(f, function()
		return function() end
	end, function()
		local box = Backdrop(f, BOX, C.panel, C.border, out)
		Grain(box, C.panel, 3)
		return function(on)
			box:SetShown(on)
		end
	end)
end

-- The resize grip, bottom right. Remembers the size.
function Window:CreateGrip(footer)
	local C = theme
	local win = self.frame
	local grip = CreateFrame("Button", nil, win)
	grip:SetSize(16, 16)
	grip:SetPoint("BOTTOMRIGHT", -3, 3)
	grip:SetFrameLevel((footer:GetFrameLevel() or 1) + 5)
	Kit.DressGrip(grip, C)
	grip:SetScript("OnMouseDown", function()
		win:StartSizing("BOTTOMRIGHT")
	end)
	grip:SetScript("OnMouseUp", function()
		win:StopMovingOrSizing()
		self.db().settingsSize = { math.floor((win:GetWidth() or W) + 0.5), math.floor((win:GetHeight() or H) + 0.5) }
		Kit.SavePoint(self.db(), win, "settingsPoint")
		self:LayoutNav() -- a taller window may no longer need the section list
	end)
end

-- Builds the window (hidden), at its saved size and spot.
function Window:Create()
	local C = theme
	local name = self.name
	local win = CreateFrame("Frame", name, UIParent)
	self.frame = win
	win:SetSize(W, H)
	win:SetFrameStrata("DIALOG")
	win:SetToplevel(true)
	win:SetClampedToScreen(true)
	win:SetMovable(true)
	win:EnableMouse(true)
	win:SetResizable(true)
	if win.SetResizeBounds then
		win:SetResizeBounds(MIN_W, MIN_H, MAX_W, MAX_H)
	end
	local db = self.db()
	local size = db.settingsSize
	if type(size) == "table" and tonumber(size[1]) and tonumber(size[2]) then
		win:SetSize(math.min(MAX_W, math.max(MIN_W, size[1])), math.min(MAX_H, math.max(MIN_H, size[2])))
	end
	if not Kit.RestorePoint(db, win, "settingsPoint") then
		win:SetPoint("CENTER")
	end
	-- Escape closes it.
	if name then
		_G[name] = win -- this one, also when the window was built before in another look
		local listed = false
		for _, special in ipairs(UISpecialFrames) do
			listed = listed or special == name
		end
		if not listed then
			table.insert(UISpecialFrames, name)
		end
	end
	Kit.DressWindow(win, C, self.headerH)
	self.ownDefs = self.ownDefs or self.defs -- without the guests, who are taken in anew each time
	self.defs = self.ownDefs
	self:AdoptGuests()
	self:CreateLogo()
	self:CreateHeader()
	self:CreateNav()
	win.body = CreateFrame("Frame", nil, win)
	if Forever() then
		win.body:SetPoint("TOPLEFT", BODY_X, -(BAR_H + 6))
		win.body:SetPoint("BOTTOMRIGHT", -EDGE_X, FOOTER_H - 8)
		Kit.DressInset(win.body, C)
		self:CreateTabs()
	else
		win.body:SetPoint("TOPLEFT", NAV_W, -self.headerH)
		win.body:SetPoint("BOTTOMRIGHT", 0, FOOTER_H)
	end
	self:CreatePageHead()
	self:CreateGrip(self:CreateFooter())
	win:SetScript("OnShow", function()
		if self.onShow then
			self.onShow()
		end
		self:Refresh()
		local page = self.current and self.pages[self.current]
		if page and page.def.shown then
			page.def.shown(page)
		end
	end)
	win:SetScript("OnHide", function()
		-- A search does not outlive the window; its page already heard that it went away.
		local searching = self.searching
		if searching then
			self:EndSearch(true)
		end
		self:PaintReset(true) -- an undo does not outlive the window
		local page = self.current and self.pages[self.current]
		if page and page.def.hidden and not searching then
			page.def.hidden(page)
		end
		if self.onHide then
			self.onHide()
		end
	end)
	win:Hide()
end

-- Opens the window on page key (or the last page shown).
function Window:Open(key)
	Kit.TrackWindow(self)
	Kit.SyncLook()
	if not self.frame then
		self:Create()
	end
	if not self.frame:IsShown() and not self.rebuilding then
		FadeIn(self.frame, 0.12, 0.2)
	end
	self.frame:Show()
	self:Select(key or self.current or self.db().settingsPage)
end

-- Opens or closes the window.
function Window:Toggle()
	if self:IsShown() then
		self.frame:Hide()
	else
		self:Open()
	end
end

-- True while the window is open.
function Window:IsShown()
	return self.frame ~= nil and self.frame:IsShown()
end

-- Closes the window.
function Window:Close()
	if self.frame then
		self.frame:Hide()
	end
end

-- Reloads the page showing (after a slash command or another window changes a setting).
function Window:Refresh()
	local page = self.current and self.pages[self.current]
	if self.searching then
		-- The results stay; only the power buttons follow.
		for def, b in pairs(self.powerButtons) do
			b.Paint()
			if b.heading then
				b.heading:SetAlpha(PowerOn(def) and 1 or 0.45)
			end
		end
		for k, b in pairs(self.navButtons) do
			b.SetSelected(k == self.current)
		end
		self:PaintHeads()
	elseif page and self:IsShown() then
		page:Refresh()
		self:PaintPower()
	end
end

-- A settings window (not built until first opened). See the top of this file for opts.
function Kit.NewSettings(opts)
	local self = setmetatable({
		name = opts.name,
		db = opts.db,
		header = opts.header,
		headerH = opts.headerHeight or HEADER_H,
		defs = opts.pages,
		footer = opts.footer,
		onError = opts.onError,
		onShow = opts.onShow,
		onHide = opts.onHide,
		defaults = opts.defaults,
		onReset = opts.onReset,
		version = type(opts.version) == "string" and opts.version ~= "" and opts.version or nil,
		suite = opts.suite,
		lookPage = opts.lookPage,
		noSearch = opts.search == false,
		sectionList = opts.sectionList == true,
		boxes = opts.boxes == true,
		-- The window's own palette: its colors over the kit's, or the kit's.
		colors = type(opts.colors) == "table" and setmetatable(opts.colors, { __index = BASE }) or BASE,
		pages = {},
		navButtons = {},
		powerButtons = {},
	}, Window)
	Kit.TrackWindow(self)
	return self
end

-- ------------------------------------------------------------ changing the look

-- Every settings window made, so a change of look reaches it.
Kit.windows = Kit.windows or {}

-- Remembers a settings window, its saved settings and its palette. Also called when one opens:
-- an older copy of the kit made its windows without this.
function Kit.TrackWindow(window)
	for _, known in ipairs(Kit.windows) do
		if known == window then
			return
		end
	end
	Kit.windows[#Kit.windows + 1] = window
	Kit.AddLookDb(window.db)
	if type(window.colors) == "table" then
		AdoptPalette(window.colors)
	end
end

-- Takes the built window down: closes it (its page and the addon hear that, as when the player
-- closes it) and puts its frames away for good. The window itself, its pages table and its
-- settings stay. Returns what Rebuild needs to bring it back, or nil when it was not open.
function Window:TakeDown()
	local win = self.frame
	if not win then
		return nil
	end
	local state
	if self:IsShown() then
		local page = self.current and self.pages[self.current]
		state = { key = self.current, width = win:GetWidth(), height = win:GetHeight(),
			point = { win:GetPoint(1) }, strata = win:GetFrameStrata() }
		if self.searching then
			state.search = self.searchBox:GetText()
		elseif page then
			state.scroll = Num(page.scroll:GetVerticalScroll(), 0)
			-- How far down the page's view the "Menu look" row is: the arrows stay under the mouse.
			state.row = page.lookRow and Num(page.lookRow.y, 0) - state.scroll or nil
		end
	end
	if not state then
		win:SetScript("OnHide", nil) -- it was closed before: nobody needs to hear it again
	end
	win:Hide()
	win:SetScript("OnShow", nil)
	win:SetScript("OnHide", nil)
	-- A frame cannot be deleted: it goes under a parent that never shows.
	if not Kit.attic then
		Kit.attic = CreateFrame("Frame")
		Kit.attic:Hide()
	end
	win:ClearAllPoints()
	win:SetParent(Kit.attic)
	self.frame = nil
	-- Emptied, not replaced: addons keep the pages table.
	wipe(self.pages)
	wipe(self.navButtons)
	wipe(self.powerButtons)
	for _, field in ipairs({ "navItems", "navScroll", "navContent", "outline", "outlineUsed", "results", "hits",
		"searchBox", "EmptySearch", "PaintNavMore", "FitHead", "PaintCard", "resetButton", "resetSaid", "undo",
		"suiteButtons", "suiteHere", "lookButton" }) do
		self[field] = nil
	end
	self.searching = false
	return state
end

-- Builds the window again and opens it where and as TakeDown found it.
function Window:Rebuild(state)
	self.rebuilding = true
	local ok, err = pcall(function()
		self:Create()
		local win = self.frame
		if type(state.width) == "number" and type(state.height) == "number" then
			win:SetSize(state.width, state.height)
		end
		local p = state.point
		if p[1] then
			win:ClearAllPoints()
			win:SetPoint(p[1], UIParent, p[3], p[4], p[5])
		end
		if type(state.strata) == "string" then
			win:SetFrameStrata(state.strata)
		end
		self:Open(state.key)
		if state.search and self.searchBox then
			self.searchBox:SetText(state.search)
			self:Search(state.search)
			return
		end
		local page = self.pages[self.current]
		-- Back to the same place on the page.
		local function Go()
			page:ScrollTo(state.row and page.lookRow and Num(page.lookRow.y, 0) - state.row or state.scroll)
		end
		Go()
		-- The page lays out once more on the next frame; go again after it.
		C_Timer.After(0, function()
			if self.pages[self.current] == page and not self.searching then
				Go()
			end
		end)
	end)
	self.rebuilding = nil
	if not ok and self.onError then
		self.onError("settings look: " .. tostring(err))
	end
end

-- True when object sits in a window that was taken down.
local function InAttic(object)
	local at = object
	for _ = 1, 40 do
		if at == nil or at == Kit.attic then
			break
		end
		at = at.GetParent and at:GetParent() or nil
	end
	return at ~= nil and at == Kit.attic
end

-- Shows the look in use everywhere, at once: the palettes change, what the panels and the
-- addons' own frames are made of redraws itself, and the settings windows are built again (an
-- open one right away, a closed one when it next opens).
function Kit.ApplyLook()
	local before = {}
	for palette in pairs(Kit.palettes) do
		before[palette] = Snapshot(palette)
	end
	Kit.lookBefore = before
	for palette in pairs(Kit.palettes) do
		FillPalette(palette)
	end
	local open = {}
	for _, window in ipairs(Kit.windows) do
		local ok, state = pcall(window.TakeDown, window)
		if ok and state then
			open[#open + 1] = { window, state }
		end
	end
	-- What went away with a window is forgotten; the rest redraws.
	local keep = {}
	for _, part in ipairs(Kit.lookParts) do
		if not (Kit.attic and InAttic(part[1])) then
			keep[#keep + 1] = part
		end
	end
	Kit.lookParts = keep
	for i = 1, #keep do
		local part = keep[i]
		pcall(part[2], part[1], part[3], part[4], part)
	end
	Kit.lookBefore = {}
	for _, one in ipairs(open) do
		one[1]:Rebuild(one[2])
	end
end

-- Building, showing and refreshing run with the window's own palette as the theme.
for _, name in ipairs({ "Create", "Select", "Refresh", "Search", "EndSearch", "Jump", "LayoutNav",
	"PaintOutline", "PaintReset", "ResetPage" }) do
	local raw = Window[name]
	Window[name] = function(self, ...)
		Themed(self, raw, self, ...)
	end
end
for _, name in ipairs({ "Layout", "Refresh", "ScrollTo", "Scrolled" }) do
	local raw = Page[name]
	Page[name] = function(self, ...)
		Themed(self.window, raw, self, ...)
	end
end
