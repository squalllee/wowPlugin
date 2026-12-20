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
	if t.currentSpell then Mock.currentSpellID = t.currentSpell end
	if t.known then Mock.known = t.known end
	if t.debuffs then Mock.debuffs = t.debuffs end
	if t.cAuras then Mock.cAuras = true Mock.SyncCUnitAuras() end
	if t.cSpell then Mock.cSpell = true Mock.SyncCSpell() end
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

scenario({ known = { [MF] = true, [WRATH] = true }, debuffs = { debuff("Moonfire", "Other Druid") } })
expectSpell("debuffs: other player's personal DoT does not count", nextSpell(), MF)

scenario({ known = { [FF] = true, [MF] = true }, debuffs = { debuff("Faerie Fire", "Other Druid") } })
expectSpell("debuffs: teammate shared debuff counts (faerie fire)", nextSpell(), MF)

scenario({ known = { [FF] = true, [MF] = true }, debuffs = { debuff("Faerie Fire (Feral)") } })
expectSpell("debuffs: feral faerie fire name blocks caster faerie fire", nextSpell(), MF)

scenario({ form = FORM_CAT, known = { [FFF] = true, [CLAW] = true }, debuffs = { debuff("Faerie Fire") } })
expectSpell("debuffs: classic faerie fire name blocks feral faerie fire", nextSpell(), CLAW)

scenario({ known = { [FF] = true } })
report("debuffs: IsKnown rejects string ids safely", ns.State:IsKnown("Faerie Fire") == false)

scenario({ currentSpell = MAUL })
report("isCurrentSpell: string id rejected, numeric id matched",
	ns.State:IsCurrentSpell("Maul") == false and ns.State:IsCurrentSpell(MAUL) == true)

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

scenario({ form = FORM_BEAR, known = { [MAUL] = true, [SWIPE] = true }, debuffs = { debuff("Faerie Fire"), debuff("Demoralizing Roar") }, power = 40, currentSpell = MAUL })
expectSpell("bear: swipe while maul queued with ample rage", nextSpell(), SWIPE)

scenario({ form = FORM_BEAR, known = { [MAUL] = true, [SWIPE] = true }, debuffs = { debuff("Faerie Fire"), debuff("Demoralizing Roar") }, power = 40, currentSpell = 8972 })
expectSpell("bear: swipe while higher-rank maul queued (id 8972)", nextSpell(), SWIPE)

scenario({ form = FORM_BEAR, known = { [MAUL] = true, [SWIPE] = true }, debuffs = { debuff("Faerie Fire"), debuff("Demoralizing Roar") }, power = 40 })
expectSpell("bear: maul not queued stays preferred", nextSpell(), MAUL)

scenario({ form = FORM_BEAR, known = { [DR] = true, [MAUL] = true }, debuffs = { debuff("Demoralizing Roar", "FriendlyDruid") }, power = 50 })
expectSpell("bear: teammate shared debuff counts (demoralizing roar)", nextSpell(), MAUL)

-- C_Spell namespace (1.15.x table contracts) ---------------------------------

scenario({ cSpell = true, form = FORM_CAT, known = { [CLAW] = true } })
-- CLAW was queried by earlier legacy tests; drop the module-local cache so
-- this really exercises the C_Spell.GetSpellInfo branch.
ns.State:ClearSpellCache()
local csName, csIcon = ns.State:GetSpellInfo(CLAW)
report("cspell: GetSpellInfo table unpacks name and icon", csName == "Claw" and csIcon == "icon_claw")

scenario({ cSpell = true, form = FORM_CAT, known = { [FFF] = true }, cooldowns = { [FFF] = { 4, 6 } } })
local csRec = nextSpell()
report("cspell: GetSpellCooldown table parsed (countdown kept)",
	csRec ~= nil and csRec.spellID == FFF and math.abs(csRec.remaining - 4) < 0.01 and csRec.duration == 6)

scenario({ cSpell = true, known = { [WRATH] = true }, cooldowns = { [WRATH] = { 1, 10, 0 } } })
local csDis = nextSpell()
report("cspell: isEnabled == false treated as ready", csDis ~= nil and csDis.spellID == WRATH and csDis.remaining == 0)

scenario({ cSpell = true, form = FORM_BEAR, known = { [MAUL] = true }, power = 50 })
expectSpell("cspell: GetSpellPowerCost table read via ipairs", nextSpell(), MAUL)

scenario({ cSpell = true, form = FORM_BEAR, known = { [MAUL] = true, [SWIPE] = true }, debuffs = { debuff("Demoralizing Roar") }, power = 40, currentSpell = 9880 })
expectSpell("cspell: IsCurrentSpell via C_Spell (rank id 9880)", nextSpell(), SWIPE)

-- UI / Core integration ------------------------------------------------------

add("UI.lua")
add("MinimapButton.lua")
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
report("core: unit-filtered events registered",
	#coreFrame.__unitEvents["UNIT_AURA"] == 1 and coreFrame.__unitEvents["UNIT_AURA"][1] == "target"
	and #coreFrame.__unitEvents["UNIT_HEALTH"] == 1 and coreFrame.__unitEvents["UNIT_HEALTH"][1] == "target"
	and #coreFrame.__unitEvents["UNIT_POWER_UPDATE"] == 1 and coreFrame.__unitEvents["UNIT_POWER_UPDATE"][1] == "player"
	and coreFrame.__unitEvents["UNIT_COMBO_POINTS"][1] == "player"
	and coreFrame.__unitEvents["UNIT_SPELLCAST_SUCCEEDED"][1] == "player"
	and coreFrame.__events["PLAYER_REGEN_DISABLED"] == nil)
report("ui: placeholder icon shown when no suggestion", rotFrame.__shown
	and Mock.lastTexture.__texture == "Interface\\Icons\\INV_Misc_QuestionMark")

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
SlashCmdList["WOWROT"]("shred OFF")
report("slash: shred case-insensitive", ns.db.shred == false)
Mock.prints = {}
SlashCmdList["WOWROT"]("shred  on  ")
report("slash: shred trims whitespace", ns.db.shred == true)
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

ns.db.scale = 1.0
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
-- The client only delivers this event for the registered unit (player).
coreFrame.__scripts.OnEvent(coreFrame, "UNIT_SPELLCAST_SUCCEEDED", "Wrath")
report("core: player cast updates immediately", #Mock.cooldownCalls == calls + 1
	and Mock.lastTexture.__texture == "icon_wrath")

coreFrame.__scripts.OnEvent(coreFrame, "SPELL_UPDATE_COOLDOWN")
calls = #Mock.cooldownCalls
coreFrame.__scripts.OnUpdate(coreFrame, 0.05)
report("core: dirty not consumed below interval", #Mock.cooldownCalls == calls)
coreFrame.__scripts.OnUpdate(coreFrame, 0.06)
report("core: dirty consumed at interval", #Mock.cooldownCalls == calls + 1)

Mock.formID = FORM_CAT
Mock.known = { [FFF] = true }
Mock.SetCooldown(FFF, 4, 6)
coreFrame.__scripts.OnEvent(coreFrame, "UPDATE_SHAPESHIFT_FORM")
local lastCd = Mock.cooldownCalls[#Mock.cooldownCalls]
report("ui: cooldown sweep set", lastCd ~= nil and lastCd.duration == 6 and lastCd.start == 98)
report("ui: countdown text", Mock.lastFontString.__text == "4.0" and Mock.lastFontString.__shown)

-- SPELL_UPDATE_COOLDOWN fires only at start/end, so the countdown must keep
-- ticking from the interval alone while IsCountingDown() is true.
Mock.time = 101.5
calls = #Mock.cooldownCalls
coreFrame.__scripts.OnUpdate(coreFrame, 0.1)
report("core: countdown ticks without cooldown events",
	Mock.lastFontString.__text == "2.5" and #Mock.cooldownCalls == calls + 1)
Mock.time = 100

-- Drive UI:Update directly: with no hostile target the throttled OnUpdate
-- path intentionally skips the engine, so visibility is exercised at the
-- unit level here.
local function hiddenWhenLocked(name, setup)
	setup()
	ns.db.locked = false
	ns.UI:Update(ns.Engine:Next())
	local shownWhileUnlocked = rotFrame.__shown
	ns.db.locked = true
	ns.UI:Update(ns.Engine:Next())
	report(name, shownWhileUnlocked and rotFrame.__shown == false)
end

Mock.targetExists = false
hiddenWhenLocked("ui: hidden when locked and no target", function() end)

Mock.targetExists = true
Mock.canAttack = false
hiddenWhenLocked("ui: hidden when locked and target not attackable", function() end)

Mock.canAttack = true
Mock.targetDead = true
hiddenWhenLocked("ui: hidden when locked and target dead", function() end)
Mock.targetDead = false

-- The engine is not queried while the frame is hidden and no hostile target
-- exists, even when a throttled event is pending.
ns.db.locked = true
Mock.targetExists = false
coreFrame.__scripts.OnEvent(coreFrame, "SPELL_UPDATE_COOLDOWN")
local nextCalls = 0
local origNext = ns.Engine.Next
ns.Engine.Next = function(self)
	nextCalls = nextCalls + 1
	return origNext(self)
end
coreFrame.__scripts.OnUpdate(coreFrame, 0.2)
ns.Engine.Next = origNext
report("core: engine not queried while hidden with no target",
	nextCalls == 0 and rotFrame.__shown == false)

-- Unlocked with a non-attackable target: frame stays visible and shows the
-- fixed placeholder even though the engine has a suggestion.
Mock.targetExists = true
Mock.canAttack = false
Mock.formID = FORM_CAT
Mock.known = { [CLAW] = true }
SlashCmdList["WOWROT"]("unlock")
report("ui: placeholder when target not attackable despite suggestion",
	rotFrame.__shown and Mock.lastTexture.__texture == "Interface\\Icons\\INV_Misc_QuestionMark")

Mock.canAttack = true
Mock.targetExists = false
SlashCmdList["WOWROT"]("unlock")
report("ui: shown while unlocked with no valid target", rotFrame.__shown == true)

-- minimap button / config frame / icon scale ----------------------------------

Mock.Reset()
Mock.targetExists = true

local MB = ns.MinimapButton
local mmBtn = Mock.framesByName["WowPluginMinimapButton"]
local cfg = Mock.framesByName["WowPluginConfigFrame"]
local sl = Mock.framesByName["WowPluginScaleSlider"]
local handle = Mock.framesByName["WowPluginScaleHandle"]

report("minimap: button parented to Minimap", mmBtn ~= nil and mmBtn.__parent == Minimap)
report("minimap: angle computation (0/90/180/270/225)",
	MB.ComputeAngle(1, 0) < 0.001 and math.abs(MB.ComputeAngle(0, 1) - 90) < 0.001
	and math.abs(MB.ComputeAngle(-1, 0) - 180) < 0.001
	and math.abs(MB.ComputeAngle(0, -1) - 270) < 0.001
	and math.abs(MB.ComputeAngle(-1, -1) - 225) < 0.001)

-- Drag along the ring: cursor at (18,18) with minimap center (68,68) is 225°.
Mock.cursorX, Mock.cursorY = 18, 18
mmBtn.__scripts.OnDragStart(mmBtn)
mmBtn.__scripts.OnUpdate(mmBtn, 0.01)
mmBtn.__scripts.OnDragStop(mmBtn)
report("minimap: drag stores angle 225", math.abs(ns.db.minimapAngle - 225) < 0.001)
-- The button ring sits outside the minimap circle: width/2 + offset.
local expX = math.cos(math.rad(ns.db.minimapAngle)) * (136 / 2 + 10)
report("minimap: position follows angle",
	mmBtn.__points ~= nil and math.abs(mmBtn.__points.x - expX) < 0.01)

-- Past the post-drag click grace window before clicking.
Mock.time = Mock.time + 1
mmBtn.__scripts.OnClick(mmBtn, "LeftButton")
report("minimap: left click opens config", cfg:IsVisible())
mmBtn.__scripts.OnClick(mmBtn, "LeftButton")
report("minimap: left click closes config", not cfg:IsVisible())

ns.db.locked = false
ns.UI:ApplySettings()
mmBtn.__scripts.OnClick(mmBtn, "RightButton")
report("minimap: right click locks frame, hides handle",
	ns.db.locked == true and not handle:IsVisible())
mmBtn.__scripts.OnClick(mmBtn, "RightButton")
report("minimap: right click unlocks frame, shows handle",
	ns.db.locked == false and handle:IsVisible())

mmBtn.__scripts.OnEnter(mmBtn)
report("minimap: tooltip lines", Mock.tooltip.shown and #Mock.tooltip.lines == 4
	and Mock.tooltip.lines[1] == "wowPlugin")
mmBtn.__scripts.OnLeave()
report("minimap: tooltip hides on leave", not Mock.tooltip.shown)

-- config frame contents
report("config: slider range and step",
	sl.__min == 0.5 and sl.__max == 2.0 and sl.__step == 0.05 and sl.__obey == true)

local function findScaleLabel()
	for _, fs in ipairs(Mock.fontStrings) do
		if fs.__text and string.find(fs.__text, "圖示大小") then return fs end
	end
end
local labelFS = findScaleLabel()
report("config: scale label initialized", labelFS ~= nil and labelFS.__text == "圖示大小：1.00x")

sl.__scripts.OnValueChanged(sl, 1.35, true)
report("config: slider scales frame, db and label",
	ns.db.scale == 1.35 and rotFrame.__scale == 1.35 and labelFS.__text == "圖示大小：1.35x")

ns.UI:SetIconScale(0.1)
report("scale: clamped to 0.5 with slider sync",
	ns.db.scale == 0.5 and sl.__value == 0.5 and rotFrame.__scale == 0.5)
ns.UI:SetIconScale(3)
report("scale: clamped to 2.0 with slider sync",
	ns.db.scale == 2.0 and sl.__value == 2.0 and rotFrame.__scale == 2.0)

local uiButtons = {}
for _, f in ipairs(Mock.createdFrames) do
	if f.__template == "UIPanelButtonTemplate" then uiButtons[#uiButtons + 1] = f end
end
local lockBtn, resetBtn = uiButtons[1], uiButtons[2]
report("config: lock button text follows state", lockBtn.__text == "鎖定技能框")
lockBtn.__scripts.OnClick(lockBtn)
report("config: lock button locks and updates text",
	ns.db.locked == true and lockBtn.__text == "解鎖技能框" and not handle:IsVisible())
lockBtn.__scripts.OnClick(lockBtn)
report("config: lock button unlocks",
	ns.db.locked == false and lockBtn.__text == "鎖定技能框" and handle:IsVisible())

ns.db.x = 50
ns.db.scale = 1.8
ns.db.minimapAngle = 90
resetBtn.__scripts.OnClick(resetBtn)
report("config: reset restores position/scale/angle and syncs slider",
	ns.db.x == 0 and ns.db.scale == 1.0 and ns.db.minimapAngle == 225
	and sl.__value == 1.0 and labelFS.__text == "圖示大小：1.00x")

-- Resize handle drag: cursor Y grows upward, so outward is right + down.
ns.db.scale = 1.0
Mock.cursorX, Mock.cursorY = 0, 0
handle.__scripts.OnDragStart(handle)
Mock.cursorX, Mock.cursorY = 100, -100
handle.__scripts.OnUpdate(handle, 0.01)
handle.__scripts.OnDragStop(handle)
report("handle: outward drag scales up to clamp",
	ns.db.scale == 2.0 and sl.__value == 2.0 and rotFrame.__scale == 2.0)
Mock.cursorX, Mock.cursorY = 0, 0
handle.__scripts.OnDragStart(handle)
Mock.cursorX, Mock.cursorY = -300, 300
handle.__scripts.OnUpdate(handle, 0.01)
handle.__scripts.OnDragStop(handle)
report("handle: inward drag clamps to 0.5", ns.db.scale == 0.5 and sl.__value == 0.5)
ns.UI:SetIconScale(1.0)

SlashCmdList["WOWROT"]("config")
report("slash: config opens", cfg:IsVisible())
SlashCmdList["WOWROT"]("config")
report("slash: config closes", not cfg:IsVisible())
SlashCmdList["WOWROT"]("scale 1.8")
report("slash: scale syncs slider and label",
	ns.db.scale == 1.8 and sl.__value == 1.8 and labelFS.__text == "圖示大小：1.80x")
SlashCmdList["WOWROT"]("reset")
report("slash: reset restores minimap angle and slider",
	ns.db.minimapAngle == 225 and sl.__value == 1.0 and labelFS.__text == "圖示大小：1.00x")

-- /reload restoration: saved values win over defaults.
WowPluginDB = { scale = 1.4, locked = true, minimapAngle = 300,
	point = "CENTER", relPoint = "BOTTOM", x = 10, y = 50 }
coreFrame.__scripts.OnEvent(coreFrame, "ADDON_LOADED", "wowPlugin")
report("reload: db and UI restored from saved values",
	ns.db.scale == 1.4 and ns.db.minimapAngle == 300 and ns.db.locked == true
	and rotFrame.__scale == 1.4 and sl.__value == 1.4)
-- Minimap button sits at the saved angle on the outer ring (78 = 136/2 + 10).
report("reload: minimap button positioned from saved angle",
	mmBtn.__points ~= nil
	and math.abs(mmBtn.__points.x - math.cos(math.rad(300)) * 78) < 0.01)

-- Regression tests for the 1.15.x contract review ----------------------------

-- Mock contracts that must mirror the real client.
report("mock: Frame rejects RegisterForClicks (Button-only)",
	not pcall(function()
		local f = CreateFrame("Frame")
		f:RegisterForClicks("RightButtonUp")
	end))
report("mock: removed OptionsSliderTemplate rejected",
	not pcall(CreateFrame, "Slider", nil, nil, "OptionsSliderTemplate"))
report("frame: rotation frame uses OnMouseUp, not click registration",
	rotFrame.__clicks == nil and rotFrame.__scripts.OnMouseUp ~= nil)
report("config: config frame uses BackdropTemplate",
	cfg.__template == "BackdropTemplate")

-- P0 #1: right-click on the plain frame arrives via OnMouseUp.
ns.db.locked = false
cfg:Hide()
rotFrame.__scripts.OnMouseUp(rotFrame, "RightButton")
report("frame: right mouse opens config when unlocked", cfg:IsVisible())
cfg:Hide()
ns.db.locked = true
rotFrame.__scripts.OnMouseUp(rotFrame, "RightButton")
report("frame: right mouse ignored while locked", not cfg:IsVisible())
ns.db.locked = false

-- P1 #3: programmatic SetValue (userInput == false) must not re-apply.
ns.UI:SetIconScale(1.6)
sl.__scripts.OnValueChanged(sl, 0.9, false)
report("slider: programmatic SetValue ignored (re-entrancy)", ns.db.scale == 1.6)

-- P1 #5: SetLocked refreshes visibility even with no target.
Mock.targetExists = false
ns.UI:SetLocked(true)
report("lock: frame hidden right after SetLocked without target", rotFrame.__shown == false)
ns.UI:SetLocked(false)
report("lock: frame shown right after SetLocked without target", rotFrame.__shown == true)
Mock.targetExists = true

-- P1 #6: hiding mid-drag must stop the OnUpdate trackers.
Mock.cursorX, Mock.cursorY = 0, 0
handle.__scripts.OnDragStart(handle)
report("onhide: handle tracks while dragging", handle.__scripts.OnUpdate ~= nil)
handle.__scripts.OnHide(handle)
report("onhide: hidden handle stops OnUpdate", handle.__scripts.OnUpdate == nil)
mmBtn.__scripts.OnDragStart(mmBtn)
report("onhide: minimap button tracks while dragging", mmBtn.__scripts.OnUpdate ~= nil)
mmBtn.__scripts.OnHide(mmBtn)
report("onhide: hidden minimap button stops OnUpdate", mmBtn.__scripts.OnUpdate == nil)
rotFrame.__scripts.OnDragStart(rotFrame)
rotFrame.__scripts.OnHide(rotFrame)
report("onhide: hidden frame stops moving", rotFrame.__moving == false)

-- P1 #4: stored offsets are visual; ApplySettings divides by the scale so
-- changing the scale does not move the frame.
ns.db.scale = 2.0
ns.db.x = 0
ns.db.y = 200
ns.UI:ApplySettings()
report("scale: offsets divided by scale (no position jump)",
	math.abs(rotFrame.__points.y - 100) < 0.001 and rotFrame.__scale == 2.0)
rotFrame.__points.x, rotFrame.__points.y = 0, 100
rotFrame.__scripts.OnDragStop(rotFrame)
report("drag: stored offsets normalized by scale", math.abs(ns.db.y - 200) < 0.001)

-- P2 #9: garbage saved values are sanitized on load.
WowPluginDB = { scale = 7.5, locked = false, minimapAngle = 100,
	point = "CENTER", relPoint = "BOTTOM", x = 0, y = 200 }
coreFrame.__scripts.OnEvent(coreFrame, "ADDON_LOADED", "wowPlugin")
report("reload: out-of-range saved scale clamped",
	ns.db.scale == 2.0 and rotFrame.__scale == 2.0 and sl.__value == 2.0)
WowPluginDB = { scale = "abc" }
coreFrame.__scripts.OnEvent(coreFrame, "ADDON_LOADED", "wowPlugin")
report("reload: non-numeric saved scale falls back to default",
	ns.db.scale == 1.0 and rotFrame.__scale == 1.0)

-- Minimap button: a click right after a drag must be swallowed.
Mock.cursorX, Mock.cursorY = 30, 30
mmBtn.__scripts.OnDragStart(mmBtn)
mmBtn.__scripts.OnUpdate(mmBtn, 0.01)
mmBtn.__scripts.OnDragStop(mmBtn)
local cfgVisBefore = cfg:IsVisible()
mmBtn.__scripts.OnClick(mmBtn, "LeftButton")
report("minimap: click right after drag suppressed", cfg:IsVisible() == cfgVisBefore)
Mock.time = Mock.time + 1
mmBtn.__scripts.OnClick(mmBtn, "LeftButton")
report("minimap: click works again after grace window", cfg:IsVisible() ~= cfgVisBefore)
if cfg:IsVisible() then cfg:Hide() end

-- P1 #7: the close button hides the config frame itself (no HideParentPanel).
local closeBtn
for _, f in ipairs(Mock.createdFrames) do
	if f.__template == "UIPanelCloseButton" then closeBtn = f end
end
cfg:Show()
closeBtn.__scripts.OnClick(closeBtn)
report("config: close button hides config frame", not cfg:IsVisible())

-- Re-review round 2 regressions (Slider template/orientation, mock gaps) -----

report("slider: BackdropTemplate + horizontal + mouse enabled",
	sl.__template == "BackdropTemplate" and sl.__orientation == "HORIZONTAL"
	and sl.__mouse == true)
report("mock: SetBackdrop requires BackdropTemplate",
	not pcall(function()
		local f = CreateFrame("Slider")
		f:SetBackdrop({})
	end))
report("mock: SetScript OnClick is Button-only",
	not pcall(function()
		local f = CreateFrame("Frame")
		f:SetScript("OnClick", function() end)
	end))

local mmTex = mmBtn.__textures
report("minimap: icon 20x20 centered inside the border",
	mmTex ~= nil and mmTex[1].__w == 20 and mmTex[1].__h == 20
	and mmTex[1].__point == "CENTER")
report("minimap: border zero-offset TOPLEFT",
	mmTex ~= nil and mmTex[2].__point == "TOPLEFT"
	and mmTex[2].__px == 0 and mmTex[2].__py == 0)
report("minimap: MEDIUM strata at level 8",
	mmBtn.__strata == "MEDIUM" and mmBtn.__level == 8)

-- summary --------------------------------------------------------------------

rawPrint(string.format("%d passed, %d failed", passed, failed))
if failed > 0 then
	error("TESTS FAILED")
end