-- Checks the translations: every L["..."] text in the code (and the data texts named in
-- tools/locale-config.lua) has a translation in each Locales/<code>.lua, no translation is left
-- over, and each translation keeps the same %d / %s placeholders in the same order.
-- Usage: lua5.1 tools/check-locales.lua            (from the addon folder)
--        lua5.1 tools/check-locales.lua --missing deDE   (prints the untranslated texts)
local config = dofile("tools/locale-config.lua")
local LOCALES = config.locales or { "deDE", "frFR", "esES" }

local function Read(path)
	local f = assert(io.open(path, "rb"))
	local s = f:read("*a")
	f:close()
	return s
end

-- Lua string escapes in a literal's source text.
local function Unescape(s)
	return (loadstring("return \"" .. s .. "\""))()
end

local wanted = {}
local function Want(key)
	wanted[key] = true
end

-- Every L["..."] literal in a file: finds L[" (not part of a longer name), then reads the
-- string up to its closing quote, escapes included.
local function Keys(text, path)
	local n, i = 1, 1
	while true do
		local s, e = text:find('L%["', i)
		if not s then
			break
		end
		local before = s > 1 and text:sub(s - 1, s - 1) or ""
		local j, lit = e + 1, {}
		while j <= #text do
			local c = text:sub(j, j)
			if c == "\\" then
				lit[#lit + 1] = text:sub(j, j + 1)
				j = j + 2
			elseif c == '"' then
				break
			else
				lit[#lit + 1] = c
				j = j + 1
			end
		end
		if not before:find("[%w_]") then
			local _, lines = text:sub(1, s):gsub("\n", "")
			Want(Unescape(table.concat(lit)), path .. ":" .. (lines + n))
		end
		i = j + 1
	end
end

for _, path in ipairs(config.code) do
	Keys(Read(path), path)
end
for _, key in ipairs(config.data and config.data() or {}) do
	Want(key, "data")
end

-- The placeholders of a text, in order ("%d", "%s", "%.1f").
local function Holes(s)
	local out = {}
	for h in s:gsub("%%%%", ""):gmatch("%%[%d%.%-]*[dsfi]") do
		out[#out + 1] = h
	end
	return table.concat(out, " ")
end

local bad = 0
local missingFor = arg[1] == "--missing" and arg[2]
for _, code in ipairs(LOCALES) do
	local got = {}
	local ns = {}
	ns.AddLocale = function(c, t)
		assert(c == code, "Locales/" .. code .. ".lua adds " .. tostring(c))
		for k, v in pairs(t) do
			if got[k] then
				print(code .. ": twice: " .. k)
				bad = bad + 1
			end
			got[k] = v
		end
	end
	ns.PYB = { AddLocale = ns.AddLocale } -- PackYerBags keeps its table on ns.PYB
	local chunk = assert(loadfile("Locales/" .. code .. ".lua"))
	chunk("Addon", ns)
	local missing, extra = 0, 0
	local keys = {}
	for k in pairs(wanted) do
		keys[#keys + 1] = k
	end
	table.sort(keys)
	for _, k in ipairs(keys) do
		if not got[k] then
			missing = missing + 1
			if missingFor == code then
				print(("%q"):format(k))
			end
		elseif Holes(got[k]) ~= Holes(k) then
			print(("%s: placeholders differ: %q -> %q"):format(code, k, got[k]))
			bad = bad + 1
		end
	end
	for k in pairs(got) do
		if not wanted[k] then
			extra = extra + 1
			if not missingFor then
				print(code .. ": not used: " .. k)
			end
		end
	end
	if not missingFor then
		print(("%s: %d texts, %d missing, %d not used"):format(code, #keys, missing, extra))
	end
	bad = bad + missing + extra
end
os.exit(bad == 0 and 0 or 1)
