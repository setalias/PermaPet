std = "lua51"
max_line_length = 120
exclude_files = { "tools/**", ".luacheckrc", "Libs/LibStub/**", "Libs/ForeverKit/**" }

-- Globals the addon defines.
globals = {
	"PermaPetDB",
	"PermaPetCharDB",
	"PermaPet_Next",
	"PermaPet_Toggle",
	"PermaPet_Back",
	"PermaPet_Target",
	"SLASH_PERMAPET1",
	"SLASH_PERMAPET2",
	"SLASH_PERMAPET3",
	"SlashCmdList",
	"BINDING_HEADER_PERMAPET",
	"BINDING_NAME_PERMAPET_NEXT",
	"BINDING_NAME_PERMAPET_TOGGLE",
	"BINDING_NAME_PERMAPET_BACK",
	"BINDING_NAME_PERMAPET_TARGET",
}

-- Game API the addon reads.
read_globals = {
	"C_TooltipInfo",
	"UnitLevel",
	"IsShiftKeyDown",
	"IsControlKeyDown",
	"IsAltKeyDown",
	"UnitGUID",
	"UnitClass",
	"UnitIsDead",
	"C_PetInfo",
	"UnitExists",
	"UnitCreatureFamily",
	"C_Spell",
	"C_Item",
	"UIParent",
	"time",
	"UnitName",
	"LibStub",
	"C_PetJournal",
	"C_Timer",
	"C_UnitAuras",
	"CreateFrame",
	"DEFAULT_CHAT_FRAME",
	"GetTime",
	"hooksecurefunc",
	"IsInInstance",
	"IsMounted",
	"IsStealthed",
	"UnitAffectingCombat",
	"UnitCastingInfo",
	"UnitChannelInfo",
	"UnitInVehicle",
	"UnitIsDeadOrGhost",
	"UnitIsFeignDeath",
	"UnitOnTaxi",
	"wipe",
}

files["tests/**"] = { std = "+busted", globals = { "_G" }, read_globals = {} }
files["tests/**"].ignore = { "211", "212", "213" }
files["Locales/**"] = { max_line_length = false }
