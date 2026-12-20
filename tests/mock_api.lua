-- fengari (test VM) only exposes 5.3-style math.atan(y, x); WoW 5.1 has
-- math.atan2(y, x). Shim for the test environment only.
if not math.atan2 then
	math.atan2 = math.atan
end

-- Mock Classic Era (1.15.x) WoW API for logic tests. Plain Lua 5.1.
-- Mirrors the 1.15.x API contracts:
--   * GetSpellInfo 4th return = cast time, NOT the power cost
--   * IsSpellKnown accepts numeric spell IDs only (strings error out)
--   * UnitDebuff 1st return = localized name, 7th = source unit
--   * UnitPower replaces the removed UnitRage/UnitEnergy/UnitMana
--   * GetShapeshiftFormID uses the 1.15.x constants (cat 1, travel 3,
--     aquatic 4, bear 5, dire bear 8, owl 31)
--   * GetSpellCooldown returns enabled as the third return value
-- It also provides minimal frame/texture/fontstring mocks so UI.lua and
-- Core.lua can be loaded and exercised in tests.

Mock = {
	time = 100,
	formID = 0,          -- 1.15.x: cat 1, travel 3, aquatic 4, bear 5, dire bear 8, owl 31
	comboPoints = 0,
	targetHP = 1000,
	targetMax = 1000,
	targetExists = true,
	canAttack = true,
	targetDead = false,
	power = 0,
	currentSpellID = nil, -- numeric spell id currently being cast
	known = {},          -- [numeric spell id] = true
	cooldowns = {},      -- [id] = { start, duration, enabled }
	debuffs = {},        -- array of { name = localized aura name, source = unit }
	cAuras = false,      -- when true, expose C_UnitAuras.GetDebuffDataByIndex
	cSpell = false,      -- when true, expose the C_Spell namespace (1.15.x tables)
	prints = {},         -- captured print() output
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
	[779]   = { name = "Swipe",                icon = "icon_swipe",     cost = 20 },
}

function Mock.SetCooldown(id, remaining, duration, enabled)
	Mock.cooldowns[id] = {
		start = Mock.time - (duration - remaining),
		duration = duration,
		enabled = (enabled == nil) and 1 or enabled,
	}
end

-- Sets/clears the C_UnitAuras global according to Mock.cAuras.
function Mock.SyncCUnitAuras()
	if Mock.cAuras then
		C_UnitAuras = {
			GetDebuffDataByIndex = function(unit, i)
				local d = Mock.debuffs[i]
				if not d then return nil end
				return { name = d.name, sourceUnit = d.source or "player" }
			end,
		}
	else
		C_UnitAuras = nil
	end
end

-- Sets/clears the C_Spell global according to Mock.cSpell. 1.15.x returns
-- tables: GetSpellInfo -> { name, iconID, ... }, GetSpellCooldown ->
-- { startTime, duration, isEnabled, modRate }.
function Mock.SyncCSpell()
	if Mock.cSpell then
		C_Spell = {
			GetSpellInfo = function(id)
				local s = Mock.spellInfo[id]
				if not s then return nil end
				return { name = s.name, iconID = s.icon }
			end,
			GetSpellCooldown = function(id)
				local c = Mock.cooldowns[id]
				if not c then
					return { startTime = 0, duration = 0, isEnabled = true, modRate = 1 }
				end
				return {
					startTime = c.start,
					duration = c.duration,
					isEnabled = (c.enabled ~= 0),
					modRate = 1,
				}
			end,
			GetSpellPowerCost = function(id)
				local s = Mock.spellInfo[id]
				if not s or s.cost == nil then return nil end
				return { [1] = { type = 1, cost = s.cost } }
			end,
			IsCurrentSpell = function(id)
				if type(id) ~= "number" then
					error("bad argument #1 to 'IsCurrentSpell' (number expected)")
				end
				return Mock.currentSpellID == id
			end,
		}
	else
		C_Spell = nil
	end
end

function Mock.Reset()
	Mock.time = 100
	Mock.formID = 0
	Mock.comboPoints = 0
	Mock.targetHP = 1000
	Mock.targetMax = 1000
	Mock.targetExists = true
	Mock.canAttack = true
	Mock.targetDead = false
	Mock.power = 0
	Mock.currentSpellID = nil
	Mock.known = {}
	Mock.cooldowns = {}
	Mock.debuffs = {}
	Mock.cAuras = false
	Mock.cSpell = false
	Mock.prints = {}
	Mock.cooldownCalls = {}
	Mock.cursorX, Mock.cursorY = 0, 0
	Mock.tooltip.lines = {}
	Mock.tooltip.shown = false
	Mock.SyncCUnitAuras()
	Mock.SyncCSpell()
end

-- WoW API mocks --------------------------------------------------------------

function GetSpellInfo(id)
	local s = Mock.spellInfo[id]
	if not s then return nil end
	-- 4th return value is the cast time in ms, not the power cost.
	return s.name, nil, s.icon, 1500
end

function IsSpellKnown(x)
	if type(x) ~= "number" then
		error("bad argument #1 to 'IsSpellKnown' (number expected, got string)")
	end
	if Mock.known[x] then return true end
	return false
end

function GetSpellCooldown(id)
	local c = Mock.cooldowns[id]
	if not c then return 0, 0, 1 end
	return c.start, c.duration, c.enabled
end

function GetSpellPowerCost(id)
	local s = Mock.spellInfo[id]
	if not s or s.cost == nil then return nil end
	return { [1] = { type = 1, cost = s.cost } }
end

function GetTime()
	return Mock.time
end

function UnitClass(unit)
	return "Druid", "DRUID"
end

function GetShapeshiftFormID()
	return Mock.formID
end

function UnitPower(unit, powerType)
	return Mock.power
end

function UnitDebuff(unit, i)
	local d = Mock.debuffs[i]
	if not d then return nil end
	return d.name, 12345, 1, nil, 30, Mock.time + 30, d.source or "player", false, nil, nil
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
	return Mock.canAttack
end

function UnitIsDead(unit)
	return Mock.targetDead
end

function GetComboPoints()
	return Mock.comboPoints
end

-- 1.15.x contract: numeric spell ID only; names raise a bad-argument error.
function IsCurrentSpell(x)
	if type(x) ~= "number" then
		error("bad argument #1 to 'IsCurrentSpell' (number expected)")
	end
	return Mock.currentSpellID == x
end

-- Frame mocks for UI.lua / Core.lua -------------------------------------------

Mock.framesByName = {}
Mock.createdFrames = {}
Mock.cooldownCalls = {}
Mock.fontStrings = {}
Mock.lastCreatedFrame = nil
Mock.lastTexture = nil
Mock.lastFontString = nil
Mock.tooltip = { lines = {}, shown = false }

local function newFrame(frameType, name, parent, template)
	local f = {
		__type = frameType,
		__name = name,
		__parent = parent,
		__template = template,
		__scripts = {},
		__events = {},
		__unitEvents = {},
		__shown = false,
		__scale = 1,
		__points = nil,
		__text = nil,
		__value = nil,
	}
	function f:SetSize() end
	function f:SetMovable() end
	function f:SetClampedToScreen() end
	function f:EnableMouse(b) f.__mouse = (b == nil) or b end
	function f:RegisterForDrag() end
	-- 1.15.x: RegisterForClicks/OnClick exist on Button frames only; a
	-- plain Frame calling them throws at runtime.
	function f:RegisterForClicks(...)
		if frameType ~= "Button" then
			error("RegisterForClicks() only exists on Button frames")
		end
		f.__clicks = { ... }
	end
	function f:SetFrameStrata(s) f.__strata = s end
	function f:SetOrientation(o) f.__orientation = o end
	function f:SetText(s) f.__text = s end
	function f:SetWidth() end
	function f:GetEffectiveScale() return 1 end
	function f:SetHighlightTexture()
		if frameType ~= "Button" then
			error("SetHighlightTexture() only exists on Button frames")
		end
	end
	function f:SetFrameLevel(l) f.__level = l end
	function f:GetFrameLevel() return f.__level or 0 end
	-- SetBackdrop/SetBackdropColor only exist on frames created with the
	-- BackdropTemplate; calling them on a bare frame throws at runtime.
	function f:SetBackdrop(t)
		if template ~= "BackdropTemplate" then
			error("SetBackdrop() requires the BackdropTemplate template")
		end
		f.__backdrop = t
	end
	function f:SetBackdropColor(...)
		if template ~= "BackdropTemplate" then
			error("SetBackdropColor() requires the BackdropTemplate template")
		end
	end
	function f:SetThumbTexture() end
	function f:SetMinMaxValues(min, max) f.__min, f.__max = min, max end
	function f:SetValueStep(step) f.__step = step end
	function f:SetObeyStepOnDrag(b) f.__obey = b end
	function f:SetValue(v)
		f.__value = v
		-- Real sliders fire OnValueChanged synchronously on SetValue,
		-- with userInput == false (programmatic change).
		if frameType == "Slider" and f.__scripts.OnValueChanged then
			f.__scripts.OnValueChanged(f, v, false)
		end
	end
	function f:GetValue() return f.__value end
	function f:SetHideCountdownNumbers() end
	function f:RegisterEvent(e) f.__events[e] = true end
	function f:RegisterUnitEvent(e, ...)
		f.__events[e] = true
		f.__unitEvents[e] = { ... }
	end
	function f:SetScript(scriptName, fn)
		-- OnClick only fires on Button frames; a Frame setting it is a bug.
		if scriptName == "OnClick" and frameType ~= "Button" then
			error("OnClick script only exists on Button frames")
		end
		f.__scripts[scriptName] = fn
	end
	function f:SetPoint(point, parent, relPoint, x, y)
		f.__points = { point = point, relPoint = relPoint, x = x, y = y }
	end
	function f:ClearAllPoints() f.__points = nil end
	function f:SetAllPoints() end
	function f:SetScale(s) f.__scale = s end
	function f:GetPoint()
		local p = f.__points
		if not p then return nil end
		return p.point, nil, p.relPoint, p.x, p.y
	end
	function f:StartMoving() f.__moving = true end
	function f:StopMovingOrSizing() f.__moving = false end
	function f:Show() f.__shown = true end
	function f:Hide() f.__shown = false end
	-- A frame is visible only when it and all mock-frame parents are shown.
	function f:IsVisible()
		local p = f.__parent
		if type(p) == "table" and p.IsVisible and not p:IsVisible() then
			return false
		end
		return f.__shown
	end
	function f:CreateTexture()
		local t = { __texture = nil }
		f.__textures = f.__textures or {}
		f.__textures[#f.__textures + 1] = t
		function t:SetAllPoints() end
		function t:SetSize(w, h) t.__w, t.__h = w, h end
		function t:SetPoint(p, rel, rp, x, y) t.__point, t.__px, t.__py = p, x, y end
		function t:SetTexCoord() end
		-- lastTexture tracks the texture most recently given a texture, so
		-- tests can assert on the frame icon without knowing creation order.
		function t:SetTexture(tex)
			t.__texture = tex
			Mock.lastTexture = t
		end
		return t
	end
	function f:CreateFontString()
		local fs = { __text = nil, __shown = false }
		function fs:SetPoint() end
		function fs:SetShadowOffset() end
		function fs:SetTextColor() end
		-- Same semantics as textures: lastFontString is the fontstring most
		-- recently given text, so tests assert on the countdown text directly.
		function fs:SetText(s)
			fs.__text = s
			Mock.lastFontString = fs
		end
		function fs:Show() fs.__shown = true end
		function fs:Hide() fs.__shown = false end
		Mock.lastFontString = fs
		Mock.fontStrings[#Mock.fontStrings + 1] = fs
		return fs
	end
	if name then Mock.framesByName[name] = f end
	Mock.createdFrames[#Mock.createdFrames + 1] = f
	Mock.lastCreatedFrame = f
	return f
end

-- 1.15.x removed several templates (e.g. OptionsSliderTemplate in 11505);
-- using a removed one throws "Couldn't find inherited node".
local ALLOWED_TEMPLATES = {
	CooldownFrameTemplate = true,
	BackdropTemplate = true,
	UIPanelButtonTemplate = true,
	UIPanelCloseButton = true,
	UISliderTemplate = true,
}

function CreateFrame(frameType, name, parent, template)
	if template and not ALLOWED_TEMPLATES[template] then
		error("Couldn't find inherited node \"" .. template .. "\"")
	end
	return newFrame(frameType, name, parent, template)
end

UIParent = { __type = "Frame", GetEffectiveScale = function() return 1 end }
SlashCmdList = {}

-- Minimap host frame and cursor position for minimap-button tests.
Minimap = {
	GetWidth = function() return 136 end,
	GetCenter = function() return 68, 68 end,
	GetEffectiveScale = function() return 1 end,
	IsVisible = function() return true end,
}
Mock.cursorX, Mock.cursorY = 0, 0
function GetCursorPosition()
	return Mock.cursorX, Mock.cursorY
end

GameTooltip = {
	SetOwner = function() end,
	AddLine = function(_, t)
		Mock.tooltip.lines[#Mock.tooltip.lines + 1] = t
	end,
	Show = function() Mock.tooltip.shown = true end,
	Hide = function() Mock.tooltip.shown = false end,
}

function CooldownFrame_Set(cf, start, duration, merge)
	Mock.cooldownCalls[#Mock.cooldownCalls + 1] = { start = start, duration = duration }
end

Mock.rawPrint = print
print = function(...)
	local args = { ... }
	Mock.prints[#Mock.prints + 1] = args[1]
end