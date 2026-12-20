local addonName, ns = ...

local eventFrame = CreateFrame("Frame")
local UPDATE_INTERVAL = 0.1
local updateTimer = 0
local dirty = false

local events = {
	"ADDON_LOADED",
	"PLAYER_ENTERING_WORLD",
	"SPELLS_CHANGED",
	"CHARACTER_POINTS_CHANGED",
	"PLAYER_LEVEL_UP",
	"UPDATE_SHAPESHIFT_FORM",
	"UNIT_SPELLCAST_SUCCEEDED",
	"SPELL_UPDATE_COOLDOWN",
	"PLAYER_TARGET_CHANGED",
	"UNIT_POWER_UPDATE",
	"UNIT_AURA",
	"PLAYER_REGEN_DISABLED",
	"PLAYER_REGEN_ENABLED",
}
for i = 1, #events do
	eventFrame:RegisterEvent(events[i])
end

local function ImmediateRefresh()
	dirty = false
	updateTimer = 0
	ns.State:Refresh()
	ns.UI:Update(ns.Engine:Next())
end

eventFrame:SetScript("OnEvent", function(self, event, ...)
	if event == "ADDON_LOADED" then
		local loaded = ...
		if loaded ~= addonName then return end
		if not WowPluginDB then WowPluginDB = {} end
		ns.db = WowPluginDB
		local db = ns.db
		if db.scale == nil then db.scale = 1.0 end
		if db.locked == nil then db.locked = false end
		if db.point == nil then db.point = "CENTER" end
		if db.relPoint == nil then db.relPoint = "BOTTOM" end
		if db.x == nil then db.x = 0 end
		if db.y == nil then db.y = 200 end
		ns.UI:Create()
		ns.UI:ApplySettings()
		ns.State:Refresh()
		return
	end

	if event == "UNIT_SPELLCAST_SUCCEEDED" then
		-- Classic passes unitTarget, caster, spellName, rank; only react to
		-- player casts and switch to the next suggestion immediately.
		for i = 1, select("#", ...) do
			if select(i, ...) == "player" then
				ImmediateRefresh()
				return
			end
		end
		return
	end

	if event == "UPDATE_SHAPESHIFT_FORM" then
		ImmediateRefresh()
		return
	end

	-- Cooldown sweeps, power ticks and auras are picked up by the throttled
	-- OnUpdate below.
	dirty = true
end)

eventFrame:SetScript("OnUpdate", function(self, elapsed)
	updateTimer = updateTimer + elapsed
	if dirty or updateTimer >= UPDATE_INTERVAL then
		updateTimer = 0
		dirty = false
		ns.UI:Update(ns.Engine:Next())
	end
end)