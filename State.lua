local addonName, ns = ...

ns.State = {}
local State = ns.State

-- Shapeshift form kinds used by rotations.
State.FORM_HUMANOID = "humanoid"
State.FORM_CAT      = "cat"
State.FORM_BEAR     = "bear"
State.FORM_TRAVEL   = "travel" -- travel/owl/aquatic forms cast like humanoids

-- GetShapeshiftFormID() constants in Classic Era 1.15.x:
-- cat 1, travel 3, aquatic 4, bear 5, dire bear 8, owl 31.
local CAT_FORM_ID       = 1
local BEAR_FORM_ID      = 5
local DIRE_BEAR_FORM_ID = 8

-- A cooldown sweep no longer than this is the global cooldown, not a real
-- spell cooldown, and must not block a rotation suggestion.
local GCD_MAX_DURATION = 1.5

local spellCache = {}

-- Prefers the C_Spell namespace when present, falls back to the legacy
-- global API.
local function apiGetSpellInfo(id)
	if C_Spell and C_Spell.GetSpellInfo then
		local info = C_Spell.GetSpellInfo(id)
		if type(info) == "table" and info.name then
			return info.name, info.iconID or info.icon
		end
	end
	return GetSpellInfo(id)
end

function State:GetSpellInfo(id)
	local cached = spellCache[id]
	if cached then
		return cached.name, cached.icon
	end
	local name, _, icon = apiGetSpellInfo(id)
	-- Never cache a miss: the spell table may only fill in later.
	if name or icon then
		spellCache[id] = { name = name, icon = icon }
	end
	return name, icon
end

-- Classic Era 1.15.x IsSpellKnown accepts a numeric spell ID only; passing a
-- name string raises a bad-argument error, so never forward strings here.
function State:IsKnown(id)
	if type(id) ~= "number" then return false end
	return IsSpellKnown(id) and true or false
end

function State:GetFormKind()
	local formID = GetShapeshiftFormID and GetShapeshiftFormID()
	if not formID or formID == 0 then
		return State.FORM_HUMANOID
	elseif formID == CAT_FORM_ID then
		return State.FORM_CAT
	elseif formID == BEAR_FORM_ID or formID == DIRE_BEAR_FORM_ID then
		return State.FORM_BEAR
	else
		-- travel (3), aquatic (4), owl (31) and any other form cast like a
		-- humanoid.
		return State.FORM_TRAVEL
	end
end

-- UnitRage/GetModifiedRage/UnitEnergy/UnitMana were removed in Classic Era
-- 1.15.x; UnitPower with the power type index is the supported call.
function State:GetPower()
	if not UnitPower then return 0 end
	local kind = self:GetFormKind()
	local powerType
	if kind == State.FORM_BEAR then
		powerType = 1 -- rage
	elseif kind == State.FORM_CAT then
		powerType = 3 -- energy
	else
		powerType = 0 -- mana
	end
	return UnitPower("player", powerType) or 0
end

function State:GetComboPoints()
	if not GetComboPoints then return 0 end
	return GetComboPoints("player", "target") or 0
end

function State:GetTargetHPPercent()
	if not UnitExists or not UnitExists("target") then return 100 end
	local hp = UnitHealth("target")
	local maxHP = UnitHealthMax("target")
	if not hp or not maxHP or maxHP <= 0 then return 100 end
	return (hp / maxHP) * 100
end

-- Returns the localized aura name and source unit at debuff index i. Prefers
-- C_UnitAuras.GetDebuffDataByIndex (1.15.x) and falls back to UnitDebuff,
-- whose first return value in 1.15.x is the localized name (the icon is the
-- second return value).
function State:GetDebuffInfo(index)
	if C_UnitAuras and C_UnitAuras.GetDebuffDataByIndex then
		local data = C_UnitAuras.GetDebuffDataByIndex("target", index)
		if not data then return nil end
		return data.name, data.sourceUnit
	end
	local name, _, _, _, _, _, source = UnitDebuff("target", index)
	return name, source
end

-- Debuffs are matched by localized spell name: both sides come from the same
-- client locale, and the name is rank-independent (Faerie Fire and Faerie
-- Fire (Feral) share the "Faerie Fire" aura name, so the two versions are
-- treated as one debuff, which matches how they interact in game). Only
-- auras cast by the player count, so other druids' DoTs do not block our own
-- rotation. The index loop ends at the first gap; 1.15.x has no fixed debuff
-- cap to work around.
function State:HasTargetDebuff(id)
	local name = self:GetSpellInfo(id)
	if not name then return false end
	local index = 1
	while true do
		local auraName, source = self:GetDebuffInfo(index)
		if not auraName then break end
		local fromPlayer = (source == nil) or (type(source) ~= "string") or (source == "player")
		if auraName == name and fromPlayer then
			return true
		end
		index = index + 1
	end
	return false
end

local function apiGetSpellCooldown(id)
	if C_Spell and C_Spell.GetSpellCooldown then
		local start, duration, enabled = C_Spell.GetSpellCooldown(id)
		if start ~= nil then
			return start, duration, enabled
		end
	end
	return GetSpellCooldown(id)
end

-- Returns remaining, duration, start. A disabled spell (enabled == 0) and
-- the global cooldown (duration <= GCD_MAX_DURATION) are both reported as
-- "ready" (0, 0, 0) so they never block a suggestion.
function State:GetCooldown(id)
	local start, duration, enabled = apiGetSpellCooldown(id)
	if enabled == 0 or not start or not duration or duration <= 0 then
		return 0, 0, 0
	end
	if duration <= GCD_MAX_DURATION then
		return 0, 0, 0
	end
	local remaining = (start + duration) - GetTime()
	if remaining < 0 then remaining = 0 end
	return remaining, duration, start
end

-- GetSpellInfo's fourth return value is the cast time, not the power cost;
-- the dedicated API reports the cost table.
function State:GetSpellPowerCost(id)
	if type(GetSpellPowerCost) ~= "function" then return 0 end
	local ok, cost = pcall(GetSpellPowerCost, id)
	if not ok or type(cost) ~= "table" then return 0 end
	if cost.cost then return cost.cost end
	for _, v in pairs(cost) do
		if type(v) == "table" and v.cost then return v.cost end
	end
	return 0
end

-- Some builds take the spell name, others the ID; try both defensively.
function State:IsCurrentSpell(id)
	if type(IsCurrentSpell) ~= "function" then return false end
	local name = self:GetSpellInfo(id)
	if name then
		local ok, active = pcall(IsCurrentSpell, name)
		if ok and active then return true end
	end
	local ok, active = pcall(IsCurrentSpell, id)
	if ok and active then return true end
	return false
end

-- Cached player data; refreshed on login and spell/talent/level changes.
function State:Refresh()
	local _, classToken = UnitClass("player")
	self.class = classToken
end