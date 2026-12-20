local addonName, ns = ...

ns.Rotations = ns.Rotations or {}

-- Spell IDs (rank 1 of each line) verified against Wowhead Classic 1.15 data.
-- Every rule is gated on State:IsKnown, so ranks/spells a character has not
-- learned yet are skipped automatically at low levels.
local SPELL = {
	FAERIE_FIRE       = 770,   -- Faerie Fire
	INSECT_SWARM      = 5570,  -- Insect Swarm
	MOONFIRE          = 8921,  -- Moonfire
	STARFIRE          = 2912,  -- Starfire
	WRATH             = 5176,  -- Wrath
	FAERIE_FIRE_FERAL = 16857, -- Faerie Fire (Feral)
	FEROCIOUS_BITE    = 22568, -- Ferocious Bite
	RIP               = 1079,  -- Rip
	RAKE              = 1822,  -- Rake
	SHRED             = 5221,  -- Shred
	CLAW              = 1082,  -- Claw
	DEMORALIZING_ROAR = 99,    -- Demoralizing Roar
	MAUL              = 6807,  -- Maul
	SWIPE             = 779,   -- Swipe (bear)
}

-- Rage costs, used when GetSpellPowerCost reports nothing. Swipe's base cost
-- in Classic Era is 20; the Feral talent Ferocity reduces it, so 20 is the
-- safe baseline.
local MAUL_RAGE_COST    = 15
local SWIPE_RAGE_COST   = 20
-- Extra rage to hold in reserve before dumping Swipe (bear).
local SWIPE_RAGE_BUFFER = 15

-- Maul ranks 1-7 are distinct spell IDs in Classic 1.15.x; any of them
-- being cast counts as Maul queued.
local MAUL_RANK_IDS = { 6807, 6808, 6809, 8972, 9745, 9880, 9881 }

local function isMaulQueued(State)
	for _, rid in ipairs(MAUL_RANK_IDS) do
		if State:IsCurrentSpell(rid) then return true end
	end
	return false
end

ns.Rotations.DRUID = {
	-- Humanoid / travel (owl) casting rotation.
	caster = {
		{ spell = SPELL.FAERIE_FIRE, check = function(State)
			return not State:HasTargetDebuff(SPELL.FAERIE_FIRE)
		end },
		{ spell = SPELL.INSECT_SWARM, check = function(State)
			-- Insect Swarm is a Restoration talent in Classic Era, not a
			-- trainer spell; the known check is the correct gate because a
			-- druid only knows it after taking the talent.
			return not State:HasTargetDebuff(SPELL.INSECT_SWARM, true)
		end },
		{ spell = SPELL.MOONFIRE, check = function(State)
			return not State:HasTargetDebuff(SPELL.MOONFIRE, true)
		end },
		{ spell = SPELL.STARFIRE, check = function(State)
			return true
		end },
		{ spell = SPELL.WRATH, check = function(State)
			return true
		end },
	},

	-- Cat form feral DPS rotation. Rip is checked before Ferocious Bite so a
	-- 5-combo-point finisher on a healthy target refreshes Rip instead of
	-- dumping Bite; Bite wins at 5 CP only when Rip is up or in execute.
	cat = {
		{ spell = SPELL.FAERIE_FIRE_FERAL, check = function(State)
			return not State:HasTargetDebuff(SPELL.FAERIE_FIRE_FERAL)
		end },
		{ spell = SPELL.RIP, check = function(State)
			local cp = State:GetComboPoints()
			local hp = State:GetTargetHPPercent()
			return cp >= 4 and cp <= 5 and hp > 25
				and not State:HasTargetDebuff(SPELL.RIP, true)
		end },
		{ spell = SPELL.FEROCIOUS_BITE, check = function(State)
			local cp = State:GetComboPoints()
			local hp = State:GetTargetHPPercent()
			return (cp >= 5) or (hp <= 25 and cp >= 3)
		end },
		{ spell = SPELL.RAKE, check = function(State)
			return not State:HasTargetDebuff(SPELL.RAKE, true)
		end },
		{ spell = SPELL.SHRED, check = function(State)
			-- Off by default: Shred needs the target behind us, which the
			-- API cannot verify, and an unconditional Shred would starve Claw
			-- for leveling solo play. Enable with /wowrot shred on for raids.
			return ns.db and ns.db.shred and true or false
		end },
		{ spell = SPELL.CLAW, check = function(State)
			return true
		end },
	},

	-- Bear / dire bear rotation.
	bear = {
		{ spell = SPELL.FAERIE_FIRE_FERAL, check = function(State)
			return not State:HasTargetDebuff(SPELL.FAERIE_FIRE_FERAL)
		end },
		{ spell = SPELL.DEMORALIZING_ROAR, check = function(State)
			return not State:HasTargetDebuff(SPELL.DEMORALIZING_ROAR)
		end },
		{ spell = SPELL.MAUL, check = function(State)
			local cost = State:GetSpellPowerCost(SPELL.MAUL)
			if cost <= 0 then cost = MAUL_RAGE_COST end
			-- While any Maul rank is already queued, fall through to Swipe
			-- so ample rage is dumped instead of standing still.
			return State:GetPower() >= cost and not isMaulQueued(State)
		end },
		{ spell = SPELL.SWIPE, check = function(State)
			local cost = State:GetSpellPowerCost(SPELL.SWIPE)
			if cost <= 0 then cost = SWIPE_RAGE_COST end
			return State:GetPower() >= cost + SWIPE_RAGE_BUFFER
		end },
	},
}