--[[
	OcelHub — клиентский скрипт для executor'а (Roblox, мобильные и ПК).
	Стиль: чёрно-белое минималистичное меню, плавающая кнопка, горячие кнопки на экране.

	Провенанс игровых данных — см. README.md, раздел «Что откуда взято».
	Коротко (всё прочитано в дампе Scripts_108902722185264.rbxlx):
	  * персонажи — R15, здоровье в Humanoid.Health/MaxHealth;
	  * атрибуты персонажа: Dead, Downed, AdminInvisible (AimAssist.lua:27);
	  * оружие в руках персонажа — Tool с атрибутом ItemId (ThirdPersonController.lua:234);
	  * ItemConfig.Get(id) -> {Name, Icon, Gun, Viewmodel, ...}, IconConfig[id] -> rbxassetid;
	  * броня — ArmorConfig.Pieces[id] = {Name, Slots, ...}, иконки в IconConfig[id];
	  * имена — PublicName.Get(player) (учитывает AnonName);
	  * команда — ремоуты TeamUi ({Members={{UserId=...}}}) и TeamPositions ({u,n,p});
	  * FireGun: Net.Fire("FireGun", origin, dir, seed, spread) для V2-оружия
	    (ViewmodelController.lua:5436) и ("FireGun", origin, dir, seed) для старого (5968);
	  * каждый вызов ремоута подписывается Seal.Tag(AcK, name, argc, args) (Net.lua, Seal.lua);
	  * отдача — клиентская, ViewmodelController: "ViewmodelUpdate" на Camera+1 (201);
	  * FOV — SprintController: "SprintFov" на Camera+2 (202);
	  * освещение — NightLighting перезаписывает Lighting каждый RenderStepped;
	  * локальный viewmodel — Model "Viewmodel" внутри workspace.CurrentCamera.

	Всё, что не подтверждено дампом, помечено в README как UNVERIFIED / GATED.
]]

--=====================================================================================
-- 0. Константы и конфиг по умолчанию
--=====================================================================================

local SCRIPT_NAME = "OcelHub"
local CONFIG_FILE = "ocelhub_config.json"
local CONFIG_VERSION = 1

-- Приоритеты рендер-степа (значения Enum.RenderPriority; проверены по дампу:
-- Camera=200, ViewmodelUpdate=201, ViewmodelGloves/SprintFov/Freelook=202, Last=2000).
local PRIO_PRE_CAMERA = Enum.RenderPriority.Camera.Value        -- 200: снимок камеры до отдачи (после CameraModule)
local PRIO_WORLD = Enum.RenderPriority.Camera.Value + 4        -- 204: no-recoil коррекция, FOV, свет, туман, fps boost
local PRIO_AIM = Enum.RenderPriority.Last.Value                -- 2000: обычный аим (после встроенного AimAssistEnd)
local PRIO_POST = Enum.RenderPriority.Last.Value + 3           -- 2003: freecam, esp, chams, цель для silent aim

-- 1 метр = 3.571 стада: коэффициент из ItemConfig (Gun.Speed = SpeedMs * 3.571, Range = RangeM * 3.571).
local STUDS_PER_METER = 3.571

local DEFAULTS = {
	version = CONFIG_VERSION,
	esp = {
		enabled = false,
		box = true,
		skeleton = true,
		name = true,
		health = true,
		distance = true,
		weapon = true,
		weaponIcon = true,
		armor = true,
		armorIcons = true,
		teamCheck = false,
		maxDistance = 600,
		primaryColor = { r = 255, g = 255, b = 255 },
		teamColor = { r = 110, g = 190, b = 255 },
		textColor = { r = 240, g = 240, b = 240 },
		dimColor = { r = 175, g = 175, b = 175 },
	},
	aim = {
		enabled = false,
		mode = "Hold",          -- Hold | Toggle
		fov = 90,               -- половина угла конуса вокруг прицела, градусы
		smooth = 8,             -- 0 = мгновенно, больше = плавнее
		maxDistance = 350,      -- метры
		bone = "Chest",         -- Head | Chest | Nearest
		visibleOnly = true,
		teamCheck = true,
	},
	silent = {
		enabled = false,
		fov = 140,
		maxDistance = 400,
		bone = "Head",          -- Head | Chest | Nearest
		visibleOnly = false,
		teamCheck = true,
		melee = true,           -- перенаправлять и SwingTool (ближний бой)
	},
	world = {
		noRecoil = false,
		noSpread = false,
		fullbright = false,
		fullbrightColor = { r = 255, g = 255, b = 255 },
		fog = false,
		fogColor = { r = 160, g = 180, b = 200 },
		fogStart = 0,
		fogEnd = 1200,
		fpsBoost = false,
		fov = false,
		fovValue = 90,
		freecam = false,
		freecamSpeed = 60,
	},
	chams = {
		enemies = false,
		style = "Both",         -- Fill | Outline | Both
		depth = "Always",       -- Always | Occluded
		fillColor = { r = 255, g = 255, b = 255 },
		outlineColor = { r = 255, g = 255, b = 255 },
		fillTransparency = 0.35,
		outlineTransparency = 0,
		maxDistance = 400,
		hands = false,
		handsColor = { r = 255, g = 255, b = 255 },
		handsMaterial = "Neon",
		weapon = false,
		weaponColor = { r = 255, g = 255, b = 255 },
		weaponMaterial = "Neon",
	},
	buttons = {
		showAim = true,
		showSilent = true,
		showFreecam = true,
		showEsp = false,
		menu = { x = 0.065, y = 0.09 },
		aim = { x = 0.94, y = 0.44 },
		silent = { x = 0.94, y = 0.57 },
		freecam = { x = 0.94, y = 0.70 },
		esp = { x = 0.94, y = 0.31 },
	},
}

local OPTIONS = {
	aimMode = { "Hold", "Toggle" },
	bone = { "Head", "Chest", "Nearest" },
	chamStyle = { "Fill", "Outline", "Both" },
	chamDepth = { "Always", "Occluded" },
	material = {
		"Neon", "ForceField", "Glass", "SmoothPlastic", "Plastic", "Metal", "Foil",
		"Marble", "Granite", "Slate", "Concrete", "Wood", "WoodPlanks", "DiamondPlate",
		"CorrodedMetal", "Fabric", "Ice", "Sandstone", "Limestone", "Basalt", "Pebble",
	},
}

--=====================================================================================
-- 1. Сервисы и утилиты
--=====================================================================================

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Lighting = game:GetService("Lighting")
local Workspace = workspace
local LocalPlayer = Players.LocalPlayer

local function clamp(v, a, b)
	if v < a then return a elseif v > b then return b end
	return v
end

local function round(v, step)
	step = step or 1
	return math.floor(v / step + 0.5) * step
end

local function deepCopy(v)
	if type(v) ~= "table" then return v end
	local out = {}
	for k, x in pairs(v) do out[k] = deepCopy(x) end
	return out
end

local function log(...)
	local parts = { "[OcelHub]" }
	for i = 1, select("#", ...) do parts[#parts + 1] = tostring(select(i, ...)) end
	print(table.concat(parts, " "))
end

-- Экранные координаты: WorldToViewportPoint даёт точку в пикселях вьюпорта (от 0,0).
-- ScreenGui с IgnoreGuiInset = true использует ту же систему координат.
local function worldToScreen(p)
	local cam = Workspace.CurrentCamera
	if not cam then return nil end
	-- Camera:WorldToViewportPoint возвращает Vector3(X, Y, Z=глубина), а не три числа.
	local vp = cam:WorldToViewportPoint(p)
	if vp.Z <= 0 then return nil end
	if vp.X ~= vp.X or vp.Y ~= vp.Y then return nil end
	return vp.X, vp.Y, vp.Z
end

local function color3FromTable(t)
	return Color3.fromRGB(clamp(round(t.r), 0, 255), clamp(round(t.g), 0, 255), clamp(round(t.b), 0, 255))
end

local function tableFromColor3(c)
	return { r = clamp(round(c.R * 255), 0, 255), g = clamp(round(c.G * 255), 0, 255), b = clamp(round(c.B * 255), 0, 255) }
end

local function colorToHex(c)
	return string.format("%02X%02X%02X", clamp(round(c.R * 255), 0, 255), clamp(round(c.G * 255), 0, 255), clamp(round(c.B * 255), 0, 255))
end

local function hexToColor(hex)
	hex = string.gsub(tostring(hex or ""), "[^%x]", "")
	if #hex == 3 then
		hex = string.sub(hex, 1, 1) .. string.sub(hex, 1, 1) .. string.sub(hex, 2, 2) .. string.sub(hex, 2, 2) .. string.sub(hex, 3, 3) .. string.sub(hex, 3, 3)
	end
	if #hex ~= 6 then return nil end
	local r = tonumber(string.sub(hex, 1, 2), 16)
	local g = tonumber(string.sub(hex, 3, 4), 16)
	local b = tonumber(string.sub(hex, 5, 6), 16)
	if not (r and g and b) then return nil end
	return Color3.fromRGB(r, g, b)
end

local function normalizeName(s)
	if type(s) ~= "string" then return "" end
	return (string.gsub(string.lower(s), "[^%w]", ""))
end

--=====================================================================================
-- 2. Хранилище конфига (in-memory + JSON-файл, если executor даёт writefile/readfile)
--=====================================================================================

local Cfg = deepCopy(DEFAULTS)
local saveScheduled = false

local function hasFileApi()
	return type(writefile) == "function" and type(readfile) == "function"
end

local function mergeValue(def, cur)
	if type(def) == "table" then
		if type(cur) ~= "table" then return deepCopy(def) end
		if def.r ~= nil and def.g ~= nil and def.b ~= nil then
			if type(cur.r) == "number" and type(cur.g) == "number" and type(cur.b) == "number" then
				return { r = clamp(round(cur.r), 0, 255), g = clamp(round(cur.g), 0, 255), b = clamp(round(cur.b), 0, 255) }
			end
			return deepCopy(def)
		end
		if def.x ~= nil and def.y ~= nil and def.r == nil then
			if type(cur.x) == "number" and type(cur.y) == "number" then
				return { x = clamp(cur.x, 0, 1), y = clamp(cur.y, 0, 1) }
			end
			return deepCopy(def)
		end
		local out = deepCopy(def)
		for k, v in pairs(def) do
			if cur[k] ~= nil then out[k] = mergeValue(v, cur[k]) end
		end
		return out
	elseif type(def) == "number" then
		if type(cur) == "number" and cur == cur and cur ~= math.huge and cur ~= -math.huge then return cur end
		return def
	elseif type(def) == "boolean" then
		if type(cur) == "boolean" then return cur end
		return def
	elseif type(def) == "string" then
		if type(cur) == "string" then return cur end
		return def
	end
	return deepCopy(def)
end

local function validateEnums()
	local function check(tbl, key, list, fallback)
		if not table.find(list, tbl[key]) then tbl[key] = fallback end
	end
	check(Cfg.aim, "mode", OPTIONS.aimMode, "Hold")
	check(Cfg.aim, "bone", OPTIONS.bone, "Chest")
	check(Cfg.silent, "bone", OPTIONS.bone, "Head")
	check(Cfg.chams, "style", OPTIONS.chamStyle, "Both")
	check(Cfg.chams, "depth", OPTIONS.chamDepth, "Always")
	check(Cfg.chams, "handsMaterial", OPTIONS.material, "Neon")
	check(Cfg.chams, "weaponMaterial", OPTIONS.material, "Neon")
end

local function loadConfig()
	if not hasFileApi() then return false end
	local ok, raw = pcall(readfile, CONFIG_FILE)
	if not ok or type(raw) ~= "string" or #raw == 0 then return false end
	local decoded
	local okJson, json = pcall(function()
		return game:GetService("HttpService"):JSONDecode(raw)
	end)
	if not okJson or type(json) ~= "table" then return false end
	decoded = mergeValue(DEFAULTS, json)
	Cfg = decoded
	Cfg.version = CONFIG_VERSION
	validateEnums()
	return true
end

local function saveConfigNow()
	if not hasFileApi() then return end
	local ok, err = pcall(function()
		writefile(CONFIG_FILE, game:GetService("HttpService"):JSONEncode(Cfg))
	end)
	if not ok then log("не удалось сохранить конфиг:", err) end
end

local saveConfig -- forward declaration (используется UI)
saveConfig = function()
	if saveScheduled then return end
	saveScheduled = true
	task.delay(1.2, function()
		saveScheduled = false
		saveConfigNow()
	end)
end

-- Доступ к вложенным ключам по пути: getPath({"esp","box"}), setPath({"esp","box"}, true)
local function getPath(path)
	local node = Cfg
	for i = 1, #path do
		node = node[path[i]]
		if node == nil then return nil end
	end
	return node
end

local function setPath(path, value)
	local node = Cfg
	for i = 1, #path - 1 do
		node = node[path[i]]
		if type(node) ~= "table" then return end
	end
	node[path[#path]] = value
end

local function colorAt(path)
	return color3FromTable(getPath(path))
end

--=====================================================================================
-- 3. Данные игры (конфиги из ReplicatedStorage)
--=====================================================================================

local Game = {
	shared = nil,
	itemConfig = nil,       -- ReplicatedStorage.Shared.Config.ItemConfig
	armorConfig = nil,      -- ReplicatedStorage.Shared.Config.ArmorConfig
	iconConfig = nil,       -- ReplicatedStorage.Shared.Config.IconConfig
	publicName = nil,       -- ReplicatedStorage.Shared.PublicName
	seal = nil,             -- ReplicatedStorage.Shared.Seal
	armorByNorm = {},       -- normalizeName(что угодно) -> pieceId
	armorPieces = {},       -- pieceId -> piece (ArmorConfig.Pieces[id])
	remotes = nil,
	ready = false,
}

local function safeRequire(parent, path)
	local node = parent
	for i = 1, #path do
		if not node then return nil end
		node = node:FindFirstChild(path[i])
	end
	if not node then return nil end
	local ok, res = pcall(require, node)
	if ok then return res end
	return nil
end

local function initGameData()
	Game.shared = ReplicatedStorage:FindFirstChild("Shared") or ReplicatedStorage:WaitForChild("Shared", 15)
	Game.remotes = ReplicatedStorage:FindFirstChild("Remotes") or ReplicatedStorage:WaitForChild("Remotes", 15)
	if not Game.shared then
		log("ReplicatedStorage.Shared не найден — игровые данные недоступны")
		return
	end
	Game.itemConfig = safeRequire(Game.shared, { "Config", "ItemConfig" })
	Game.armorConfig = safeRequire(Game.shared, { "Config", "ArmorConfig" })
	Game.iconConfig = safeRequire(Game.shared, { "Config", "IconConfig" })
	Game.publicName = safeRequire(Game.shared, { "PublicName" })
	Game.seal = safeRequire(Game.shared, { "Seal" })

	if Game.armorConfig and type(Game.armorConfig.Pieces) == "table" then
		for id, piece in pairs(Game.armorConfig.Pieces) do
			Game.armorPieces[id] = piece
			Game.armorByNorm[normalizeName(id)] = id
			if type(piece) == "table" and type(piece.Name) == "string" then
				Game.armorByNorm[normalizeName(piece.Name)] = id
			end
		end
	end
	Game.ready = true
end

local function publicNameOf(player)
	if Game.publicName and Game.publicName.Get then
		local ok, name = pcall(Game.publicName.Get, player)
		if ok and type(name) == "string" and name ~= "" then return name end
	end
	return player.DisplayName or player.Name
end

local function itemInfo(itemId)
	if type(itemId) ~= "string" or itemId == "" then return nil end
	local item = Game.itemConfig and Game.itemConfig.Get and Game.itemConfig.Get(itemId) or nil
	local name = item and item.Name or itemId
	local icon = item and item.Icon or nil
	if (not icon or icon == "") and Game.iconConfig then icon = Game.iconConfig[itemId] end
	return { id = itemId, name = name, icon = icon, item = item }
end

--=====================================================================================
-- 4. Команда: TeamUi и TeamPositions (как в AimAssist.lua и NameTagController.lua)
--=====================================================================================

local Team = {
	fromUi = {},     -- [userId] = true
	fromPos = {},    -- [userId] = true
}

local function isTeammate(player)
	if not player then return false end
	local id = player.UserId
	return Team.fromUi[id] == true or Team.fromPos[id] == true
end

local function bindTeamRemotes()
	local remotes = Game.remotes
	if not remotes then return end

	local teamUi = remotes:FindFirstChild("TeamUi")
	if teamUi and teamUi:IsA("RemoteEvent") then
		teamUi.OnClientEvent:Connect(function(payload)
			local fresh = {}
			if type(payload) == "table" and type(payload.Members) == "table" then
				for _, m in ipairs(payload.Members) do
					if type(m) == "table" and type(m.UserId) == "number" then fresh[m.UserId] = true end
				end
			end
			Team.fromUi = fresh
		end)
	end

	local teamPos = remotes:FindFirstChild("TeamPositions")
	if teamPos and teamPos:IsA("RemoteEvent") then
		teamPos.OnClientEvent:Connect(function(list)
			local fresh = {}
			if type(list) == "table" then
				for _, m in ipairs(list) do
					if type(m) == "table" and type(m.u) == "number" then fresh[m.u] = true end
				end
			end
			Team.fromPos = fresh
		end)
	end
end

--=====================================================================================
-- 5. Сущности (персонажи) и выбор цели
--=====================================================================================

local Entities = {
	cache = {},              -- [player] = {char=, t=, weapon=, armor=}
}

local function entityAlive(char)
	if not char or not char.Parent then return nil end
	local hum = char:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health <= 0 then return nil end
	if char:GetAttribute("Dead") or char:GetAttribute("Downed") or char:GetAttribute("AdminInvisible") == true then return nil end
	local root = char:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") then return nil end
	return hum, root
end

-- Оружие в руках: Tool с атрибутом ItemId (ThirdPersonController.lua:234, 255).
local function detectWeapon(char)
	local tool = char:FindFirstChildOfClass("Tool")
	if not tool then return nil end
	local id = tool:GetAttribute("ItemId")
	if type(id) ~= "string" or id == "" then return nil end
	local info = itemInfo(id)
	if not info then return nil end
	return info
end

-- Броня. GATED: дампом не подтверждено, что сервер репликует броню чужих персонажей.
-- Ищем id/имя детали брони в атрибутах персонажа и в именах/ItemId его потомков;
-- если сервер ничего не репликует — список будет пуст, ESP просто не рисует броню.
local function detectArmor(char)
	local found, seen = {}, {}
	local function consider(value)
		if type(value) ~= "string" or value == "" then return end
		local id = Game.armorByNorm[normalizeName(value)]
		if id and not seen[id] then
			seen[id] = true
			local piece = Game.armorPieces[id]
			found[#found + 1] = {
				id = id,
				name = piece and piece.Name or id,
				icon = Game.iconConfig and Game.iconConfig[id] or nil,
			}
		end
	end
	if next(Game.armorByNorm) == nil then return found end

	for _, value in pairs(char:GetAttributes()) do
		if type(value) == "string" then
			consider(value)
		elseif type(value) == "table" then
			for _, v in pairs(value) do consider(v) end
		end
	end
	for _, d in ipairs(char:GetDescendants()) do
		if d:IsA("Tool") or d:IsA("Accessory") or d:IsA("Folder") or d:IsA("Model") or d:IsA("BasePart") or d:IsA("StringValue") or d:IsA("ObjectValue") then
			local itemId = d:GetAttribute("ItemId")
			if type(itemId) == "string" then consider(itemId) end
			consider(d.Name)
		end
	end
	return found
end

-- Возвращает актуальные данные сущности; weapon/armor пересчитываются не чаще 4 раз в секунду.
local function entityInfo(player, char)
	local hum, root = entityAlive(char)
	if not hum then
		Entities.cache[player] = nil
		return nil
	end
	local now = os.clock()
	local cached = Entities.cache[player]
	if not cached or cached.char ~= char then
		cached = { char = char, t = 0, weapon = nil, armor = {} }
		Entities.cache[player] = cached
	end
	if now - cached.t >= 0.25 then
		cached.t = now
		cached.weapon = detectWeapon(char)
		cached.armor = detectArmor(char)
	end
	return {
		player = player,
		char = char,
		humanoid = hum,
		root = root,
		weapon = cached.weapon,
		armor = cached.armor,
	}
end

-- Точка прицеливания по «кости»: Head / Chest (UpperTorso, запасные варианты — R6 Torso, HumanoidRootPart).
local function bonePoint(char, bone)
	if bone == "Head" then
		local p = char:FindFirstChild("Head")
		if p and p:IsA("BasePart") then return p.Position end
		return nil
	elseif bone == "Chest" then
		local p = char:FindFirstChild("UpperTorso") or char:FindFirstChild("Torso") or char:FindFirstChild("HumanoidRootPart")
		if p and p:IsA("BasePart") then return p.Position end
		return nil
	end
	return nil
end

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
rayParams.IgnoreWater = true

local visCache = {}   -- [char] = {t=, [bone]=bool}

local function canSee(char, bone, point, camPos, now)
	local cached = visCache[char]
	if cached and now - cached.t < 0.08 and cached[bone] ~= nil then
		return cached[bone]
	end
	local cam = Workspace.CurrentCamera
	local filter = {}
	if LocalPlayer.Character then filter[#filter + 1] = LocalPlayer.Character end
	if cam then
		local vm = cam:FindFirstChild("Viewmodel")
		if vm then filter[#filter + 1] = vm end
	end
	filter[#filter + 1] = char
	rayParams.FilterDescendantsInstances = filter
	local ok, res = pcall(function()
		return Workspace:Raycast(camPos, point - camPos, rayParams)
	end)
	local visible = (not ok) and false or (res == nil or res.Instance:IsDescendantOf(char))
	if not cached or now - cached.t > 0.5 then
		cached = { t = now }
		visCache[char] = cached
	end
	cached[bone] = visible
	return visible
end

local Targets = {}

-- Чистая математика: угол между направлением взгляда и точкой (радианы) и дистанция в стадах.
function Targets.measure(camPos, look, point)
	local d = point - camPos
	local dist = d.Magnitude
	if dist < 1e-6 then return math.pi, 0 end
	local ang = math.acos(clamp(look:Dot(d / dist), -1, 1))
	return ang, dist
end

-- opts: fov (полный угол конуса, градусы), maxDistance (метры), bone (Head|Chest|Nearest),
--       visibleOnly (bool), teamCheck (bool)
-- Кандидаты в конусе сортируются по углу к прицелу; возвращается первый, прошедший проверку видимости.
function Targets.pick(opts)
	local cam = Workspace.CurrentCamera
	if not cam then return nil end
	local camCF = cam.CFrame
	local camPos = camCF.Position
	local look = camCF.LookVector
	local fovRad = math.rad(clamp(opts.fov or 90, 1, 180))
	local maxDist = (opts.maxDistance or 400) * STUDS_PER_METER
	local now = os.clock()
	local cone = {}
	local bones = (opts.bone == "Nearest") and { "Head", "Chest" } or { opts.bone or "Head" }

	for _, player in ipairs(Players:GetPlayers()) do
		if player ~= LocalPlayer and not (opts.teamCheck and isTeammate(player)) then
			local char = player.Character
			if entityAlive(char) then
				for _, bone in ipairs(bones) do
					local pt = bonePoint(char, bone)
					if pt then
						local ang, dist = Targets.measure(camPos, look, pt)
						if dist >= 1 and dist <= maxDist and ang <= fovRad then
							cone[#cone + 1] = { player = player, char = char, bone = bone, point = pt, dist = dist, angle = ang }
						end
					end
				end
			end
		end
	end
	if #cone == 0 then return nil end
	table.sort(cone, function(a, b) return a.angle < b.angle end)
	for _, c in ipairs(cone) do
		if (not opts.visibleOnly) or canSee(c.char, c.bone, c.point, camPos, now) then
			return c
		end
	end
	return nil
end

--=====================================================================================
-- 6. Runtime-состояние и диагностика
--=====================================================================================

local State = {
	loadedConfig = false,
	aimHeld = false,       -- кнопка AIM зажата / включена (в режиме Toggle)
	aimToggle = false,
	silentTarget = nil,    -- {player, char, point, bone, dist, angle}
	canUnload = {},
	diagnostics = {},
}

local function diag(key, ok, detail)
	State.diagnostics[key] = { ok = ok, detail = detail }
end


--=====================================================================================
-- 7. ESP: боксы, скелет, ник, HP, дистанция, оружие, броня, иконки
--=====================================================================================

local UiParent, UiParentKind = nil, "none"

local function resolveUiParent()
	if type(gethui) == "function" then
		local ok, h = pcall(gethui)
		if ok and typeof(h) == "Instance" then return h, "gethui" end
	end
	local ok, cg = pcall(function() return game:GetService("CoreGui") end)
	if ok and typeof(cg) == "Instance" then return cg, "CoreGui" end
	return LocalPlayer:FindFirstChild("PlayerGui") or LocalPlayer:WaitForChild("PlayerGui"), "PlayerGui"
end

local ESP_GUI_NAME = "OcelHub_ESP"
local ESP_LAYER = 5

local SKELETON_R15 = {
	{ "Head", "UpperTorso" }, { "UpperTorso", "LowerTorso" },
	{ "UpperTorso", "LeftUpperArm" }, { "LeftUpperArm", "LeftLowerArm" }, { "LeftLowerArm", "LeftHand" },
	{ "UpperTorso", "RightUpperArm" }, { "RightUpperArm", "RightLowerArm" }, { "RightLowerArm", "RightHand" },
	{ "LowerTorso", "LeftUpperLeg" }, { "LeftUpperLeg", "LeftLowerLeg" }, { "LeftLowerLeg", "LeftFoot" },
	{ "LowerTorso", "RightUpperLeg" }, { "RightUpperLeg", "RightLowerLeg" }, { "RightLowerLeg", "RightFoot" },
}
local SKELETON_R6 = {
	{ "Head", "Torso" }, { "Torso", "Left Arm" }, { "Torso", "Right Arm" }, { "Torso", "Left Leg" }, { "Torso", "Right Leg" },
}
local BODY_PARTS = {
	"Head", "UpperTorso", "LowerTorso", "LeftUpperArm", "LeftLowerArm", "LeftHand",
	"RightUpperArm", "RightLowerArm", "RightHand", "LeftUpperLeg", "LeftLowerLeg", "LeftFoot",
	"RightUpperLeg", "RightLowerLeg", "RightFoot", "Torso", "Left Arm", "Right Arm", "Left Leg", "Right Leg",
}
local MAX_SKELETON_LINES = 16
local MAX_ARMOR_ICONS = 6

local Esp = {
	gui = nil,
	root = nil,
	visuals = {},    -- [player] = visual
	running = false,
}

local function uiNew(className, props, children)
	local inst = Instance.new(className)
	for k, v in pairs(props or {}) do
		if k ~= "Parent" then inst[k] = v end
	end
	for _, child in ipairs(children or {}) do child.Parent = inst end
	if props and props.Parent then inst.Parent = props.Parent end
	return inst
end

local function ensureEspGui()
	if Esp.gui and Esp.gui.Parent then return true end
	local parent = UiParent
	if not parent then return false end
	local old = parent:FindFirstChild(ESP_GUI_NAME)
	if old then old:Destroy() end
	local root = Instance.new("Frame")
	root.Name = "Root"
	root.BackgroundTransparency = 1
	root.BorderSizePixel = 0
	root.Size = UDim2.fromScale(1, 1)
	root.Active = false
	root.ClipsDescendants = false
	local gui = Instance.new("ScreenGui")
	gui.Name = ESP_GUI_NAME
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = ESP_LAYER
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	root.Parent = gui
	gui.Parent = parent
	Esp.gui = gui
	Esp.root = root
	Esp.visuals = {}
	return true
end

local function espDestroyVisual(player)
	local v = Esp.visuals[player]
	if not v then return end
	for _, inst in pairs(v.instances) do
		if inst and inst.Parent then inst:Destroy() end
	end
	Esp.visuals[player] = nil
end

local function espClear()
	for player in pairs(Esp.visuals) do espDestroyVisual(player) end
	Esp.visuals = {}
end

local function espCreateVisual(player)
	local root = Esp.root
	local instances = {}

	local function track(inst)
		instances[#instances + 1] = inst
		return inst
	end

	-- health bar (слева от бокса)
	local hpBack = track(uiNew("Frame", {
		Name = "HpBack", Parent = root, BackgroundColor3 = Color3.fromRGB(0, 0, 0), BackgroundTransparency = 0.35,
		BorderSizePixel = 0, ZIndex = 2,
	}))
	local hpFill = track(uiNew("Frame", {
		Name = "HpFill", Parent = root, BackgroundColor3 = Color3.fromRGB(255, 255, 255),
		BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 1), ZIndex = 3,
	}))

	-- box: полупрозрачная заливка + рамка
	local boxFill = track(uiNew("Frame", {
		Name = "BoxFill", Parent = root, BackgroundColor3 = Color3.fromRGB(0, 0, 0), BackgroundTransparency = 0.88,
		BorderSizePixel = 0, ZIndex = 2,
	}))
	local box = track(uiNew("Frame", {
		Name = "Box", Parent = root, BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = 3,
	}, {
		uiNew("UIStroke", { Name = "Stroke", Thickness = 1, Color = Color3.fromRGB(255, 255, 255), Transparency = 0, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }),
	}))

	-- скелет
	local lines = {}
	for i = 1, MAX_SKELETON_LINES do
		lines[i] = track(uiNew("Frame", {
			Name = "Bone" .. i, Parent = root, BackgroundColor3 = Color3.fromRGB(255, 255, 255), BorderSizePixel = 0,
			AnchorPoint = Vector2.new(0, 0.5), Size = UDim2.fromOffset(0, 1), ZIndex = 3, Visible = false,
		}))
	end

	local name = track(uiNew("TextLabel", {
		Name = "Name", Parent = root, BackgroundTransparency = 1, Font = Enum.Font.GothamBold, TextSize = 12,
		TextColor3 = Color3.fromRGB(255, 255, 255), TextStrokeColor3 = Color3.fromRGB(0, 0, 0), TextStrokeTransparency = 0.35,
		Size = UDim2.fromOffset(240, 16), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 4, Visible = false,
	}))
	local weaponText = track(uiNew("TextLabel", {
		Name = "Weapon", Parent = root, BackgroundTransparency = 1, Font = Enum.Font.GothamMedium, TextSize = 11,
		TextColor3 = Color3.fromRGB(255, 255, 255), TextStrokeColor3 = Color3.fromRGB(0, 0, 0), TextStrokeTransparency = 0.35,
		Size = UDim2.fromOffset(240, 14), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 4, Visible = false,
	}))
	local distText = track(uiNew("TextLabel", {
		Name = "Distance", Parent = root, BackgroundTransparency = 1, Font = Enum.Font.GothamMedium, TextSize = 11,
		TextColor3 = Color3.fromRGB(255, 255, 255), TextStrokeColor3 = Color3.fromRGB(0, 0, 0), TextStrokeTransparency = 0.35,
		Size = UDim2.fromOffset(120, 14), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 4, Visible = false,
	}))
	local armorText = track(uiNew("TextLabel", {
		Name = "ArmorText", Parent = root, BackgroundTransparency = 1, Font = Enum.Font.GothamMedium, TextSize = 10,
		TextColor3 = Color3.fromRGB(255, 255, 255), TextStrokeColor3 = Color3.fromRGB(0, 0, 0), TextStrokeTransparency = 0.4,
		Size = UDim2.fromOffset(240, 13), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 4, Visible = false,
	}))
	local weaponIcon = track(uiNew("ImageLabel", {
		Name = "WeaponIcon", Parent = root, BackgroundTransparency = 1, ImageColor3 = Color3.fromRGB(255, 255, 255),
		Size = UDim2.fromOffset(30, 30), ZIndex = 4, Visible = false, ScaleType = Enum.ScaleType.Fit,
	}))
	local armorIcons = {}
	for i = 1, MAX_ARMOR_ICONS do
		armorIcons[i] = track(uiNew("ImageLabel", {
			Name = "ArmorIcon" .. i, Parent = root, BackgroundTransparency = 1, ImageColor3 = Color3.fromRGB(255, 255, 255),
			Size = UDim2.fromOffset(24, 24), ZIndex = 4, Visible = false, ScaleType = Enum.ScaleType.Fit,
		}))
	end

	local v = {
		instances = instances,
		box = box, boxStroke = box:FindFirstChild("Stroke"), boxFill = boxFill,
		hpBack = hpBack, hpFill = hpFill,
		lines = lines, name = name, weaponText = weaponText, distText = distText, armorText = armorText,
		weaponIcon = weaponIcon, armorIcons = armorIcons,
	}
	Esp.visuals[player] = v
	return v
end

local function espHide(v)
	v.box.Visible = false
	v.boxFill.Visible = false
	v.hpBack.Visible = false
	v.hpFill.Visible = false
	v.name.Visible = false
	v.weaponText.Visible = false
	v.distText.Visible = false
	v.armorText.Visible = false
	v.weaponIcon.Visible = false
	for i = 1, MAX_SKELETON_LINES do v.lines[i].Visible = false end
	for i = 1, MAX_ARMOR_ICONS do v.armorIcons[i].Visible = false end
end

local function espGetPartPoint(char, partName)
	local part = char:FindFirstChild(partName)
	if part and part:IsA("BasePart") then
		local x, y, z = worldToScreen(part.Position)
		if x then return x, y, z end
	end
	return nil
end

local function espUpdate()
	if not Cfg.esp.enabled then
		if Esp.running then
			espClear()
			Esp.running = false
		end
		return
	end
	if not ensureEspGui() then return end
	Esp.running = true

	local cfg = Cfg.esp
	local mainColor = colorAt({ "esp", "primaryColor" })
	local teamColor = colorAt({ "esp", "teamColor" })
	local textColor = colorAt({ "esp", "textColor" })
	local dimColor = colorAt({ "esp", "dimColor" })
	local maxDist = (cfg.maxDistance or 600) * STUDS_PER_METER
	local cam = Workspace.CurrentCamera
	if not cam then return end
	local camPos = cam.CFrame.Position

	local seen = {}
	for _, player in ipairs(Players:GetPlayers()) do
		if player ~= LocalPlayer and not (cfg.teamCheck and isTeammate(player)) then
			local char = player.Character
			local info = entityInfo(player, char)
			if info and (info.root.Position - camPos).Magnitude <= maxDist then
				local headX, headY, headZ = espGetPartPoint(char, "Head")
				-- собираем экранные точки частей тела для бокса
				local minX, minY, maxX, maxY = math.huge, math.huge, -math.huge, -math.huge
				local anchors = {}   -- [partName] = {x, y}
				local count = 0
				for _, partName in ipairs(BODY_PARTS) do
					local px, py, pz = espGetPartPoint(char, partName)
					if px and pz then
						anchors[partName] = { px, py }
						count = count + 1
						if px < minX then minX = px end
						if px > maxX then maxX = px end
						if py < minY then minY = py end
						if py > maxY then maxY = py end
					end
				end
				if count >= 3 and headX and headZ and maxX > 0 and maxY > 0 then
					seen[player] = true
					local v = Esp.visuals[player] or espCreateVisual(player)
					local palette = isTeammate(player) and teamColor or mainColor
					local w = math.max(maxX - minX, 2)
					local h = math.max(maxY - minY, 2)

					-- box
					if cfg.box then
						v.box.Visible = true
						v.boxFill.Visible = true
						v.box.Position = UDim2.fromOffset(minX, minY)
						v.box.Size = UDim2.fromOffset(w, h)
						v.boxFill.Position = UDim2.fromOffset(minX, minY)
						v.boxFill.Size = UDim2.fromOffset(w, h)
						v.boxStroke.Color = palette
						v.boxStroke.Transparency = 0.1
						v.boxFill.BackgroundTransparency = 0.88
					else
						v.box.Visible = false
						v.boxFill.Visible = false
					end

					-- health bar
					if cfg.health then
						local frac = clamp(info.humanoid.Health / math.max(info.humanoid.MaxHealth, 1), 0, 1)
						local barH = math.max(h * frac, 1)
						v.hpBack.Visible = true
						v.hpBack.Position = UDim2.fromOffset(minX - 6, minY)
						v.hpBack.Size = UDim2.fromOffset(3, h)
						v.hpFill.Visible = true
						v.hpFill.Position = UDim2.fromOffset(minX - 6, minY + h)
						v.hpFill.Size = UDim2.fromOffset(3, barH)
						v.hpFill.BackgroundColor3 = (frac < 0.3) and Color3.fromRGB(235, 70, 70) or palette
					else
						v.hpBack.Visible = false
						v.hpFill.Visible = false
					end

					-- skeleton
					if cfg.skeleton then
						local skeleton = anchors["UpperTorso"] and SKELETON_R15 or SKELETON_R6
						local used = 0
						for _, link in ipairs(skeleton) do
							local a, b = anchors[link[1]], anchors[link[2]]
							if a and b then
								used = used + 1
								if used <= MAX_SKELETON_LINES then
									local line = v.lines[used]
									local dx, dy = b[1] - a[1], b[2] - a[2]
									local len = math.sqrt(dx * dx + dy * dy)
									line.Visible = true
									line.Position = UDim2.fromOffset(a[1], a[2])
									line.Size = UDim2.fromOffset(len, 1)
									line.Rotation = math.deg(math.atan2(dy, dx))
									line.BackgroundColor3 = palette
									line.BackgroundTransparency = 0.05
								end
							end
						end
						for i = used + 1, MAX_SKELETON_LINES do v.lines[i].Visible = false end
					else
						for i = 1, MAX_SKELETON_LINES do v.lines[i].Visible = false end
					end

					-- name
					if cfg.name then
						v.name.Visible = true
						v.name.Text = publicNameOf(player)
						v.name.TextColor3 = textColor
						v.name.Position = UDim2.fromOffset(minX + w / 2 - 120, minY - 17)
					else
						v.name.Visible = false
					end

					-- weapon + distance + armor (под боксом)
					local textY = minY + h + 2
					if cfg.weapon and info.weapon then
						v.weaponText.Visible = true
						v.weaponText.Text = info.weapon.name
						v.weaponText.TextColor3 = palette
						v.weaponText.Position = UDim2.fromOffset(minX + w / 2 - 120, textY)
						textY = textY + 14
					else
						v.weaponText.Visible = false
					end
					if cfg.distance then
						v.distText.Visible = true
						v.distText.Text = string.format("%d m", math.floor((info.root.Position - camPos).Magnitude / STUDS_PER_METER + 0.5))
						v.distText.TextColor3 = dimColor
						v.distText.Position = UDim2.fromOffset(minX + w / 2 - 60, textY)
						textY = textY + 14
					else
						v.distText.Visible = false
					end

					-- иконка оружия справа от бокса
					if cfg.weapon and cfg.weaponIcon and info.weapon and type(info.weapon.icon) == "string" and info.weapon.icon ~= "" then
						v.weaponIcon.Visible = true
						v.weaponIcon.Image = info.weapon.icon
						v.weaponIcon.ImageColor3 = Color3.fromRGB(255, 255, 255)
						v.weaponIcon.Position = UDim2.fromOffset(maxX + 6, minY)
						v.weaponIcon.Size = UDim2.fromOffset(30, 30)
					else
						v.weaponIcon.Visible = false
					end

					-- броня: иконки справа от бокса, текстом — только если иконок нет
					local armorShown, armorNames = 0, {}
					if cfg.armor and #info.armor > 0 then
						for _, piece in ipairs(info.armor) do
							armorNames[#armorNames + 1] = piece.name
							if cfg.armorIcons and type(piece.icon) == "string" and piece.icon ~= "" and armorShown < MAX_ARMOR_ICONS then
								armorShown = armorShown + 1
								local icon = v.armorIcons[armorShown]
								icon.Visible = true
								icon.Image = piece.icon
								icon.ImageColor3 = Color3.fromRGB(255, 255, 255)
								icon.Position = UDim2.fromOffset(maxX + 6, minY + 32 + (armorShown - 1) * 26)
							end
						end
					end
					for i = armorShown + 1, MAX_ARMOR_ICONS do v.armorIcons[i].Visible = false end

					if cfg.armor and #info.armor > 0 and armorShown == 0 then
						-- иконок нет: показываем названия (текст под дистанцией)
						v.armorText.Visible = true
						v.armorText.Text = table.concat(armorNames, ", ")
						v.armorText.TextColor3 = dimColor
						v.armorText.Position = UDim2.fromOffset(minX + w / 2 - 120, textY)
					else
						v.armorText.Visible = false
					end
				end
			end
		end
	end

	for player, v in pairs(Esp.visuals) do
		if not seen[player] then espHide(v) end
	end
	for player in pairs(Esp.visuals) do
		if not player.Parent then
			espDestroyVisual(player)
		end
	end
end


--=====================================================================================
-- 8. Шина событий и общие пометки касаний
--=====================================================================================

local Signal = { listeners = {} }

function Signal.on(name, fn)
	Signal.listeners[name] = Signal.listeners[name] or {}
	table.insert(Signal.listeners[name], fn)
	return fn
end

function Signal.fire(name, ...)
	local list = Signal.listeners[name]
	if not list then return end
	for _, fn in ipairs(list) do
		local ok, err = pcall(fn, ...)
		if not ok then log("signal " .. tostring(name) .. ":", err) end
	end
end

-- Касания, которые уже обработаны нашим UI (слайдеры, кнопки). Freecam их игнорирует.
local Claimed = setmetatable({}, { __mode = "k" })

local function claimInput(input)
	if input then Claimed[input] = true end
end

--=====================================================================================
-- 9. Чамсы: враги (Highlight), свои руки и оружие (Material + Color у Viewmodel)
--=====================================================================================

local Chams = {
	highlights = {},     -- [char] = Highlight
	saved = setmetatable({}, { __mode = "k" }),   -- [BasePart] = {Material=, Color=}
}

local MAX_ENEMY_CHAMS = 30

local VIEWMODEL_SKIP = {
	reticle = true, holo = true, scope = true, scopeoverlay = true, mod_glass = true, glass = true,
	lens = true, laser = true, beam = true, tracer = true, sight = true, nozzle = true,
}

local function viewmodelClass(part)
	local n = string.lower(part.Name)
	if string.find(n, "melee", 1, true) or string.find(n, "glove", 1, true) or string.find(n, "sleeve", 1, true) then
		return "hands"
	end
	if string.find(n, "arm", 1, true) or string.find(n, "hand", 1, true) then
		return "hands"
	end
	return "weapon"
end

local function chamsEnemiesStep()
	local cfg = Cfg.chams
	if not cfg.enemies then
		for char, hl in pairs(Chams.highlights) do
			if hl then hl:Destroy() end
			Chams.highlights[char] = nil
		end
		return
	end
	local cam = Workspace.CurrentCamera
	if not cam then return end
	local camPos = cam.CFrame.Position
	local maxDist = (cfg.maxDistance or 400) * STUDS_PER_METER
	local camCF = cam.CFrame

	local candidates = {}
	for _, player in ipairs(Players:GetPlayers()) do
		if player ~= LocalPlayer then
			local char = player.Character
			if entityAlive(char) then
				local root = char:FindFirstChild("HumanoidRootPart")
				if root then
					local d = (root.Position - camPos).Magnitude
					if d <= maxDist then
						candidates[#candidates + 1] = { char = char, dist = d }
					end
				end
			end
		end
	end
	table.sort(candidates, function(a, b) return a.dist < b.dist end)

	local keep = {}
	local fillOn = cfg.style == "Fill" or cfg.style == "Both"
	local outlineOn = cfg.style == "Outline" or cfg.style == "Both"
	local fillColor = colorAt({ "chams", "fillColor" })
	local outlineColor = colorAt({ "chams", "outlineColor" })
	local depth = (cfg.depth == "Always") and Enum.HighlightDepthMode.AlwaysOnTop or Enum.HighlightDepthMode.Occluded

	for i = 1, math.min(#candidates, MAX_ENEMY_CHAMS) do
		local char = candidates[i].char
		local hl = Chams.highlights[char]
		if not (hl and hl.Parent == char) then
			if hl then pcall(function() hl:Destroy() end) end
			local old = char:FindFirstChild("OcelCham")
			if old then old:Destroy() end
			hl = Instance.new("Highlight")
			hl.Name = "OcelCham"
			hl.Adornee = char
			hl.Parent = char
			Chams.highlights[char] = hl
		end
		if hl.FillColor ~= fillColor then hl.FillColor = fillColor end
		if hl.FillTransparency ~= (fillOn and cfg.fillTransparency or 1) then hl.FillTransparency = fillOn and cfg.fillTransparency or 1 end
		if hl.OutlineColor ~= outlineColor then hl.OutlineColor = outlineColor end
		if hl.OutlineTransparency ~= (outlineOn and cfg.outlineTransparency or 1) then hl.OutlineTransparency = outlineOn and cfg.outlineTransparency or 1 end
		if hl.DepthMode ~= depth then hl.DepthMode = depth end
		if not hl.Enabled then hl.Enabled = true end
		keep[char] = true
	end

	for char, hl in pairs(Chams.highlights) do
		if not keep[char] or not char.Parent then
			if hl then pcall(function() hl:Destroy() end) end
			Chams.highlights[char] = nil
		end
	end
end

local function chamsViewmodelStep()
	local cfg = Cfg.chams
	local cam = Workspace.CurrentCamera
	local vm = cam and cam:FindFirstChild("Viewmodel")
	local hasSaved = next(Chams.saved) ~= nil
	if not vm then return end
	if not (cfg.hands or cfg.weapon or hasSaved) then return end

	local matHands = Enum.Material[cfg.handsMaterial] or Enum.Material.Neon
	local matWeapon = Enum.Material[cfg.weaponMaterial] or Enum.Material.Neon
	local colHands = colorAt({ "chams", "handsColor" })
	local colWeapon = colorAt({ "chams", "weaponColor" })

	for _, d in ipairs(vm:GetDescendants()) do
		if d:IsA("BasePart") then
			local cls = viewmodelClass(d)
			local want = (cls == "hands" and cfg.hands) or (cls == "weapon" and cfg.weapon)
			local skip = VIEWMODEL_SKIP[string.lower(d.Name)] or d.Transparency >= 0.99 or d.LocalTransparencyModifier >= 0.99
			if want and not skip then
				if not Chams.saved[d] then
					Chams.saved[d] = { Material = d.Material, Color = d.Color }
				end
				local mat = (cls == "hands") and matHands or matWeapon
				local col = (cls == "hands") and colHands or colWeapon
				if d.Material ~= mat then d.Material = mat end
				if d.Color ~= col then d.Color = col end
			elseif Chams.saved[d] then
				local saved = Chams.saved[d]
				Chams.saved[d] = nil
				pcall(function()
					d.Material = saved.Material
					d.Color = saved.Color
				end)
			end
		end
	end
end

local function chamsRestoreAll()
	for part, saved in pairs(Chams.saved) do
		if part.Parent then
			pcall(function()
				part.Material = saved.Material
				part.Color = saved.Color
			end)
		end
		Chams.saved[part] = nil
	end
end

--=====================================================================================
-- 10. Freecam
--=====================================================================================

local Freecam = {
	on = false,
	pos = Vector3.new(0, 0, 0),
	yaw = 0,
	pitch = 0,
	move = { f = 0, b = 0, l = 0, r = 0, u = 0, d = 0 },   -- кнопки экранного пада
	suppress = setmetatable({}, { __mode = "k" }),
}

State.freecam = Freecam

local function freecamEnable()
	local cam = Workspace.CurrentCamera
	if not cam then return false end
	local char = LocalPlayer.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health <= 0 then return false end
	local cf = cam.CFrame
	Freecam.pos = cf.Position
	local look = cf.LookVector
	Freecam.yaw = math.atan2(-look.X, -look.Z)
	Freecam.pitch = math.asin(clamp(look.Y, -1, 1))
	Freecam.on = true
	Cfg.world.freecam = true
	Signal.fire("freecam", true)
	saveConfig()
	return true
end

local function freecamDisable()
	if not Freecam.on then return end
	Freecam.on = false
	Cfg.world.freecam = false
	for k in pairs(Freecam.move) do Freecam.move[k] = 0 end
	Signal.fire("freecam", false)
	saveConfig()
end

local function freecamSet(on)
	if on == Freecam.on then return end
	if on then freecamEnable() else freecamDisable() end
end

local function freecamStep(dt)
	if not Freecam.on then return end
	local cam = Workspace.CurrentCamera
	if not cam then return end
	local char = LocalPlayer.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health <= 0 or LocalPlayer:GetAttribute("Dead") then
		freecamDisable()
		return
	end

	-- клавиатура (ПК)
	local function key(code)
		return UserInputService:IsKeyDown(code) and 1 or 0
	end
	local f = (Freecam.move.f - Freecam.move.b) + (key(Enum.KeyCode.W) - key(Enum.KeyCode.S))
	local r = (Freecam.move.r - Freecam.move.l) + (key(Enum.KeyCode.D) - key(Enum.KeyCode.A))
	local u = (Freecam.move.u - Freecam.move.d) + (key(Enum.KeyCode.Space) - key(Enum.KeyCode.LeftControl))
	local speed = Cfg.world.freecamSpeed or 60
	if UserInputService:IsKeyDown(Enum.KeyCode.LeftShift) then speed = speed * 3 end

	local rotCF = CFrame.fromOrientation(Freecam.pitch, Freecam.yaw, 0)
	if f ~= 0 or r ~= 0 or u ~= 0 then
		local delta = (rotCF.LookVector * f + rotCF.RightVector * r + Vector3.new(0, 1, 0) * u) * speed * dt
		Freecam.pos = Freecam.pos + delta
	end
	cam.CFrame = CFrame.new(Freecam.pos) * rotCF
end

-- поворот камеры пальцем/правой кнопкой мыши, пока freecam включён
local fcLastTouch = nil
UserInputService.InputBegan:Connect(function(input, processed)
	if not Freecam.on then return end
	if input.UserInputType == Enum.UserInputType.Touch and not Claimed[input] and not Freecam.suppress[input] then
		if not fcLastTouch then fcLastTouch = input end
	elseif input.UserInputType == Enum.UserInputType.MouseButton2 then
		fcLastTouch = input
	end
end)

UserInputService.InputChanged:Connect(function(input, processed)
	if not Freecam.on then return end
	if input.UserInputType == Enum.UserInputType.MouseMovement then
		-- ПК: вращение правой кнопкой мыши (InputObject движения не совпадает с InputObject кнопки)
		if fcLastTouch and fcLastTouch.UserInputType == Enum.UserInputType.MouseButton2
			and UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton2) then
			Freecam.yaw = Freecam.yaw - input.Delta.X * 0.004
			Freecam.pitch = clamp(Freecam.pitch - input.Delta.Y * 0.004, math.rad(-85), math.rad(85))
		end
		return
	end
	if input ~= fcLastTouch then return end
	if input.UserInputType == Enum.UserInputType.Touch then
		Freecam.yaw = Freecam.yaw - input.Delta.X * 0.0065
		Freecam.pitch = clamp(Freecam.pitch - input.Delta.Y * 0.0065, math.rad(-85), math.rad(85))
	end
end)

UserInputService.InputEnded:Connect(function(input)
	Freecam.suppress[input] = nil
	if input == fcLastTouch then fcLastTouch = nil end
end)

--=====================================================================================
-- 11. Aimbot (обычный, двигает камеру) и silent aim (подмена аргументов FireGun/SwingTool)
--=====================================================================================

local Aimbot = { active = false }

local function localPlayerReady()
	local lp = LocalPlayer
	if lp:GetAttribute("CursorFree") or lp:GetAttribute("Dead") or lp:GetAttribute("Downed") then return false end
	local char = lp.Character
	if not char then return false end
	local hum = char:FindFirstChildOfClass("Humanoid")
	return hum ~= nil and hum.Health > 0
end

local function aimAllowed()
	if not Cfg.aim.enabled then return false end
	if Cfg.aim.mode == "Hold" then
		if not State.aimHeld then return false end
	else
		if not State.aimToggle then return false end
	end
	if Freecam.on then return false end
	return localPlayerReady()
end

local function aimStep(dt)
	local active = aimAllowed()
	Aimbot.active = active
	if not active then return end
	local cfg = Cfg.aim
	local target = Targets.pick({
		fov = cfg.fov, maxDistance = cfg.maxDistance, bone = cfg.bone,
		visibleOnly = cfg.visibleOnly, teamCheck = cfg.teamCheck,
	})
	if not target then return end
	local cam = Workspace.CurrentCamera
	if not cam then return end
	local camCF = cam.CFrame
	local camPos = camCF.Position
	local delta = target.point - camPos
	if delta.Magnitude < 0.5 then return end
	local desired = CFrame.lookAt(camPos, target.point)
	local smooth = tonumber(cfg.smooth) or 0
	local alpha = 1
	if smooth > 0 then
		alpha = 1 - math.exp(-dt / (0.02 + smooth * 0.015))
	end
	cam.CFrame = CFrame.new(camPos) * camCF.Rotation:Lerp(desired.Rotation, clamp(alpha, 0, 1))
end

-- ---------- silent aim: подпись ремоутов (Seal.Tag) ----------

local acKCached, acKTime = nil, 0

local function getAcKey()
	local now = os.clock()
	if acKCached and now - acKTime < 5 then return acKCached end
	local pg = LocalPlayer:FindFirstChild("PlayerGui")
	local ps = pg and pg:FindFirstChild("PrivateState")
	local k = ps and ps:GetAttribute("AcK")
	if typeof(k) == "number" then
		acKCached, acKTime = k, now
		return k
	end
	acKCached = nil
	return nil
end

local function isTag(v)
	return type(v) == "string" and #v == 10 and string.sub(v, 1, 2) == "~#"
end

local Silent = { hooked = false, oldNamecall = nil, mt = nil }

-- Собирает новый вызов с пересчитанной подписью.
-- Возвращает true, result если вызов был перехвачен и выполнен; false — если надо пропустить как есть.
local function silentForward(old, self, name, newArgs, argc, sealed)
	if not sealed then
		return true, old(self, table.unpack(newArgs, 1, argc))
	end
	local acK = getAcKey()
	local seal = Game.seal
	if not (acK and seal and seal.Tag) then return false end
	local packed = table.pack(table.unpack(newArgs, 1, argc))
	local okTag, tag = pcall(seal.Tag, acK, name, argc, packed)
	if not okTag or not isTag(tag) then return false end
	-- ВАЖНО: в Lua/Luau вызов функции не в последней позиции списка аргументов даёт только 1 значение,
	-- поэтому old(self, table.unpack(...), tag) передал бы ровно один аргумент. Кладём тег в конец и
	-- разворачиваем единым хвостом.
	newArgs[argc + 1] = tag
	return true, old(self, table.unpack(newArgs, 1, argc + 1))
end

local function handleFireServer(self, old, ...)
	local args = table.pack(...)
	local remoteName = self.Name
	if remoteName ~= "FireGun" and remoteName ~= "SwingTool" then return false end

	local target = Cfg.silent.enabled and State.silentTarget or nil
	if Freecam.on then target = nil end

	if remoteName == "FireGun" then
		local n = args.n
		if n < 3 then return false end
		local a1, a2, a3, a4, a5 = args[1], args[2], args[3], args[4], args[5]
		if typeof(a1) ~= "Vector3" or typeof(a2) ~= "Vector3" or typeof(a3) ~= "number" then return false end

		local isV2, argc, sealed = false, 3, false
		if typeof(a4) == "number" then
			-- V2: (origin, dir, seed, spread[, seal])
			isV2 = true
			argc = 4
			if isTag(a5) then
				sealed = true
			elseif a5 ~= nil then
				return false
			end
		elseif isTag(a4) then
			-- старый формат: (origin, dir, seed, seal)
			sealed = true
		elseif a4 ~= nil then
			return false
		end

		local noSpread = Cfg.world.noSpread == true
		if not target and not noSpread then return false end

		local newArgs = table.pack(table.unpack(args, 1, argc))
		if target then
			local dir = target.point - a1
			if dir.Magnitude < 0.5 then return false end
			newArgs[2] = dir.Unit
			if isV2 then newArgs[4] = 0 end
		elseif isV2 then
			if newArgs[4] == 0 then return false end
			newArgs[4] = 0
		else
			-- старый формат без spread в аргументах: сервер считает разброс сам
			return false
		end
		return silentForward(old, self, "FireGun", newArgs, argc, sealed)

	else -- SwingTool: (look[, origin], mode[, seal])
		if not (Cfg.silent.enabled and Cfg.silent.melee and target) then return false end
		local n = args.n
		local a1, a3, a4 = args[1], args[3], args[4]
		if typeof(a1) ~= "Vector3" or type(a3) ~= "string" then return false end
		local argc, sealed = 3, false
		if isTag(a4) then
			sealed = true
		elseif a4 ~= nil then
			return false
		end
		local n2 = n
		if n2 < argc then return false end
		local cam = Workspace.CurrentCamera
		if not cam then return false end
		local dir = target.point - cam.CFrame.Position
		if dir.Magnitude < 0.5 then return false end
		local newArgs = table.pack(table.unpack(args, 1, argc))
		newArgs[1] = dir.Unit
		return silentForward(old, self, "SwingTool", newArgs, argc, sealed)
	end
end

local function installSilentHook()
	if Silent.hooked then return true end
	if type(getnamecallmethod) ~= "function" then return false end
	local getmt = (type(getrawmetatable) == "function") and getrawmetatable or getmetatable
	if type(getmt) ~= "function" then return false end
	local ok, mt = pcall(getmt, game)
	if not ok or type(mt) ~= "table" or type(mt.__namecall) ~= "function" then return false end
	local old = mt.__namecall
	local setro = (type(setreadonly) == "function") and setreadonly or nil
	if setro then pcall(setro, mt, false) end
	local function hook(self, ...)
		if getnamecallmethod() == "FireServer" and typeof(self) == "Instance" then
			local okH, handled, res = pcall(handleFireServer, self, old, ...)
			if okH and handled then return res end
		end
		return old(self, ...)
	end
	if type(newcclosure) == "function" then
		local okN, wrapped = pcall(newcclosure, hook)
		if okN and type(wrapped) == "function" then hook = wrapped end
	end
	mt.__namecall = hook
	if setro then pcall(setro, mt, true) end
	Silent.oldNamecall = old
	Silent.mt = mt
	Silent.hooked = true
	return true
end

local function uninstallSilentHook()
	if not Silent.hooked or not Silent.mt then return end
	local setro = (type(setreadonly) == "function") and setreadonly or nil
	if setro then pcall(setro, Silent.mt, false) end
	Silent.mt.__namecall = Silent.oldNamecall
	if setro then pcall(setro, Silent.mt, true) end
	Silent.hooked = false
	Silent.mt = nil
	Silent.oldNamecall = nil
end

-- Цель для silent aim обновляется раз в кадр в post-шаге (см. ниже).
local function silentTargetStep()
	if not (Cfg.silent.enabled and Silent.hooked) or Freecam.on then
		State.silentTarget = nil
		return
	end
	local cfg = Cfg.silent
	State.silentTarget = Targets.pick({
		fov = cfg.fov, maxDistance = cfg.maxDistance, bone = cfg.bone,
		visibleOnly = cfg.visibleOnly, teamCheck = cfg.teamCheck,
	})
end

--=====================================================================================
-- 12. No recoil: снимок камеры до отдачи (200) и восстановление после (204)
--=====================================================================================

local Recoil = {
	preCam = nil,
	untilT = 0,
	vmModule = nil,
	hasSignal = false,
	window = 1.0,       -- сек: отдача затухает за ~10*tau (tau = ttt*0.45 = 0.0315 при ttt=0.07)
}

local function findViewmodelModule()
	local ps = LocalPlayer:FindFirstChild("PlayerScripts")
	if not ps then return nil end
	local fallback
	for _, d in ipairs(ps:GetDescendants()) do
		if d:IsA("ModuleScript") and d.Name == "ViewmodelController" then
			if d.Parent and d.Parent.Name == "Controllers" then return d end
			fallback = fallback or d
		end
	end
	return fallback
end

local function bindViewmodelSignal()
	local module = findViewmodelModule()
	if not module then return false end
	local ok, mod = pcall(require, module)
	if not ok or type(mod) ~= "table" or not mod.Fired then return false end
	local ok2, fired = pcall(function() return mod.Fired.Event end)
	if not ok2 or fired == nil then return false end
	local okConn = pcall(function() return type(fired.Connect) end)
	if not okConn then return false end
	local ok3 = pcall(function()
		fired:Connect(function()
			Recoil.untilT = os.clock() + Recoil.window
		end)
	end)
	if not ok3 then return false end
	Recoil.vmModule = mod
	Recoil.hasSignal = true
	return true
end

local function recoilPreStep()
	Recoil.preCam = nil
	if not (Cfg.world.noRecoil and Recoil.hasSignal) then return end
	if Freecam.on or os.clock() > Recoil.untilT then return end
	if LocalPlayer:GetAttribute("Freelook") then return end
	local cam = Workspace.CurrentCamera
	if cam then Recoil.preCam = cam.CFrame end
end

local function recoilPostStep()
	if not Cfg.world.noRecoil then Recoil.preCam = nil; return end
	local pre = Recoil.preCam
	Recoil.preCam = nil
	if not pre then return end
	if Freecam.on or LocalPlayer:GetAttribute("Freelook") or os.clock() > Recoil.untilT then return end
	local cam = Workspace.CurrentCamera
	if not cam then return end
	local cur = cam.CFrame
	local dot = clamp(pre.LookVector:Dot(cur.LookVector), -1, 1)
	local ang = math.acos(dot)
	if ang > 1e-5 and ang < math.rad(20) then
		cam.CFrame = CFrame.new(cur.Position) * pre.Rotation
	end
end

--=====================================================================================
-- 13. Мир: fullbright, туман, FOV, FPS boost
--=====================================================================================

local World = {
	origGlobalShadows = nil,
	fbWasOn = false,
	fogWasOn = false,
	fogSaved = nil,
	fpsSaved = {},          -- массив {inst=, prop=, old=}
	fpsConns = {},
	fpsOn = false,
}

local POST_FX = { BloomEffect = true, SunRaysEffect = true, DepthOfFieldEffect = true, BlurEffect = true }
local FX_CLASSES = { ParticleEmitter = true, Beam = true, Trail = true, Fire = true, Smoke = true, Sparkles = true }

local function lightingStep()
	local w = Cfg.world

	-- fullbright
	if w.fullbright then
		if not World.fbWasOn then
			World.fbWasOn = true
			if World.origGlobalShadows == nil then World.origGlobalShadows = Lighting.GlobalShadows end
		end
		local c = colorAt({ "world", "fullbrightColor" })
		if Lighting.Brightness ~= 3 then Lighting.Brightness = 3 end
		if Lighting.Ambient ~= c then Lighting.Ambient = c end
		if Lighting.OutdoorAmbient ~= c then Lighting.OutdoorAmbient = c end
		if Lighting.EnvironmentDiffuseScale ~= 1 then Lighting.EnvironmentDiffuseScale = 1 end
		if Lighting.EnvironmentSpecularScale ~= 0 then Lighting.EnvironmentSpecularScale = 0 end
		if Lighting.ExposureCompensation ~= 0 then Lighting.ExposureCompensation = 0 end
		if Lighting.ClockTime ~= 14 then Lighting.ClockTime = 14 end
		if Lighting.GlobalShadows then Lighting.GlobalShadows = false end
		local atm = Lighting:FindFirstChildOfClass("Atmosphere")
		if atm then
			if atm.Density ~= 0 then atm.Density = 0 end
			if atm.Haze ~= 0 then atm.Haze = 0 end
			if atm.Glare ~= 0 then atm.Glare = 0 end
		end
	elseif World.fbWasOn then
		World.fbWasOn = false
		-- NightLighting перезапишет Brightness/Ambient/Atmosphere сам; возвращаем только то, что он не трогает
		pcall(function() Lighting.GlobalShadows = World.origGlobalShadows ~= false end)
	end

	-- туман
	if w.fog then
		if not World.fogWasOn then
			World.fogWasOn = true
			World.fogSaved = { Color = Lighting.FogColor, Start = Lighting.FogStart, End = Lighting.FogEnd }
		end
		local c = colorAt({ "world", "fogColor" })
		if Lighting.FogColor ~= c then Lighting.FogColor = c end
		if Lighting.FogStart ~= w.fogStart then Lighting.FogStart = w.fogStart end
		if Lighting.FogEnd ~= w.fogEnd then Lighting.FogEnd = w.fogEnd end
		local atm = Lighting:FindFirstChildOfClass("Atmosphere")
		if atm and atm.Density ~= 0 then atm.Density = 0 end
	elseif World.fogWasOn then
		World.fogWasOn = false
		if World.fogSaved then
			pcall(function()
				Lighting.FogColor = World.fogSaved.Color
				Lighting.FogStart = World.fogSaved.Start
				Lighting.FogEnd = World.fogSaved.End
			end)
			World.fogSaved = nil
		end
	end

	-- кастомный FOV (SprintFov пишет FieldOfView на Camera+2, мы — на 204)
	if w.fov then
		local cam = Workspace.CurrentCamera
		if cam then
			local target = clamp(w.fovValue, 1, 120)
			if cam.FieldOfView ~= target then cam.FieldOfView = target end
		end
	end
end

-- ---------- FPS boost ----------

local function fpsSet(inst, prop, value)
	local ok, cur = pcall(function() return inst[prop] end)
	if not ok or cur == value then return end
	local ok2 = pcall(function() inst[prop] = value end)
	if ok2 then
		World.fpsSaved[#World.fpsSaved + 1] = { inst = inst, prop = prop, old = cur }
	end
end

local function fpsApply(inst)
	local cls = inst.ClassName
	if FX_CLASSES[cls] then
		fpsSet(inst, "Enabled", false)
	elseif cls == "Light" or cls == "PointLight" or cls == "SpotLight" or cls == "SurfaceLight" then
		fpsSet(inst, "Shadows", false)
	elseif POST_FX[cls] then
		fpsSet(inst, "Enabled", false)
	elseif inst:IsA("BasePart") then
		fpsSet(inst, "CastShadow", false)
		if cls == "MeshPart" then
			local ok, rf = pcall(function() return inst.RenderFidelity end)
			if ok and rf ~= Enum.RenderFidelity.Performance then fpsSet(inst, "RenderFidelity", Enum.RenderFidelity.Performance) end
		end
	end
end

local function fpsEnable()
	if World.fpsOn then return end
	World.fpsOn = true
	if World.origGlobalShadows == nil then World.origGlobalShadows = Lighting.GlobalShadows end
	fpsSet(Lighting, "GlobalShadows", false)
	pcall(function()
		local terrain = Workspace:FindFirstChildOfClass("Terrain")
		if terrain then
			fpsSet(terrain, "WaterWaveSize", 0)
			fpsSet(terrain, "WaterReflectance", 0)
		end
	end)
	for _, d in ipairs(Lighting:GetDescendants()) do fpsApply(d) end
	for _, d in ipairs(Workspace:GetDescendants()) do fpsApply(d) end
	local function watch(d)
		if Cfg.world.fpsBoost then fpsApply(d) end
	end
	World.fpsConns[#World.fpsConns + 1] = Workspace.DescendantAdded:Connect(watch)
	World.fpsConns[#World.fpsConns + 1] = Lighting.DescendantAdded:Connect(watch)
	local cam = Workspace.CurrentCamera
	if cam then World.fpsConns[#World.fpsConns + 1] = cam.DescendantAdded:Connect(watch) end
end

local function fpsDisable()
	if not World.fpsOn then return end
	World.fpsOn = false
	for _, c in ipairs(World.fpsConns) do pcall(function() c:Disconnect() end) end
	World.fpsConns = {}
	for i = #World.fpsSaved, 1, -1 do
		local rec = World.fpsSaved[i]
		if rec.inst and rec.inst.Parent then
			pcall(function() rec.inst[rec.prop] = rec.old end)
		end
	end
	World.fpsSaved = {}
	if not Cfg.world.fullbright then
		pcall(function() Lighting.GlobalShadows = World.origGlobalShadows ~= false end)
	end
end


--=====================================================================================
-- 14. UI-библиотека: чёрно-белые виджеты (toggle, slider, dropdown, color picker, button)
--=====================================================================================

local UI = {
	refreshers = {},
	screen = nil,
	window = nil,
	isOpen = true,
	tabs = {},
	pages = {},
	activeTab = nil,
}

local T = {
	bg = Color3.fromRGB(10, 10, 10),
	card = Color3.fromRGB(17, 17, 17),
	row = Color3.fromRGB(24, 24, 24),
	off = Color3.fromRGB(46, 46, 46),
	knobOff = Color3.fromRGB(140, 140, 140),
	text = Color3.fromRGB(245, 245, 245),
	dim = Color3.fromRGB(150, 150, 150),
	white = Color3.fromRGB(255, 255, 255),
	black = Color3.fromRGB(10, 10, 10),
	stroke = Color3.fromRGB(255, 255, 255),
}
local FONT = Enum.Font.GothamMedium
local FONT_B = Enum.Font.GothamBold

local function reg(fn)
	UI.refreshers[#UI.refreshers + 1] = fn
end

function UI.refreshAll()
	for _, fn in ipairs(UI.refreshers) do pcall(fn) end
end

local function corner(parent, radius)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius or 6)
	c.Parent = parent
	return c
end

local function stroke(parent, transparency, thickness)
	local s = Instance.new("UIStroke")
	s.Color = T.stroke
	s.Transparency = transparency or 0.85
	s.Thickness = thickness or 1
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = parent
	return s
end

-- следующая строка в списке с UIListLayout
local function addRow(page, height, background, transparency)
	local index = (page:GetAttribute("Rows") or 0) + 1
	page:SetAttribute("Rows", index)
	local row = Instance.new("Frame")
	row.Name = "Row" .. index
	row.BackgroundTransparency = 1
	row.BorderSizePixel = 0
	row.Size = UDim2.new(1, -10, 0, height)
	row.LayoutOrder = index
	if background then
		row.BackgroundColor3 = background
		row.BackgroundTransparency = transparency or 0.25
		corner(row, 5)
	end
	row.Parent = page
	return row
end

-- кнопка-строка на всю ширину (для тапов по toggle)
local function rowButton(row)
	local btn = Instance.new("TextButton")
	btn.Name = "Hit"
	btn.Text = ""
	btn.AutoButtonColor = false
	btn.BackgroundTransparency = 1
	btn.Size = UDim2.fromScale(1, 1)
	btn.ZIndex = 2
	btn.Parent = row
	btn.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
			claimInput(input)
		end
	end)
	return btn
end

-- ---------- Универсальный драг для плавающих кнопок и окна ----------

local function attachDrag(handle, opts)
	-- opts: onStart(), onMove(delta: Vector2), onEnd(moved: boolean), onTap(), threshold
	local active, startPos, total, moved = nil, nil, Vector2.zero, false
	local threshold = opts.threshold or 6
	handle.Active = true

	handle.InputBegan:Connect(function(input)
		if input.UserInputType ~= Enum.UserInputType.Touch and input.UserInputType ~= Enum.UserInputType.MouseButton1 then return end
		claimInput(input)
		active = input
		startPos = Vector2.new(input.Position.X, input.Position.Y)
		total = Vector2.zero
		moved = false
		if opts.onStart then opts.onStart() end
	end)

	UserInputService.InputChanged:Connect(function(input)
		if not active then return end
		local delta
		if input == active then
			delta = Vector2.new(input.Position.X - startPos.X, input.Position.Y - startPos.Y)
		elseif active.UserInputType == Enum.UserInputType.MouseButton1 and input.UserInputType == Enum.UserInputType.MouseMovement then
			total = total + Vector2.new(input.Delta.X, input.Delta.Y)
			delta = total
		else
			return
		end
		if not moved and delta.Magnitude > threshold then moved = true end
		if moved and opts.onMove then opts.onMove(delta) end
	end)

	UserInputService.InputEnded:Connect(function(input)
		if input ~= active then return end
		active = nil
		if not moved and opts.onTap then opts.onTap() end
		if opts.onEnd then opts.onEnd(moved) end
	end)
end

-- ---------- Виджеты ----------

function UI.Section(page, title)
	local row = addRow(page, 26)
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Text = string.upper(title)
	label.Font = FONT_B
	label.TextSize = 11
	label.TextColor3 = T.dim
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.Position = UDim2.fromOffset(2, 6)
	label.Size = UDim2.new(1, -4, 0, 16)
	label.Parent = row
	local line = Instance.new("Frame")
	line.BackgroundColor3 = T.stroke
	line.BackgroundTransparency = 0.88
	line.BorderSizePixel = 0
	line.Position = UDim2.new(0, 2, 1, -1)
	line.Size = UDim2.new(1, -4, 0, 1)
	line.Parent = row
	return row
end

function UI.Toggle(page, label, path, onChange)
	local row = addRow(page, 32, T.row, 0.35)
	local btn = rowButton(row)

	local text = Instance.new("TextLabel")
	text.BackgroundTransparency = 1
	text.Text = label
	text.Font = FONT
	text.TextSize = 13
	text.TextColor3 = T.text
	text.TextXAlignment = Enum.TextXAlignment.Left
	text.Position = UDim2.fromOffset(10, 0)
	text.Size = UDim2.new(1, -60, 1, 0)
	text.ZIndex = 3
	text.Parent = row

	local pill = Instance.new("Frame")
	pill.Name = "Pill"
	pill.AnchorPoint = Vector2.new(1, 0.5)
	pill.Position = UDim2.new(1, -10, 0.5, 0)
	pill.Size = UDim2.fromOffset(38, 20)
	pill.BorderSizePixel = 0
	pill.ZIndex = 3
	corner(pill, 10)
	pill.Parent = row

	local knob = Instance.new("Frame")
	knob.Name = "Knob"
	knob.AnchorPoint = Vector2.new(0.5, 0.5)
	knob.Size = UDim2.fromOffset(14, 14)
	knob.BorderSizePixel = 0
	knob.ZIndex = 4
	corner(knob, 7)
	knob.Parent = pill

	local refresh
	refresh = function()
		local on = getPath(path) == true
		pill.BackgroundColor3 = on and T.white or T.off
		knob.BackgroundColor3 = on and T.black or T.knobOff
		knob.Position = UDim2.new(on and 1 or 0, on and -11 or 11, 0.5, 0)
		text.TextColor3 = on and T.white or T.text
		btn.Active = true
	end
	refresh()
	reg(refresh)

	btn.Activated:Connect(function()
		local cur = getPath(path) == true
		setPath(path, not cur)
		refresh()
		if onChange then pcall(onChange, not cur) end
		saveConfig()
	end)
	return row
end

function UI.Slider(page, label, path, minValue, maxValue, step, fmt, onChange)
	local row = addRow(page, 42, T.row, 0.35)

	local text = Instance.new("TextLabel")
	text.BackgroundTransparency = 1
	text.Text = label
	text.Font = FONT
	text.TextSize = 13
	text.TextColor3 = T.text
	text.TextXAlignment = Enum.TextXAlignment.Left
	text.Position = UDim2.fromOffset(10, 4)
	text.Size = UDim2.new(0.65, -10, 0, 16)
	text.Parent = row

	local valueLabel = Instance.new("TextLabel")
	valueLabel.BackgroundTransparency = 1
	valueLabel.Font = FONT_B
	valueLabel.TextSize = 12
	valueLabel.TextColor3 = T.white
	valueLabel.TextXAlignment = Enum.TextXAlignment.Right
	valueLabel.Position = UDim2.new(0.65, 0, 4, 0)
	valueLabel.Size = UDim2.new(0.35, -10, 0, 16)
	valueLabel.Parent = row

	local bar = Instance.new("Frame")
	bar.Name = "Bar"
	bar.BackgroundTransparency = 1
	bar.Active = true
	bar.Position = UDim2.fromOffset(10, 24)
	bar.Size = UDim2.new(1, -20, 0, 14)
	bar.Parent = row

	local track = Instance.new("Frame")
	track.BackgroundColor3 = T.off
	track.BorderSizePixel = 0
	track.AnchorPoint = Vector2.new(0, 0.5)
	track.Position = UDim2.new(0, 0, 0.5, 0)
	track.Size = UDim2.new(1, 0, 0, 3)
	track.Parent = bar
	corner(track, 1)

	local fill = Instance.new("Frame")
	fill.BackgroundColor3 = T.white
	fill.BorderSizePixel = 0
	fill.AnchorPoint = Vector2.new(0, 0.5)
	fill.Position = UDim2.new(0, 0, 0.5, 0)
	fill.Size = UDim2.new(0, 0, 0, 3)
	fill.Parent = bar
	corner(fill, 1)

	local knob = Instance.new("Frame")
	knob.BackgroundColor3 = T.white
	knob.BorderSizePixel = 0
	knob.AnchorPoint = Vector2.new(0.5, 0.5)
	knob.Position = UDim2.new(0, 0, 0.5, 0)
	knob.Size = UDim2.fromOffset(10, 10)
	knob.Parent = bar
	corner(knob, 5)

	local function clampValue(v)
		v = clamp(v, minValue, maxValue)
		if step and step > 0 then v = round(v, step) end
		return v
	end

	local function paint(v)
		local alpha = (maxValue > minValue) and clamp((v - minValue) / (maxValue - minValue), 0, 1) or 0
		fill.Size = UDim2.new(alpha, 0, 0, 3)
		knob.Position = UDim2.new(alpha, 0, 0.5, 0)
		valueLabel.Text = fmt and fmt(v) or tostring(v)
	end

	local refresh = function()
		local v = tonumber(getPath(path)) or minValue
		paint(v)
	end
	refresh()
	reg(refresh)

	-- перетаскивание
	local activeInput = nil
	local function setFromX(x)
		local absX = bar.AbsolutePosition.X
		local w = math.max(bar.AbsoluteSize.X, 1)
		local alpha = clamp((x - absX) / w, 0, 1)
		local v = clampValue(minValue + (maxValue - minValue) * alpha)
		setPath(path, v)
		paint(v)
		if onChange then pcall(onChange, v) end
	end

	bar.InputBegan:Connect(function(input)
		if input.UserInputType ~= Enum.UserInputType.Touch and input.UserInputType ~= Enum.UserInputType.MouseButton1 then return end
		claimInput(input)
		activeInput = input
		setFromX(input.Position.X)
	end)
	UserInputService.InputChanged:Connect(function(input)
		if not activeInput then return end
		if input == activeInput then
			setFromX(input.Position.X)
		elseif activeInput.UserInputType == Enum.UserInputType.MouseButton1 and input.UserInputType == Enum.UserInputType.MouseMovement then
			local absX = bar.AbsolutePosition.X
			local w = math.max(bar.AbsoluteSize.X, 1)
			local cur = tonumber(getPath(path)) or minValue
			local alpha = clamp((cur - minValue) / math.max(maxValue - minValue, 0.0001), 0, 1)
			local v = clampValue(minValue + (maxValue - minValue) * clamp(alpha + input.Delta.X / w, 0, 1))
			setPath(path, v)
			paint(v)
			if onChange then pcall(onChange, v) end
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input == activeInput then
			activeInput = nil
			saveConfig()
		end
	end)
	return row
end

function UI.Dropdown(page, label, path, options, onChange)
	local row = addRow(page, 32, T.row, 0.35)
	row.AutomaticSize = Enum.AutomaticSize.Y
	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 4)
	layout.Parent = row

	local header = Instance.new("TextButton")
	header.Name = "Header"
	header.Text = ""
	header.AutoButtonColor = false
	header.BackgroundTransparency = 1
	header.Size = UDim2.new(1, 0, 0, 32)
	header.LayoutOrder = 1
	header.Parent = row

	local text = Instance.new("TextLabel")
	text.BackgroundTransparency = 1
	text.Text = label
	text.Font = FONT
	text.TextSize = 13
	text.TextColor3 = T.text
	text.TextXAlignment = Enum.TextXAlignment.Left
	text.Position = UDim2.fromOffset(10, 0)
	text.Size = UDim2.new(1, -30, 1, 0)
	text.Parent = header

	local valueLabel = Instance.new("TextLabel")
	valueLabel.BackgroundTransparency = 1
	valueLabel.Font = FONT_B
	valueLabel.TextSize = 12
	valueLabel.TextColor3 = T.white
	valueLabel.TextXAlignment = Enum.TextXAlignment.Right
	valueLabel.Position = UDim2.fromOffset(10, 0)
	valueLabel.Size = UDim2.new(1, -30, 1, 0)
	valueLabel.Parent = header

	local arrow = Instance.new("TextLabel")
	arrow.BackgroundTransparency = 1
	arrow.Text = "v"
	arrow.Font = FONT_B
	arrow.TextSize = 10
	arrow.TextColor3 = T.dim
	arrow.AnchorPoint = Vector2.new(1, 0.5)
	arrow.Position = UDim2.new(1, -10, 0.5, 0)
	arrow.Size = UDim2.fromOffset(12, 12)
	arrow.Parent = header

	local list = Instance.new("ScrollingFrame")
	list.Name = "List"
	list.BackgroundColor3 = Color3.fromRGB(13, 13, 13)
	list.BackgroundTransparency = 0.1
	list.BorderSizePixel = 0
	list.Size = UDim2.new(1, -8, 0, math.min(#options * 28, 150))
	list.Position = UDim2.fromOffset(4, 0)
	list.CanvasSize = UDim2.new(0, 0, 0, #options * 28)
	list.ScrollBarThickness = 2
	list.ScrollBarImageColor3 = T.dim
	list.AutomaticCanvasSize = Enum.AutomaticSize.Y
	list.Visible = false
	list.LayoutOrder = 2
	list.Parent = row
	corner(list, 4)
	stroke(list, 0.88)

	local listLayout = Instance.new("UIListLayout")
	listLayout.Padding = UDim.new(0, 0)
	listLayout.SortOrder = Enum.SortOrder.LayoutOrder
	listLayout.Parent = list

	local refresh
	refresh = function()
		local cur = getPath(path)
		valueLabel.Text = tostring(cur)
		header.Active = true
	end
	refresh()
	reg(refresh)

	local optionButtons = {}
	header.Activated:Connect(function()
		list.Visible = not list.Visible
		arrow.Text = list.Visible and "^" or "v"
		if list.Visible then
			for _, item in ipairs(optionButtons) do
				item.row.BackgroundTransparency = (item.value == getPath(path)) and 0.75 or 1
			end
		end
	end)

	for i, value in ipairs(options) do
		local item = Instance.new("TextButton")
		item.Name = "Option" .. i
		item.Text = ""
		item.AutoButtonColor = false
		item.BackgroundColor3 = T.white
		item.BackgroundTransparency = 1
		item.BorderSizePixel = 0
		item.Size = UDim2.new(1, 0, 0, 28)
		item.LayoutOrder = i
		item.Parent = list

		local itemText = Instance.new("TextLabel")
		itemText.BackgroundTransparency = 1
		itemText.Text = value
		itemText.Font = FONT
		itemText.TextSize = 13
		itemText.TextColor3 = T.text
		itemText.TextXAlignment = Enum.TextXAlignment.Left
		itemText.Position = UDim2.fromOffset(12, 0)
		itemText.Size = UDim2.new(1, -24, 1, 0)
		itemText.Parent = item

		optionButtons[i] = { row = item, value = value }
		item.Activated:Connect(function()
			if getPath(path) ~= value then
				setPath(path, value)
				refresh()
				if onChange then pcall(onChange, value) end
				saveConfig()
			end
			list.Visible = false
			arrow.Text = "v"
		end)
	end
	return row
end

function UI.ColorPicker(page, label, path, onChange)
	local row = addRow(page, 32, T.row, 0.35)
	row.AutomaticSize = Enum.AutomaticSize.Y
	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 6)
	layout.Parent = row

	local header = Instance.new("TextButton")
	header.Name = "Header"
	header.Text = ""
	header.AutoButtonColor = false
	header.BackgroundTransparency = 1
	header.Size = UDim2.new(1, 0, 0, 32)
	header.LayoutOrder = 1
	header.Parent = row

	local text = Instance.new("TextLabel")
	text.BackgroundTransparency = 1
	text.Text = label
	text.Font = FONT
	text.TextSize = 13
	text.TextColor3 = T.text
	text.TextXAlignment = Enum.TextXAlignment.Left
	text.Position = UDim2.fromOffset(10, 0)
	text.Size = UDim2.new(1, -90, 1, 0)
	text.Parent = header

	local swatch = Instance.new("Frame")
	swatch.AnchorPoint = Vector2.new(1, 0.5)
	swatch.Position = UDim2.new(1, -74, 0.5, 0)
	swatch.Size = UDim2.fromOffset(18, 18)
	swatch.BorderSizePixel = 0
	swatch.Parent = header
	corner(swatch, 4)
	stroke(swatch, 0.6, 1)

	local hexLabel = Instance.new("TextLabel")
	hexLabel.BackgroundTransparency = 1
	hexLabel.Font = FONT_B
	hexLabel.TextSize = 11
	hexLabel.TextColor3 = T.white
	hexLabel.TextXAlignment = Enum.TextXAlignment.Right
	hexLabel.AnchorPoint = Vector2.new(1, 0.5)
	hexLabel.Position = UDim2.new(1, -10, 0.5, 0)
	hexLabel.Size = UDim2.fromOffset(52, 16)
	hexLabel.Parent = header

	local body = Instance.new("Frame")
	body.Name = "Body"
	body.BackgroundTransparency = 1
	body.Size = UDim2.new(1, -16, 0, 168)
	body.Position = UDim2.fromOffset(8, 0)
	body.LayoutOrder = 2
	body.Visible = false
	body.Parent = row

	-- квадрат насыщенность/яркость
	local sv = Instance.new("Frame")
	sv.Name = "SV"
	sv.Active = true
	sv.BackgroundColor3 = Color3.fromHSV(0, 1, 1)
	sv.BorderSizePixel = 0
	sv.Size = UDim2.new(1, 0, 0, 116)
	sv.Parent = body
	corner(sv, 4)

	local svWhite = Instance.new("Frame")
	svWhite.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	svWhite.BorderSizePixel = 0
	svWhite.Size = UDim2.fromScale(1, 1)
	svWhite.Parent = sv
	corner(svWhite, 4)
	local gw = Instance.new("UIGradient")
	gw.Color = Color3.fromRGB(255, 255, 255)
	gw.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(1, 1),
	})
	gw.Parent = svWhite

	local svBlack = Instance.new("Frame")
	svBlack.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
	svBlack.BorderSizePixel = 0
	svBlack.Size = UDim2.fromScale(1, 1)
	svBlack.Parent = sv
	corner(svBlack, 4)
	local gb = Instance.new("UIGradient")
	gb.Color = Color3.fromRGB(0, 0, 0)
	gb.Rotation = 90
	gb.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(1, 0),
	})
	gb.Parent = svBlack

	local svKnob = Instance.new("Frame")
	svKnob.BackgroundTransparency = 1
	svKnob.AnchorPoint = Vector2.new(0.5, 0.5)
	svKnob.Size = UDim2.fromOffset(12, 12)
	svKnob.ZIndex = 5
	svKnob.Parent = sv
	corner(svKnob, 6)
	stroke(svKnob, 0, 2)

	-- полоса тона
	local hue = Instance.new("Frame")
	hue.Name = "Hue"
	hue.Active = true
	hue.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	hue.BorderSizePixel = 0
	hue.Position = UDim2.fromOffset(0, 124)
	hue.Size = UDim2.new(1, 0, 0, 14)
	hue.Parent = body
	corner(hue, 4)
	local gh = Instance.new("UIGradient")
	gh.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 0, 0)),
		ColorSequenceKeypoint.new(1 / 6, Color3.fromRGB(255, 255, 0)),
		ColorSequenceKeypoint.new(2 / 6, Color3.fromRGB(0, 255, 0)),
		ColorSequenceKeypoint.new(3 / 6, Color3.fromRGB(0, 255, 255)),
		ColorSequenceKeypoint.new(4 / 6, Color3.fromRGB(0, 0, 255)),
		ColorSequenceKeypoint.new(5 / 6, Color3.fromRGB(255, 0, 255)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 0, 0)),
	})
	gh.Parent = hue

	local hueKnob = Instance.new("Frame")
	hueKnob.BackgroundColor3 = T.white
	hueKnob.BorderSizePixel = 0
	hueKnob.AnchorPoint = Vector2.new(0.5, 0.5)
	hueKnob.Position = UDim2.new(0, 0, 0.5, 0)
	hueKnob.Size = UDim2.fromOffset(4, 18)
	hueKnob.ZIndex = 5
	hueKnob.Parent = hue
	corner(hueKnob, 2)

	-- hex
	local hexBox = Instance.new("TextBox")
	hexBox.Name = "Hex"
	hexBox.BackgroundColor3 = Color3.fromRGB(13, 13, 13)
	hexBox.BackgroundTransparency = 0
	hexBox.BorderSizePixel = 0
	hexBox.Font = FONT_B
	hexBox.TextSize = 12
	hexBox.TextColor3 = T.white
	hexBox.PlaceholderText = "RRGGBB"
	hexBox.PlaceholderColor3 = T.dim
	hexBox.Text = ""
	hexBox.ClearTextOnFocus = false
	hexBox.Position = UDim2.fromOffset(0, 144)
	hexBox.Size = UDim2.fromOffset(90, 22)
	hexBox.Parent = body
	corner(hexBox, 4)
	stroke(hexBox, 0.85)

	local hexHint = Instance.new("TextLabel")
	hexHint.BackgroundTransparency = 1
	hexHint.Text = "HEX  #"
	hexHint.Font = FONT
	hexHint.TextSize = 11
	hexHint.TextColor3 = T.dim
	hexHint.TextXAlignment = Enum.TextXAlignment.Right
	hexHint.Position = UDim2.new(1, -110, 0, 144)
	hexHint.Size = UDim2.fromOffset(104, 22)
	hexHint.Parent = body

	local h, s, v = 0, 0, 1
	local syncing = false

	local function apply(color, fire)
		local tbl = tableFromColor3(color)
		setPath(path, tbl)
		swatch.BackgroundColor3 = color
		hexLabel.Text = "#" .. colorToHex(color)
		if not hexBox:IsFocused() then hexBox.Text = colorToHex(color) end
		if fire and onChange then pcall(onChange, tbl) end
	end

	local function paintKnobs()
		sv.BackgroundColor3 = Color3.fromHSV(h, 1, 1)
		svKnob.Position = UDim2.new(clamp(s, 0.03, 0.97), 0, clamp(1 - v, 0.03, 0.97), 0)
		hueKnob.Position = UDim2.new(clamp(h, 0.01, 0.99), 0, 0.5, 0)
	end

	local function syncFromConfig()
		local c = colorAt(path)
		h, s, v = Color3.toHSV(c)
		syncing = true
		apply(c, false)
		syncing = false
		paintKnobs()
	end

	apply(colorAt(path), false)
	syncFromConfig()
	reg(function()
		if not body.Visible then syncFromConfig() else
			local c = colorAt(path)
			swatch.BackgroundColor3 = c
			hexLabel.Text = "#" .. colorToHex(c)
		end
	end)

	header.Activated:Connect(function()
		body.Visible = not body.Visible
		if body.Visible then syncFromConfig() end
	end)

	-- drag: SV
	local svInput = nil
	local function svFromPos(px, py)
		local ax, ay = sv.AbsolutePosition.X, sv.AbsolutePosition.Y
		local w, hh = math.max(sv.AbsoluteSize.X, 1), math.max(sv.AbsoluteSize.Y, 1)
		s = clamp((px - ax) / w, 0, 1)
		v = 1 - clamp((py - ay) / hh, 0, 1)
		paintKnobs()
		apply(Color3.fromHSV(h, s, v), true)
	end
	local function svFromInput(input)
		local pos = input.Position
		if svInput and svInput.UserInputType == Enum.UserInputType.MouseButton1 and input.UserInputType == Enum.UserInputType.MouseMovement then
			-- для мыши используем текущую позицию курсора из последнего события
			pos = input.Position
		end
		svFromPos(pos.X, pos.Y)
	end
	sv.InputBegan:Connect(function(input)
		if input.UserInputType ~= Enum.UserInputType.Touch and input.UserInputType ~= Enum.UserInputType.MouseButton1 then return end
		claimInput(input)
		svInput = input
		svFromInput(input)
	end)
	UserInputService.InputChanged:Connect(function(input)
		if not svInput then return end
		if input == svInput or (svInput.UserInputType == Enum.UserInputType.MouseButton1 and input.UserInputType == Enum.UserInputType.MouseMovement) then
			svFromInput(input)
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input == svInput then
			svInput = nil
			saveConfig()
		end
	end)

	-- drag: hue
	local hueInput = nil
	local function hueFromPos(px)
		local ax = hue.AbsolutePosition.X
		local w = math.max(hue.AbsoluteSize.X, 1)
		h = clamp((px - ax) / w, 0, 1)
		paintKnobs()
		apply(Color3.fromHSV(h, s, v), true)
	end
	hue.InputBegan:Connect(function(input)
		if input.UserInputType ~= Enum.UserInputType.Touch and input.UserInputType ~= Enum.UserInputType.MouseButton1 then return end
		claimInput(input)
		hueInput = input
		hueFromPos(input.Position.X)
	end)
	UserInputService.InputChanged:Connect(function(input)
		if not hueInput then return end
		if input == hueInput or (hueInput.UserInputType == Enum.UserInputType.MouseButton1 and input.UserInputType == Enum.UserInputType.MouseMovement) then
			hueFromPos(input.Position.X)
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input == hueInput then
			hueInput = nil
			saveConfig()
		end
	end)

	-- hex ввод
	hexBox.FocusLost:Connect(function()
		local c = hexToColor(hexBox.Text)
		if c then
			h, s, v = Color3.toHSV(c)
			paintKnobs()
			apply(c, true)
			saveConfig()
		else
			hexBox.Text = colorToHex(colorAt(path))
		end
	end)

	return row
end

function UI.Button(page, label, callback)
	local row = addRow(page, 30, T.row, 0.35)
	local btn = rowButton(row)
	local text = Instance.new("TextLabel")
	text.BackgroundTransparency = 1
	text.Text = label
	text.Font = FONT_B
	text.TextSize = 12
	text.TextColor3 = T.white
	text.TextXAlignment = Enum.TextXAlignment.Center
	text.Size = UDim2.fromScale(1, 1)
	text.ZIndex = 3
	text.Parent = row
	btn.Activated:Connect(function()
		if callback then pcall(callback) end
	end)
	return row
end

function UI.Info(page, height, getText)
	local row = addRow(page, height, T.row, 0.35)
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Text = ""
	label.Font = FONT
	label.TextSize = 11
	label.TextColor3 = T.dim
	label.TextWrapped = true
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextYAlignment = Enum.TextYAlignment.Top
	label.Position = UDim2.fromOffset(10, 6)
	label.Size = UDim2.new(1, -20, 1, -12)
	label.Parent = row
	local refresh = function()
		if getText then label.Text = getText() or "" end
	end
	refresh()
	reg(refresh)
	return row
end

-- ---------- Каркас окна и вкладки ----------

function UI.buildShell()
	local parent = UiParent
	local old = parent:FindFirstChild("OcelHub")
	if old then old:Destroy() end

	local vp = Workspace.CurrentCamera and Workspace.CurrentCamera.ViewportSize or Vector2.new(800, 450)
	local winW = math.min(352, math.max(280, vp.X - 24))
	local winH = math.min(470, math.max(260, vp.Y - 24))

	local gui = Instance.new("ScreenGui")
	gui.Name = "OcelHub"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 50
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

	local win = Instance.new("Frame")
	win.Name = "Window"
	win.AnchorPoint = Vector2.new(0.5, 0.5)
	win.Position = UDim2.fromScale(0.5, 0.5)
	win.Size = UDim2.fromOffset(winW, winH)
	win.BackgroundColor3 = T.bg
	win.BackgroundTransparency = 0.04
	win.BorderSizePixel = 0
	win.Active = true
	win.ClipsDescendants = true
	win.Parent = gui
	corner(win, 10)
	stroke(win, 0.82, 1)

	local header = Instance.new("Frame")
	header.Name = "Header"
	header.BackgroundTransparency = 1
	header.Size = UDim2.new(1, 0, 0, 38)
	header.Parent = win

	local title = Instance.new("TextLabel")
	title.Name = "Title"
	title.BackgroundTransparency = 1
	title.Text = "OCEL"
	title.Font = Enum.Font.GothamBlack
	title.TextSize = 17
	title.TextColor3 = T.white
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.Position = UDim2.fromOffset(14, 0)
	title.Size = UDim2.fromOffset(60, 38)
	title.Parent = header

	local subtitle = Instance.new("TextLabel")
	subtitle.BackgroundTransparency = 1
	subtitle.Text = "hub"
	subtitle.Font = FONT
	subtitle.TextSize = 12
	subtitle.TextColor3 = T.dim
	subtitle.TextXAlignment = Enum.TextXAlignment.Left
	subtitle.Position = UDim2.fromOffset(62, 0)
	subtitle.Size = UDim2.fromOffset(60, 38)
	subtitle.Parent = header

	local close = Instance.new("TextButton")
	close.Name = "Close"
	close.Text = "—"
	close.Font = FONT_B
	close.TextSize = 16
	close.TextColor3 = T.text
	close.AutoButtonColor = false
	close.BackgroundTransparency = 1
	close.AnchorPoint = Vector2.new(1, 0.5)
	close.Position = UDim2.new(1, -8, 0.5, 0)
	close.Size = UDim2.fromOffset(34, 30)
	close.Parent = header
	close.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
			claimInput(input)
		end
	end)
	close.Activated:Connect(function()
		UI.setOpen(false)
	end)

	local tabBar = Instance.new("Frame")
	tabBar.Name = "Tabs"
	tabBar.BackgroundTransparency = 1
	tabBar.Position = UDim2.fromOffset(10, 38)
	tabBar.Size = UDim2.new(1, -20, 0, 30)
	tabBar.Parent = win

	local tabLayout = Instance.new("UIListLayout")
	tabLayout.FillDirection = Enum.FillDirection.Horizontal
	tabLayout.Padding = UDim.new(0, 6)
	tabLayout.SortOrder = Enum.SortOrder.LayoutOrder
	tabLayout.Parent = tabBar

	local content = Instance.new("Frame")
	content.Name = "Content"
	content.BackgroundTransparency = 1
	content.Position = UDim2.fromOffset(0, 74)
	content.Size = UDim2.new(1, 0, 1, -80)
	content.Parent = win

	UI.screen = gui
	UI.window = win
	UI.tabs = {}
	UI.pages = {}
	UI.activeTab = nil

	-- перетаскивание окна за заголовок
	local centreStart
	attachDrag(title, {
		threshold = 4,
		onStart = function()
			centreStart = Vector2.new(win.AbsolutePosition.X + win.AbsoluteSize.X * 0.5, win.AbsolutePosition.Y + win.AbsoluteSize.Y * 0.5)
		end,
		onMove = function(delta)
			win.Position = UDim2.fromOffset(centreStart.X + delta.X, centreStart.Y + delta.Y)
		end,
	})

	-- пересчёт размеров при повороте экрана/ресайзе
	local function fit()
		local cam = Workspace.CurrentCamera
		local v = cam and cam.ViewportSize or vp
		local w = math.min(352, math.max(260, v.X - 24))
		local h = math.min(470, math.max(220, v.Y - 24))
		win.Size = UDim2.fromOffset(w, h)
	end
	if Workspace.CurrentCamera then
		Workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(fit)
	end

	gui.Parent = parent
	return gui, win, header, tabBar, content
end

-- Добавляет вкладку: кнопка в tabBar + ScrollingFrame в content. builder(page) наполняет страницу.
function UI.addTab(name, builder)
	local tabBar = UI.window:FindFirstChild("Tabs")
	local content = UI.window:FindFirstChild("Content")
	local index = #UI.tabs + 1

	local tab = Instance.new("TextButton")
	tab.Name = "Tab_" .. name
	tab.Text = name
	tab.Font = FONT_B
	tab.TextSize = 12
	tab.AutoButtonColor = false
	tab.BorderSizePixel = 0
	tab.Size = UDim2.new(1 / 4, -5, 1, 0)
	tab.LayoutOrder = index
	tab.Parent = tabBar
	corner(tab, 6)

	local page = Instance.new("ScrollingFrame")
	page.Name = "Page_" .. name
	page.BackgroundTransparency = 1
	page.BorderSizePixel = 0
	page.Position = UDim2.fromOffset(6, 2)
	page.Size = UDim2.new(1, -12, 1, -4)
	page.CanvasSize = UDim2.new(0, 0, 0, 0)
	page.AutomaticCanvasSize = Enum.AutomaticSize.Y
	page.ScrollBarThickness = 2
	page.ScrollBarImageColor3 = T.dim
	page.ScrollBarImageTransparency = 0.3
	page.Visible = false
	page.Parent = content

	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 6)
	layout.Parent = page

	local pad = Instance.new("Frame")
	pad.Name = "Pad"
	pad.BackgroundTransparency = 1
	pad.Size = UDim2.new(1, 0, 0, 4)
	pad.LayoutOrder = 0
	pad.Parent = page

	UI.tabs[index] = tab
	UI.pages[index] = page

	tab.Activated:Connect(function()
		UI.selectTab(index)
	end)

	builder(page)
	return index
end

function UI.selectTab(index)
	UI.activeTab = index
	for i, tab in ipairs(UI.tabs) do
		local active = (i == index)
		tab.BackgroundColor3 = active and T.white or T.row
		tab.BackgroundTransparency = active and 0 or 0.35
		tab.TextColor3 = active and T.black or T.text
	end
	for i, page in ipairs(UI.pages) do
		page.Visible = (i == index)
	end
	if index and UI.pages[index] then
		UI.pages[index].CanvasPosition = Vector2.new(0, 0)
	end
	UI.refreshAll()
end

function UI.setOpen(open)
	UI.isOpen = open and true or false
	if UI.window then UI.window.Visible = UI.isOpen end
	Signal.fire("menu", UI.isOpen)
end



--=====================================================================================
-- 15. Меню: вкладки и наполнение
--=====================================================================================

local execName = "unknown"
if type(identifyexecutor) == "function" then
	local ok, n = pcall(identifyexecutor)
	if ok and n then execName = tostring(n) end
end

local function aimActiveNow()
	if Cfg.aim.mode == "Hold" then return State.aimHeld == true end
	return State.aimToggle == true
end

local API   -- forward declaration (заполняется в конце файла)

local function diagnosticsText()
	local function mark(ok) return ok and "ok" or "НЕТ" end
	local lines = {
		"executor: " .. execName,
		"UI parent: " .. tostring(UiParentKind),
		"silent hook: " .. mark(Silent.hooked),
		"seal/AcK: " .. mark(Game.seal ~= nil) .. " / " .. mark(getAcKey() ~= nil),
		"no-recoil signal: " .. mark(Recoil.hasSignal),
		"team list: " .. mark(next(Team.fromUi) ~= nil or next(Team.fromPos) ~= nil),
		"config file: " .. (hasFileApi() and "ok" or "нет (не сохраняется)"),
	}
	return table.concat(lines, "\n")
end

local function buildMenu()
	UI.buildShell()

	UI.addTab("ESP", function(page)
		UI.Section(page, "ESP")
		UI.Toggle(page, "Включить ESP", { "esp", "enabled" })
		UI.Toggle(page, "Бокс", { "esp", "box" })
		UI.Toggle(page, "Скелет", { "esp", "skeleton" })
		UI.Toggle(page, "Ник", { "esp", "name" })
		UI.Toggle(page, "HP", { "esp", "health" })
		UI.Toggle(page, "Дистанция", { "esp", "distance" })
		UI.Toggle(page, "Оружие", { "esp", "weapon" })
		UI.Toggle(page, "Иконка оружия", { "esp", "weaponIcon" })
		UI.Toggle(page, "Броня", { "esp", "armor" })
		UI.Toggle(page, "Иконки брони", { "esp", "armorIcons" })
		UI.Toggle(page, "Скрывать тиммейтов", { "esp", "teamCheck" })
		UI.Slider(page, "Макс. дистанция", { "esp", "maxDistance" }, 50, 2000, 10, function(v) return string.format("%d m", v) end)
		UI.Section(page, "Цвета")
		UI.ColorPicker(page, "Основной (бокс, скелет, HP)", { "esp", "primaryColor" })
		UI.ColorPicker(page, "Тиммейты", { "esp", "teamColor" })
		UI.ColorPicker(page, "Ник", { "esp", "textColor" })
		UI.ColorPicker(page, "Дистанция / броня", { "esp", "dimColor" })
	end)

	UI.addTab("AIM", function(page)
		UI.Section(page, "Aimbot (камера)")
		UI.Toggle(page, "Включить аим", { "aim", "enabled" }, function()
			State.aimHeld = false
			State.aimToggle = false
			UI.refreshAll()
		end)
		UI.Toggle(page, "Подменять аргументы выстрела", { "silent", "enabled" })
		UI.Section(page, "Aimbot")
		UI.Dropdown(page, "Режим", { "aim", "mode" }, OPTIONS.aimMode, function()
			State.aimHeld = false
			State.aimToggle = false
			UI.refreshAll()
		end)
		UI.Slider(page, "FOV (конус от прицела)", { "aim", "fov" }, 5, 180, 1, function(v) return string.format("%d°", v) end)
		UI.Slider(page, "Плавность (0 = резко)", { "aim", "smooth" }, 0, 20, 1, function(v) return string.format("%d", v) end)
		UI.Slider(page, "Макс. дистанция", { "aim", "maxDistance" }, 10, 600, 5, function(v) return string.format("%d m", v) end)
		UI.Dropdown(page, "Кость", { "aim", "bone" }, OPTIONS.bone)
		UI.Toggle(page, "Только видимые", { "aim", "visibleOnly" })
		UI.Toggle(page, "Игнорировать тиммейтов", { "aim", "teamCheck" })
		UI.Section(page, "Silent aim")
		UI.Slider(page, "FOV", { "silent", "fov" }, 5, 180, 1, function(v) return string.format("%d°", v) end)
		UI.Slider(page, "Макс. дистанция", { "silent", "maxDistance" }, 10, 800, 5, function(v) return string.format("%d m", v) end)
		UI.Dropdown(page, "Кость", { "silent", "bone" }, OPTIONS.bone)
		UI.Toggle(page, "Только видимые", { "silent", "visibleOnly" })
		UI.Toggle(page, "Игнорировать тиммейтов", { "silent", "teamCheck" })
		UI.Toggle(page, "Ближний бой (SwingTool)", { "silent", "melee" })
		UI.Info(page, 72, function()
			if not Silent.hooked then
				return "Silent aim недоступен: executor не даёт getnamecallmethod/getrawmetatable. Остальные функции работают."
			end
			return "Silent aim меняет направление в аргументах FireGun/SwingTool и заново считает подпись Seal. Проверка на сервере в дамп не входит."
		end)
	end)

	UI.addTab("OTHER", function(page)
		UI.Section(page, "Бой")
		UI.Toggle(page, "No recoil", { "world", "noRecoil" })
		UI.Toggle(page, "No spread", { "world", "noSpread" })
		UI.Info(page, 58, function()
			return "No spread обнуляет spread только у выстрелов, где клиент его передаёт (V2-оружие). No recoil гасит клиентскую отдачу камеры."
		end)
		UI.Section(page, "Свет и туман")
		UI.Toggle(page, "Fullbright", { "world", "fullbright" })
		UI.ColorPicker(page, "Цвет fullbright", { "world", "fullbrightColor" })
		UI.Toggle(page, "Кастомный туман", { "world", "fog" })
		UI.ColorPicker(page, "Цвет тумана", { "world", "fogColor" })
		UI.Slider(page, "FogStart", { "world", "fogStart" }, 0, 3000, 50, function(v) return string.format("%d", v) end)
		UI.Slider(page, "FogEnd", { "world", "fogEnd" }, 100, 20000, 100, function(v) return string.format("%d", v) end)
		UI.Section(page, "Камера")
		UI.Toggle(page, "Кастомный FOV", { "world", "fov" })
		UI.Slider(page, "FOV", { "world", "fovValue" }, 40, 120, 1, function(v) return string.format("%d°", v) end)
		UI.Toggle(page, "Freecam", { "world", "freecam" }, function(on)
			freecamSet(on == true)
			UI.refreshAll()
		end)
		UI.Slider(page, "Скорость freecam", { "world", "freecamSpeed" }, 10, 300, 5, function(v) return string.format("%d", v) end)
		UI.Section(page, "Производительность")
		UI.Toggle(page, "FPS boost", { "world", "fpsBoost" }, function(on)
			if on then fpsEnable() else fpsDisable() end
		end)
		UI.Section(page, "Кнопки на экране")
		UI.Toggle(page, "Кнопка AIM", { "buttons", "showAim" }, function() UI.refreshAll() end)
		UI.Toggle(page, "Кнопка SILENT", { "buttons", "showSilent" }, function() UI.refreshAll() end)
		UI.Toggle(page, "Кнопка FREE", { "buttons", "showFreecam" }, function() UI.refreshAll() end)
		UI.Toggle(page, "Кнопка ESP", { "buttons", "showEsp" }, function() UI.refreshAll() end)
		UI.Button(page, "Сбросить позиции кнопок", function()
			Cfg.buttons.menu = deepCopy(DEFAULTS.buttons.menu)
			Cfg.buttons.aim = deepCopy(DEFAULTS.buttons.aim)
			Cfg.buttons.silent = deepCopy(DEFAULTS.buttons.silent)
			Cfg.buttons.freecam = deepCopy(DEFAULTS.buttons.freecam)
			Cfg.buttons.esp = deepCopy(DEFAULTS.buttons.esp)
			Signal.fire("resetpos")
			saveConfig()
		end)
		UI.Section(page, "Состояние")
		UI.Info(page, 122, diagnosticsText)
		UI.Button(page, "Выгрузить OcelHub", function()
			API.unload()
		end)
	end)

	UI.addTab("CHAMS", function(page)
		UI.Section(page, "Чамсы на противников")
		UI.Toggle(page, "Включить", { "chams", "enemies" })
		UI.Dropdown(page, "Стиль", { "chams", "style" }, OPTIONS.chamStyle)
		UI.Dropdown(page, "Режим глубины", { "chams", "depth" }, OPTIONS.chamDepth)
		UI.ColorPicker(page, "Цвет заливки", { "chams", "fillColor" })
		UI.ColorPicker(page, "Цвет контура", { "chams", "outlineColor" })
		UI.Slider(page, "Прозрачность заливки", { "chams", "fillTransparency" }, 0, 1, 0.05, function(v) return string.format("%.2f", v) end)
		UI.Slider(page, "Прозрачность контура", { "chams", "outlineTransparency" }, 0, 1, 0.05, function(v) return string.format("%.2f", v) end)
		UI.Slider(page, "Макс. дистанция", { "chams", "maxDistance" }, 50, 1500, 10, function(v) return string.format("%d m", v) end)
		UI.Section(page, "Свои руки")
		UI.Toggle(page, "Чамс на руки", { "chams", "hands" })
		UI.ColorPicker(page, "Цвет рук", { "chams", "handsColor" })
		UI.Dropdown(page, "Материал рук", { "chams", "handsMaterial" }, OPTIONS.material)
		UI.Section(page, "Своё оружие")
		UI.Toggle(page, "Чамс на оружие", { "chams", "weapon" })
		UI.ColorPicker(page, "Цвет оружия", { "chams", "weaponColor" })
		UI.Dropdown(page, "Материал оружия", { "chams", "weaponMaterial" }, OPTIONS.material)
	end)
end

--=====================================================================================
-- 16. Плавающие кнопки вне меню и экранный пад для freecam
--=====================================================================================

local Hot = {
	gui = nil,
	root = nil,
	buttons = {},
}

local function buildFloatingUi()
	local parent = UiParent
	local old = parent:FindFirstChild("OcelHub_Buttons")
	if old then old:Destroy() end

	local gui = Instance.new("ScreenGui")
	gui.Name = "OcelHub_Buttons"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 60
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

	local root = Instance.new("Frame")
	root.Name = "Root"
	root.BackgroundTransparency = 1
	root.Size = UDim2.fromScale(1, 1)
	root.Parent = gui

	gui.Parent = parent
	Hot.gui = gui
	Hot.root = root

	local function viewport()
		local cam = Workspace.CurrentCamera
		return cam and cam.ViewportSize or Vector2.new(800, 450)
	end

	-- Круглая перетаскиваемая кнопка; позиция хранится в Cfg.buttons[cfgKey] = {x, y} (доли экрана).
	local function makeButton(cfgKey, label, size, textSize)
		local btn = Instance.new("TextButton")
		btn.Name = "Btn_" .. cfgKey
		btn.Text = label
		btn.Font = FONT_B
		btn.TextSize = textSize
		btn.AutoButtonColor = false
		btn.TextColor3 = T.white
		btn.BackgroundColor3 = T.bg
		btn.BackgroundTransparency = 0.08
		btn.BorderSizePixel = 0
		btn.AnchorPoint = Vector2.new(0.5, 0.5)
		btn.Size = UDim2.fromOffset(size, size)
		btn.ZIndex = 20
		btn.Parent = root
		corner(btn, size / 2)
		stroke(btn, 0.5, 1)

		local pos = getPath({ "buttons", cfgKey })
		if type(pos) == "table" and type(pos.x) == "number" and type(pos.y) == "number" then
			btn.Position = UDim2.fromScale(pos.x, pos.y)
		else
			btn.Position = UDim2.fromScale(0.5, 0.5)
		end

		local function setActive(on)
			on = on == true
			btn.BackgroundColor3 = on and T.white or T.bg
			btn.BackgroundTransparency = on and 0 or 0.08
			btn.TextColor3 = on and T.black or T.white
			local st = btn:FindFirstChildOfClass("UIStroke")
			if st then st.Transparency = on and 0.05 or 0.5 end
		end

		local function resetPos()
			local p = getPath({ "buttons", cfgKey })
			if type(p) == "table" and type(p.x) == "number" and type(p.y) == "number" then
				btn.Position = UDim2.fromScale(p.x, p.y)
			end
		end

		return btn, setActive, resetPos
	end

	-- drag-обработчики: сдвиг кнопки и сохранение позиции в долях экрана
	local function makeDrag(btn, cfgKey)
		local startCentre
		return {
			threshold = 6,
			onStart = function()
				startCentre = Vector2.new(btn.AbsolutePosition.X + btn.AbsoluteSize.X * 0.5, btn.AbsolutePosition.Y + btn.AbsoluteSize.Y * 0.5)
			end,
			onMove = function(delta)
				local vp = viewport()
				local c = startCentre + delta
				local nx = clamp(c.X / math.max(vp.X, 1), 0.03, 0.97)
				local ny = clamp(c.Y / math.max(vp.Y, 1), 0.03, 0.97)
				btn.Position = UDim2.fromScale(nx, ny)
				setPath({ "buttons", cfgKey }, { x = nx, y = ny })
			end,
			onEnd = function(moved)
				if moved then saveConfig() end
			end,
		}
	end

	local function withTap(drag, onTap)
		drag.onTap = onTap
		return drag
	end

	-- кнопка открытия/скрытия меню
	local menuBtn, _menuSet, menuReset = makeButton("menu", "O", 46, 18)
	attachDrag(menuBtn, withTap(makeDrag(menuBtn, "menu"), function()
		UI.setOpen(not UI.isOpen)
		UI.refreshAll()
	end))
	local function refreshMenuBtn()
		local open = UI.isOpen
		menuBtn.Text = open and "X" or "O"
		menuBtn.BackgroundColor3 = open and T.white or T.bg
		menuBtn.BackgroundTransparency = open and 0 or 0.08
		menuBtn.TextColor3 = open and T.black or T.white
		local st = menuBtn:FindFirstChildOfClass("UIStroke")
		if st then st.Transparency = open and 0.05 or 0.5 end
	end

	-- AIM: в режиме Hold — активно, пока палец/кнопка зажаты; в Toggle — переключается тапом
	local aimBtn, aimSet, aimReset = makeButton("aim", "AIM", 54, 11)
	attachDrag(aimBtn, withTap(makeDrag(aimBtn, "aim"), function()
		if Cfg.aim.mode == "Toggle" then
			State.aimToggle = not State.aimToggle
			UI.refreshAll()
		end
	end))
	-- для Hold-режима: удержание активно, пока зажато именно касание, начатое на кнопке AIM
	local aimHoldInput = nil
	aimBtn.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
			if Cfg.aim.mode == "Hold" then
				aimHoldInput = input
				State.aimHeld = true
				UI.refreshAll()
			end
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if aimHoldInput ~= nil and input == aimHoldInput then
			aimHoldInput = nil
			State.aimHeld = false
			UI.refreshAll()
		end
	end)

	local silentBtn, silentSet, silentReset = makeButton("silent", "SILENT", 54, 10)
	attachDrag(silentBtn, withTap(makeDrag(silentBtn, "silent"), function()
		Cfg.silent.enabled = not Cfg.silent.enabled
		saveConfig()
		UI.refreshAll()
	end))

	local freeBtn, freeSet, freeReset = makeButton("freecam", "FREE", 54, 11)
	attachDrag(freeBtn, withTap(makeDrag(freeBtn, "freecam"), function()
		freecamSet(not Freecam.on)
		UI.refreshAll()
	end))

	local espBtn, espSet, espReset = makeButton("esp", "ESP", 54, 11)
	attachDrag(espBtn, withTap(makeDrag(espBtn, "esp"), function()
		Cfg.esp.enabled = not Cfg.esp.enabled
		saveConfig()
		UI.refreshAll()
	end))

	-- пад перемещения для freecam (появляется только при включённом freecam)
	local pad = Instance.new("Frame")
	pad.Name = "FreecamPad"
	pad.BackgroundColor3 = T.bg
	pad.BackgroundTransparency = 0.35
	pad.BorderSizePixel = 0
	pad.AnchorPoint = Vector2.new(0.5, 0.5)
	pad.Position = UDim2.fromScale(0.5, 0.86)
	pad.Size = UDim2.fromOffset(150, 104)
	pad.Visible = false
	pad.ZIndex = 15
	pad.Parent = root
	corner(pad, 10)
	stroke(pad, 0.6, 1)

	local padGrid = Instance.new("UIGridLayout")
	padGrid.CellSize = UDim2.fromOffset(44, 44)
	padGrid.CellPadding = UDim2.fromOffset(3, 3)
	padGrid.SortOrder = Enum.SortOrder.LayoutOrder
	padGrid.HorizontalAlignment = Enum.HorizontalAlignment.Center
	padGrid.VerticalAlignment = Enum.VerticalAlignment.Center
	padGrid.Parent = pad

	local padHint = Instance.new("TextLabel")
	padHint.BackgroundTransparency = 1
	padHint.Text = "FREE"
	padHint.Font = FONT_B
	padHint.TextSize = 12
	padHint.TextColor3 = T.dim
	padHint.AnchorPoint = Vector2.new(0.5, 1)
	padHint.Position = UDim2.new(0.5, 0, 0, -4)
	padHint.Size = UDim2.fromOffset(60, 14)
	padHint.ZIndex = 16
	padHint.Parent = pad

	local PAD_KEYS = {
		{ key = "l", label = "<" },
		{ key = "f", label = "^" },
		{ key = "r", label = ">" },
		{ key = "u", label = "UP" },
		{ key = "b", label = "v" },
		{ key = "d", label = "DN" },
	}
	for i, def in ipairs(PAD_KEYS) do
		local b = Instance.new("TextButton")
		b.Name = "Pad_" .. def.key
		b.Text = def.label
		b.Font = FONT_B
		b.TextSize = 13
		b.TextColor3 = T.white
		b.AutoButtonColor = false
		b.BackgroundColor3 = T.row
		b.BackgroundTransparency = 0.15
		b.BorderSizePixel = 0
		b.LayoutOrder = i
		b.ZIndex = 16
		b.Parent = pad
		corner(b, 6)
		stroke(b, 0.7, 1)
		b.InputBegan:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
				claimInput(input)
				Freecam.suppress[input] = true
				Freecam.move[def.key] = 1
				b.BackgroundColor3 = T.white
				b.TextColor3 = T.black
			end
		end)
		UserInputService.InputEnded:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
				if Freecam.move[def.key] == 1 then
					Freecam.move[def.key] = 0
					b.BackgroundColor3 = T.row
					b.TextColor3 = T.white
				end
			end
		end)
	end

	-- принудительный сброс всех направлений, если фокус потерян
	UserInputService.WindowFocusReleased:Connect(function()
		for k in pairs(Freecam.move) do Freecam.move[k] = 0 end
	end)

	local function refreshHot()
		local show = Cfg.buttons
		aimBtn.Visible = show.showAim == true
		silentBtn.Visible = show.showSilent == true
		freeBtn.Visible = show.showFreecam == true
		espBtn.Visible = show.showEsp == true
		aimSet(aimActiveNow())
		silentSet(Cfg.silent.enabled == true and Silent.hooked == true)
		freeSet(Freecam.on)
		espSet(Cfg.esp.enabled == true)
		pad.Visible = Freecam.on
		refreshMenuBtn()
	end
	UI.refreshers[#UI.refreshers + 1] = refreshHot
	Signal.on("menu", refreshHot)
	Signal.on("freecam", refreshHot)
	Signal.on("resetpos", function()
		menuReset(); aimReset(); silentReset(); freeReset(); espReset()
	end)
	refreshHot()
end

--=====================================================================================
-- 17. Рендер-шаги, запуск, API и выгрузка
--=====================================================================================

local BOUND_STEPS = {
	{ "OcelPreCam", PRIO_PRE_CAMERA },
	{ "OcelWorld", PRIO_WORLD },
	{ "OcelAim", PRIO_AIM },
	{ "OcelPost", PRIO_POST },
}

local warned = {}

local function safe(name, fn, ...)
	local ok, err = pcall(fn, ...)
	if not ok then
		if not warned[name] then
			warned[name] = true
			log("ошибка в шаге '" .. name .. "': " .. tostring(err))
		end
	end
end

local function postStep(dt)
	freecamStep(dt)
	silentTargetStep()
	chamsEnemiesStep()
	chamsViewmodelStep()
	espUpdate()
end

local initialized = false
local unloaded = false

local function startOcelHub()
	if initialized or unloaded then return end
	initialized = true

	UiParent, UiParentKind = resolveUiParent()
	State.loadedConfig = loadConfig()
	validateEnums()
	initGameData()
	bindTeamRemotes()

	local hookOk = false
	do
		local ok, res = pcall(installSilentHook)
		if ok and res == true then hookOk = true end
	end
	diag("silent_hook", hookOk, hookOk and "namecall hook установлен" or "getnamecallmethod/getrawmetatable недоступны")

	local signalOk = false
	do
		local ok, res = pcall(bindViewmodelSignal)
		if ok and res == true then signalOk = true end
	end
	diag("no_recoil_signal", signalOk, signalOk and "ViewmodelController.Fired найден" or "ModuleScript ViewmodelController/Fired не найден")

	buildMenu()
	buildFloatingUi()
	UI.selectTab(1)
	UI.refreshAll()

	RunService:BindToRenderStep("OcelPreCam", PRIO_PRE_CAMERA, function()
		safe("recoilPre", recoilPreStep)
	end)
	RunService:BindToRenderStep("OcelWorld", PRIO_WORLD, function()
		safe("recoilPost", recoilPostStep)
		safe("lighting", lightingStep)
	end)
	RunService:BindToRenderStep("OcelAim", PRIO_AIM, function(dt)
		safe("aim", aimStep, dt)
	end)
	RunService:BindToRenderStep("OcelPost", PRIO_POST, function(dt)
		safe("post", postStep, dt)
	end)

	if Cfg.world.fpsBoost then safe("fps", fpsEnable) end
	if Cfg.world.freecam then
		Freecam.on = false
		Signal.fire("freecam", false)
		safe("freecam", freecamEnable)
	end

	log(string.format("запущен: executor=%s, ui=%s, silentHook=%s, recoilSignal=%s, config=%s",
		execName, tostring(UiParentKind), tostring(hookOk), tostring(signalOk), tostring(State.loadedConfig)))
end

API = {}

function API.status()
	local lines = { "OcelHub status:" }
	for k, v in pairs(State.diagnostics) do
		lines[#lines + 1] = string.format("  %s: %s (%s)", k, v.ok and "ok" or "FAIL", tostring(v.detail))
	end
	lines[#lines + 1] = "  seal=" .. tostring(Game.seal ~= nil) .. " AcK=" .. tostring(getAcKey() ~= nil)
	lines[#lines + 1] = "  teamUi=" .. tostring(next(Team.fromUi) ~= nil) .. " teamPos=" .. tostring(next(Team.fromPos) ~= nil)
	lines[#lines + 1] = "  aim=" .. tostring(Cfg.aim.enabled) .. "/" .. tostring(aimActiveNow()) .. " silent=" .. tostring(Cfg.silent.enabled)
		.. " esp=" .. tostring(Cfg.esp.enabled) .. " chams=" .. tostring(Cfg.chams.enemies) .. " freecam=" .. tostring(Freecam.on)
	print(table.concat(lines, "\n"))
end

-- Диагностика цели: печатает атрибуты и ключевых потомков персонажа (что сервер реально репликует).
function API.dump(target)
	local player
	if typeof(target) == "Instance" and target:IsA("Player") then
		player = target
	else
		local q = string.lower(tostring(target or ""))
		for _, p in ipairs(Players:GetPlayers()) do
			if string.lower(p.Name) == q or string.lower(p.DisplayName) == q then
				player = p
				break
			end
		end
	end
	if not player then
		print("[OcelHub] игрок не найден; API.dump(имя или Player)")
		return
	end
	local char = player.Character
	if not char then
		print("[OcelHub] у игрока нет персонажа")
		return
	end
	print(("[OcelHub] dump %s / %s"):format(player.Name, char.Name))
	for k, v in pairs(char:GetAttributes()) do
		print(("  attr %s = %s (%s)"):format(k, tostring(v), typeof(v)))
	end
	for _, d in ipairs(char:GetDescendants()) do
		local attrs = {}
		for k, v in pairs(d:GetAttributes()) do attrs[#attrs + 1] = k .. "=" .. tostring(v) end
		local interesting = d:IsA("Tool") or d:IsA("Accessory") or d:IsA("Folder") or d:IsA("Model") or d:IsA("StringValue")
		if interesting or (#attrs > 0 and d:IsA("BasePart")) then
			print(("  %s %s [%s]"):format(d.ClassName, d:GetFullName(), table.concat(attrs, ", ")))
		end
	end
	local info = entityInfo(player, char)
	print("  weapon: " .. (info and info.weapon and (info.weapon.id .. " (" .. info.weapon.name .. ")") or "не найден"))
	print("  armor pieces: " .. tostring(info and #info.armor or 0))
end

function API.unload()
	if unloaded then return end
	unloaded = true
	initialized = false

	pcall(uninstallSilentHook)
	for _, b in ipairs(BOUND_STEPS) do
		pcall(function() RunService:UnbindFromRenderStep(b[1]) end)
	end

	pcall(fpsDisable)
	Cfg.world.fpsBoost = false

	for char, hl in pairs(Chams.highlights) do
		if hl then pcall(function() hl:Destroy() end) end
		Chams.highlights[char] = nil
	end
	pcall(chamsRestoreAll)
	pcall(espClear)

	Freecam.on = false
	Recoil.preCam = nil
	pcall(function() Lighting.GlobalShadows = World.origGlobalShadows ~= false end)
	if World.fogSaved then
		pcall(function()
			Lighting.FogColor = World.fogSaved.Color
			Lighting.FogStart = World.fogSaved.Start
			Lighting.FogEnd = World.fogSaved.End
		end)
		World.fogSaved = nil
	end

	if Esp.gui then pcall(function() Esp.gui:Destroy() end) end
	Esp.gui, Esp.root = nil, nil
	if Hot.gui then pcall(function() Hot.gui:Destroy() end) end
	Hot.gui, Hot.root = nil, nil
	if UI.screen then pcall(function() UI.screen:Destroy() end) end
	UI.screen, UI.window = nil, nil
	UI.isOpen = false

	if type(getgenv) == "function" then
		pcall(function()
			local env = getgenv()
			if env and env.OcelHub == API then env.OcelHub = nil end
		end)
	end
	log("выгружен")
end

if type(getgenv) == "function" then
	pcall(function() getgenv().OcelHub = API end)
end

startOcelHub()


