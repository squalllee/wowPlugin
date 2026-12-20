-- Logic tests for the wowPlugin rotation engine and UI/Core (plain Lua 5.1,
-- no WoW API). Run from the repository root:  lua tests/run_tests.lua
-- (or: node tests/run_fengari.js when no Lua interpreter is installed)

assert(loadfile("tests/mock_api.lua"))()

local rawPrint = Mock.rawPrint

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

-- GetShapeshiftFormID() constants in Classic Era 1.15.x
local FORM_CAT, FORM_BEAR, FORM_DIRE_BEAR = 1, 5, 8
local FORM_TRAVEL, FORM_OWL = 3, 31

local passed, failed = 0, 0
local function report(name, ok, msg)
	if ok then
		passed = passed + 1
		rawPrint("ok   " .. name)
	else
		failed = failed + 1
		rawPrint("FAIL " .. name .. ": " .. (msg or ""))
	end
end

local function debuff(name, source)
	return { name = name, source = source or "player" }
end

local function scenario(t)
	Mock.Reset()
	if t.form then Mock.formID = t.form end
	if t.cp then Mock.comboPoints = t.cp end
	if t.hp then Mock.targetHP = t.hp end
	if t.power then Mock.power = t.power end
	if t.currentSpell then Mock.currentSpell = t.currentSpell end
	if t.known then Mock.known = t.known end
	if t.debuffs then Mock.debuffs = t.debuffs end
	if t.cAuras then Mock.cAuras = true Mock.SyncCUnitAuras() end
	ns.db = t.db
	if t.cooldowns then
		for id, c in pairs(t.cooldowns) do Mock.SetCooldown(id, c[1], c[2], c[3]) end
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

scenario({ known = { [FF] = true, [MF] = true }, debuffs = { debuff("Faerie Fire") } })
expectSpell("caster: moonfire when faerie fire debuff up", nextSpell(), MF)

scenario({ known = { [MF] = true, [SF] = true, [WRATH] = true }, debuffs = { debuff("Moonfire") } })
expectSpell("caster: starfire when moonfire debuff up", nextSpell(), SF)

scenario({ known = { [WRATH] = true } })
expectSpell("caster: wrath as only option", nextSpell(), WRATH)

scenario({ known = { [IS] = true, [MF] = true } })
expectSpell("caster: insect swarm before moonfire", nextSpell(), IS)

scenario({ known = { [MF] = true }, debuffs = { debuff("Insect Swarm") } })
expectSpell("caster: moonfire when insect swarm debuff up", nextSpell(), MF)

scenario({ known = { [MF] = true }, level = 5 })
expectSpell("caster: unknown spells skipped at low level", nextSpell(), MF)

-- form mapping (1.15.x constants)

scenario({ form = FORM_TRAVEL, known = { [WRATH] = true } })
expectSpell("travel form uses caster rotation", nextSpell(), WRATH)

scenario({ form = FORM_OWL, known = { [WRATH] = true } })
expectSpell("owl form uses caster rotation", nextSpell(), WRATH)

scenario({ form = FORM_DIRE_BEAR, known = { [DR] = true } })
expectSpell("dire bear form uses bear rotation", nextSpell(), DR)

-- debuff matching

scenario({ cAuras = true, known = { [FF] = true, [MF] = true }, debuffs = { debuff("Faerie Fire") } })
expectSpell("debuffs: C_UnitAuras path matched by name", nextSpell(), MF)

scenario({ known = { [FF] = true, [MF] = true }, debuffs = { debuff("Faerie Fire", "Other Druid") } })
expectSpell("debuffs: other player's aura does not count", nextSpell(), FF)

scenario({ known = { [FF] = true } })
report("debuffs: IsKnown rejects string ids safely", ns.State:IsKnown("Faerie Fire") == false)

-- cat rotation ---------------------------------------------------------------

scenario({ form = FORM_CAT, known = { [FFF] = true, [FB] = true, [RAKE] = true, [CLAW] = true } })
expectSpell("cat: faerie fire (feral) first", nextSpell(), FFF)

scenario({ form = FORM_CAT, known = { [FB] = true, [RIP] = true }, debuffs = { debuff("Faerie Fire") }, cp = 4 })
expectSpell("cat: rip at 4 combo points", nextSpell(), RIP)

scenario({ form = FORM_CAT, known = { [FB] = true, [RIP] = true }, debuffs = { debuff("Faerie Fire") }, cp = 5 })
expectSpell("cat: rip preferred over bite at 5cp on healthy target", nextSpell(), RIP)

scenario({ form = FORM_CAT, known = { [FB] = true, [RIP] = true }, debuffs = { debuff("Faerie Fire"), debuff("Rip") }, cp = 5 })
expectSpell("cat: ferocious bite at 5 combo points when rip up", nextSpell(), FB)

scenario({ form = FORM_CAT, known = { [FB] = true }, debuffs = { debuff("Faerie Fire") }, cp = 3, hp = 200 })
expectSpell("cat: ferocious bite execute at 3cp <= 25% hp", nextSpell(), FB)

scenario({ form = FORM_CAT, known = { [RIP] = true }, debuffs = { debuff("Faerie Fire"), debuff("Rip") }, cp = 4 })
expectNil("cat: rip not refreshed while debuff up", nextSpell())

scenario({ form = FORM_CAT, known = { [RAKE] = true, [CLAW] = true }, debuffs = { debuff("Faerie Fire"), debuff("Rake") } })
expectSpell("cat: claw filler when rake debuff up", nextSpell(), CLAW)

scenario({ form = FORM_CAT, known = { [SHRED] = true, [CLAW] = true }, debuffs = { debuff("Faerie Fire"), debuff("Rake") } })
expectSpell("cat: shred off by default, claw fills", nextSpell(), CLAW)

scenario({ form = FORM_CAT, db = { shred = true }, known = { [SHRED] = true, [CLAW] = true }, debuffs = { debuff("Faerie Fire"), debuff("Rake") } })
expectSpell("cat: shred preferred when enabled", nextSpell(), SHRED)

scenario({ form = FORM_CAT, known = { [CLAW] = true } })
expectSpell("cat: claw when nothing else known", nextSpell(), CLAW)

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

scenario({ known = { [WRATH] = true }, cooldowns = { [WRATH] = { 1, 10, 0 } } })
local disRec = nextSpell()
if disRec and disRec.spellID == WRATH and disRec.remaining == 0 then
	report("cd: disabled spell (enabled == 0) treated as ready", true)
else
	report("cd: disabled spell (enabled == 0) treated as ready", false, "unexpected result")
end

-- bear rotation --------------------------------------------------------------

scenario({ form = FORM_BEAR, known = { [DR] = true, [MAUL] = true }, debuffs = { debuff("Faerie Fire") }, power = 50 })
expectSpell("bear: demoralizing roar before maul", nextSpell(), DR)

scenario({ form = FORM_BEAR, known = { [DR] = true, [MAUL] = true }, debuffs = { debuff("Faerie Fire"), debuff("Demoralizing Roar") }, power = 50 })
expectSpell("bear: maul when roar debuff up and rage enough", nextSpell(), MAUL)

scenario({ form = FORM_BEAR, known = { [MAUL] = true }, debuffs = { debuff("Faerie Fire"), debuff("Demoralizing Roar") }, power = 5 })
expectNil("bear: nothing when rage too low", nextSpell())

scenario({ form = FORM_BEAR, known = { [SWIPE] = true }, debuffs = { debuff("Faerie Fire"), debuff("Demoralizing Roar") }, power = 40 })
expectSpell("bear: swipe filler when maul unknown", nextSpell(), SWIPE)

scenario({ form = FORM_BEAR, known = { [MAUL] = true, [SWIPE] = true }, debuffs = { debuff("Faerie Fire"), debuff("Demoralizing Roar") }, power = 40, currentSpell = "Maul" })
expectSpell("bear: swipe while maul queued with ample rage", nextSpell(), SWIPE)

scenario({ form = FORM_BEAR, known = { [MAUL] = true, [SWIPE] = true }, debuffs = { debuff("Faerie Fire"), debuff("Demoralizing Roar") }, power = 40 })
expectSpell("bear: maul not queued stays preferred", nextSpell(), MAUL)

-- UI / Core integration ------------------------------------------------------

add("UI.lua")
add("Core.lua")
local coreFrame = Mock.lastCreatedFrame

Mock.Reset()
Mock.targetExists = true
coreFrame.__scripts.OnEvent(coreFrame, "ADDON_LOADED", "wowPlugin")

local rotFrame = Mock.framesByName["WowPluginRotationFrame"]
report("core: addon loaded creates frame", rotFrame ~= nil)
report("core: db defaults", ns.db ~= nil
	and ns.db.scale == 1.0 and ns.db.locked == false and ns.db.shred == false
	and ns.db.point == "CENTER" and ns.db.relPoint == "BOTTOM" and ns.db.x == 0 and ns.db.y == 200)
report("core: unit-filtered events registered", coreFrame.__unitEvents["UNIT_AURA"] ~= nil
	and coreFrame.__unitEvents["UNIT_AURA"][1] == "player" and coreFrame.__unitEvents["UNIT_AURA"][2] == "target"
	and coreFrame.__unitEvents["UNIT_POWER_UPDATE"][2] == "target"
	and coreFrame.__unitEvents["UNIT_COMBO_POINTS"] ~= nil
	and coreFrame.__events["PLAYER_REGEN_DISABLED"] == nil)
report("ui: placeholder icon shown when no suggestion", rotFrame.__shown and Mock.lastTexture.__texture == "INV_Misc_QuestionMark")

-- slash commands
SlashCmdList["WOWROT"]("lock")
report("slash: lock", ns.db.locked == true)
SlashCmdList["WOWROT"]("unlock")
report("slash: unlock", ns.db.locked == false)
SlashCmdList["WOWROT"]("scale 1.5")
report("slash: scale valid", ns.db.scale == 1.5 and rotFrame.__scale == 1.5)
Mock.prints = {}
SlashCmdList["WOWROT"]("scale abc")
report("slash: scale invalid prints and keeps value", ns.db.scale == 1.5 and #Mock.prints == 1)
SlashCmdList["WOWROT"]("scale 3")
report("slash: scale out of range rejected", ns.db.scale == 1.5)
SlashCmdList["WOWROT"]("shred on")
report("slash: shred on", ns.db.shred == true)
Mock.prints = {}
SlashCmdList["WOWROT"]("shred")
report("slash: shred usage printed, value kept", ns.db.shred == true and #Mock.prints == 1)
SlashCmdList["WOWROT"]("shred off")
report("slash: shred off", ns.db.shred == false)
Mock.prints = {}
SlashCmdList["WOWROT"]("badcmd")
report("slash: unknown command prints usage", #Mock.prints == 1)
Mock.prints = {}
SlashCmdList["WOWROT"]("")
report("slash: empty command prints usage", #Mock.prints == 1)

ns.db.x = 50
SlashCmdList["WOWROT"]("lock")
report("ui: ApplySettings uses db position", rotFrame.__points ~= nil
	and rotFrame.__points.point == "CENTER" and rotFrame.__points.x == 50)
SlashCmdList["WOWROT"]("reset")
report("slash: reset restores defaults", ns.db.scale == 1.0 and ns.db.locked == false
	and ns.db.shred == false and ns.db.x == 0)

ns.db.locked = true
rotFrame.__scripts.OnDragStart(rotFrame)
report("ui: drag blocked while locked", rotFrame.__moving == nil)
ns.db.locked = false
rotFrame.__scripts.OnDragStart(rotFrame)
report("ui: drag allowed while unlocked", rotFrame.__moving == true)
rotFrame.__moving = nil

-- events
Mock.formID = FORM_CAT
Mock.known = { [CLAW] = true }
local calls = #Mock.cooldownCalls
coreFrame.__scripts.OnEvent(coreFrame, "UPDATE_SHAPESHIFT_FORM")
report("core: form change updates immediately", #Mock.cooldownCalls == calls + 1
	and Mock.lastTexture.__texture == "icon_claw")

Mock.formID = 0
Mock.known = { [WRATH] = true }
calls = #Mock.cooldownCalls
coreFrame.__scripts.OnEvent(coreFrame, "UNIT_SPELLCAST_SUCCEEDED", "player", "Druid", "Wrath")
report("core: player cast updates immediately", #Mock.cooldownCalls == calls + 1
	and Mock.lastTexture.__texture == "icon_wrath")
calls = #Mock.cooldownCalls
coreFrame.__scripts.OnEvent(coreFrame, "UNIT_SPELLCAST_SUCCEEDED", "party1", "Druid", "Wrath")
report("core: other unit cast ignored", #Mock.cooldownCalls == calls)

coreFrame.__scripts.OnEvent(coreFrame, "SPELL_UPDATE_COOLDOWN")
calls = #Mock.cooldownCalls
coreFrame.__scripts.OnUpdate(coreFrame, 0.001)
report("core: dirty event updates on next OnUpdate", #Mock.cooldownCalls == calls + 1)
calls = #Mock.cooldownCalls
coreFrame.__scripts.OnUpdate(coreFrame, 0.05)
report("core: throttled below interval", #Mock.cooldownCalls == calls)
coreFrame.__scripts.OnUpdate(coreFrame, 0.06)
report("core: update at interval", #Mock.cooldownCalls == calls + 1)

Mock.formID = FORM_CAT
Mock.known = { [FFF] = true }
Mock.SetCooldown(FFF, 4, 6)
coreFrame.__scripts.OnEvent(coreFrame, "UPDATE_SHAPESHIFT_FORM")
local lastCd = Mock.cooldownCalls[#Mock.cooldownCalls]
report("ui: cooldown sweep set", lastCd ~= nil and lastCd.duration == 6 and lastCd.start == 98)
report("ui: countdown text", Mock.lastFontString.__text == "4.0" and Mock.lastFontString.__shown)

ns.db.locked = true
Mock.targetExists = false
coreFrame.__scripts.OnEvent(coreFrame, "PLAYER_TARGET_CHANGED")
coreFrame.__scripts.OnUpdate(coreFrame, 0.2)
report("ui: hidden when locked and no target", rotFrame.__shown == false)

Mock.targetExists = true
Mock.canAttack = false
coreFrame.__scripts.OnEvent(coreFrame, "PLAYER_TARGET_CHANGED")
coreFrame.__scripts.OnUpdate(coreFrame, 0.2)
report("ui: hidden when locked and target not attackable", rotFrame.__shown == false)

Mock.canAttack = true
Mock.targetDead = true
coreFrame.__scripts.OnEvent(coreFrame, "PLAYER_TARGET_CHANGED")
coreFrame.__scripts.OnUpdate(coreFrame, 0.2)
report("ui: hidden when locked and target dead", rotFrame.__shown == false)

Mock.targetDead = false
ns.db.locked = false
coreFrame.__scripts.OnEvent(coreFrame, "PLAYER_TARGET_CHANGED")
coreFrame.__scripts.OnUpdate(coreFrame, 0.2)
report("ui: shown while unlocked with no valid target", rotFrame.__shown == true)

-- summary --------------------------------------------------------------------

rawPrint(string.format("%d passed, %d failed", passed, failed))
if failed > 0 then
	error("TESTS FAILED")
end