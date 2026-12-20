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
	"SPELL_UPDATE_COOLDOWN",
	"PLAYER_TARGET_CHANGED",
}
for i = 1, #globalEvents do
	eventFrame:RegisterEvent(globalEvents[i])
end
-- Unit-filtered so raid-wide aura/power/combo noise cannot reach OnUpdate.
eventFrame:RegisterUnitEvent("UNIT_AURA", "target")
eventFrame:RegisterUnitEvent("UNIT_HEALTH", "target")
eventFrame:RegisterUnitEvent("UNIT_POWER_UPDATE", "player")
eventFrame:RegisterUnitEvent("UNIT_COMBO_POINTS", "player")
eventFrame:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")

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
		if db.minimapAngle == nil then db.minimapAngle = ns.MinimapButton.DEFAULT_ANGLE end
		ns.UI:Create()
		ns.MinimapButton:Create()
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
		-- The unit filter guarantees a player cast; switch to the next
		-- suggestion immediately.
		ImmediateRefresh()
		return
	end

	-- Cooldown sweeps, power ticks and auras are picked up by the throttled
	-- OnUpdate below.
	dirty = true
end)

eventFrame:SetScript("OnUpdate", function(self, elapsed)
	updateTimer = updateTimer + elapsed
	-- Throttle cap: at most one update per interval, so high-frequency
	-- events (raid auras, power ticks) cannot recompute every frame.
	if updateTimer < UPDATE_INTERVAL then return end
	-- WoW fires SPELL_UPDATE_COOLDOWN only at cooldown start/end, so while a
	-- countdown is displayed the refresh must be driven by the interval, not
	-- by an event, or the text would freeze.
	if not dirty and not ns.UI:IsCountingDown() then return end
	dirty = false
	updateTimer = 0
	-- Stop querying the engine while the frame is hidden and no hostile
	-- target exists.
	if not ns.UI:IsFrameShown() and not ns.UI:HasAttackableTarget() then return end
	ns.UI:Update(ns.Engine:Next())
end)