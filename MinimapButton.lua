local addonName, ns = ...

ns.MinimapButton = {}
local MB = ns.MinimapButton

MB.DEFAULT_ANGLE = 225
local RADIUS_INSET = 10
local ICON = "Interface\\Icons\\Spell_Nature_WispHeal"
local BORDER = "Interface\\Minimap\\MiniMap-TrackingBorder"
local HIGHLIGHT = "Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight"

local button

-- Angle on the minimap circle in degrees: 0 = east, counter-clockwise.
function MB.ComputeAngle(dx, dy)
	local deg = math.deg(math.atan2(dy, dx))
	if deg < 0 then deg = deg + 360 end
	return deg
end

local function UpdatePosition()
	local db = ns.db
	if not button or not db then return end
	local angle = math.rad(db.minimapAngle or MB.DEFAULT_ANGLE)
	local radius = (Minimap:GetWidth() / 2) - RADIUS_INSET
	button:ClearAllPoints()
	button:SetPoint("CENTER", Minimap, "CENTER",
		math.cos(angle) * radius, math.sin(angle) * radius)
end

-- Runs every frame while the button is being dragged along the ring.
local function TrackCursor()
	local db = ns.db
	if not db then return end
	local scale = Minimap:GetEffectiveScale()
	local cx, cy = GetCursorPosition()
	local mx, my = Minimap:GetCenter()
	local dx, dy = cx / scale - mx, cy / scale - my
	if dx == 0 and dy == 0 then return end
	db.minimapAngle = MB.ComputeAngle(dx, dy)
	UpdatePosition()
end

function MB:Create()
	if button then return end

	button = CreateFrame("Button", "WowPluginMinimapButton", Minimap)
	button:SetSize(31, 31)
	button:RegisterForDrag("LeftButton")
	button:RegisterForClicks("LeftButtonUp", "RightButtonUp")

	local icon = button:CreateTexture(nil, "ARTWORK")
	icon:SetAllPoints()
	icon:SetTexture(ICON)
	local border = button:CreateTexture(nil, "OVERLAY")
	border:SetSize(52, 52)
	border:SetTexture(BORDER)
	border:SetPoint("CENTER")

	button:SetHighlightTexture(HIGHLIGHT)

	button:SetScript("OnDragStart", function(self)
		self:SetScript("OnUpdate", TrackCursor)
	end)
	button:SetScript("OnDragStop", function(self)
		self:SetScript("OnUpdate", nil)
	end)
	button:SetScript("OnClick", function(self, mouseButton)
		local db = ns.db
		if not db then return end
		if mouseButton == "LeftButton" then
			ns.UI:ToggleConfig()
		else
			ns.UI:SetLocked(not db.locked)
		end
	end)
	button:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:AddLine("wowPlugin")
		GameTooltip:AddLine("左鍵：開啟設定")
		GameTooltip:AddLine("右鍵：鎖定/解鎖技能框")
		GameTooltip:AddLine("拖曳：移動按鈕")
		GameTooltip:Show()
	end)
	button:SetScript("OnLeave", function()
		GameTooltip:Hide()
	end)

	UpdatePosition()
end

-- Resets the stored angle to the default and repositions the button.
function MB:ResetPosition()
	local db = ns.db
	if not db then return end
	db.minimapAngle = MB.DEFAULT_ANGLE
	UpdatePosition()
end