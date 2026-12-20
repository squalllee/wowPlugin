-- Logic tests for the wowPlugin rotation engine (plain Lua 5.1, no WoW API).
-- Run from the repository root:  lua tests/run_tests.lua
-- (or: node tests/run_fengari.js when no Lua interpreter is installed)

assert(loadfile("tests/mock_api.lua"))()

local ns = {}
local function add(path)
	assert(loadfile(path))("wowPlugin", ns)
end
add("State.lua")
add("Engine.lua")
add("Rotations/Druid.lua")

-- IDs used by the tests
local FF, IS, MF, SF, WRATH = 770, 5570, 8921, 2912, 5176
local FFF, FB, RIP, RAKE, SHRED, CLAW = 16857, 22568, 1079, 1822, 5221, 1082
local DR, MAUL, SWIPE = 99, 6807, 779

local FORM_CAT, FORM_BEAR, FORM_TRAVEL = 3, 1, 5

local passed, failed = 0, 0
local function report(name, ok, msg)
	if ok then
		passed = passed + 1
		print("ok   " .. name)
	else
		failed = failed + 1
		print("FAIL " .. name .. ": " .. (msg or ""))
	end
end

local function scenario(t)
	Mock.Reset()
	if t.form then Mock.formID = t.form end
	if t.cp then Mock.comboPoints = t.cp end
	if t.hp then Mock.targetHP = t.hp end
	if t.power then Mock.power = t.power end
	if t.level then Mock.level = t.level end
	if t.known then Mock.known = t.known end
	if t.debuffs then Mock.debuffIcons = t.debuffs end
	if t.cooldowns then
		for id, c in pairs(t.cooldowns) do Mock.SetCooldown(id, c[1], c[2]) end
	end
	ns.State:Refresh()
end

local function nextSpell()
	return ns.Engine:Next()
end

local function expectSpell(name, rec, id)
	if rec == nil then
		report(name, false, "expected spell " .. id .. ", got nil")
	elseif rec.spellID == id then
		report(name, true)
	else
		report(name, false, "expected " .. id .. ", got " .. tostring(rec.spellID))
	end
end

local function expectNil(name, rec)
	if rec == nil then
		report(name, true)
	else
		report(name, false, "expected nil, got " .. tostring(rec.spellID))
	end
end

-- caster (humanoid) rotation -------------------------------------------------

scenario({ known = { [FF] = true, [MF] = true, [WRATH] = true } })
expectSpell("caster: faerie fire first when no debuff", nextSpell(), FF)

scenario({ known = { [FF] = true, [MF] = true }, debuffs = { "icon_ff" } })
expectSpell("caster: moonfire when faerie fire debuff up", nextSpell(), MF)

scenario({ known = { [MF] = true, [SF] = true, [WRATH] = true }, debuffs = { "icon_moonfire" } })
expectSpell("caster: starfire when moonfire debuff up", nextSpell(), SF)

scenario({ known = { [WRATH] = true } })
expectSpell("caster: wrath as only option", nextSpell(), WRATH)

scenario({ known = { [MF] = true }, debuffs = { "icon_is" } })
expectSpell("caster: insect swarm between ff and moonfire", nextSpell(), MF)

scenario({ known = { [IS] = true, [MF] = true } })
expectSpell("caster: insect swarm before moonfire", nextSpell(), IS)

scenario({ known = { [MF] = true }, level = 5 })
expectSpell("caster: unknown spells skipped at low level", nextSpell(), MF)

-- travel form uses the caster rotation
scenario({ form = FORM_TRAVEL, known = { [WRATH] = true } })
expectSpell("travel form uses caster rotation", nextSpell(), WRATH)

-- cat rotation ---------------------------------------------------------------

scenario({ form = FORM_CAT, known = { [FFF] = true, [FB] = true, [RAKE] = true, [CLAW] = true } })
expectSpell("cat: faerie fire (feral) first", nextSpell(), FFF)

scenario({ form = FORM_CAT, known = { [FB] = true, [RIP] = true }, debuffs = { "icon_ff_feral" }, cp = 4 })
expectSpell("cat: rip at 4 combo points", nextSpell(), RIP)

scenario({ form = FORM_CAT, known = { [FB] = true, [RIP] = true }, debuffs = { "icon_ff_feral" }, cp = 5 })
expectSpell("cat: ferocious bite at 5 combo points", nextSpell(), FB)

scenario({ form = FORM_CAT, known = { [FB] = true }, debuffs = { "icon_ff_feral" }, cp = 3, hp = 200 })
expectSpell("cat: ferocious bite execute at 3cp <= 25% hp", nextSpell(), FB)

scenario({ form = FORM_CAT, known = { [RIP] = true }, debuffs = { "icon_ff_feral", "icon_rip" }, cp = 4 })
expectNil("cat: rip not refreshed while debuff up", nextSpell())

scenario({ form = FORM_CAT, known = { [RAKE] = true, [CLAW] = true }, debuffs = { "icon_ff_feral", "icon_rake" } })
expectSpell("cat: claw filler when rake debuff up", nextSpell(), CLAW)

scenario({ form = FORM_CAT, known = { [SHRED] = true, [CLAW] = true }, debuffs = { "icon_ff_feral", "icon_rake" } })
expectSpell("cat: shred preferred over claw", nextSpell(), SHRED)

scenario({ form = FORM_CAT, known = { [CLAW] = true } })
expectSpell("cat: claw when nothing else known", nextSpell(), CLAW)

scenario({ form = FORM_CAT, known = { ["Claw"] = true } })
expectSpell("cat: spell known by name resolves", nextSpell(), CLAW)

-- cooldown handling ----------------------------------------------------------

scenario({ form = FORM_CAT, known = { [FFF] = true }, cooldowns = { [FFF] = { 4, 6 } } })
local rec = nextSpell()
if rec and rec.spellID == FFF and math.abs(rec.remaining - 4) < 0.01 and rec.duration == 6 then
	report("cd: on-cooldown top spell returned with countdown", true)
else
	report("cd: on-cooldown top spell returned with countdown", false,
		rec and ("got " .. tostring(rec.spellID) .. " remaining=" .. tostring(rec.remaining)) or "got nil")
end

scenario({ form = FORM_CAT, known = { [FFF] = true, [RAKE] = true }, cooldowns = { [FFF] = { 4, 6 } } })
expectSpell("cd: ready lower-priority spell preferred over cooling top spell", nextSpell(), RAKE)

scenario({ known = { [WRATH] = true }, cooldowns = { [WRATH] = { 1.0, 1.5 } } })
local gcdRec = nextSpell()
if gcdRec and gcdRec.spellID == WRATH and gcdRec.remaining == 0 then
	report("gcd: global cooldown does not block suggestion", true)
else
	report("gcd: global cooldown does not block suggestion", false, "gcd leaked into suggestion")
end

-- bear rotation --------------------------------------------------------------

scenario({ form = FORM_BEAR, known = { [DR] = true, [MAUL] = true }, debuffs = { "icon_ff_feral" }, power = 50 })
expectSpell("bear: demoralizing roar before maul", nextSpell(), DR)

scenario({ form = FORM_BEAR, known = { [DR] = true, [MAUL] = true }, debuffs = { "icon_ff_feral", "icon_dr" }, power = 50 })
expectSpell("bear: maul when roar debuff up and rage enough", nextSpell(), MAUL)

scenario({ form = FORM_BEAR, known = { [MAUL] = true }, debuffs = { "icon_ff_feral", "icon_dr" }, power = 5 })
expectNil("bear: nothing when rage too low", nextSpell())

scenario({ form = FORM_BEAR, known = { [SWIPE] = true }, debuffs = { "icon_ff_feral", "icon_dr" }, power = 40 })
expectSpell("bear: swipe filler when maul unknown", nextSpell(), SWIPE)

-- summary --------------------------------------------------------------------

print(string.format("%d passed, %d failed", passed, failed))
if failed > 0 then
	error("TESTS FAILED")
end