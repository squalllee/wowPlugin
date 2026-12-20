local addonName, ns = ...

ns.Engine = {}
local Engine = ns.Engine

-- Evaluates the active rotation's priority list and returns the next suggested
-- spell, or nil when no rule applies:
--   { spellID, name, icon, remaining, duration, cdStart }
-- Unknown (not yet learned) spells are skipped automatically, which covers
-- low-level characters. If the highest-priority applicable spell is on a real
-- cooldown and nothing else is ready, that spell is returned with its
-- remaining cooldown so the UI can show the countdown.
function Engine:Next()
	local State = ns.State
	local rotation = ns.Rotations and ns.Rotations[State.class]
	if not rotation then return nil end

	local kind = State:GetFormKind()
	local rules
	if kind == State.FORM_CAT then
		rules = rotation.cat
	elseif kind == State.FORM_BEAR then
		rules = rotation.bear
	else
		rules = rotation.caster
	end
	if not rules then return nil end

	local best, onCooldown
	for i = 1, #rules do
		local rule = rules[i]
		local id = rule.spell
		if id and State:IsKnown(id) and rule.check(State) then
			local remaining = State:GetCooldown(id)
			if remaining <= 0 then
				best = rule
				break
			elseif not onCooldown then
				onCooldown = rule
			end
		end
	end

	local chosen = best or onCooldown
	if not chosen then return nil end

	local id = chosen.spell
	local name, icon = State:GetSpellInfo(id)
	local remaining, duration, cdStart = State:GetCooldown(id)
	return {
		spellID   = id,
		name      = name,
		icon      = icon,
		remaining = remaining,
		duration  = duration,
		cdStart   = cdStart,
	}
end