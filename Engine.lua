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

	-- The cooldown of the chosen rule is captured here so each spell is
	-- queried at most once.
	local best, bestRemaining, bestDuration, bestStart
	local onCooldown, onRem, onDur, onStart
	for i = 1, #rules do
		local rule = rules[i]
		local id = rule.spell
		if id and State:IsKnown(id) and rule.check(State) then
			local remaining, duration, start = State:GetCooldown(id)
			if remaining <= 0 then
				best = rule
				bestRemaining, bestDuration, bestStart = remaining, duration, start
				break
			elseif not onCooldown then
				onCooldown = rule
				onRem, onDur, onStart = remaining, duration, start
			end
		end
	end

	local chosen, remaining, duration, start
	if best then
		chosen, remaining, duration, start = best, bestRemaining, bestDuration, bestStart
	elseif onCooldown then
		chosen, remaining, duration, start = onCooldown, onRem, onDur, onStart
	end
	if not chosen then return nil end

	local id = chosen.spell
	local name, icon = State:GetSpellInfo(id)
	return {
		spellID   = id,
		name      = name,
		icon      = icon,
		remaining = remaining,
		duration  = duration,
		cdStart   = start,
	}
end