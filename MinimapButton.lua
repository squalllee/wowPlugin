local addonName, ns = ...

ns.MinimapButton = {}
local MB = ns.MinimapButton

MB.DEFAULT_ANGLE = 225
-- The ring sits just outside the minimap circle, so the radius is half the
-- width plus the ring offset (not minus, which would clip the circle).
local RADIUS_OFFSET = 10
local ICON = "Interface\\Icons\\Spell_Nature_WispHeal"
local BORDER = "Interface\\Minimap\\MiniMap-TrackingBorder"
local HIGHLIGHT = "Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight"

local button
local isDragging = false
-- Clicks can arrive right after a drag ends; swallow them for a short grace
-- window on top of the flag (event order differs between drag implementations).
local lastDragEnd = 0
local DRAG_CLICK_GRACE = 0.25

-- Angle on the minimap circle in degrees: 0 = east, counter-clockwise.
function MB.ComputeAngle(dx, dy)
	local deg = math.deg(math.atan2(dy, dx))
	if deg < 0 then deg = deg + 360 end
	return deg
end

local function UpdatePosition()
	local db = ns.db
	if not button or not db then return end
	local angle = tonumber(db.minimapAngle) or MB.DEFAULT_ANGLE
	local radius = (Minimap:GetWidth() / 2) + RADIUS_OFFSET
	button:ClearAllPoints()
	button:SetPoint("CENTER", Minimap, "CENTER",
		math.cos(math.rad(angle)) * radius, math.sin(math.rad(angle)) * radius)
end

-- Runs every frame while the button is being dragged along the ring.
local function TrackCursor()
	local db = ns.db
	if not db then return end
	local scale = Minimap:GetEffectiveScale()
	if not scale or scale == 0 then scale = 1 end
	local mx, my = Minimap:GetCenter()
	if not mx or not my then return end
	local cx, cy = GetCursorPosition()
	local dx, dy = cx / scale - mx, cy / scale - my
	if dx == 0 and dy == 0 then return end
	db.minimapAngle = MB.ComputeAngle(dx, dy)
	UpdatePosition()
end

function MB:Create()
	if button then
		UpdatePosition()
		return
	end

	button = CreateFrame("Button", "WowPluginMinimapButton", Minimap)
	button:SetSize(31, 31)
	-- MEDIUM keeps the button below character/bag windows; level 8 sits
	-- above the default minimap blend layers.
	button:SetFrameStrata("MEDIUM")
	button:SetFrameLevel(8)
	button:RegisterForDrag("LeftButton")
	button:RegisterForClicks("LeftButtonUp", "RightButtonUp")

	local icon = button:CreateTexture(nil, "ARTWORK")
	-- Smaller than the button so the corners stay inside the circular border.
	icon:SetSize(20, 20)
	icon:SetPoint("CENTER")
	icon:SetTexture(ICON)
	local border = button:CreateTexture(nil, "OVERLAY")
	border:SetSize(52, 52)
	border:SetTexture(BORDER)
	-- The tracking border texture anchors from its top-left corner, zero offset.
	border:SetPoint("TOPLEFT", button, "TOPLEFT", 0, 0)

	button:SetHighlightTexture(HIGHLIGHT)

	button:SetScript("OnDragStart", function(self)
		isDragging = true
		self:SetScript("OnUpdate", TrackCursor)
	end)
	button:SetScript("OnDragStop", function(self)
		self:SetScript("OnUpdate", nil)
		isDragging = false
		lastDragEnd = GetTime()
	end)
	-- A drag that leaves the frame hidden must not keep running OnUpdate.
	button:SetScript("OnHide", function(self)
		self:SetScript("OnUpdate", nil)
		isDragging = false
	end)
	button:SetScript("OnClick", function(self, mouseButton)
		if isDragging or (GetTime() - lastDragEnd) < DRAG_CLICK_GRACE then
			isDragging = false
			return
		end
		local db = ns.db
		if not db then return end
		if mouseButton == "LeftButton" then
			ns.UI:ToggleConfig()
		else
			ns.UI:SetLocked(not db.locked)
		end
	end)
	button:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_LEFT")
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