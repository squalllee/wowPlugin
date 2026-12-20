-- Mock Classic Era (1.15.x) WoW API for logic tests. Plain Lua 5.1.

Mock = {
	time = 100,
	level = 60,
	formID = 0,        -- 0 humanoid, 1 bear, 3 cat, other travel
	comboPoints = 0,
	targetHP = 1000,
	targetMax = 1000,
	targetExists = true,
	power = 0,
	known = {},        -- [id or name] = true
	cooldowns = {},    -- [id] = { start, duration }
	debuffIcons = {},  -- array of aura textures on the target
	spellInfo = {},    -- [id] = { name, icon, cost }
}

-- Full druid spell table used by the tests (rank 1 IDs, distinct icons).
Mock.spellInfo = {
	[770]   = { name = "Faerie Fire",          icon = "icon_ff",        cost = 0 },
	[5570]  = { name = "Insect Swarm",         icon = "icon_is",        cost = 0 },
	[8921]  = { name = "Moonfire",             icon = "icon_moonfire",  cost = 0 },
	[2912]  = { name = "Starfire",             icon = "icon_starfire",  cost = 0 },
	[5176]  = { name = "Wrath",                icon = "icon_wrath",     cost = 0 },
	[16857] = { name = "Faerie Fire (Feral)",  icon = "icon_ff_feral",  cost = 0 },
	[22568] = { name = "Ferocious Bite",       icon = "icon_fb",        cost = 0 },
	[1079]  = { name = "Rip",                  icon = "icon_rip",       cost = 0 },
	[1822]  = { name = "Rake",                 icon = "icon_rake",      cost = 0 },
	[5221]  = { name = "Shred",                icon = "icon_shred",     cost = 0 },
	[1082]  = { name = "Claw",                 icon = "icon_claw",      cost = 0 },
	[99]    = { name = "Demoralizing Roar",    icon = "icon_dr",        cost = 0 },
	[6807]  = { name = "Maul",                 icon = "icon_maul",      cost = 15 },
	[779]   = { name = "Swipe",                icon = "icon_swipe",     cost = 15 },
}

function Mock.SetCooldown(id, remaining, duration)
	Mock.cooldowns[id] = { start = Mock.time - (duration - remaining), duration = duration }
end

function Mock.Reset()
	Mock.time = 100
	Mock.level = 60
	Mock.formID = 0
	Mock.comboPoints = 0
	Mock.targetHP = 1000
	Mock.targetMax = 1000
	Mock.targetExists = true
	Mock.power = 0
	Mock.known = {}
	Mock.cooldowns = {}
	Mock.debuffIcons = {}
end

-- WoW API mocks --------------------------------------------------------------

function GetSpellInfo(id)
	local s = Mock.spellInfo[id]
	if not s then return nil end
	return s.name, "", s.icon, s.cost
end

function IsSpellKnown(x)
	if Mock.known[x] then return true end
	if type(x) == "string" then
		for id, s in pairs(Mock.spellInfo) do
			if s.name == x and Mock.known[id] then return true end
		end
	end
	return false
end

function GetSpellCooldown(id)
	local c = Mock.cooldowns[id]
	if not c then return 0, 0 end
	return c.start, c.duration
end

function GetTime()
	return Mock.time
end

function UnitClass(unit)
	return "Druid", "DRUID"
end

function UnitLevel(unit)
	return Mock.level
end

function GetTalentInfo(tab, idx)
	return nil
end

function GetShapeshiftFormID()
	return Mock.formID
end

function UnitDebuff(unit, i)
	return Mock.debuffIcons[i]
end

function UnitHealth(unit)
	return Mock.targetHP
end

function UnitHealthMax(unit)
	return Mock.targetMax
end

function UnitExists(unit)
	return Mock.targetExists
end

function UnitCanAttack(a, b)
	return true
end

function UnitIsDead(unit)
	return false
end

function GetComboPoints()
	return Mock.comboPoints
end

function UnitRage()
	return Mock.power
end

function GetModifiedRage()
	return Mock.power
end

function UnitEnergy()
	return Mock.power
end

function UnitMana()
	return Mock.power
end