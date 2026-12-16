std = "lua51"
max_line_length = 120
exclude_files = { "tools/**", ".luacheckrc", "Libs/LibStub/**", "Libs/ForeverKit/**" }

-- Globals the addon defines.
globals = {
	"PermanentPetDB",
	"PermanentPetCharDB",
	"PermanentPet_Next",
	"PermanentPet_Toggle",
	"SLASH_PERMANENTPET1",
	"SLASH_PERMANENTPET2",
	"SlashCmdList",
	"BINDING_HEADER_PERMANENTPET",
	"BINDING_NAME_PERMANENTPET_NEXT",
	"BINDING_NAME_PERMANENTPET_TOGGLE",
}

-- Game API the addon reads.
read_globals = {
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
