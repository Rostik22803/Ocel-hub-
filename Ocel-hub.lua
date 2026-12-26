-- Ocel-hub | Mobile Minimalist B&W | Roblox Luau
-- Target: Scripts_108902722185264 (IconConfig, Ballistics, ItemConfig, Viewmodel)

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Lighting = game:GetService("Lighting")
local Workspace = game:GetService("Workspace")
local CoreGui = game:GetService("CoreGui")

local LocalPlayer = Players.LocalPlayer
local Camera = Workspace.CurrentCamera

-- Safe parent for GUI
local function getGuiParent()
	local ok, res = pcall(function()
		return gethui and gethui() or CoreGui
	end)
	return (ok and res) or LocalPlayer:WaitForChild("PlayerGui")
end

-- Game Modules (IconConfig, Ballistics, ItemConfig)
local IconConfig = {}
local Ballistics = nil
local ItemConfig = nil

pcall(function()
	local shared = ReplicatedStorage:FindFirstChild("Shared")
	if shared then
		local cfg = shared:FindFirstChild("Config")
		if cfg and cfg:FindFirstChild("IconConfig") then
			IconConfig = require(cfg.IconConfig)
		end
		if cfg and cfg:FindFirstChild("ItemConfig") then
			ItemConfig = require(cfg.ItemConfig)
		end
		if shared:FindFirstChild("Ballistics") then
			Ballistics = require(shared.Ballistics)
		end
	end
end)

-- State
local State = {
	MenuOpen = true,
	ActiveTab = "ESP",
	ESP = {
		Enabled = false,
		TeamCheck = false,
		Boxes = true,
		Skeleton = true,
		Names = true,
		Health = true,
		Distance = true,
		WeaponText = true,
		WeaponIcon = true,
		ArmorText = true,
		ArmorIcon = true,
		MaxDistance = 1000,
	},
	Aim = {
		Enabled = false,
		SilentAim = false,
		TeamCheck = false,
		VisibleCheck = true,
		FOV = 140,
		ShowFOV = true,
		Smoothness = 0.25,
		TargetPart = "Head", -- Head / HumanoidRootPart
	},
	Chams = {
		EnemyEnabled = false,
		EnemyColor = Color3.fromRGB(255, 255, 255),
		EnemyOutline = Color3.fromRGB(0, 0, 0),
		EnemyMaterial = Enum.Material.ForceField,

		HandsEnabled = false,
		HandsColor = Color3.fromRGB(200, 200, 200),
		HandsMaterial = Enum.Material.ForceField,

		WeaponEnabled = false,
		WeaponColor = Color3.fromRGB(255, 255, 255),
		WeaponMaterial = Enum.Material.Neon,
	},
	Misc = {
		NoRecoil = false,
		NoSpread = false,
		Fullbright = false,
		FullbrightColor = Color3.fromRGB(255, 255, 255),
		CustomFog = false,
		FogColor = Color3.fromRGB(180, 180, 180),
		FogEnd = 400,
		FPSBoost = false,
		CustomFOV = false,
		FOVValue = 90,
		Freecam = false,
		FreecamSpeed = 1.5,
	},
	QuickButtons = {
		Aim = true,
		SilentAim = true,
		Freecam = true,
		ESP = false,
	}
}

-- Helpers
local function getIcon(itemName)
	if not itemName or itemName == "" then return "" end
	local key = string.lower(tostring(itemName)):gsub("%s+", "_")
	if IconConfig[key] then return IconConfig[key] end
	for k, v in pairs(IconConfig) do
		if string.find(key, k, 1, true) or string.find(k, key, 1, true) then
			return v
		end
	end
	return ""
end

local function isEnemy(player)
	if player == LocalPlayer then return false end
	if State.ESP.TeamCheck or State.Aim.TeamCheck then
		if LocalPlayer.Team and player.Team and LocalPlayer.Team == player.Team then
			return false
		end
	end
	return true
end

local function getCharacterWeapon(char)
	if not char then return nil end
	local tool = char:FindFirstChildOfClass("Tool")
	if tool then return tool.Name end
	local eq = char:GetAttribute("EquippedItem") or char:GetAttribute("Weapon") or char:GetAttribute("CurrentWeapon")
	if eq then return tostring(eq) end
	return nil
end

local function getCharacterArmor(char)
	if not char then return {} end
	local armors = {}
	for _, attr in ipairs({"Helmet", "Chestplate", "Armor", "Legs", "Boots", "HeadArmor", "BodyArmor"}) do
		local v = char:GetAttribute(attr)
		if v and v ~= "" and v ~= false then
			table.insert(armors, tostring(v))
		end
	end
	if #armors == 0 then
		for _, child in ipairs(char:GetChildren()) do
			if child:IsA("Accessory") or child:IsA("Model") then
				local n = string.lower(child.Name)
				if string.find(n, "armor") or string.find(n, "helmet") or string.find(n, "vest") or string.find(n, "hazmat") then
					table.insert(armors, child.Name)
				end
			end
		end
	end
	return armors
end

-- ==========================================
-- UI: Ocel-hub (Minimalist B&W Mobile)
-- ==========================================
local ScreenGui = Instance.new("ScreenGui")
ScreenGui.Name = "OcelHub"
ScreenGui.ResetOnSpawn = false
ScreenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
ScreenGui.Parent = getGuiParent()

local function makeDraggable(frame, handle)
	handle = handle or frame
	local dragging, dragStart, startPos
	handle.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = true
			dragStart = input.Position
			startPos = frame.Position
			input.Changed:Connect(function()
				if input.UserInputState == Enum.UserInputState.End then
					dragging = false
				end
			end)
		end
	end)
	UserInputService.InputChanged:Connect(function(input)
		if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
			local delta = input.Position - dragStart
			frame.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X, startPos.Y.Scale, startPos.Y.Offset + delta.Y)
		end
	end)
end

-- Toggle Pill (Always visible to hide/open)
local ToggleBtn = Instance.new("TextButton")
ToggleBtn.Name = "OcelToggle"
ToggleBtn.Size = UDim2.new(0, 74, 0, 32)
ToggleBtn.Position = UDim2.new(0, 16, 0, 80)
ToggleBtn.BackgroundColor3 = Color3.fromRGB(12, 12, 12)
ToggleBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
ToggleBtn.Font = Enum.Font.GothamBold
ToggleBtn.TextSize = 12
ToggleBtn.Text = "OCEL"
ToggleBtn.AutoButtonColor = false
ToggleBtn.Parent = ScreenGui
Instance.new("UICorner", ToggleBtn).CornerRadius = UDim.new(0, 6)
local tStroke = Instance.new("UIStroke", ToggleBtn)
tStroke.Color = Color3.fromRGB(255, 255, 255)
tStroke.Thickness = 1
makeDraggable(ToggleBtn)

-- Main Window
local MainFrame = Instance.new("Frame")
MainFrame.Name = "MainFrame"
MainFrame.Size = UDim2.new(0, 370, 0, 300)
MainFrame.Position = UDim2.new(0.5, -185, 0.5, -150)
MainFrame.BackgroundColor3 = Color3.fromRGB(10, 10, 10)
MainFrame.BorderSizePixel = 0
MainFrame.Visible = State.MenuOpen
MainFrame.Parent = ScreenGui
Instance.new("UICorner", MainFrame).CornerRadius = UDim.new(0, 8)
local mStroke = Instance.new("UIStroke", MainFrame)
mStroke.Color = Color3.fromRGB(255, 255, 255)
mStroke.Thickness = 1

-- Header
local Header = Instance.new("Frame")
Header.Size = UDim2.new(1, 0, 0, 36)
Header.BackgroundColor3 = Color3.fromRGB(18, 18, 18)
Header.BorderSizePixel = 0
Header.Parent = MainFrame
Instance.new("UICorner", Header).CornerRadius = UDim.new(0, 8)
makeDraggable(MainFrame, Header)

local Title = Instance.new("TextLabel")
Title.Size = UDim2.new(1, -80, 1, 0)
Title.Position = UDim2.new(0, 12, 0, 0)
Title.BackgroundTransparency = 1
Title.Text = "OCEL-HUB"
Title.TextColor3 = Color3.fromRGB(255, 255, 255)
Title.Font = Enum.Font.GothamBold
Title.TextSize = 14
Title.TextXAlignment = Enum.TextXAlignment.Left
Title.Parent = Header

local CloseBtn = Instance.new("TextButton")
CloseBtn.Size = UDim2.new(0, 28, 0, 24)
CloseBtn.Position = UDim2.new(1, -34, 0, 6)
CloseBtn.BackgroundColor3 = Color3.fromRGB(28, 28, 28)
CloseBtn.Text = "—"
CloseBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
CloseBtn.Font = Enum.Font.GothamBold
CloseBtn.TextSize = 14
CloseBtn.Parent = Header
Instance.new("UICorner", CloseBtn).CornerRadius = UDim.new(0, 4)

local function toggleMenu()
	State.MenuOpen = not State.MenuOpen
	MainFrame.Visible = State.MenuOpen
end
ToggleBtn.MouseButton1Click:Connect(toggleMenu)
CloseBtn.MouseButton1Click:Connect(toggleMenu)

-- Tab Bar
local TabBar = Instance.new("Frame")
TabBar.Size = UDim2.new(1, -16, 0, 28)
TabBar.Position = UDim2.new(0, 8, 0, 42)
TabBar.BackgroundTransparency = 1
TabBar.Parent = MainFrame
local tabLayout = Instance.new("UIListLayout", TabBar)
tabLayout.FillDirection = Enum.FillDirection.Horizontal
tabLayout.Padding = UDim.new(0, 6)

-- Content Container
local ContentArea = Instance.new("Frame")
ContentArea.Size = UDim2.new(1, -16, 1, -78)
ContentArea.Position = UDim2.new(0, 8, 0, 74)
ContentArea.BackgroundTransparency = 1
ContentArea.Parent = MainFrame

local Pages = {}
local TabButtons = {}

local function createTab(name)
	local btn = Instance.new("TextButton")
	btn.Size = UDim2.new(0, 66, 1, 0)
	btn.BackgroundColor3 = Color3.fromRGB(20, 20, 20)
	btn.Text = name
	btn.TextColor3 = Color3.fromRGB(160, 160, 160)
	btn.Font = Enum.Font.GothamBold
	btn.TextSize = 11
	btn.AutoButtonColor = false
	btn.Parent = TabBar
	Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 4)
	local st = Instance.new("UIStroke", btn)
	st.Color = Color3.fromRGB(60, 60, 60)
	st.Thickness = 1

	local page = Instance.new("ScrollingFrame")
	page.Size = UDim2.new(1, 0, 1, 0)
	page.BackgroundTransparency = 1
	page.ScrollBarThickness = 2
	page.ScrollBarImageColor3 = Color3.fromRGB(255, 255, 255)
	page.CanvasSize = UDim2.new(0, 0, 0, 0)
	page.AutomaticCanvasSize = Enum.AutomaticSize.Y
	page.Visible = false
	page.Parent = ContentArea

	local layout = Instance.new("UIListLayout", page)
	layout.Padding = UDim.new(0, 6)
	layout.SortOrder = Enum.SortOrder.LayoutOrder

	Pages[name] = page
	TabButtons[name] = {btn = btn, stroke = st}

	btn.MouseButton1Click:Connect(function()
		State.ActiveTab = name
		for tName, p in pairs(Pages) do
			p.Visible = (tName == name)
			local tb = TabButtons[tName]
			if tName == name then
				tb.btn.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
				tb.btn.TextColor3 = Color3.fromRGB(0, 0, 0)
				tb.stroke.Color = Color3.fromRGB(255, 255, 255)
			else
				tb.btn.BackgroundColor3 = Color3.fromRGB(20, 20, 20)
				tb.btn.TextColor3 = Color3.fromRGB(160, 160, 160)
				tb.stroke.Color = Color3.fromRGB(60, 60, 60)
			end
		end
	end)
	return page
end

-- UI Controls Builders
local function addToggle(page, label, initial, callback)
	local row = Instance.new("Frame")
	row.Size = UDim2.new(1, -4, 0, 32)
	row.BackgroundColor3 = Color3.fromRGB(18, 18, 18)
	row.Parent = page
	Instance.new("UICorner", row).CornerRadius = UDim.new(0, 5)

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.new(1, -60, 1, 0)
	lbl.Position = UDim2.new(0, 10, 0, 0)
	lbl.BackgroundTransparency = 1
	lbl.Text = label
	lbl.TextColor3 = Color3.fromRGB(235, 235, 235)
	lbl.Font = Enum.Font.Gotham
	lbl.TextSize = 12
	lbl.TextXAlignment = Enum.TextXAlignment.Left
	lbl.Parent = row

	local box = Instance.new("TextButton")
	box.Size = UDim2.new(0, 40, 0, 20)
	box.Position = UDim2.new(1, -48, 0.5, -10)
	box.BackgroundColor3 = initial and Color3.fromRGB(255, 255, 255) or Color3.fromRGB(35, 35, 35)
	box.Text = initial and "ON" or "OFF"
	box.TextColor3 = initial and Color3.fromRGB(0, 0, 0) or Color3.fromRGB(180, 180, 180)
	box.Font = Enum.Font.GothamBold
	box.TextSize = 10
	box.AutoButtonColor = false
	box.Parent = row
	Instance.new("UICorner", box).CornerRadius = UDim.new(0, 4)

	local val = initial
	local function setVal(v)
		val = v
		box.BackgroundColor3 = val and Color3.fromRGB(255, 255, 255) or Color3.fromRGB(35, 35, 35)
		box.Text = val and "ON" or "OFF"
		box.TextColor3 = val and Color3.fromRGB(0, 0, 0) or Color3.fromRGB(180, 180, 180)
		callback(val)
	end
	box.MouseButton1Click:Connect(function() setVal(not val) end)
	return setVal
end

local function addSlider(page, label, min, max, initial, step, callback)
	local row = Instance.new("Frame")
	row.Size = UDim2.new(1, -4, 0, 42)
	row.BackgroundColor3 = Color3.fromRGB(18, 18, 18)
	row.Parent = page
	Instance.new("UICorner", row).CornerRadius = UDim.new(0, 5)

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.new(1, -20, 0, 18)
	lbl.Position = UDim2.new(0, 10, 0, 2)
	lbl.BackgroundTransparency = 1
	lbl.Text = string.format("%s: %s", label, tostring(initial))
	lbl.TextColor3 = Color3.fromRGB(235, 235, 235)
	lbl.Font = Enum.Font.Gotham
	lbl.TextSize = 11
	lbl.TextXAlignment = Enum.TextXAlignment.Left
	lbl.Parent = row

	local bar = Instance.new("Frame")
	bar.Size = UDim2.new(1, -20, 0, 8)
	bar.Position = UDim2.new(0, 10, 0, 25)
	bar.BackgroundColor3 = Color3.fromRGB(40, 40, 40)
	bar.Parent = row
	Instance.new("UICorner", bar).CornerRadius = UDim.new(0, 4)

	local fill = Instance.new("Frame")
	local pct = math.clamp((initial - min) / (max - min), 0, 1)
	fill.Size = UDim2.new(pct, 0, 1, 0)
	fill.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	fill.Parent = bar
	Instance.new("UICorner", fill).CornerRadius = UDim.new(0, 4)

	local dragging = false
	local function update(x)
		local p = math.clamp((x - bar.AbsolutePosition.X) / bar.AbsoluteSize.X, 0, 1)
		local v = min + (max - min) * p
		if step then v = math.floor(v / step + 0.5) * step end
		v = math.clamp(v, min, max)
		fill.Size = UDim2.new((v - min) / (max - min), 0, 1, 0)
		lbl.Text = string.format("%s: %s", label, string.format(step and step < 1 and "%.2f" or "%d", v))
		callback(v)
	end
	bar.InputBegan:Connect(function(i)
		if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
			dragging = true
			update(i.Position.X)
		end
	end)
	UserInputService.InputEnded:Connect(function(i)
		if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
			dragging = false
		end
	end)
	UserInputService.InputChanged:Connect(function(i)
		if dragging and (i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch) then
			update(i.Position.X)
		end
	end)
end

local function addCycle(page, label, options, initialIdx, callback)
	local row = Instance.new("Frame")
	row.Size = UDim2.new(1, -4, 0, 32)
	row.BackgroundColor3 = Color3.fromRGB(18, 18, 18)
	row.Parent = page
	Instance.new("UICorner", row).CornerRadius = UDim.new(0, 5)

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.new(0.5, 0, 1, 0)
	lbl.Position = UDim2.new(0, 10, 0, 0)
	lbl.BackgroundTransparency = 1
	lbl.Text = label
	lbl.TextColor3 = Color3.fromRGB(235, 235, 235)
	lbl.Font = Enum.Font.Gotham
	lbl.TextSize = 12
	lbl.TextXAlignment = Enum.TextXAlignment.Left
	lbl.Parent = row

	local btn = Instance.new("TextButton")
	btn.Size = UDim2.new(0.45, -10, 0, 22)
	btn.Position = UDim2.new(0.55, 0, 0.5, -11)
	btn.BackgroundColor3 = Color3.fromRGB(35, 35, 35)
	btn.TextColor3 = Color3.fromRGB(255, 255, 255)
	btn.Font = Enum.Font.GothamBold
	btn.TextSize = 10
	btn.Parent = row
	Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 4)

	local idx = initialIdx or 1
	btn.Text = tostring(options[idx].name or options[idx])
	btn.MouseButton1Click:Connect(function()
		idx = (idx % #options) + 1
		btn.Text = tostring(options[idx].name or options[idx])
		callback(options[idx].val or options[idx])
	end)
end

-- Create Tabs
local pESP = createTab("ESP")
local pAIM = createTab("AIM")
local pCHAMS = createTab("CHAMS")
local pMISC = createTab("MISC")
local pUI = createTab("UI")

-- Activate first tab
TabButtons["ESP"].btn.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
TabButtons["ESP"].btn.TextColor3 = Color3.fromRGB(0, 0, 0)
TabButtons["ESP"].stroke.Color = Color3.fromRGB(255, 255, 255)
pESP.Visible = true

-- Populate ESP
local setESPEnabled = addToggle(pESP, "ESP Enabled", State.ESP.Enabled, function(v) State.ESP.Enabled = v end)
addToggle(pESP, "Team Check", State.ESP.TeamCheck, function(v) State.ESP.TeamCheck = v end)
addToggle(pESP, "Boxes", State.ESP.Boxes, function(v) State.ESP.Boxes = v end)
addToggle(pESP, "Skeleton", State.ESP.Skeleton, function(v) State.ESP.Skeleton = v end)
addToggle(pESP, "Names & Distance", State.ESP.Names, function(v) State.ESP.Names = v; State.ESP.Distance = v end)
addToggle(pESP, "Health Bar", State.ESP.Health, function(v) State.ESP.Health = v end)
addToggle(pESP, "Weapon Text", State.ESP.WeaponText, function(v) State.ESP.WeaponText = v end)
addToggle(pESP, "Weapon Photo (Icon)", State.ESP.WeaponIcon, function(v) State.ESP.WeaponIcon = v end)
addToggle(pESP, "Armor Text", State.ESP.ArmorText, function(v) State.ESP.ArmorText = v end)
addToggle(pESP, "Armor Photo (Icon)", State.ESP.ArmorIcon, function(v) State.ESP.ArmorIcon = v end)
addSlider(pESP, "Max Distance", 100, 2500, State.ESP.MaxDistance, 50, function(v) State.ESP.MaxDistance = v end)

-- Populate AIM
local setAimEnabled = addToggle(pAIM, "Aimbot (Camera)", State.Aim.Enabled, function(v) State.Aim.Enabled = v end)
local setSilentEnabled = addToggle(pAIM, "Silent Aim", State.Aim.SilentAim, function(v) State.Aim.SilentAim = v end)
addToggle(pAIM, "Team Check", State.Aim.TeamCheck, function(v) State.Aim.TeamCheck = v end)
addToggle(pAIM, "Visible Check", State.Aim.VisibleCheck, function(v) State.Aim.VisibleCheck = v end)
addToggle(pAIM, "Show FOV Circle", State.Aim.ShowFOV, function(v) State.Aim.ShowFOV = v end)
addSlider(pAIM, "FOV Radius", 30, 400, State.Aim.FOV, 5, function(v) State.Aim.FOV = v end)
addSlider(pAIM, "Smoothness", 0.05, 1, State.Aim.Smoothness, 0.05, function(v) State.Aim.Smoothness = v end)
addCycle(pAIM, "Target Part", {"Head", "HumanoidRootPart"}, 1, function(v) State.Aim.TargetPart = v end)

-- Color & Material Presets for Chams
local ColorPresets = {
	{name = "White", val = Color3.fromRGB(255, 255, 255)},
	{name = "Black", val = Color3.fromRGB(15, 15, 15)},
	{name = "Red", val = Color3.fromRGB(255, 60, 60)},
	{name = "Cyan", val = Color3.fromRGB(60, 220, 255)},
	{name = "Purple", val = Color3.fromRGB(180, 80, 255)},
	{name = "Green", val = Color3.fromRGB(80, 255, 120)},
}
local MatPresets = {
	{name = "ForceField", val = Enum.Material.ForceField},
	{name = "Neon", val = Enum.Material.Neon},
	{name = "Glass", val = Enum.Material.Glass},
	{name = "SmoothPlastic", val = Enum.Material.SmoothPlastic},
}

-- Populate CHAMS
addToggle(pCHAMS, "Enemy Chams", State.Chams.EnemyEnabled, function(v) State.Chams.EnemyEnabled = v end)
addCycle(pCHAMS, "Enemy Color", ColorPresets, 1, function(v) State.Chams.EnemyColor = v end)
addCycle(pCHAMS, "Enemy Material", MatPresets, 1, function(v) State.Chams.EnemyMaterial = v end)
addToggle(pCHAMS, "Hands Chams", State.Chams.HandsEnabled, function(v) State.Chams.HandsEnabled = v end)
addCycle(pCHAMS, "Hands Color", ColorPresets, 1, function(v) State.Chams.HandsColor = v end)
addCycle(pCHAMS, "Hands Material", MatPresets, 1, function(v) State.Chams.HandsMaterial = v end)
addToggle(pCHAMS, "Weapon Chams", State.Chams.WeaponEnabled, function(v) State.Chams.WeaponEnabled = v end)
addCycle(pCHAMS, "Weapon Color", ColorPresets, 1, function(v) State.Chams.WeaponColor = v end)
addCycle(pCHAMS, "Weapon Material", MatPresets, 2, function(v) State.Chams.WeaponMaterial = v end)

-- Populate MISC
addToggle(pMISC, "No Recoil", State.Misc.NoRecoil, function(v) State.Misc.NoRecoil = v end)
addToggle(pMISC, "No Spread", State.Misc.NoSpread, function(v) State.Misc.NoSpread = v end)
addToggle(pMISC, "Fullbright", State.Misc.Fullbright, function(v) State.Misc.Fullbright = v end)
addCycle(pMISC, "Fullbright Color", ColorPresets, 1, function(v) State.Misc.FullbrightColor = v end)
addToggle(pMISC, "Custom Fog", State.Misc.CustomFog, function(v) State.Misc.CustomFog = v end)
addCycle(pMISC, "Fog Color", ColorPresets, 1, function(v) State.Misc.FogColor = v end)
addSlider(pMISC, "Fog Distance", 50, 2000, State.Misc.FogEnd, 50, function(v) State.Misc.FogEnd = v end)
addToggle(pMISC, "FPS Boost", State.Misc.FPSBoost, function(v)
	State.Misc.FPSBoost = v
	if v then
		Lighting.GlobalShadows = false
		for _, obj in ipairs(Workspace:GetDescendants()) do
			if obj:IsA("ParticleEmitter") or obj:IsA("Trail") or obj:IsA("Smoke") or obj:IsA("Fire") then
				obj.Enabled = false
			elseif obj:IsA("BasePart") then
				obj.CastShadow = false
			end
		end
		for _, eff in ipairs(Lighting:GetChildren()) do
			if eff:IsA("PostEffect") then eff.Enabled = false end
		end
	end
end)
addToggle(pMISC, "Custom FOV", State.Misc.CustomFOV, function(v) State.Misc.CustomFOV = v end)
addSlider(pMISC, "FOV Value", 50, 120, State.Misc.FOVValue, 1, function(v) State.Misc.FOVValue = v end)
local setFreecamEnabled = addToggle(pMISC, "Freecam", State.Misc.Freecam, function(v) State.Misc.Freecam = v end)
addSlider(pMISC, "Freecam Speed", 0.5, 5, State.Misc.FreecamSpeed, 0.25, function(v) State.Misc.FreecamSpeed = v end)

-- ==========================================
-- External Quick-Action Floating Buttons
-- ==========================================
local QuickButtonsGui = {}
local function createQuickButton(key, labelText, defaultPos, getState, setState)
	local btn = Instance.new("TextButton")
	btn.Name = "Quick_" .. key
	btn.Size = UDim2.new(0, 68, 0, 34)
	btn.Position = defaultPos
	btn.BackgroundColor3 = Color3.fromRGB(14, 14, 14)
	btn.TextColor3 = Color3.fromRGB(255, 255, 255)
	btn.Font = Enum.Font.GothamBold
	btn.TextSize = 11
	btn.Text = labelText
	btn.Visible = State.QuickButtons[key]
	btn.AutoButtonColor = false
	btn.Parent = ScreenGui
	Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 6)
	local st = Instance.new("UIStroke", btn)
	st.Color = Color3.fromRGB(120, 120, 120)
	st.Thickness = 1
	makeDraggable(btn)

	local function refresh()
		local active = getState()
		btn.BackgroundColor3 = active and Color3.fromRGB(255, 255, 255) or Color3.fromRGB(14, 14, 14)
		btn.TextColor3 = active and Color3.fromRGB(0, 0, 0) or Color3.fromRGB(255, 255, 255)
		st.Color = active and Color3.fromRGB(255, 255, 255) or Color3.fromRGB(120, 120, 120)
	end
	btn.MouseButton1Click:Connect(function()
		setState(not getState())
		refresh()
	end)
	QuickButtonsGui[key] = {btn = btn, refresh = refresh}
end

createQuickButton("Aim", "AIM", UDim2.new(1, -84, 0.35, 0), function() return State.Aim.Enabled end, function(v) setAimEnabled(v) end)
createQuickButton("SilentAim", "SILENT", UDim2.new(1, -84, 0.35, 42), function() return State.Aim.SilentAim end, function(v) setSilentEnabled(v) end)
createQuickButton("Freecam", "FREECAM", UDim2.new(1, -84, 0.35, 84), function() return State.Misc.Freecam end, function(v) setFreecamEnabled(v) end)
createQuickButton("ESP", "ESP", UDim2.new(1, -84, 0.35, 126), function() return State.ESP.Enabled end, function(v) setESPEnabled(v) end)

-- Populate UI Tab (toggle external quick buttons)
addToggle(pUI, "Quick Btn: AIM", State.QuickButtons.Aim, function(v) State.QuickButtons.Aim = v; QuickButtonsGui.Aim.btn.Visible = v end)
addToggle(pUI, "Quick Btn: SILENT", State.QuickButtons.SilentAim, function(v) State.QuickButtons.SilentAim = v; QuickButtonsGui.SilentAim.btn.Visible = v end)
addToggle(pUI, "Quick Btn: FREECAM", State.QuickButtons.Freecam, function(v) State.QuickButtons.Freecam = v; QuickButtonsGui.Freecam.btn.Visible = v end)
addToggle(pUI, "Quick Btn: ESP", State.QuickButtons.ESP, function(v) State.QuickButtons.ESP = v; QuickButtonsGui.ESP.btn.Visible = v end)

-- ==========================================
-- No Recoil / No Spread Hooks
-- ==========================================
if Ballistics and type(Ballistics) == "table" and Ballistics.Spread then
	local oldSpread = Ballistics.Spread
	Ballistics.Spread = function(dir, seed, count, angle)
		if State.Misc.NoSpread then
			local out = {}
			for i = 1, (count or 1) do
				out[i] = dir.Unit
			end
			return out
		end
		return oldSpread(dir, seed, count, angle)
	end
end

if ItemConfig and type(ItemConfig) == "table" then
	local origStats = {}
	for k, item in pairs(ItemConfig) do
		if type(item) == "table" then
			origStats[k] = {
				Recoil = item.Recoil,
				Spread = item.Spread,
				HipSpread = item.HipSpread,
				AimSpread = item.AimSpread,
			}
		end
	end
	RunService.Heartbeat:Connect(function()
		for k, item in pairs(ItemConfig) do
			if type(item) == "table" and origStats[k] then
				if State.Misc.NoRecoil and item.Recoil ~= nil then
					item.Recoil = 0
				elseif not State.Misc.NoRecoil and origStats[k].Recoil ~= nil then
					item.Recoil = origStats[k].Recoil
				end
				if State.Misc.NoSpread then
					if item.Spread ~= nil then item.Spread = 0 end
					if item.HipSpread ~= nil then item.HipSpread = 0 end
					if item.AimSpread ~= nil then item.AimSpread = 0 end
				else
					if origStats[k].Spread ~= nil then item.Spread = origStats[k].Spread end
					if origStats[k].HipSpread ~= nil then item.HipSpread = origStats[k].HipSpread end
					if origStats[k].AimSpread ~= nil then item.AimSpread = origStats[k].AimSpread end
				end
			end
		end
	end)
end

-- ==========================================
-- Aimbot & Silent Aim
-- ==========================================
local FOVCircle = Drawing.new("Circle")
FOVCircle.Color = Color3.fromRGB(255, 255, 255)
FOVCircle.Thickness = 1
FOVCircle.NumSides = 48
FOVCircle.Filled = false
FOVCircle.Visible = false

local function getClosestTarget()
	local center = Vector2.new(Camera.ViewportSize.X / 2, Camera.ViewportSize.Y / 2)
	local bestPart, bestDist = nil, State.Aim.FOV
	for _, plr in ipairs(Players:GetPlayers()) do
		if isEnemy(plr) and plr.Character then
			local hum = plr.Character:FindFirstChildOfClass("Humanoid")
			local part = plr.Character:FindFirstChild(State.Aim.TargetPart) or plr.Character:FindFirstChild("HumanoidRootPart")
			if hum and hum.Health > 0 and part then
				local pos, onScreen = Camera:WorldToViewportPoint(part.Position)
				if onScreen then
					local dist = (Vector2.new(pos.X, pos.Y) - center).Magnitude
					if dist < bestDist then
						if State.Aim.VisibleCheck then
							local params = RaycastParams.new()
							params.FilterType = Enum.RaycastFilterType.Exclude
							params.FilterDescendantsInstances = {LocalPlayer.Character, Camera}
							local res = Workspace:Raycast(Camera.CFrame.Position, part.Position - Camera.CFrame.Position, params)
							if res and not res.Instance:IsDescendantOf(plr.Character) then
								continue
							end
						end
						bestDist = dist
						bestPart = part
					end
				end
			end
		end
	end
	return bestPart
end

-- Silent Aim Hook
if hookmetamethod then
	local oldNamecall
	oldNamecall = hookmetamethod(game, "__namecall", function(self, ...)
		local method = getnamecallmethod()
		if State.Aim.SilentAim and not checkcaller() and self == Workspace and method == "Raycast" then
			local args = {...}
			local origin = args[1]
			if typeof(origin) == "Vector3" then
				local target = getClosestTarget()
				if target then
					local dir = (target.Position - origin).Unit * (args[2] and args[2].Magnitude or 1000)
					args[2] = dir
					return oldNamecall(self, unpack(args))
				end
			end
		end
		return oldNamecall(self, ...)
	end)
end

-- ==========================================
-- ESP (Drawing + Icon Billboard/Overlay)
-- ==========================================
local ESPCache = {}

local function createESP(plr)
	local box = Drawing.new("Square")
	box.Thickness = 1
	box.Color = Color3.fromRGB(255, 255, 255)
	box.Filled = false
	box.Visible = false

	local nameTxt = Drawing.new("Text")
	nameTxt.Size = 13
	nameTxt.Center = true
	nameTxt.Outline = true
	nameTxt.Color = Color3.fromRGB(255, 255, 255)
	nameTxt.Visible = false

	local infoTxt = Drawing.new("Text")
	infoTxt.Size = 11
	infoTxt.Center = true
	infoTxt.Outline = true
	infoTxt.Color = Color3.fromRGB(210, 210, 210)
	infoTxt.Visible = false

	local hpBar = Drawing.new("Line")
	hpBar.Thickness = 2
	hpBar.Visible = false

	local bones = {}
	for i = 1, 14 do
		local l = Drawing.new("Line")
		l.Thickness = 1
		l.Color = Color3.fromRGB(255, 255, 255)
		l.Visible = false
		bones[i] = l
	end

	-- Weapon & Armor Icon Frame in ScreenGui
	local iconHolder = Instance.new("Frame")
	iconHolder.BackgroundTransparency = 1
	iconHolder.Size = UDim2.new(0, 80, 0, 26)
	iconHolder.Visible = false
	iconHolder.Parent = ScreenGui
	local il = Instance.new("UIListLayout", iconHolder)
	il.FillDirection = Enum.FillDirection.Horizontal
	il.HorizontalAlignment = Enum.HorizontalAlignment.Center
	il.Padding = UDim.new(0, 3)

	local wIcon = Instance.new("ImageLabel")
	wIcon.Size = UDim2.new(0, 22, 0, 22)
	wIcon.BackgroundColor3 = Color3.fromRGB(15, 15, 15)
	wIcon.BackgroundTransparency = 0.3
	wIcon.Visible = false
	wIcon.Parent = iconHolder
	Instance.new("UICorner", wIcon).CornerRadius = UDim.new(0, 3)

	local aIcon = Instance.new("ImageLabel")
	aIcon.Size = UDim2.new(0, 22, 0, 22)
	aIcon.BackgroundColor3 = Color3.fromRGB(15, 15, 15)
	aIcon.BackgroundTransparency = 0.3
	aIcon.Visible = false
	aIcon.Parent = iconHolder
	Instance.new("UICorner", aIcon).CornerRadius = UDim.new(0, 3)

	ESPCache[plr] = {
		box = box, nameTxt = nameTxt, infoTxt = infoTxt, hpBar = hpBar, bones = bones,
		iconHolder = iconHolder, wIcon = wIcon, aIcon = aIcon
	}
end

local function removeESP(plr)
	local c = ESPCache[plr]
	if not c then return end
	c.box:Remove()
	c.nameTxt:Remove()
	c.infoTxt:Remove()
	c.hpBar:Remove()
	for _, b in ipairs(c.bones) do b:Remove() end
	c.iconHolder:Destroy()
	ESPCache[plr] = nil
end

Players.PlayerRemoving:Connect(removeESP)

local R15Pairs = {
	{"Head", "UpperTorso"}, {"UpperTorso", "LowerTorso"},
	{"UpperTorso", "LeftUpperArm"}, {"LeftUpperArm", "LeftLowerArm"}, {"LeftLowerArm", "LeftHand"},
	{"UpperTorso", "RightUpperArm"}, {"RightUpperArm", "RightLowerArm"}, {"RightLowerArm", "RightHand"},
	{"LowerTorso", "LeftUpperLeg"}, {"LeftUpperLeg", "LeftLowerLeg"}, {"LeftLowerLeg", "LeftFoot"},
	{"LowerTorso", "RightUpperLeg"}, {"RightUpperLeg", "RightLowerLeg"}, {"RightLowerLeg", "RightFoot"},
}

-- ==========================================
-- Chams Updater
-- ==========================================
local function applyChamsToModel(model, enabled, color, material)
	if not model then return end
	for _, p in ipairs(model:GetDescendants()) do
		if p:IsA("BasePart") then
			if enabled then
				p.Color = color
				p.Material = material
			end
		end
	end
end

-- ==========================================
-- Main Render Loop
-- ==========================================
local freecamCF = Camera.CFrame
local wasFreecam = false

RunService.RenderStepped:Connect(function(dt)
	-- FOV Circle
	FOVCircle.Position = Vector2.new(Camera.ViewportSize.X / 2, Camera.ViewportSize.Y / 2)
	FOVCircle.Radius = State.Aim.FOV
	FOVCircle.Visible = State.Aim.ShowFOV and (State.Aim.Enabled or State.Aim.SilentAim)

	-- Custom FOV
	if State.Misc.CustomFOV then
		Camera.FieldOfView = State.Misc.FOVValue
	end

	-- Fullbright
	if State.Misc.Fullbright then
		Lighting.Ambient = State.Misc.FullbrightColor
		Lighting.OutdoorAmbient = State.Misc.FullbrightColor
		Lighting.Brightness = 2
		Lighting.ClockTime = 14
	end

	-- Custom Fog
	if State.Misc.CustomFog then
		Lighting.FogColor = State.Misc.FogColor
		Lighting.FogEnd = State.Misc.FogEnd
		Lighting.FogStart = 0
	end

	-- Freecam
	if State.Misc.Freecam then
		if not wasFreecam then
			freecamCF = Camera.CFrame
			wasFreecam = true
		end
		Camera.CameraType = Enum.CameraType.Scriptable
		local move = Vector3.zero
		if UserInputService:IsKeyDown(Enum.KeyCode.W) then move += freecamCF.LookVector end
		if UserInputService:IsKeyDown(Enum.KeyCode.S) then move -= freecamCF.LookVector end
		if UserInputService:IsKeyDown(Enum.KeyCode.A) then move -= freecamCF.RightVector end
		if UserInputService:IsKeyDown(Enum.KeyCode.D) then move += freecamCF.RightVector end
		if UserInputService:IsKeyDown(Enum.KeyCode.E) then move += Vector3.new(0, 1, 0) end
		if UserInputService:IsKeyDown(Enum.KeyCode.Q) then move -= Vector3.new(0, 1, 0) end
		freecamCF = freecamCF + move * State.Misc.FreecamSpeed * (dt * 60)
		Camera.CFrame = freecamCF
	elseif wasFreecam then
		wasFreecam = false
		Camera.CameraType = Enum.CameraType.Custom
	end

	-- Camera Aimbot
	if State.Aim.Enabled and not State.Misc.Freecam then
		local target = getClosestTarget()
		if target then
			local desired = CFrame.lookAt(Camera.CFrame.Position, target.Position)
			Camera.CFrame = Camera.CFrame:Lerp(desired, State.Aim.Smoothness)
		end
	end

	-- Viewmodel Chams (Hands & Weapon)
	if State.Chams.HandsEnabled or State.Chams.WeaponEnabled then
		for _, child in ipairs(Camera:GetChildren()) do
			if child:IsA("Model") then
				for _, part in ipairs(child:GetDescendants()) do
					if part:IsA("BasePart") then
						local n = string.lower(part.Name)
						local isHand = string.find(n, "arm") or string.find(n, "hand") or string.find(n, "sleeve")
						if isHand and State.Chams.HandsEnabled then
							part.Color = State.Chams.HandsColor
							part.Material = State.Chams.HandsMaterial
						elseif not isHand and State.Chams.WeaponEnabled then
							part.Color = State.Chams.WeaponColor
							part.Material = State.Chams.WeaponMaterial
						end
					end
				end
			end
		end
	end

	-- ESP & Enemy Chams
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr ~= LocalPlayer then
			if not ESPCache[plr] then createESP(plr) end
			local c = ESPCache[plr]
			local char = plr.Character
			local hum = char and char:FindFirstChildOfClass("Humanoid")
			local hrp = char and char:FindFirstChild("HumanoidRootPart")

			-- Enemy Chams
			if char and isEnemy(plr) and State.Chams.EnemyEnabled then
				local hl = char:FindFirstChild("OcelCham") or Instance.new("Highlight")
				hl.Name = "OcelCham"
				hl.FillColor = State.Chams.EnemyColor
				hl.OutlineColor = State.Chams.EnemyOutline
				hl.FillTransparency = 0.45
				hl.OutlineTransparency = 0
				hl.Parent = char
				applyChamsToModel(char, true, State.Chams.EnemyColor, State.Chams.EnemyMaterial)
			elseif char and char:FindFirstChild("OcelCham") then
				char.OcelCham:Destroy()
			end

			local show = State.ESP.Enabled and isEnemy(plr) and char and hum and hum.Health > 0 and hrp
			if show then
				local dist = (Camera.CFrame.Position - hrp.Position).Magnitude
				if dist > State.ESP.MaxDistance then show = false end
			end

			if show then
				local pos, onScreen = Camera:WorldToViewportPoint(hrp.Position)
				if onScreen then
					local scale = 1 / (pos.Z * math.tan(math.rad(Camera.FieldOfView / 2)) * 2) * Camera.ViewportSize.Y
					local w, h = math.max(18, scale * 2.2), math.max(28, scale * 3.2)
					local x, y = pos.X - w / 2, pos.Y - h / 2

					c.box.Visible = State.ESP.Boxes
					c.box.Size = Vector2.new(w, h)
					c.box.Position = Vector2.new(x, y)

					c.nameTxt.Visible = State.ESP.Names
					c.nameTxt.Text = string.format("%s [%dm]", plr.Name, math.floor((Camera.CFrame.Position - hrp.Position).Magnitude))
					c.nameTxt.Position = Vector2.new(pos.X, y - 16)

					if State.ESP.Health then
						local hpPct = math.clamp(hum.Health / math.max(1, hum.MaxHealth), 0, 1)
						c.hpBar.Visible = true
						c.hpBar.From = Vector2.new(x - 5, y + h)
						c.hpBar.To = Vector2.new(x - 5, y + h - h * hpPct)
						c.hpBar.Color = Color3.fromRGB(255 * (1 - hpPct), 255 * hpPct, 60)
					else
						c.hpBar.Visible = false
					end

					-- Weapon & Armor text + icons
					local wep = getCharacterWeapon(char)
					local armors = getCharacterArmor(char)
					local infoParts = {}
					if State.ESP.WeaponText and wep then table.insert(infoParts, wep) end
					if State.ESP.ArmorText and #armors > 0 then table.insert(infoParts, table.concat(armors, ", ")) end
					c.infoTxt.Visible = #infoParts > 0
					c.infoTxt.Text = table.concat(infoParts, " | ")
					c.infoTxt.Position = Vector2.new(pos.X, y + h + 4)

					local wImg = (State.ESP.WeaponIcon and wep) and getIcon(wep) or ""
					local aImg = (State.ESP.ArmorIcon and #armors > 0) and getIcon(armors[1]) or ""
					c.wIcon.Image = wImg
					c.wIcon.Visible = (wImg ~= "")
					c.aIcon.Image = aImg
					c.aIcon.Visible = (aImg ~= "")
					c.iconHolder.Visible = (c.wIcon.Visible or c.aIcon.Visible)
					c.iconHolder.Position = UDim2.new(0, pos.X - 40, 0, y + h + 18)

					-- Skeleton
					if State.ESP.Skeleton then
						for i, pair in ipairs(R15Pairs) do
							local p1, p2 = char:FindFirstChild(pair[1]), char:FindFirstChild(pair[2])
							if p1 and p2 then
								local v1, o1 = Camera:WorldToViewportPoint(p1.Position)
								local v2, o2 = Camera:WorldToViewportPoint(p2.Position)
								if o1 and o2 then
									c.bones[i].From = Vector2.new(v1.X, v1.Y)
									c.bones[i].To = Vector2.new(v2.X, v2.Y)
									c.bones[i].Visible = true
								else
									c.bones[i].Visible = false
								end
							else
								c.bones[i].Visible = false
							end
						end
					else
						for _, b in ipairs(c.bones) do b.Visible = false end
					end
				else
					c.box.Visible = false; c.nameTxt.Visible = false; c.infoTxt.Visible = false
					c.hpBar.Visible = false; c.iconHolder.Visible = false
					for _, b in ipairs(c.bones) do b.Visible = false end
				end
			else
				c.box.Visible = false; c.nameTxt.Visible = false; c.infoTxt.Visible = false
				c.hpBar.Visible = false; c.iconHolder.Visible = false
				for _, b in ipairs(c.bones) do b.Visible = false end
			end
		end
	end
end)
