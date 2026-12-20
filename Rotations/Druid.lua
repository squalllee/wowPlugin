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
	FAERIE_FIRE_FERAL = 16857, -- Faerie Fire (Feral), feral talent
	FEROCIOUS_BITE    = 22568, -- Ferocious Bite
	RIP               = 1079,  -- Rip
	RAKE              = 1822,  -- Rake
	SHRED             = 5221,  -- Shred
	CLAW              = 1082,  -- Claw
	DEMORALIZING_ROAR = 99,    -- Demoralizing Roar
	MAUL              = 6807,  -- Maul
	SWIPE             = 779,   -- Swipe (bear)
}

-- Rage fallbacks used when GetSpellInfo cost data is unavailable.
local MAUL_RAGE_COST    = 15
local SWIPE_RAGE_COST   = 15
-- Extra rage to hold in reserve before dumping Swipe (bear).
local SWIPE_RAGE_BUFFER = 15

ns.Rotations.DRUID = {
	-- Humanoid / travel (owl) casting rotation.
	caster = {
		{ spell = SPELL.FAERIE_FIRE, check = function(State)
			return not State:HasTargetDebuff(SPELL.FAERIE_FIRE)
		end },
		{ spell = SPELL.INSECT_SWARM, check = function(State)
			-- The SDD gates this on a talent point, but Insect Swarm is a
			-- trainer spell in Classic Era; the known check is the correct
			-- gate here.
			return not State:HasTargetDebuff(SPELL.INSECT_SWARM)
		end },
		{ spell = SPELL.MOONFIRE, check = function(State)
			return not State:HasTargetDebuff(SPELL.MOONFIRE)
		end },
		{ spell = SPELL.STARFIRE, check = function(State)
			return true
		end },
		{ spell = SPELL.WRATH, check = function(State)
			return true
		end },
	},

	-- Cat form feral DPS rotation.
	cat = {
		{ spell = SPELL.FAERIE_FIRE_FERAL, check = function(State)
			return not State:HasTargetDebuff(SPELL.FAERIE_FIRE_FERAL)
		end },
		{ spell = SPELL.FEROCIOUS_BITE, check = function(State)
			local cp = State:GetComboPoints()
			local hp = State:GetTargetHPPercent()
			return (cp >= 5) or (hp <= 25 and cp >= 3)
		end },
		{ spell = SPELL.RIP, check = function(State)
			local cp = State:GetComboPoints()
			local hp = State:GetTargetHPPercent()
			return cp >= 4 and cp <= 5 and hp > 25
				and not State:HasTargetDebuff(SPELL.RIP)
		end },
		{ spell = SPELL.RAKE, check = function(State)
			return not State:HasTargetDebuff(SPELL.RAKE)
		end },
		{ spell = SPELL.SHRED, check = function(State)
			return true -- filler when known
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
			return State:GetPower() >= cost
		end },
		{ spell = SPELL.SWIPE, check = function(State)
			local cost = State:GetSpellPowerCost(SPELL.SWIPE)
			if cost <= 0 then cost = SWIPE_RAGE_COST end
			return State:GetPower() >= cost + SWIPE_RAGE_BUFFER
		end },
	},
}