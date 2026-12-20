local addonName, ns = ...

local eventFrame = CreateFrame("Frame")
local UPDATE_INTERVAL = 0.1
local updateTimer = 0
local dirty = false

local globalEvents = {
	"ADDON_LOADED",
	"PLAYER_ENTERING_WORLD",
	"SPELLS_CHANGED",
	"CHARACTER_POINTS_CHANGED",
	"PLAYER_LEVEL_UP",
	"UPDATE_SHAPESHIFT_FORM",
	"UNIT_SPELLCAST_SUCCEEDED",
	"SPELL_UPDATE_COOLDOWN",
	"PLAYER_TARGET_CHANGED",
}
for i = 1, #globalEvents do
	eventFrame:RegisterEvent(globalEvents[i])
end
-- Unit-filtered so raid-wide power/aura/combo noise cannot bypass the
-- throttle below.
eventFrame:RegisterUnitEvent("UNIT_AURA", "player", "target")
eventFrame:RegisterUnitEvent("UNIT_POWER_UPDATE", "player", "target")
eventFrame:RegisterUnitEvent("UNIT_COMBO_POINTS", "player")

-- Cheap immediate refresh for events that only change state the engine reads
-- live (form, completed casts); the cached player data is not re-read here.
local function ImmediateRefresh()
	dirty = false
	updateTimer = 0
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
		if db.shred == nil then db.shred = false end
		if db.point == nil then db.point = "CENTER" end
		if db.relPoint == nil then db.relPoint = "BOTTOM" end
		if db.x == nil then db.x = 0 end
		if db.y == nil then db.y = 200 end
		ns.UI:Create()
		ns.UI:ApplySettings()
		ns.State:Refresh()
		ImmediateRefresh()
		return
	end

	-- Rare events that can change known spells/talents/class: re-read the
	-- cached data, then let the throttled update pick it up.
	if event == "PLAYER_ENTERING_WORLD"
		or event == "SPELLS_CHANGED"
		or event == "CHARACTER_POINTS_CHANGED"
		or event == "PLAYER_LEVEL_UP" then
		ns.State:Refresh()
		dirty = true
		return
	end

	if event == "UPDATE_SHAPESHIFT_FORM" then
		ImmediateRefresh()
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