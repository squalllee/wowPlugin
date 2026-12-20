local addonName, ns = ...

ns.UI = {}
local UI = ns.UI

local DEFAULT_SCALE = 1.0
local PLACEHOLDER_ICON = "Interface\\Icons\\INV_Misc_QuestionMark"

local frame
local iconTex
local cooldown
local countText
local countingDown = false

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

	frame:Hide()
end

function UI:ApplySettings()
	if not frame then return end
	local db = ns.db
	if not db then return end
	frame:ClearAllPoints()
	frame:SetPoint(db.point or "CENTER", UIParent, db.relPoint or "BOTTOM", db.x or 0, db.y or 200)
	frame:SetScale(db.scale or DEFAULT_SCALE)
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
	elseif cmd == "reset" then
		db.point, db.relPoint, db.x, db.y = "CENTER", "BOTTOM", 0, 200
		db.scale = DEFAULT_SCALE
		db.locked = false
		db.shred = false
	elseif not cmd or cmd == "" then
		print("|cffff2020wowPlugin:|r 用法：/wowrot lock | unlock | scale <0.5~2.0> | shred on|off | reset")
		return
	else
		print("|cffff2020wowPlugin:|r 未知指令，用法：/wowrot lock | unlock | scale <0.5~2.0> | shred on|off | reset")
		return
	end

	UI:ApplySettings()
	UI:Update(ns.Engine:Next())
end