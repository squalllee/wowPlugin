local addonName, ns = ...

ns.UI = {}
local UI = ns.UI

local DEFAULT_SCALE = 1.0
local MIN_SCALE = 0.5
local MAX_SCALE = 2.0
local PLACEHOLDER_ICON = "Interface\\Icons\\INV_Misc_QuestionMark"

local frame
local iconTex
local cooldown
local countText
local countingDown = false

local handle
local configFrame
local slider
local scaleLabel
local lockButton
local resetButton

local function formatScaleLabel(v)
	return string.format("圖示大小：%.2fx", v)
end

function UI:IsCountingDown()
	return countingDown
end

function UI:Create()
	if frame then return end

	frame = CreateFrame("Frame", "WowPluginRotationFrame", UIParent)
	frame:SetSize(48, 48)
	frame:SetMovable(true)
	frame:SetClampedToScreen(true)
	frame:EnableMouse(true)
	frame:RegisterForDrag("LeftButton")
	frame:SetFrameStrata("HIGH")
	frame:SetScript("OnDragStart", function(self)
		if ns.db and ns.db.locked then return end
		self:StartMoving()
	end)
	frame:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
		local db = ns.db
		if db then
			local point, _, relPoint, x, y = self:GetPoint()
			db.point, db.relPoint, db.x, db.y = point, relPoint, x, y
		end
	end)

	iconTex = frame:CreateTexture(nil, "ARTWORK")
	iconTex:SetAllPoints()

	cooldown = CreateFrame("Cooldown", nil, frame, "CooldownFrameTemplate")
	cooldown:SetAllPoints()
	cooldown:SetHideCountdownNumbers(true)

	countText = frame:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
	countText:SetPoint("CENTER", frame, "CENTER")
	countText:SetShadowOffset(1, -1)
	countText:SetTextColor(1, 1, 1)

	-- Right-click on the rotation frame opens the config while unlocked.
	frame:RegisterForClicks("RightButtonUp")
	frame:SetScript("OnClick", function()
		if ns.db and not ns.db.locked then UI:ToggleConfig() end
	end)

	-- Resize handle at the bottom-right corner, shown only while unlocked.
	handle = CreateFrame("Frame", "WowPluginScaleHandle", frame)
	handle:SetSize(16, 16)
	handle:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 2, -2)
	handle:EnableMouse(true)
	handle:RegisterForDrag("LeftButton")
	handle:SetFrameStrata("HIGH")
	local handleTex = handle:CreateTexture(nil, "ARTWORK")
	handleTex:SetAllPoints()
	handleTex:SetTexture(PLACEHOLDER_ICON)

	local dragStartX, dragStartY, dragStartScale
	handle:SetScript("OnDragStart", function(self)
		local uiScale = frame:GetEffectiveScale()
		dragStartX, dragStartY = GetCursorPosition()
		dragStartX, dragStartY = dragStartX / uiScale, dragStartY / uiScale
		dragStartScale = (ns.db and ns.db.scale) or DEFAULT_SCALE
		self:SetScript("OnUpdate", function()
			local cx, cy = GetCursorPosition()
			-- Dragging right/down (outward from the corner) grows the icons.
			local delta = ((cx / uiScale - dragStartX) + (cy / uiScale - dragStartY)) / 200
			UI:SetIconScale(dragStartScale + delta)
		end)
	end)
	handle:SetScript("OnDragStop", function(self)
		self:SetScript("OnUpdate", nil)
	end)

	-- Config window: scale slider, lock toggle and reset buttons.
	configFrame = CreateFrame("Frame", "WowPluginConfigFrame", UIParent)
	configFrame:SetSize(280, 200)
	configFrame:SetPoint("CENTER", UIParent, "CENTER")
	configFrame:SetMovable(true)
	configFrame:SetClampedToScreen(true)
	configFrame:EnableMouse(true)
	configFrame:RegisterForDrag("LeftButton")
	configFrame:SetFrameStrata("DIALOG")
	configFrame:SetScript("OnDragStart", function(self)
		self:StartMoving()
	end)
	configFrame:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
	end)

	local title = configFrame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	title:SetPoint("TOP", configFrame, "TOP", 0, -14)
	title:SetText("wowPlugin 設定")

	local close = CreateFrame("Button", nil, configFrame, "UIPanelCloseButton")
	close:SetPoint("TOPRIGHT", configFrame, "TOPRIGHT", -16, -16)

	slider = CreateFrame("Slider", "WowPluginScaleSlider", configFrame, "OptionsSliderTemplate")
	slider:SetPoint("TOP", configFrame, "TOP", 0, -60)
	slider:SetWidth(200)
	slider:SetMinMaxValues(MIN_SCALE, MAX_SCALE)
	slider:SetValueStep(0.05)
	slider:SetObeyStepOnDrag(true)
	slider:SetValue((ns.db and ns.db.scale) or DEFAULT_SCALE)
	slider:SetScript("OnValueChanged", function(self, value)
		UI:SetIconScale(value)
	end)

	scaleLabel = configFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	scaleLabel:SetPoint("TOP", slider, "BOTTOM", 0, -8)
	scaleLabel:SetText(formatScaleLabel((ns.db and ns.db.scale) or DEFAULT_SCALE))

	lockButton = CreateFrame("Button", nil, configFrame, "UIPanelButtonTemplate")
	lockButton:SetSize(120, 24)
	lockButton:SetPoint("TOP", scaleLabel, "BOTTOM", 0, -16)
	lockButton:SetScript("OnClick", function()
		local db = ns.db
		if db then UI:SetLocked(not db.locked) end
	end)

	resetButton = CreateFrame("Button", nil, configFrame, "UIPanelButtonTemplate")
	resetButton:SetSize(120, 24)
	resetButton:SetPoint("TOP", lockButton, "BOTTOM", 0, -8)
	resetButton:SetText("重設位置與大小")
	resetButton:SetScript("OnClick", function()
		local db = ns.db
		if not db then return end
		db.point, db.relPoint, db.x, db.y = "CENTER", "BOTTOM", 0, 200
		db.scale = DEFAULT_SCALE
		ns.MinimapButton:ResetPosition()
		UI:ApplySettings()
	end)

	configFrame:Hide()
	frame:Hide()
end

-- Clamped icon scale applied to the frame, the db and the config UI.
function UI:SetIconScale(value)
	value = tonumber(value)
	if not value then return end
	if value < MIN_SCALE then
		value = MIN_SCALE
	elseif value > MAX_SCALE then
		value = MAX_SCALE
	end
	local db = ns.db
	if db then db.scale = value end
	if frame then frame:SetScale(value) end
	UI:RefreshConfig()
end

function UI:SetLocked(locked)
	local db = ns.db
	if not db then return end
	db.locked = locked and true or false
	UI:ApplySettings()
end

function UI:ToggleConfig()
	if not configFrame then return end
	if configFrame:IsVisible() then
		configFrame:Hide()
	else
		configFrame:Show()
		UI:RefreshConfig()
	end
end

-- Keeps slider, label, lock button and resize handle in sync with the db.
function UI:RefreshConfig()
	local db = ns.db
	local scale = (db and db.scale) or DEFAULT_SCALE
	if handle then
		if db and not db.locked then
			handle:Show()
		else
			handle:Hide()
		end
	end
	if slider then slider:SetValue(scale) end
	if scaleLabel then scaleLabel:SetText(formatScaleLabel(scale)) end
	if lockButton then
		lockButton:SetText((db and db.locked) and "解鎖技能框" or "鎖定技能框")
	end
end

function UI:ApplySettings()
	if not frame then return end
	local db = ns.db
	if not db then return end
	frame:ClearAllPoints()
	frame:SetPoint(db.point or "CENTER", UIParent, db.relPoint or "BOTTOM", db.x or 0, db.y or 200)
	frame:SetScale(db.scale or DEFAULT_SCALE)
	UI:RefreshConfig()
end

function UI:HasAttackableTarget()
	return UnitExists("target")
		and UnitCanAttack("player", "target")
		and not UnitIsDead("target")
end

function UI:IsFrameShown()
	return frame ~= nil and frame:IsVisible()
end

-- rec: { spellID, name, icon, remaining, duration, cdStart } or nil
function UI:Update(rec)
	if not frame then return end
	local db = ns.db

	local hasTarget = UI:HasAttackableTarget()

	-- Shown whenever there is an attackable target; while unlocked it also
	-- stays visible so the frame can always be dragged.
	if hasTarget or (db and not db.locked) then
		frame:Show()
	else
		frame:Hide()
		countingDown = false
		return
	end

	if not hasTarget or not rec then
		-- Fixed placeholder so the frame stays visible and draggable while
		-- unlocked with no valid target or no usable spell.
		iconTex:SetTexture(PLACEHOLDER_ICON)
		CooldownFrame_Set(cooldown, 0, 0, true)
		countText:Hide()
		countingDown = false
		return
	end

	iconTex:SetTexture(rec.icon or PLACEHOLDER_ICON)
	if rec.remaining and rec.remaining > 0 then
		CooldownFrame_Set(cooldown, rec.cdStart, rec.duration, true)
		if rec.remaining >= 10 then
			countText:SetText(string.format("%.0f", rec.remaining))
		else
			countText:SetText(string.format("%.1f", rec.remaining))
		end
		countText:Show()
		countingDown = true
	else
		CooldownFrame_Set(cooldown, 0, 0, true)
		countText:Hide()
		countingDown = false
	end
end

SLASH_WOWROT1 = "/wowrot"
SlashCmdList["WOWROT"] = function(msg)
	local db = ns.db
	if not db then return end
	local cmd, arg = string.match(msg or "", "^%s*(%S+)%s*(.-)$")
	cmd = cmd and string.lower(cmd)

	if cmd == "lock" then
		db.locked = true
	elseif cmd == "unlock" then
		db.locked = false
	elseif cmd == "scale" then
		local scale = tonumber(arg)
		if scale and scale >= 0.5 and scale <= 2.0 then
			db.scale = scale
		else
			print("|cffff2020wowPlugin:|r 縮放範圍為 0.5 ~ 2.0，用法：/wowrot scale 1.2")
			return
		end
	elseif cmd == "shred" then
		local a = string.lower(string.gsub(arg or "", "^%s*(.-)%s*$", "%1"))
		if a == "on" then
			db.shred = true
		elseif a == "off" then
			db.shred = false
		else
			print("|cffff2020wowPlugin:|r 用法：/wowrot shred on | off")
			return
		end
	elseif cmd == "config" then
		UI:ToggleConfig()
		return
	elseif cmd == "reset" then
		db.point, db.relPoint, db.x, db.y = "CENTER", "BOTTOM", 0, 200
		db.scale = DEFAULT_SCALE
		db.locked = false
		db.shred = false
		ns.MinimapButton:ResetPosition()
	elseif not cmd or cmd == "" then
		print("|cffff2020wowPlugin:|r 用法：/wowrot lock | unlock | scale <0.5~2.0> | shred on|off | config | reset")
		return
	else
		print("|cffff2020wowPlugin:|r 未知指令，用法：/wowrot lock | unlock | scale <0.5~2.0> | shred on|off | config | reset")
		return
	end

	UI:ApplySettings()
	UI:Update(ns.Engine:Next())
end