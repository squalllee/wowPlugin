local addonName, ns = ...

ns.State = {}
local State = ns.State

-- Shapeshift form kinds used by rotations.
State.FORM_HUMANOID = "humanoid"
State.FORM_CAT      = "cat"
State.FORM_BEAR     = "bear"
State.FORM_TRAVEL   = "travel" -- travel/moonkin-like forms cast like humanoids

-- Shapeshift form IDs returned by GetShapeshiftFormID() in Classic Era.
local BEAR_FORM_ID       = 1
local QUEST_BEAR_FORM_ID = 2
local CAT_FORM_ID        = 3

-- A cooldown sweep no longer than this is the global cooldown, not a real spell
-- cooldown, and must not block a rotation suggestion.
local GCD_MAX_DURATION = 1.5

local spellCache = {}

function State:GetSpellInfo(id)
	local cached = spellCache[id]
	if not cached then
		local name, _, icon = GetSpellInfo(id)
		cached = { name = name, icon = icon }
		spellCache[id] = cached
	end
	return cached.name, cached.icon
end

-- IsSpellKnown may accept a spell ID or a (localized) spell name depending on
-- client build, so try both.
function State:IsKnown(id)
	if not id then return false end
	if IsSpellKnown(id) then return true end
	local name = self:GetSpellInfo(id)
	if name then
		if IsSpellKnown(name) then return true end
	end
	return false
end

function State:GetFormKind()
	local formID = GetShapeshiftFormID and GetShapeshiftFormID()
	if not formID or formID == 0 then
		return State.FORM_HUMANOID
	elseif formID == CAT_FORM_ID then
		return State.FORM_CAT
	elseif formID == BEAR_FORM_ID or formID == QUEST_BEAR_FORM_ID then
		return State.FORM_BEAR
	else
		return State.FORM_TRAVEL
	end
end

function State:GetPower()
	local kind = self:GetFormKind()
	if kind == State.FORM_BEAR then
		if UnitRage then return UnitRage("player") or 0 end
		if GetModifiedRage then return GetModifiedRage("player") or 0 end
		return 0
	elseif kind == State.FORM_CAT then
		if UnitEnergy then return UnitEnergy("player") or 0 end
		return 0
	else
		if UnitMana then return UnitMana("player") or 0 end
		return 0
	end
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

-- Classic Era UnitDebuff returns aura textures only (no spell name/ID), so
-- debuffs are matched by comparing the aura icon with the spell's icon.
function State:HasTargetDebuff(id)
	local _, icon = self:GetSpellInfo(id)
	if not icon then return false end
	for i = 1, 40 do
		local tex = UnitDebuff("target", i)
		if not tex then break end
		if tex == icon then return true end
	end
	return false
end

-- Returns remaining, duration, start. The global cooldown is reported as
-- "ready" (0, 0, 0) so it never blocks a suggestion.
function State:GetCooldown(id)
	local name = self:GetSpellInfo(id)
	local start, duration = GetSpellCooldown(id)
	if start == nil and name then
		start, duration = GetSpellCooldown(name)
	end
	if not start or not duration or duration <= 0 then
		return 0, 0, 0
	end
	if duration <= GCD_MAX_DURATION then
		return 0, 0, 0
	end
	local remaining = (start + duration) - GetTime()
	if remaining < 0 then remaining = 0 end
	return remaining, duration, start
end

function State:GetSpellPowerCost(id)
	local cost = select(4, GetSpellInfo(id))
	return tonumber(cost) or 0
end

-- Cached player data; refreshed on login, talent/spell/level events.
function State:Refresh()
	local _, classToken = UnitClass("player")
	self.class = classToken
	self.level = UnitLevel("player")
	self.talents = {}
	for tab = 1, 3 do
		for idx = 1, 31 do
			local name, _, _, _, rank = GetTalentInfo(tab, idx)
			if name and type(rank) == "number" and rank > 0 then
				self.talents[name] = true
			end
		end
	end
end

function State:HasTalent(name)
	return self.talents and self.talents[name] and true or false
end