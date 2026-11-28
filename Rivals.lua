-- ── SERVICES ──────────────────────────────────────────────
local Players          = game:GetService("Players")
local TweenService     = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local RunService       = game:GetService("RunService")
local Lighting         = game:GetService("Lighting")

local player    = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

-- Clean up any previous instance if re-executed
if type(_G.__FlamerainCleanup) == "function" then
	pcall(_G.__FlamerainCleanup)
end
for _, name in ipairs({ "FlamerainsCheatsGui", "AimbotFovGui" }) do
	local old = playerGui:FindFirstChild(name)
	if old then old:Destroy() end
end

-- ── THEME & STATE ─────────────────────────────────────────
local THEME = {
	bg          = Color3.fromRGB(8, 15, 13),
	bgPanel     = Color3.fromRGB(13, 24, 21),
	bgCard      = Color3.fromRGB(17, 31, 27),
	bgElevated  = Color3.fromRGB(22, 41, 35),
	bgActive    = Color3.fromRGB(24, 56, 46),
	accent      = Color3.fromRGB(0, 255, 178),
	accentDim   = Color3.fromRGB(0, 185, 132),
	accentGlow  = Color3.fromRGB(90, 255, 208),
	danger      = Color3.fromRGB(255, 92, 108),
	warning     = Color3.fromRGB(255, 196, 77),
	text        = Color3.fromRGB(232, 255, 248),
	textDim     = Color3.fromRGB(145, 198, 180),
	textMuted   = Color3.fromRGB(85, 136, 118),
	border      = Color3.fromRGB(0, 150, 112),
	borderDim   = Color3.fromRGB(28, 62, 52),
	sliderTrack = Color3.fromRGB(20, 44, 37),
	sliderFill  = Color3.fromRGB(0, 210, 155),
	sliderKnob  = Color3.fromRGB(225, 255, 246),
	off         = Color3.fromRGB(48, 72, 64),
	onBg        = Color3.fromRGB(12, 48, 38),
	onStroke    = Color3.fromRGB(0, 225, 165),
}

local COLOR_PRESETS = {
	{ name = "Mint",    color = Color3.fromRGB(0, 255, 178) },
	{ name = "Crimson", color = Color3.fromRGB(255, 70, 90) },
	{ name = "Azure",   color = Color3.fromRGB(64, 176, 255) },
	{ name = "Amber",   color = Color3.fromRGB(255, 196, 56) },
	{ name = "Violet",  color = Color3.fromRGB(185, 108, 255) },
	{ name = "White",   color = Color3.fromRGB(245, 250, 255) },
}

local STATE = {
	-- Menu
	menuVisible    = true,
	minimized      = false,
	activeTab      = "client",

	-- Client / Visuals
	rtxEnabled     = false,
	espColor       = Color3.fromRGB(255, 70, 90),
	fovColor       = THEME.accent,
	bgTint         = THEME.bg,

	-- ESP
	espEnabled     = false,
	showNames      = true,
	showHealth     = true,
	showDistance   = true,
	showHighlight  = false,
	showBoxESP     = false,
	espTeamCheck   = false,
	espMaxDist     = 300,

	-- Aimbot
	aimbotEnabled  = false,
	aimbotFov      = 150,
	aimbotSmooth   = 0.15, -- 0 = instant snap, 1 = very smooth
	aimbotMaxDist  = 150,
	aimTeamCheck   = false,
	aimWallCheck   = false,
	aimTargetPart  = "Head", -- "Head" or "HumanoidRootPart"
}

local HAS_MOUSE_MOVE = (typeof(mousemoverel) == "function")

-- ── LIFECYCLE & HELPERS ───────────────────────────────────
local connections     = {}
local playerConns     = {}
local espObjects      = {}
local rtxPartConn     = nil
local origPartProps   = {}
local origLighting    = {
	Technology = Lighting.Technology,
	Brightness = Lighting.Brightness,
}
local isUnloaded      = false

local function trackConn(conn)
	table.insert(connections, conn)
	return conn
end

local function tween(obj, duration, props, style)
	local tw = TweenService:Create(
		obj,
		TweenInfo.new(duration, style or Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		props
	)
	tw:Play()
	return tw
end

local function addCorner(parent, radius)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = parent
	return c
end

local function addStroke(parent, color, thickness, transparency)
	local s = Instance.new("UIStroke")
	s.Color = color
	s.Thickness = thickness or 1
	s.Transparency = transparency or 0
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = parent
	return s
end

local function addPadding(parent, top, right, bottom, left)
	local p = Instance.new("UIPadding")
	p.PaddingTop    = UDim.new(0, top or 0)
	p.PaddingRight  = UDim.new(0, right or top or 0)
	p.PaddingBottom = UDim.new(0, bottom or top or 0)
	p.PaddingLeft   = UDim.new(0, left or right or top or 0)
	p.Parent = parent
	return p
end

local function toHex(c)
	return string.format(
		"#%02X%02X%02X",
		math.round(math.clamp(c.R, 0, 1) * 255),
		math.round(math.clamp(c.G, 0, 1) * 255),
		math.round(math.clamp(c.B, 0, 1) * 255)
	)
end

local function getCamera()
	return workspace.CurrentCamera
end

local function clampWindowPosition(frame, posUDim)
	local cam = getCamera()
	local vp = cam and cam.ViewportSize or Vector2.new(1920, 1080)
	local absSize = frame.AbsoluteSize
	local w = (absSize.X > 0) and absSize.X or 400
	local h = (absSize.Y > 0) and absSize.Y or 54

	local xPx = posUDim.X.Scale * vp.X + posUDim.X.Offset
	local yPx = posUDim.Y.Scale * vp.Y + posUDim.Y.Offset

	xPx = math.clamp(xPx, 8, math.max(8, vp.X - w - 8))
	yPx = math.clamp(yPx, 8, math.max(8, vp.Y - h - 8))
	return UDim2.new(0, xPx, 0, yPx)
end

-- ── SCREEN GUIS ───────────────────────────────────────────
local screenGui = Instance.new("ScreenGui")
screenGui.Name = "FlamerainsCheatsGui"
screenGui.ResetOnSpawn = false
screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
screenGui.Parent = playerGui

local fovGui = Instance.new("ScreenGui")
fovGui.Name = "AimbotFovGui"
fovGui.ResetOnSpawn = false
fovGui.IgnoreGuiInset = true
fovGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
fovGui.Parent = playerGui

local fovCircle = Instance.new("Frame")
fovCircle.Name = "FovCircle"
fovCircle.AnchorPoint = Vector2.new(0.5, 0.5)
fovCircle.BackgroundTransparency = 1
fovCircle.BorderSizePixel = 0
fovCircle.Size = UDim2.new(0, STATE.aimbotFov * 2, 0, STATE.aimbotFov * 2)
fovCircle.Visible = false
fovCircle.ZIndex = 100
fovCircle.Parent = fovGui
addCorner(fovCircle, 999)
local fovStroke = addStroke(fovCircle, STATE.fovColor, 1.5, 0.15)

-- ── MAIN WINDOW ───────────────────────────────────────────
local WINDOW_W = 400
local WINDOW_H = 540
local HEADER_H = 52

local bgBox = Instance.new("Frame")
bgBox.Name = "BgBox"
bgBox.Size = UDim2.new(0, WINDOW_W, 0, WINDOW_H)
bgBox.Position = UDim2.new(0, 24, 0, 64)
bgBox.BackgroundColor3 = THEME.bg
bgBox.BorderSizePixel = 0
bgBox.Active = true
bgBox.ClipsDescendants = true
bgBox.ZIndex = 5
bgBox.Parent = screenGui
addCorner(bgBox, 14)
local bgStroke = addStroke(bgBox, THEME.border, 1.5, 0.25)

-- ── HEADER / DRAG BAR ─────────────────────────────────────
local dragBar = Instance.new("Frame")
dragBar.Name = "Header"
dragBar.Size = UDim2.new(1, 0, 0, HEADER_H)
dragBar.BackgroundColor3 = THEME.bgPanel
dragBar.BorderSizePixel = 0
dragBar.Active = true
dragBar.ZIndex = 8
dragBar.Parent = bgBox

local headerBorder = Instance.new("Frame")
headerBorder.Size = UDim2.new(1, 0, 0, 1)
headerBorder.Position = UDim2.new(0, 0, 1, -1)
headerBorder.BackgroundColor3 = THEME.borderDim
headerBorder.BorderSizePixel = 0
headerBorder.ZIndex = 9
headerBorder.Parent = dragBar

local statusDot = Instance.new("Frame")
statusDot.Size = UDim2.new(0, 8, 0, 8)
statusDot.Position = UDim2.new(0, 16, 0.5, -4)
statusDot.BackgroundColor3 = THEME.accent
statusDot.BorderSizePixel = 0
statusDot.ZIndex = 10
statusDot.Parent = dragBar
addCorner(statusDot, 999)

local brandLabel = Instance.new("TextLabel")
brandLabel.Size = UDim2.new(0, 180, 0, 20)
brandLabel.Position = UDim2.new(0, 32, 0, 9)
brandLabel.BackgroundTransparency = 1
brandLabel.Text = "FLAMERAIN"
brandLabel.TextColor3 = THEME.text
brandLabel.Font = Enum.Font.GothamBold
brandLabel.TextSize = 15
brandLabel.TextXAlignment = Enum.TextXAlignment.Left
brandLabel.ZIndex = 10
brandLabel.Parent = dragBar

local badgeLabel = Instance.new("TextLabel")
badgeLabel.Size = UDim2.new(0, 46, 0, 16)
badgeLabel.Position = UDim2.new(0, 126, 0, 11)
badgeLabel.BackgroundColor3 = THEME.onBg
badgeLabel.BorderSizePixel = 0
badgeLabel.Text = "RIVALS"
badgeLabel.TextColor3 = THEME.accentGlow
badgeLabel.Font = Enum.Font.GothamBold
badgeLabel.TextSize = 9
badgeLabel.ZIndex = 10
badgeLabel.Parent = dragBar
addCorner(badgeLabel, 5)
addStroke(badgeLabel, THEME.border, 1, 0.45)

local subHeaderLabel = Instance.new("TextLabel")
subHeaderLabel.Size = UDim2.new(1, -110, 0, 14)
subHeaderLabel.Position = UDim2.new(0, 32, 0, 30)
subHeaderLabel.BackgroundTransparency = 1
subHeaderLabel.Text = "Drag header or RShift + Arrows · [Ins] Toggle"
subHeaderLabel.TextColor3 = THEME.textMuted
subHeaderLabel.Font = Enum.Font.Gotham
subHeaderLabel.TextSize = 10
subHeaderLabel.TextXAlignment = Enum.TextXAlignment.Left
subHeaderLabel.ZIndex = 10
subHeaderLabel.Parent = dragBar

local function makeHeaderBtn(offsetRight, symbol, hoverColor)
	local btn = Instance.new("TextButton")
	btn.Size = UDim2.new(0, 28, 0, 28)
	btn.Position = UDim2.new(1, offsetRight, 0.5, -14)
	btn.BackgroundColor3 = THEME.bgCard
	btn.BorderSizePixel = 0
	btn.Text = symbol
	btn.TextColor3 = THEME.textDim
	btn.Font = Enum.Font.GothamBold
	btn.TextSize = 13
	btn.AutoButtonColor = false
	btn.ZIndex = 11
	btn.Parent = dragBar
	addCorner(btn, 7)
	addStroke(btn, THEME.borderDim, 1, 0.2)

	btn.MouseEnter:Connect(function()
		tween(btn, 0.12, { BackgroundColor3 = THEME.bgElevated, TextColor3 = hoverColor })
	end)
	btn.MouseLeave:Connect(function()
		tween(btn, 0.12, { BackgroundColor3 = THEME.bgCard, TextColor3 = THEME.textDim })
	end)
	return btn
end

local minimizeBtn = makeHeaderBtn(-70, "—", THEME.accentGlow)
local closeBtn    = makeHeaderBtn(-36, "✕", THEME.danger)

-- ── CONTENT SHELL (HIDDEN WHEN MINIMIZED) ─────────────────
local bodyFrame = Instance.new("Frame")
bodyFrame.Name = "Body"
bodyFrame.Size = UDim2.new(1, 0, 1, -HEADER_H)
bodyFrame.Position = UDim2.new(0, 0, 0, HEADER_H)
bodyFrame.BackgroundTransparency = 1
bodyFrame.ZIndex = 6
bodyFrame.Parent = bgBox

-- ── SEGMENTED TAB BAR ─────────────────────────────────────
local tabBar = Instance.new("Frame")
tabBar.Size = UDim2.new(1, -24, 0, 38)
tabBar.Position = UDim2.new(0, 12, 0, 10)
tabBar.BackgroundColor3 = THEME.bgPanel
tabBar.BorderSizePixel = 0
tabBar.ZIndex = 8
tabBar.Parent = bodyFrame
addCorner(tabBar, 10)
addStroke(tabBar, THEME.borderDim, 1, 0.1)

local tabIndicator = Instance.new("Frame")
tabIndicator.Size = UDim2.new(1 / 3, -6, 1, -6)
tabIndicator.Position = UDim2.new(0, 3, 0, 3)
tabIndicator.BackgroundColor3 = THEME.bgActive
tabIndicator.BorderSizePixel = 0
tabIndicator.ZIndex = 9
tabIndicator.Parent = tabBar
addCorner(tabIndicator, 7)
addStroke(tabIndicator, THEME.border, 1, 0.3)

local tabButtons = {}
local tabPanels  = {}

local TAB_DEFS = {
	{ id = "client", label = "Client" },
	{ id = "esp",    label = "ESP  [L]" },
	{ id = "aim",    label = "Aim  [P]" },
}

for idx, def in ipairs(TAB_DEFS) do
	local btn = Instance.new("TextButton")
	btn.Size = UDim2.new(1 / 3, 0, 1, 0)
	btn.Position = UDim2.new((idx - 1) / 3, 0, 0, 0)
	btn.BackgroundTransparency = 1
	btn.Text = def.label
	btn.TextColor3 = (idx == 1) and THEME.accentGlow or THEME.textDim
	btn.Font = Enum.Font.GothamBold
	btn.TextSize = 12
	btn.ZIndex = 10
	btn.Parent = tabBar
	tabButtons[def.id] = btn

	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = def.id .. "Scroll"
	scroll.Size = UDim2.new(1, -16, 1, -94)
	scroll.Position = UDim2.new(0, 8, 0, 56)
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.ScrollBarThickness = 4
	scroll.ScrollBarImageColor3 = THEME.accentDim
	scroll.CanvasSize = UDim2.new(0, 0, 0, 0)
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.Visible = (idx == 1)
	scroll.ZIndex = 6
	scroll.Parent = bodyFrame
	addPadding(scroll, 2, 6, 10, 4)

	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 10)
	layout.Parent = scroll

	tabPanels[def.id] = scroll
end

local function switchTab(tabId)
	STATE.activeTab = tabId
	for idx, def in ipairs(TAB_DEFS) do
		local active = (def.id == tabId)
		tabPanels[def.id].Visible = active
		tween(tabButtons[def.id], 0.15, {
			TextColor3 = active and THEME.accentGlow or THEME.textDim,
		})
		if active then
			tween(tabIndicator, 0.2, {
				Position = UDim2.new((idx - 1) / 3, 3, 0, 3),
			})
		end
	end
end

for _, def in ipairs(TAB_DEFS) do
	tabButtons[def.id].MouseButton1Click:Connect(function()
		switchTab(def.id)
	end)
end

-- ── FOOTER STATUS BAR ─────────────────────────────────────
local footerBar = Instance.new("Frame")
footerBar.Size = UDim2.new(1, -24, 0, 28)
footerBar.Position = UDim2.new(0, 12, 1, -34)
footerBar.BackgroundColor3 = THEME.bgPanel
footerBar.BorderSizePixel = 0
footerBar.ZIndex = 8
footerBar.Parent = bodyFrame
addCorner(footerBar, 8)
addStroke(footerBar, THEME.borderDim, 1, 0.15)

local footerStatusLabel = Instance.new("TextLabel")
footerStatusLabel.Size = UDim2.new(1, -16, 1, 0)
footerStatusLabel.Position = UDim2.new(0, 10, 0, 0)
footerStatusLabel.BackgroundTransparency = 1
footerStatusLabel.Text = "AIM: OFF  ·  ESP: OFF (0)"
footerStatusLabel.TextColor3 = THEME.textDim
footerStatusLabel.Font = Enum.Font.Code
footerStatusLabel.TextSize = 10
footerStatusLabel.TextXAlignment = Enum.TextXAlignment.Left
footerStatusLabel.ZIndex = 9
footerStatusLabel.Parent = footerBar

local trackedCount = 0
local function updateFooter()
	local aimStr = STATE.aimbotEnabled and "AIM: ON" or "AIM: OFF"
	local espStr = (STATE.espEnabled and "ESP: ON" or "ESP: OFF") .. " (" .. trackedCount .. ")"
	local warnStr = (STATE.aimbotEnabled and not HAS_MOUSE_MOVE) and "  ·  NO mousemoverel" or ""
	footerStatusLabel.Text = aimStr .. "  ·  " .. espStr .. warnStr
end

-- ── UNIFIED DRAG STATE ────────────────────────────────────
local activeDrag = nil -- { type = "window" | "slider", ... }

-- ── UI COMPONENT FACTORIES ────────────────────────────────
local cardRegistry = {}

local function createCard(parent, titleText, layoutOrder)
	local card = Instance.new("Frame")
	card.Size = UDim2.new(1, 0, 0, 0)
	card.AutomaticSize = Enum.AutomaticSize.Y
	card.BackgroundColor3 = THEME.bgPanel
	card.BorderSizePixel = 0
	card.LayoutOrder = layoutOrder or 1
	card.ZIndex = 7
	card.Parent = parent
	addCorner(card, 10)
	local stroke = addStroke(card, THEME.borderDim, 1, 0.1)
	addPadding(card, 10, 12, 12, 12)

	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 8)
	layout.Parent = card

	if titleText and titleText ~= "" then
		local hdr = Instance.new("Frame")
		hdr.Size = UDim2.new(1, 0, 0, 18)
		hdr.BackgroundTransparency = 1
		hdr.LayoutOrder = 0
		hdr.ZIndex = 8
		hdr.Parent = card

		local bar = Instance.new("Frame")
		bar.Size = UDim2.new(0, 3, 0, 12)
		bar.Position = UDim2.new(0, 0, 0.5, -6)
		bar.BackgroundColor3 = THEME.accent
		bar.BorderSizePixel = 0
		bar.ZIndex = 8
		bar.Parent = hdr
		addCorner(bar, 2)

		local lbl = Instance.new("TextLabel")
		lbl.Size = UDim2.new(1, -10, 1, 0)
		lbl.Position = UDim2.new(0, 9, 0, 0)
		lbl.BackgroundTransparency = 1
		lbl.Text = string.upper(titleText)
		lbl.TextColor3 = THEME.accentDim
		lbl.Font = Enum.Font.GothamBold
		lbl.TextSize = 11
		lbl.TextXAlignment = Enum.TextXAlignment.Left
		lbl.ZIndex = 8
		lbl.Parent = hdr
	end

	table.insert(cardRegistry, { frame = card, stroke = stroke })
	return card
end

local function createMasterSwitch(parent, titleText, subtitleText, initialState, layoutOrder, onChanged)
	local card = Instance.new("TextButton")
	card.Size = UDim2.new(1, 0, 0, 56)
	card.BackgroundColor3 = initialState and THEME.onBg or THEME.bgCard
	card.BorderSizePixel = 0
	card.Text = ""
	card.AutoButtonColor = false
	card.LayoutOrder = layoutOrder or 1
	card.ZIndex = 7
	card.Parent = parent
	addCorner(card, 10)
	local stroke = addStroke(card, initialState and THEME.onStroke or THEME.borderDim, 1.2, 0.1)

	local title = Instance.new("TextLabel")
	title.Size = UDim2.new(1, -80, 0, 20)
	title.Position = UDim2.new(0, 14, 0, 9)
	title.BackgroundTransparency = 1
	title.Text = titleText
	title.TextColor3 = initialState and THEME.accentGlow or THEME.text
	title.Font = Enum.Font.GothamBold
	title.TextSize = 14
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.ZIndex = 8
	title.Parent = card

	local sub = Instance.new("TextLabel")
	sub.Size = UDim2.new(1, -80, 0, 16)
	sub.Position = UDim2.new(0, 14, 0, 30)
	sub.BackgroundTransparency = 1
	sub.Text = subtitleText
	sub.TextColor3 = THEME.textMuted
	sub.Font = Enum.Font.Gotham
	sub.TextSize = 11
	sub.TextXAlignment = Enum.TextXAlignment.Left
	sub.ZIndex = 8
	sub.Parent = card

	local pill = Instance.new("Frame")
	pill.Size = UDim2.new(0, 48, 0, 24)
	pill.Position = UDim2.new(1, -62, 0.5, -12)
	pill.BackgroundColor3 = initialState and THEME.onStroke or THEME.off
	pill.BorderSizePixel = 0
	pill.ZIndex = 8
	pill.Parent = card
	addCorner(pill, 999)

	local knob = Instance.new("Frame")
	knob.Size = UDim2.new(0, 18, 0, 18)
	knob.Position = initialState and UDim2.new(1, -21, 0.5, -9) or UDim2.new(0, 3, 0.5, -9)
	knob.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	knob.BorderSizePixel = 0
	knob.ZIndex = 9
	knob.Parent = pill
	addCorner(knob, 999)

	local state = initialState
	local function setState(newState, fireCallback)
		state = newState
		tween(card, 0.16, { BackgroundColor3 = state and THEME.onBg or THEME.bgCard })
		tween(stroke, 0.16, { Color = state and THEME.onStroke or THEME.borderDim })
		tween(title, 0.16, { TextColor3 = state and THEME.accentGlow or THEME.text })
		tween(pill, 0.16, { BackgroundColor3 = state and THEME.onStroke or THEME.off })
		tween(knob, 0.16, { Position = state and UDim2.new(1, -21, 0.5, -9) or UDim2.new(0, 3, 0.5, -9) })
		if fireCallback and onChanged then
			onChanged(state)
		end
	end

	card.MouseButton1Click:Connect(function()
		setState(not state, true)
	end)

	return {
		setState = setState,
		getState = function() return state end,
	}
end

local function createToggle(parent, labelText, initialState, layoutOrder, callback)
	local row = Instance.new("TextButton")
	row.Size = UDim2.new(1, 0, 0, 32)
	row.BackgroundColor3 = THEME.bgCard
	row.BorderSizePixel = 0
	row.Text = ""
	row.AutoButtonColor = false
	row.LayoutOrder = layoutOrder or 1
	row.ZIndex = 8
	row.Parent = parent
	addCorner(row, 8)

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.new(1, -64, 1, 0)
	lbl.Position = UDim2.new(0, 10, 0, 0)
	lbl.BackgroundTransparency = 1
	lbl.Text = labelText
	lbl.TextColor3 = THEME.text
	lbl.Font = Enum.Font.Gotham
	lbl.TextSize = 12
	lbl.TextXAlignment = Enum.TextXAlignment.Left
	lbl.ZIndex = 9
	lbl.Parent = row

	local pill = Instance.new("Frame")
	pill.Size = UDim2.new(0, 40, 0, 20)
	pill.Position = UDim2.new(1, -50, 0.5, -10)
	pill.BackgroundColor3 = initialState and THEME.onStroke or THEME.off
	pill.BorderSizePixel = 0
	pill.ZIndex = 9
	pill.Parent = row
	addCorner(pill, 999)

	local knob = Instance.new("Frame")
	knob.Size = UDim2.new(0, 14, 0, 14)
	knob.Position = initialState and UDim2.new(1, -17, 0.5, -7) or UDim2.new(0, 3, 0.5, -7)
	knob.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	knob.BorderSizePixel = 0
	knob.ZIndex = 10
	knob.Parent = pill
	addCorner(knob, 999)

	local state = initialState
	row.MouseEnter:Connect(function()
		tween(row, 0.1, { BackgroundColor3 = THEME.bgElevated })
	end)
	row.MouseLeave:Connect(function()
		tween(row, 0.1, { BackgroundColor3 = THEME.bgCard })
	end)

	row.MouseButton1Click:Connect(function()
		state = not state
		tween(pill, 0.15, { BackgroundColor3 = state and THEME.onStroke or THEME.off })
		tween(knob, 0.15, { Position = state and UDim2.new(1, -17, 0.5, -7) or UDim2.new(0, 3, 0.5, -7) })
		if callback then callback(state) end
	end)

	return row
end

local function createSlider(parent, opts)
	-- opts: label, min, max, step, initial, formatValue(val), layoutOrder, onChanged(val)
	local minVal = opts.min or 0
	local maxVal = opts.max or 100
	local step   = opts.step or 1
	local value  = math.clamp(opts.initial or minVal, minVal, maxVal)

	local container = Instance.new("Frame")
	container.Size = UDim2.new(1, 0, 0, 44)
	container.BackgroundColor3 = THEME.bgCard
	container.BorderSizePixel = 0
	container.LayoutOrder = opts.layoutOrder or 1
	container.ZIndex = 8
	container.Parent = parent
	addCorner(container, 8)
	addPadding(container, 6, 10, 8, 10)

	local topRow = Instance.new("Frame")
	topRow.Size = UDim2.new(1, 0, 0, 18)
	topRow.BackgroundTransparency = 1
	topRow.ZIndex = 9
	topRow.Parent = container

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.new(1, -84, 1, 0)
	lbl.BackgroundTransparency = 1
	lbl.Text = opts.label
	lbl.TextColor3 = THEME.text
	lbl.Font = Enum.Font.Gotham
	lbl.TextSize = 12
	lbl.TextXAlignment = Enum.TextXAlignment.Left
	lbl.ZIndex = 9
	lbl.Parent = topRow

	local valuePill = Instance.new("TextLabel")
	valuePill.Size = UDim2.new(0, 78, 1, 0)
	valuePill.Position = UDim2.new(1, -78, 0, 0)
	valuePill.BackgroundColor3 = THEME.bgElevated
	valuePill.BorderSizePixel = 0
	valuePill.Text = opts.formatValue and opts.formatValue(value) or tostring(value)
	valuePill.TextColor3 = THEME.accentGlow
	valuePill.Font = Enum.Font.Code
	valuePill.TextSize = 11
	valuePill.ZIndex = 9
	valuePill.Parent = topRow
	addCorner(valuePill, 5)

	local track = Instance.new("Frame")
	track.Size = UDim2.new(1, 0, 0, 8)
	track.Position = UDim2.new(0, 0, 1, -10)
	track.BackgroundColor3 = THEME.sliderTrack
	track.BorderSizePixel = 0
	track.ZIndex = 9
	track.Parent = container
	addCorner(track, 999)

	local fill = Instance.new("Frame")
	fill.Size = UDim2.new((value - minVal) / math.max(maxVal - minVal, 1e-6), 0, 1, 0)
	fill.BackgroundColor3 = THEME.sliderFill
	fill.BorderSizePixel = 0
	fill.ZIndex = 10
	fill.Parent = track
	addCorner(fill, 999)

	local knob = Instance.new("Frame")
	knob.Size = UDim2.new(0, 14, 0, 14)
	knob.AnchorPoint = Vector2.new(0.5, 0.5)
	knob.Position = UDim2.new((value - minVal) / math.max(maxVal - minVal, 1e-6), 0, 0.5, 0)
	knob.BackgroundColor3 = THEME.sliderKnob
	knob.BorderSizePixel = 0
	knob.ZIndex = 11
	knob.Parent = track
	addCorner(knob, 999)
	addStroke(knob, THEME.accent, 1.5, 0.25)

	local hitBox = Instance.new("TextButton")
	hitBox.Size = UDim2.new(1, 0, 0, 20)
	hitBox.Position = UDim2.new(0, 0, 1, -16)
	hitBox.BackgroundTransparency = 1
	hitBox.Text = ""
	hitBox.ZIndex = 12
	hitBox.Parent = container

	local function applyRatio(t, fire)
		t = math.clamp(t, 0, 1)
		local raw = minVal + t * (maxVal - minVal)
		local snapped = math.clamp(math.round(raw / step) * step, minVal, maxVal)
		local norm = (snapped - minVal) / math.max(maxVal - minVal, 1e-6)
		value = snapped
		fill.Size = UDim2.new(norm, 0, 1, 0)
		knob.Position = UDim2.new(norm, 0, 0.5, 0)
		valuePill.Text = opts.formatValue and opts.formatValue(value) or tostring(value)
		if fire and opts.onChanged then
			opts.onChanged(value)
		end
	end

	local function updateFromX(inputX)
		local w = track.AbsoluteSize.X
		if w <= 0 then return end
		local t = (inputX - track.AbsolutePosition.X) / w
		applyRatio(t, true)
	end

	hitBox.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1
		   or input.UserInputType == Enum.UserInputType.Touch then
			updateFromX(input.Position.X)
			activeDrag = {
				type = "slider",
				update = updateFromX,
			}
		end
	end)

	return {
		setValue = function(v, fire)
			local t = (v - minVal) / math.max(maxVal - minVal, 1e-6)
			applyRatio(t, fire)
		end,
	}
end

local function createColorPicker(parent, labelText, initialColor, layoutOrder, onChanged)
	local container = Instance.new("Frame")
	container.Size = UDim2.new(1, 0, 0, 74)
	container.BackgroundColor3 = THEME.bgCard
	container.BorderSizePixel = 0
	container.LayoutOrder = layoutOrder or 1
	container.ZIndex = 8
	container.Parent = parent
	addCorner(container, 8)
	addPadding(container, 8, 10, 8, 10)

	local topRow = Instance.new("Frame")
	topRow.Size = UDim2.new(1, 0, 0, 20)
	topRow.BackgroundTransparency = 1
	topRow.ZIndex = 9
	topRow.Parent = container

	local swatch = Instance.new("Frame")
	swatch.Size = UDim2.new(0, 14, 0, 14)
	swatch.Position = UDim2.new(0, 0, 0.5, -7)
	swatch.BackgroundColor3 = initialColor
	swatch.BorderSizePixel = 0
	swatch.ZIndex = 9
	swatch.Parent = topRow
	addCorner(swatch, 4)
	addStroke(swatch, Color3.fromRGB(255, 255, 255), 1, 0.55)

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.new(1, -96, 1, 0)
	lbl.Position = UDim2.new(0, 22, 0, 0)
	lbl.BackgroundTransparency = 1
	lbl.Text = labelText
	lbl.TextColor3 = THEME.text
	lbl.Font = Enum.Font.Gotham
	lbl.TextSize = 12
	lbl.TextXAlignment = Enum.TextXAlignment.Left
	lbl.ZIndex = 9
	lbl.Parent = topRow

	local hexPill = Instance.new("TextLabel")
	hexPill.Size = UDim2.new(0, 68, 1, 0)
	hexPill.Position = UDim2.new(1, -68, 0, 0)
	hexPill.BackgroundColor3 = THEME.bgElevated
	hexPill.BorderSizePixel = 0
	hexPill.Text = toHex(initialColor)
	hexPill.TextColor3 = THEME.textDim
	hexPill.Font = Enum.Font.Code
	hexPill.TextSize = 10
	hexPill.ZIndex = 9
	hexPill.Parent = topRow
	addCorner(hexPill, 5)

	-- Quick presets row
	local presetRow = Instance.new("Frame")
	presetRow.Size = UDim2.new(1, 0, 0, 16)
	presetRow.Position = UDim2.new(0, 0, 0, 24)
	presetRow.BackgroundTransparency = 1
	presetRow.ZIndex = 9
	presetRow.Parent = container

	local pLayout = Instance.new("UIListLayout")
	pLayout.FillDirection = Enum.FillDirection.Horizontal
	pLayout.Padding = UDim.new(0, 6)
	pLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	pLayout.Parent = presetRow

	-- Rainbow hue track
	local track = Instance.new("Frame")
	track.Size = UDim2.new(1, 0, 0, 10)
	track.Position = UDim2.new(0, 0, 1, -10)
	track.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	track.BorderSizePixel = 0
	track.ZIndex = 9
	track.Parent = container
	addCorner(track, 999)

	local grad = Instance.new("UIGradient")
	grad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0,    Color3.fromHSV(0,    1, 1)),
		ColorSequenceKeypoint.new(0.17, Color3.fromHSV(0.17, 1, 1)),
		ColorSequenceKeypoint.new(0.33, Color3.fromHSV(0.33, 1, 1)),
		ColorSequenceKeypoint.new(0.50, Color3.fromHSV(0.50, 1, 1)),
		ColorSequenceKeypoint.new(0.67, Color3.fromHSV(0.67, 1, 1)),
		ColorSequenceKeypoint.new(0.83, Color3.fromHSV(0.83, 1, 1)),
		ColorSequenceKeypoint.new(1,    Color3.fromHSV(1,    1, 1)),
	})
	grad.Parent = track

	local h0, _, _ = initialColor:ToHSV()
	local knob = Instance.new("Frame")
	knob.Size = UDim2.new(0, 14, 0, 14)
	knob.AnchorPoint = Vector2.new(0.5, 0.5)
	knob.Position = UDim2.new(h0, 0, 0.5, 0)
	knob.BackgroundColor3 = initialColor
	knob.BorderSizePixel = 0
	knob.ZIndex = 11
	knob.Parent = track
	addCorner(knob, 999)
	addStroke(knob, Color3.fromRGB(255, 255, 255), 1.5, 0.2)

	local function applyColor(col, knobHue)
		swatch.BackgroundColor3 = col
		hexPill.Text = toHex(col)
		knob.BackgroundColor3 = col
		if knobHue ~= nil then
			knob.Position = UDim2.new(math.clamp(knobHue, 0, 1), 0, 0.5, 0)
		else
			local h = col:ToHSV()
			knob.Position = UDim2.new(h, 0, 0.5, 0)
		end
		if onChanged then onChanged(col) end
	end

	for _, preset in ipairs(COLOR_PRESETS) do
		local dot = Instance.new("TextButton")
		dot.Size = UDim2.new(0, 14, 0, 14)
		dot.BackgroundColor3 = preset.color
		dot.BorderSizePixel = 0
		dot.Text = ""
		dot.ZIndex = 10
		dot.Parent = presetRow
		addCorner(dot, 999)
		addStroke(dot, Color3.fromRGB(255, 255, 255), 1, 0.65)
		dot.MouseButton1Click:Connect(function()
			applyColor(preset.color, nil)
		end)
	end

	local hitBox = Instance.new("TextButton")
	hitBox.Size = UDim2.new(1, 0, 0, 18)
	hitBox.Position = UDim2.new(0, 0, 1, -14)
	hitBox.BackgroundTransparency = 1
	hitBox.Text = ""
	hitBox.ZIndex = 12
	hitBox.Parent = container

	local function updateFromX(inputX)
		local w = track.AbsoluteSize.X
		if w <= 0 then return end
		local hue = math.clamp((inputX - track.AbsolutePosition.X) / w, 0, 1)
		applyColor(Color3.fromHSV(hue, 1, 0.95), hue)
	end

	hitBox.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1
		   or input.UserInputType == Enum.UserInputType.Touch then
			updateFromX(input.Position.X)
			activeDrag = {
				type = "slider",
				update = updateFromX,
			}
		end
	end)

	return {
		applyColor = applyColor,
	}
end

-- ── RTX LOGIC ─────────────────────────────────────────────
local function applyRtxToPart(v)
	if not v:IsA("BasePart") or v:IsA("Terrain") then return end
	if not origPartProps[v] then
		origPartProps[v] = {
			Reflectance = v.Reflectance,
			Material    = v.Material,
		}
	end
	v.Reflectance = math.max(v.Reflectance, 0.35)
	v.Material    = Enum.Material.SmoothPlastic
end

local function setRtxEnabled(on)
	STATE.rtxEnabled = on
	for _, fx in ipairs(Lighting:GetChildren()) do
		if fx.Name == "RTX_Bloom" then fx:Destroy() end
	end

	if on then
		pcall(function()
			Lighting.Technology = Enum.Technology.Future
		end)
		Lighting.Brightness = 3

		local bloom = Instance.new("BloomEffect")
		bloom.Name      = "RTX_Bloom"
		bloom.Intensity = 1.6
		bloom.Size      = 56
		bloom.Threshold = 0.8
		bloom.Parent    = Lighting

		origPartProps = {}
		for _, v in ipairs(workspace:GetDescendants()) do
			applyRtxToPart(v)
		end

		if rtxPartConn then rtxPartConn:Disconnect() end
		rtxPartConn = trackConn(workspace.DescendantAdded:Connect(function(v)
			if STATE.rtxEnabled then
				applyRtxToPart(v)
			end
		end))
	else
		if rtxPartConn then
			rtxPartConn:Disconnect()
			rtxPartConn = nil
		end

		pcall(function()
			Lighting.Technology = origLighting.Technology
		end)
		Lighting.Brightness = origLighting.Brightness

		for v, props in pairs(origPartProps) do
			if v and v.Parent then
				v.Reflectance = props.Reflectance
				v.Material    = props.Material
			end
		end
		origPartProps = {}
	end
end

-- ── ESP HELPERS ───────────────────────────────────────────
local function isWithinEspRange(hrp, localHrp)
	if not localHrp or not hrp then return true end
	return (hrp.Position - localHrp.Position).Magnitude <= STATE.espMaxDist
end

local function isTeammate(plr)
	return plr.Team ~= nil and player.Team ~= nil and plr.Team == player.Team
end

local function syncEspAppearance(data, withinRange, plr)
	local teamSkip = STATE.espTeamCheck and isTeammate(plr)
	local active = STATE.espEnabled and withinRange and not teamSkip

	data.nameLabel.Visible = STATE.showNames and active
	data.healthBg.Visible  = STATE.showHealth and active
	data.distLabel.Visible = STATE.showDistance and active

	if data.highlight and data.highlight.Parent then
		data.highlight.Enabled      = STATE.showHighlight and active
		data.highlight.FillColor    = STATE.espColor
		data.highlight.OutlineColor = STATE.espColor
	end

	if data.selectionBox and data.selectionBox.Parent then
		data.selectionBox.Visible = STATE.showBoxESP and active
		data.selectionBox.Color3  = STATE.espColor
	end
end

local function removeESP(plr)
	local d = espObjects[plr]
	if not d then return end
	if d.healthConn then d.healthConn:Disconnect() end
	if d.nameConn   then d.nameConn:Disconnect() end
	if d.bill         and d.bill.Parent         then d.bill:Destroy()         end
	if d.highlight    and d.highlight.Parent    then d.highlight:Destroy()    end
	if d.selectionBox and d.selectionBox.Parent then d.selectionBox:Destroy() end
	espObjects[plr] = nil
end

local function createESP(plr)
	if isUnloaded or plr == player or plr.Parent ~= Players then return end
	removeESP(plr)

	local char = plr.Character
	if not char or not char.Parent then return end
	local head = char:FindFirstChild("Head")
	local hrp  = char:FindFirstChild("HumanoidRootPart")
	local hum  = char:FindFirstChildOfClass("Humanoid")
	if not head or not hrp or not hum then return end

	local bill = Instance.new("BillboardGui")
	bill.Name = "ESP_Bill"
	bill.Adornee = hrp
	bill.AlwaysOnTop = true
	bill.Size = UDim2.new(0, 140, 0, 62)
	bill.StudsOffset = Vector3.new(0, 3.2, 0)
	bill.ResetOnSpawn = false
	bill.Parent = playerGui

	local nameLabel = Instance.new("TextLabel")
	nameLabel.Size = UDim2.new(1, 0, 0.45, 0)
	nameLabel.BackgroundTransparency = 1
	nameLabel.Text = plr.DisplayName
	nameLabel.TextColor3 = STATE.espColor
	nameLabel.Font = Enum.Font.GothamBold
	nameLabel.TextSize = 13
	nameLabel.TextStrokeTransparency = 0.35
	nameLabel.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
	nameLabel.Parent = bill

	local healthBg = Instance.new("Frame")
	healthBg.Size = UDim2.new(0.8, 0, 0, 5)
	healthBg.Position = UDim2.new(0.1, 0, 0.52, 0)
	healthBg.BackgroundColor3 = Color3.fromRGB(25, 25, 25)
	healthBg.BorderSizePixel = 0
	addCorner(healthBg, 999)
	healthBg.Parent = bill

	local healthBar = Instance.new("Frame")
	healthBar.BorderSizePixel = 0
	addCorner(healthBar, 999)
	healthBar.Parent = healthBg

	local function updateHealthBar()
		local pct = math.clamp(hum.Health / math.max(hum.MaxHealth, 1), 0, 1)
		healthBar.Size = UDim2.new(pct, 0, 1, 0)
		local r = math.clamp(2 * (1 - pct), 0, 1)
		local g = math.clamp(2 * pct,       0, 1)
		healthBar.BackgroundColor3 = Color3.new(r, g, 0.12)
	end
	updateHealthBar()

	local distLabel = Instance.new("TextLabel")
	distLabel.Size = UDim2.new(1, 0, 0.35, 0)
	distLabel.Position = UDim2.new(0, 0, 0.65, 0)
	distLabel.BackgroundTransparency = 1
	distLabel.Text = ""
	distLabel.TextColor3 = Color3.fromRGB(205, 215, 210)
	distLabel.Font = Enum.Font.Code
	distLabel.TextSize = 10
	distLabel.TextStrokeTransparency = 0.4
	distLabel.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
	distLabel.Parent = bill

	local highlight = Instance.new("Highlight")
	highlight.Name = "ESP_Highlight"
	highlight.Adornee = char
	highlight.FillColor = STATE.espColor
	highlight.FillTransparency = 0.8
	highlight.OutlineColor = STATE.espColor
	highlight.OutlineTransparency = 0
	highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
	highlight.Enabled = false
	highlight.Parent = char

	local selectionBox = Instance.new("BoxHandleAdornment")
	selectionBox.Name         = "ESP_SelectionBox"
	selectionBox.Adornee      = hrp
	selectionBox.AlwaysOnTop  = true
	selectionBox.ZIndex       = 5
	selectionBox.Size         = Vector3.new(4.5, 6.5, 4.5)
	selectionBox.Color3       = STATE.espColor
	selectionBox.Transparency = 0.25
	selectionBox.Visible      = false
	selectionBox.Parent       = workspace

	local data = {
		bill         = bill,
		nameLabel    = nameLabel,
		healthBar    = healthBar,
		healthBg     = healthBg,
		distLabel    = distLabel,
		highlight    = highlight,
		selectionBox = selectionBox,
		hrp          = hrp,
		hum          = hum,
		char         = char,
		healthConn   = hum.HealthChanged:Connect(updateHealthBar),
		nameConn     = plr:GetPropertyChangedSignal("DisplayName"):Connect(function()
			nameLabel.Text = plr.DisplayName
		end),
	}

	espObjects[plr] = data

	local localChar = player.Character
	local localHrp  = localChar and localChar:FindFirstChild("HumanoidRootPart")
	syncEspAppearance(data, isWithinEspRange(hrp, localHrp), plr)
end

local function refreshAllESP()
	for plr in pairs(espObjects) do
		removeESP(plr)
	end
	if not STATE.espEnabled or isUnloaded then return end
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr ~= player then
			createESP(plr)
		end
	end
end

local function bindPlayerESP(plr)
	if plr == player or playerConns[plr] then return end
	playerConns[plr] = plr.CharacterAdded:Connect(function(char)
		local head = char:WaitForChild("Head", 5)
		local hrp  = char:WaitForChild("HumanoidRootPart", 5)
		local hum  = char:FindFirstChildOfClass("Humanoid") or char:WaitForChild("Humanoid", 5)
		if isUnloaded or plr.Parent ~= Players or plr.Character ~= char then return end
		if head and hrp and hum and STATE.espEnabled then
			createESP(plr)
		end
	end)
end

for _, plr in ipairs(Players:GetPlayers()) do
	bindPlayerESP(plr)
end

trackConn(Players.PlayerAdded:Connect(bindPlayerESP))
trackConn(Players.PlayerRemoving:Connect(function(plr)
	removeESP(plr)
	if playerConns[plr] then
		playerConns[plr]:Disconnect()
		playerConns[plr] = nil
	end
end))

-- ── BUILD TAB 1: CLIENT ───────────────────────────────────
local clientScroll = tabPanels.client

local rtxMaster = createMasterSwitch(
	clientScroll,
	"RTX Graphics",
	"Future lighting, bloom & glossy surfaces",
	STATE.rtxEnabled,
	1,
	setRtxEnabled
)

local themeCard = createCard(clientScroll, "Appearance", 2)

createColorPicker(themeCard, "ESP Color", STATE.espColor, 1, function(col)
	STATE.espColor = col
	for _, data in pairs(espObjects) do
		data.nameLabel.TextColor3 = col
		if data.highlight and data.highlight.Parent then
			data.highlight.FillColor    = col
			data.highlight.OutlineColor = col
		end
		if data.selectionBox and data.selectionBox.Parent then
			data.selectionBox.Color3 = col
		end
	end
end)

createColorPicker(themeCard, "FOV Circle Color", STATE.fovColor, 2, function(col)
	STATE.fovColor  = col
	fovStroke.Color = col
end)

createColorPicker(themeCard, "Window Tint", THEME.bg, 3, function(col)
	local h, s, v = col:ToHSV()
	local bgCol     = Color3.fromHSV(h, math.min(s, 0.55), math.clamp(v * 0.14, 0.04, 0.14))
	local panelCol  = Color3.fromHSV(h, math.min(s, 0.50), math.clamp(v * 0.20, 0.07, 0.20))
	local strokeCol = Color3.fromHSV(h, math.min(s, 0.65), math.clamp(v * 0.45, 0.18, 0.45))

	bgBox.BackgroundColor3     = bgCol
	bgStroke.Color             = strokeCol
	dragBar.BackgroundColor3   = panelCol
	tabBar.BackgroundColor3    = panelCol
	footerBar.BackgroundColor3 = panelCol
	for _, item in ipairs(cardRegistry) do
		item.frame.BackgroundColor3 = panelCol
		item.stroke.Color           = strokeCol
	end
end)

-- ── BUILD TAB 2: ESP ──────────────────────────────────────
local espScroll = tabPanels.esp
local espPlayerCountLabel -- forward-declared for render loop

local espMaster = createMasterSwitch(
	espScroll,
	"Player ESP",
	"Toggle [L] · Render overlays through walls",
	STATE.espEnabled,
	1,
	function(on)
		STATE.espEnabled = on
		refreshAllESP()
		updateFooter()
	end
)

local espDisplayCard = createCard(espScroll, "Display Options", 2)
createToggle(espDisplayCard, "Show Names",     STATE.showNames,     1, function(v) STATE.showNames     = v end)
createToggle(espDisplayCard, "Show Health",    STATE.showHealth,    2, function(v) STATE.showHealth    = v end)
createToggle(espDisplayCard, "Show Distance",  STATE.showDistance,  3, function(v) STATE.showDistance  = v end)
createToggle(espDisplayCard, "Highlight Glow", STATE.showHighlight, 4, function(v) STATE.showHighlight = v end)
createToggle(espDisplayCard, "Wireframe Box",  STATE.showBoxESP,    5, function(v) STATE.showBoxESP    = v end)
createToggle(espDisplayCard, "Team Check",     STATE.espTeamCheck,  6, function(v) STATE.espTeamCheck  = v end)

local espRangeCard = createCard(espScroll, "Range & Tracking", 3)
createSlider(espRangeCard, {
	label       = "Max Distance",
	min         = 25,
	max         = 1000,
	step        = 5,
	initial     = STATE.espMaxDist,
	layoutOrder = 1,
	formatValue = function(v) return v .. " st" end,
	onChanged   = function(v) STATE.espMaxDist = v end,
})

espPlayerCountLabel = Instance.new("TextLabel")
espPlayerCountLabel.Size = UDim2.new(1, 0, 0, 18)
espPlayerCountLabel.BackgroundTransparency = 1
espPlayerCountLabel.Text = "Tracking 0 players"
espPlayerCountLabel.TextColor3 = THEME.textMuted
espPlayerCountLabel.Font = Enum.Font.Code
espPlayerCountLabel.TextSize = 11
espPlayerCountLabel.TextXAlignment = Enum.TextXAlignment.Left
espPlayerCountLabel.LayoutOrder = 2
espPlayerCountLabel.ZIndex = 8
espPlayerCountLabel.Parent = espRangeCard

-- ── BUILD TAB 3: AIM ──────────────────────────────────────
local aimScroll = tabPanels.aim

local aimMaster = createMasterSwitch(
	aimScroll,
	"Aimbot",
	"Toggle [P] · Hold Right Mouse to lock",
	STATE.aimbotEnabled,
	1,
	function(on)
		STATE.aimbotEnabled = on
		fovCircle.Visible   = on
		updateFooter()
	end
)

local aimTuningCard = createCard(aimScroll, "Aim Tuning", 2)
createSlider(aimTuningCard, {
	label       = "FOV Radius",
	min         = 20,
	max         = 400,
	step        = 5,
	initial     = STATE.aimbotFov,
	layoutOrder = 1,
	formatValue = function(v) return v .. " px" end,
	onChanged   = function(v)
		STATE.aimbotFov = v
		fovCircle.Size  = UDim2.new(0, v * 2, 0, v * 2)
	end,
})

createSlider(aimTuningCard, {
	label       = "Smoothing",
	min         = 0,
	max         = 100,
	step        = 1,
	initial     = math.round(STATE.aimbotSmooth * 100),
	layoutOrder = 2,
	formatValue = function(v) return v .. "%" end,
	onChanged   = function(v) STATE.aimbotSmooth = v / 100 end,
})

createSlider(aimTuningCard, {
	label       = "Max Distance",
	min         = 10,
	max         = 500,
	step        = 5,
	initial     = STATE.aimbotMaxDist,
	layoutOrder = 3,
	formatValue = function(v) return v .. " st" end,
	onChanged   = function(v) STATE.aimbotMaxDist = v end,
})

local aimTargetCard = createCard(aimScroll, "Targeting Filters", 3)
createToggle(aimTargetCard, "Team Check", STATE.aimTeamCheck, 1, function(v) STATE.aimTeamCheck = v end)
createToggle(aimTargetCard, "Wall Check", STATE.aimWallCheck, 2, function(v) STATE.aimWallCheck = v end)

-- Target part selector pill (Head / Torso)
local partRow = Instance.new("Frame")
partRow.Size = UDim2.new(1, 0, 0, 32)
partRow.BackgroundColor3 = THEME.bgCard
partRow.BorderSizePixel = 0
partRow.LayoutOrder = 3
partRow.ZIndex = 8
partRow.Parent = aimTargetCard
addCorner(partRow, 8)

local partLbl = Instance.new("TextLabel")
partLbl.Size = UDim2.new(1, -124, 1, 0)
partLbl.Position = UDim2.new(0, 10, 0, 0)
partLbl.BackgroundTransparency = 1
partLbl.Text = "Target Bone"
partLbl.TextColor3 = THEME.text
partLbl.Font = Enum.Font.Gotham
partLbl.TextSize = 12
partLbl.TextXAlignment = Enum.TextXAlignment.Left
partLbl.ZIndex = 9
partLbl.Parent = partRow

local partBtn = Instance.new("TextButton")
partBtn.Size = UDim2.new(0, 104, 0, 22)
partBtn.Position = UDim2.new(1, -112, 0.5, -11)
partBtn.BackgroundColor3 = THEME.bgElevated
partBtn.BorderSizePixel = 0
partBtn.Text = "Head"
partBtn.TextColor3 = THEME.accentGlow
partBtn.Font = Enum.Font.GothamBold
partBtn.TextSize = 11
partBtn.ZIndex = 9
partBtn.Parent = partRow
addCorner(partBtn, 6)
addStroke(partBtn, THEME.border, 1, 0.35)

partBtn.MouseButton1Click:Connect(function()
	if STATE.aimTargetPart == "Head" then
		STATE.aimTargetPart = "HumanoidRootPart"
		partBtn.Text = "Torso"
	else
		STATE.aimTargetPart = "Head"
		partBtn.Text = "Head"
	end
end)

-- ── HEADER ACTIONS & CLEANUP ──────────────────────────────
local function toggleMinimize()
	STATE.minimized = not STATE.minimized
	bodyFrame.Visible = not STATE.minimized
	minimizeBtn.Text  = STATE.minimized and "+" or "—"
	tween(bgBox, 0.18, {
		Size = UDim2.new(0, WINDOW_W, 0, STATE.minimized and HEADER_H or WINDOW_H),
	})
end

minimizeBtn.MouseButton1Click:Connect(toggleMinimize)

local function cleanup()
	if isUnloaded then return end
	isUnloaded = true

	if STATE.rtxEnabled then
		setRtxEnabled(false)
	end
	STATE.espEnabled    = false
	STATE.aimbotEnabled = false

	for plr in pairs(espObjects) do
		removeESP(plr)
	end
	for _, conn in pairs(playerConns) do
		conn:Disconnect()
	end
	playerConns = {}

	for _, conn in ipairs(connections) do
		if conn.Connected then conn:Disconnect() end
	end
	connections = {}

	if screenGui and screenGui.Parent then screenGui:Destroy() end
	if fovGui    and fovGui.Parent    then fovGui:Destroy()    end
end

_G.__FlamerainCleanup = cleanup
closeBtn.MouseButton1Click:Connect(cleanup)

-- ── AIMBOT TARGETING ──────────────────────────────────────
local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude

local function hasLineOfSight(cam, targetPart, targetChar)
	local origin = cam.CFrame.Position
	local dir    = targetPart.Position - origin
	rayParams.FilterDescendantsInstances = { player.Character, targetChar }
	local hit = workspace:Raycast(origin, dir, rayParams)
	return hit == nil
end

local function getClosestTargetInFov(cam, mousePos)
	local localChar = player.Character
	local localHrp  = localChar and localChar:FindFirstChild("HumanoidRootPart")

	local bestPart = nil
	local bestDist = math.huge

	for _, plr in ipairs(Players:GetPlayers()) do
		if plr == player then continue end
		if STATE.aimTeamCheck and isTeammate(plr) then continue end

		local char = plr.Character
		if not char then continue end
		local hum = char:FindFirstChildOfClass("Humanoid")
		if not hum or hum.Health <= 0 then continue end

		local targetPart = char:FindFirstChild(STATE.aimTargetPart)
			or char:FindFirstChild("Head")
			or char:FindFirstChild("HumanoidRootPart")
		if not targetPart then continue end

		local screenPos, onScreen = cam:WorldToViewportPoint(targetPart.Position)
		if not onScreen or screenPos.Z <= 0 then continue end

		local dist2d = (Vector2.new(screenPos.X, screenPos.Y) - mousePos).Magnitude
		if dist2d >= STATE.aimbotFov or dist2d >= bestDist then continue end

		if localHrp then
			local worldDist = (targetPart.Position - localHrp.Position).Magnitude
			if worldDist > STATE.aimbotMaxDist then continue end
		end

		if STATE.aimWallCheck and not hasLineOfSight(cam, targetPart, char) then
			continue
		end

		bestDist = dist2d
		bestPart = targetPart
	end

	return bestPart
end

-- ── UNIFIED INPUT & DRAGGING ──────────────────────────────
dragBar.InputBegan:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1
	   or input.UserInputType == Enum.UserInputType.Touch then
		activeDrag = {
			type       = "window",
			startMouse = Vector2.new(input.Position.X, input.Position.Y),
			startPos   = bgBox.Position,
		}
	end
end)

trackConn(UserInputService.InputChanged:Connect(function(input)
	if not activeDrag then return end
	if input.UserInputType ~= Enum.UserInputType.MouseMovement
	   and input.UserInputType ~= Enum.UserInputType.Touch then
		return
	end

	if activeDrag.type == "window" then
		local delta = Vector2.new(input.Position.X, input.Position.Y) - activeDrag.startMouse
		local rawPos = UDim2.new(
			activeDrag.startPos.X.Scale, activeDrag.startPos.X.Offset + delta.X,
			activeDrag.startPos.Y.Scale, activeDrag.startPos.Y.Offset + delta.Y
		)
		bgBox.Position = clampWindowPosition(bgBox, rawPos)
	elseif activeDrag.type == "slider" then
		activeDrag.update(input.Position.X)
	end
end))

trackConn(UserInputService.InputEnded:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1
	   or input.UserInputType == Enum.UserInputType.Touch then
		activeDrag = nil
	end
end))

trackConn(UserInputService.InputBegan:Connect(function(input, gameProcessed)
	if gameProcessed or isUnloaded then return end
	if input.KeyCode == Enum.KeyCode.P then
		aimMaster.setState(not STATE.aimbotEnabled, true)
	elseif input.KeyCode == Enum.KeyCode.L then
		espMaster.setState(not STATE.espEnabled, true)
	elseif input.KeyCode == Enum.KeyCode.Insert then
		STATE.menuVisible = not STATE.menuVisible
		bgBox.Visible     = STATE.menuVisible
		bgBox.Active      = STATE.menuVisible
	end
end))

-- ── MAIN RENDER LOOP ──────────────────────────────────────
local KEY_MOVE_SPEED = 360
local KEY_MOVE_DIRS = {
	[Enum.KeyCode.Up]    = Vector2.new(0, -1),
	[Enum.KeyCode.Down]  = Vector2.new(0, 1),
	[Enum.KeyCode.Left]  = Vector2.new(-1, 0),
	[Enum.KeyCode.Right] = Vector2.new(1, 0),
}

trackConn(RunService.RenderStepped:Connect(function(dt)
	if isUnloaded then return end

	-- 1) Keyboard window move (RightShift + Arrows)
	if bgBox.Visible and UserInputService:IsKeyDown(Enum.KeyCode.RightShift) then
		local moveDir = Vector2.zero
		for key, dir in pairs(KEY_MOVE_DIRS) do
			if UserInputService:IsKeyDown(key) then
				moveDir += dir
			end
		end
		if moveDir.Magnitude > 0 then
			local step = moveDir.Unit * KEY_MOVE_SPEED * dt
			local rawPos = UDim2.new(
				bgBox.Position.X.Scale, bgBox.Position.X.Offset + step.X,
				bgBox.Position.Y.Scale, bgBox.Position.Y.Offset + step.Y
			)
			bgBox.Position = clampWindowPosition(bgBox, rawPos)
		end
	end

	-- 2) ESP distance culling & distance text
	local localChar = player.Character
	local localHrp  = localChar and localChar:FindFirstChild("HumanoidRootPart")
	local count     = 0

	for plr, data in pairs(espObjects) do
		if not plr.Character or not data.hrp or not data.hrp.Parent
		   or not data.char or not data.char.Parent then
			removeESP(plr)
			continue
		end

		count += 1
		local withinRange = isWithinEspRange(data.hrp, localHrp)
		syncEspAppearance(data, withinRange, plr)

		if STATE.espEnabled and STATE.showDistance and withinRange and localHrp then
			local dist = math.floor((data.hrp.Position - localHrp.Position).Magnitude)
			data.distLabel.Text = dist .. " studs"
		end
	end

	if count ~= trackedCount then
		trackedCount = count
		espPlayerCountLabel.Text = "Tracking " .. count .. (count == 1 and " player" or " players")
		updateFooter()
	end

	-- 3) Aimbot & FOV circle
	if STATE.aimbotEnabled then
		local mousePos = UserInputService:GetMouseLocation()
		fovCircle.Position = UDim2.new(0, mousePos.X, 0, mousePos.Y)

		if HAS_MOUSE_MOVE and UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton2) then
			local cam = getCamera()
			if cam then
				local targetPart = getClosestTargetInFov(cam, mousePos)
				if targetPart then
					local screenPos, onScreen = cam:WorldToViewportPoint(targetPart.Position)
					if onScreen and screenPos.Z > 0 then
						local goal = Vector2.new(screenPos.X, screenPos.Y)
						-- Smooth 0 -> alpha 1.0 (instant), Smooth 1 -> alpha 0.05 (gentle)
						local lerpAlpha = 1 - (math.clamp(STATE.aimbotSmooth, 0, 1) * 0.95)
						local delta = (goal - mousePos) * lerpAlpha
						mousemoverel(delta.X, delta.Y)
					end
				end
			end
		end
	end
end))

-- Initialize footer and RTX state cleanly
updateFooter()
