-- WorldBuilder (ModuleScript in ServerScriptService)
-- Baut die komplette Welt zur Laufzeit: Holzfäller-Camp mit Sägewerk und Shop,
-- vier Zonen (Lichtung, Nadelwald, Nebelwald, Goldwald) mit Wegen, Toren,
-- Schildern und Deko, Grenzen, Licht und Wolken.
-- Ausserdem: Freischalt-Effekt. Baeume, Fall-Animation und Holzstuecke baut TreeBuilder.

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage:WaitForChild("GameConfig"))

local WorldBuilder = {}

local HUB_RADIUS = 24
local HUB_TOP = 0.3
local PATH_TOP = 0.36
local ZONE_DISTANCE = 88
local ZONE_RADIUS = 34
local GATE_DISTANCE = 54
local WORLD_RADIUS = 140

local COLOR_WOOD_DARK = Color3.fromRGB(104, 72, 48)
local COLOR_PATH = Color3.fromRGB(176, 136, 92)
local COLOR_PANEL = Color3.fromRGB(14, 24, 20)
local COLOR_ACCENT = Color3.fromRGB(120, 225, 140)
local COLOR_WOOD_GLOW = Color3.fromRGB(240, 185, 105)

local ZONE_LAYOUTS = {
	{
		key = "clearing",
		dir = Vector3.new(1, 0, 0),
		accent = Color3.fromRGB(120, 225, 140),
		ground = Color3.fromRGB(108, 186, 104),
		groundMaterial = Enum.Material.Grass,
	},
	{
		key = "pine",
		dir = Vector3.new(-1, 0, 0),
		accent = Color3.fromRGB(95, 190, 255),
		ground = Color3.fromRGB(82, 142, 104),
		groundMaterial = Enum.Material.Grass,
	},
	{
		key = "mist",
		dir = Vector3.new(0, 0, 1),
		accent = Color3.fromRGB(190, 140, 255),
		ground = Color3.fromRGB(72, 86, 110),
		groundMaterial = Enum.Material.Slate,
	},
	{
		key = "gold",
		dir = Vector3.new(0, 0, -1),
		accent = Color3.fromRGB(255, 205, 80),
		ground = Color3.fromRGB(120, 100, 55),
		groundMaterial = Enum.Material.Sand,
	},
}

-- Feste Baumplaetze in einer Zone: { seitlich, vorwaerts } relativ zur Mitte.
-- Der Eingang liegt bei vorwaerts = -34 (also in Richtung Camp), deshalb bleibt
-- der Streifen |seitlich| < 6 und vorwaerts < -26 frei.
local TREE_SPOTS = {
	{ 0, 6 },
	{ -14, 4 },
	{ 14, 4 },
	{ -17, -9 },
	{ 17, -9 },
	{ -7, 19 },
	{ 7, 19 },
	{ -21, 13 },
	{ 21, 13 },
	{ -11, -22 },
	{ 11, -22 },
	{ 0, 28 },
}

-- Deko-Baeume (nicht faellbar) am Rand jeder Zone.
local DECOR_SPOTS = {
	{ -30, 6 },
	{ 30, 6 },
	{ -26, 20 },
	{ 26, 20 },
	{ -10, 30 },
	{ 10, 30 },
}

local areaObjects = {} -- [zoneKey] = Welt-Referenzen
local sellPrompts = {} -- [ProximityPrompt] = true
local shopPrompts = {} -- [ProximityPrompt] = true
local gatePrompts = {} -- [ProximityPrompt] = zoneKey
local treeSpawns = {} -- Liste: { zone, speciesId, x, z, rotY }

-- ---------------------------------------------------------------------------
-- Bausteine
-- ---------------------------------------------------------------------------

local function newPart(props)
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide = true
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	local parent = Workspace
	for key, value in pairs(props) do
		if key == "Parent" then
			parent = value
		else
			part[key] = value
		end
	end
	part.Parent = parent
	return part
end

-- Flache Scheibe (liegender Zylinder). topY ist die Oberkante.
local function createDisc(name, x, z, radius, topY, color, material, transparency, reflectance)
	local thickness = 0.4
	return newPart({
		Name = name,
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(thickness, radius * 2, radius * 2),
		CFrame = CFrame.new(x, topY - thickness * 0.5, z) * CFrame.Angles(0, 0, math.pi * 0.5),
		Color = color,
		Material = material or Enum.Material.SmoothPlastic,
		Transparency = transparency or 0,
		Reflectance = reflectance or 0,
		CanCollide = true,
	})
end

-- Balken entlang der Richtung dir (nur achsenparallel: +-X oder +-Z).
local function createBeamBox(name, dir, along, length, width, topY, thickness, color, material)
	local size
	local position
	if dir.X ~= 0 then
		size = Vector3.new(length, thickness, width)
		position = Vector3.new(dir.X * along, topY - thickness * 0.5, 0)
	else
		size = Vector3.new(width, thickness, length)
		position = Vector3.new(0, topY - thickness * 0.5, dir.Z * along)
	end
	return newPart({
		Name = name,
		Size = size,
		Position = position,
		Color = color,
		Material = material or Enum.Material.SmoothPlastic,
	})
end

-- Quer zur Richtung dir: bei Abstand r von der Mitte, seitlich um acrossOffset versetzt.
local function acrossBox(name, dir, r, acrossOffset, y, height, width, thickness, color, material, transparency)
	local perp = Vector3.new(-dir.Z, 0, dir.X)
	local pos = dir * r + perp * acrossOffset
	local size
	if dir.X ~= 0 then
		size = Vector3.new(thickness, height, width)
	else
		size = Vector3.new(width, height, thickness)
	end
	return newPart({
		Name = name,
		Size = size,
		Position = Vector3.new(pos.X, y, pos.Z),
		Color = color,
		Material = material or Enum.Material.SmoothPlastic,
		Transparency = transparency or 0,
	})
end

local function makePrompt(parentPart, actionText, objectText, distance)
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = actionText
	prompt.ObjectText = objectText
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = distance or 10
	prompt.RequiresLineOfSight = false
	prompt.Parent = parentPart
	return prompt
end

local function addSignGui(board, title, subtitle, accent)
	local gui = Instance.new("SurfaceGui")
	gui.Name = "SignGui"
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 50
	gui.LightInfluence = 0
	gui.Parent = board

	local bg = Instance.new("Frame")
	bg.Name = "Background"
	bg.Size = UDim2.fromScale(1, 1)
	bg.BackgroundColor3 = COLOR_PANEL
	bg.BackgroundTransparency = 0.06
	bg.BorderSizePixel = 0
	bg.Parent = gui

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 16)
	corner.Parent = bg

	local stroke = Instance.new("UIStroke")
	stroke.Color = accent
	stroke.Thickness = 3
	stroke.Transparency = 0.1
	stroke.Parent = bg

	local titleLabel = Instance.new("TextLabel")
	titleLabel.Name = "Title"
	titleLabel.Position = UDim2.new(0, 12, 0, 12)
	titleLabel.Size = UDim2.new(1, -24, 0, 56)
	titleLabel.BackgroundTransparency = 1
	titleLabel.Font = Enum.Font.GothamBlack
	titleLabel.Text = title
	titleLabel.TextColor3 = accent
	titleLabel.TextScaled = true
	titleLabel.Parent = bg

	local subtitleLabel = Instance.new("TextLabel")
	subtitleLabel.Name = "Subtitle"
	subtitleLabel.Position = UDim2.new(0, 12, 0, 76)
	subtitleLabel.Size = UDim2.new(1, -24, 0, 40)
	subtitleLabel.BackgroundTransparency = 1
	subtitleLabel.Font = Enum.Font.GothamBold
	subtitleLabel.Text = subtitle or ""
	subtitleLabel.TextColor3 = Color3.fromRGB(240, 247, 255)
	subtitleLabel.TextScaled = true
	subtitleLabel.Parent = bg

	return subtitleLabel
end

local function createInvisibleWall(position, size, rotationY)
	return newPart({
		Name = "Grenze",
		Size = size,
		CFrame = CFrame.new(position) * CFrame.Angles(0, rotationY or 0, 0),
		Transparency = 1,
		CanCollide = true,
		CanQuery = false,
		CanTouch = false,
		CastShadow = false,
		Material = Enum.Material.SmoothPlastic,
	})
end

local function createCloud(x, y, z, scale)
	for index, offset in ipairs({
		Vector3.new(0, 0, 0),
		Vector3.new(5, 0.6, 0),
		Vector3.new(-5, 0.4, 0.5),
		Vector3.new(2.2, -0.5, 1.5),
	}) do
		newPart({
			Name = "Wolke",
			Shape = Enum.PartType.Ball,
			Size = Vector3.new(8, 5.5, 7) * scale * (index == 1 and 1.15 or 0.85),
			Position = Vector3.new(x, y, z) + offset * scale,
			Color = Color3.fromRGB(250, 252, 255),
			Material = Enum.Material.SmoothPlastic,
			Transparency = 0.12,
			CanCollide = false,
			CastShadow = false,
		})
	end
end

local function unlockFx(position, color)
	for index = 1, 14 do
		local angle = index * math.pi * 2 / 14
		local ball = newPart({
			Name = "Feuerwerk",
			Shape = Enum.PartType.Ball,
			Size = Vector3.new(0.8, 0.8, 0.8),
			Position = position,
			Color = color,
			Material = Enum.Material.Neon,
			CanCollide = false,
			CanQuery = false,
			CanTouch = false,
			CastShadow = false,
		})
		local target = position + Vector3.new(math.cos(angle) * 8, 4 + (index % 3) * 1.6, math.sin(angle) * 8)
		TweenService:Create(ball, TweenInfo.new(0.85, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Position = target,
			Transparency = 1,
			Size = Vector3.new(0.2, 0.2, 0.2),
		}):Play()
		task.delay(0.95, function()
			if ball.Parent then
				ball:Destroy()
			end
		end)
	end
end

-- ---------------------------------------------------------------------------
-- Deko-Baum (nicht faellbar)
-- ---------------------------------------------------------------------------

local function createDecorTree(x, z, scale, kind, leafColor, leafColor2, trunkColor)
	local trunkHeight = (kind == "fir" and 9.5 or 6.8) * scale
	newPart({
		Name = "DekoStamm",
		Size = Vector3.new(1.2 * scale, trunkHeight, 1.2 * scale),
		Position = Vector3.new(x, trunkHeight * 0.5, z),
		Color = trunkColor or Color3.fromRGB(112, 78, 52),
		Material = Enum.Material.Wood,
		CanCollide = false,
	})
	if kind == "fir" then
		for layer = 1, 4 do
			local radius = 3.3 * scale * (1 - 0.2 * (layer - 1))
			local y = trunkHeight * (0.58 + 0.16 * (layer - 1))
			newPart({
				Name = "DekoNadeln",
				Shape = Enum.PartType.Ball,
				Size = Vector3.new(radius * 2, radius * 1.6, radius * 2),
				Position = Vector3.new(x, y, z),
				Color = (layer % 2 == 1) and (leafColor or Color3.fromRGB(42, 110, 76))
					or (leafColor2 or Color3.fromRGB(58, 132, 90)),
				Material = Enum.Material.Grass,
				CanCollide = false,
				CastShadow = false,
			})
		end
	else
		local colorA = leafColor or Color3.fromRGB(80, 170, 92)
		local colorB = leafColor2 or Color3.fromRGB(104, 196, 104)
		for index, offset in ipairs({
			Vector3.new(0, 0.6, 0),
			Vector3.new(1.6, 0.1, 0.5),
			Vector3.new(-1.5, 0.2, -0.5),
			Vector3.new(0.2, 0.3, -1.6),
			Vector3.new(-0.3, 0.2, 1.6),
			Vector3.new(0, 2.3, 0),
		}) do
			newPart({
				Name = "DekoBlätter",
				Shape = Enum.PartType.Ball,
				Size = Vector3.new(3.5, 3.1, 3.5) * scale * (index == 6 and 0.8 or 1),
				Position = Vector3.new(x, trunkHeight + 0.4, z) + offset * scale,
				Color = (index % 2 == 0) and colorB or colorA,
				Material = Enum.Material.Grass,
				CanCollide = false,
				CastShadow = false,
			})
		end
	end
end

-- ---------------------------------------------------------------------------
-- Camp: Wiese, Hub, Sägewerk, Shop
-- ---------------------------------------------------------------------------

local function setupLighting()
	Lighting.Ambient = Color3.fromRGB(135, 145, 150)
	Lighting.OutdoorAmbient = Color3.fromRGB(175, 185, 190)
	Lighting.Brightness = 2.5
	Lighting.ClockTime = 14
	Lighting.GeographicLatitude = 35
	Lighting.FogColor = Color3.fromRGB(200, 230, 245)
	Lighting.FogStart = 380
	Lighting.FogEnd = 1600
	Lighting.GlobalShadows = true
	Lighting.ShadowSoftness = 0.3
	Lighting.EnvironmentDiffuseScale = 0.6
	Lighting.EnvironmentSpecularScale = 0.6
end

local function buildGround()
	createDisc("Weltwiese", 0, 0, WORLD_RADIUS + 4, 0, Color3.fromRGB(100, 176, 100), Enum.Material.Grass)
	createDisc("CampBoden", 0, 0, HUB_RADIUS, HUB_TOP, Color3.fromRGB(158, 122, 84), Enum.Material.Ground)

	-- Spawn
	local spawnLocation = Instance.new("SpawnLocation")
	spawnLocation.Name = "SpawnLocation"
	spawnLocation.Size = Vector3.new(8, 1, 8)
	spawnLocation.Position = Vector3.new(0, HUB_TOP + 0.5, 9)
	spawnLocation.Anchored = true
	spawnLocation.CanCollide = true
	spawnLocation.Neutral = true
	spawnLocation.Duration = 0
	spawnLocation.Color = COLOR_ACCENT
	spawnLocation.Material = Enum.Material.Neon
	spawnLocation.TopSurface = Enum.SurfaceType.Smooth
	spawnLocation.BottomSurface = Enum.SurfaceType.Smooth
	spawnLocation.Parent = Workspace

	-- Lagerfeuer
	local firePos = Vector3.new(0, HUB_TOP, -5)
	for index = 1, 4 do
		local angle = index * math.pi * 0.5
		newPart({
			Name = "Feuerholz",
			Size = Vector3.new(2.6, 0.5, 0.5),
			CFrame = CFrame.new(firePos + Vector3.new(math.cos(angle) * 0.5, 0.35, math.sin(angle) * 0.5))
				* CFrame.Angles(0, angle + math.pi * 0.25, 0.12),
			Color = Color3.fromRGB(110, 74, 48),
			Material = Enum.Material.Wood,
			CanCollide = false,
		})
	end
	for index, offset in ipairs({
		Vector3.new(0, 1.7, 0),
		Vector3.new(0.55, 1.2, 0.2),
		Vector3.new(-0.4, 1.1, -0.35),
	}) do
		newPart({
			Name = "Flamme",
			Shape = Enum.PartType.Ball,
			Size = Vector3.new(1.1, 1.9, 1.1) * (index == 1 and 1.15 or 0.8),
			Position = firePos + offset,
			Color = index == 1 and Color3.fromRGB(255, 160, 50) or Color3.fromRGB(255, 215, 90),
			Material = Enum.Material.Neon,
			CanCollide = false,
			CastShadow = false,
		})
	end

	-- Kisten
	for index, offset in ipairs({ Vector3.new(6, 0, -4), Vector3.new(-6.5, 0, -6), Vector3.new(7.4, 0, 3) }) do
		newPart({
			Name = "Kiste",
			Size = Vector3.new(2.2, 2.0, 2.2),
			CFrame = CFrame.new(offset.X, HUB_TOP + 1.0, offset.Z) * CFrame.Angles(0, index * 0.5, 0),
			Color = Color3.fromRGB(150, 104, 62),
			Material = Enum.Material.WoodPlanks,
		})
	end

	-- Begruessungsschild hinter dem Spawn
	local welcomePos = Vector3.new(0, 6.2, 16.5)
	newPart({
		Name = "WillkommenPfosten",
		Size = Vector3.new(0.6, 6.2, 0.6),
		Position = Vector3.new(-4.6, HUB_TOP + 3.1, 16.5),
		Color = COLOR_WOOD_DARK,
		Material = Enum.Material.Wood,
		CanCollide = false,
	})
	newPart({
		Name = "WillkommenPfosten",
		Size = Vector3.new(0.6, 6.2, 0.6),
		Position = Vector3.new(4.6, HUB_TOP + 3.1, 16.5),
		Color = COLOR_WOOD_DARK,
		Material = Enum.Material.Wood,
		CanCollide = false,
	})
	local welcomeBoard = newPart({
		Name = "WillkommenSchild",
		Size = Vector3.new(11, 3.6, 0.4),
		CFrame = CFrame.lookAt(welcomePos, Vector3.new(0, 6.2, 0)),
		Color = COLOR_PANEL,
		Material = Enum.Material.SmoothPlastic,
		CanCollide = false,
	})
	addSignGui(welcomeBoard, "HOLZFÄLLER-CAMP", "Schlage Bäume · Verkaufe Holz · Werde reich", COLOR_ACCENT)

	-- Blumen auf dem Camp
	local flowerColors = {
		Color3.fromRGB(255, 120, 170),
		Color3.fromRGB(255, 220, 100),
		Color3.fromRGB(160, 140, 255),
		Color3.fromRGB(255, 160, 90),
	}
	for index = 1, 16 do
		local angle = index * math.pi * 2 / 16 + 0.2
		local radius = 12 + (index % 3) * 3
		local x = math.cos(angle) * radius
		local z = math.sin(angle) * radius
		if math.abs(x) > 5 and z < 6 then
			local color = flowerColors[(index % #flowerColors) + 1]
			newPart({
				Name = "Blume",
				Size = Vector3.new(0.16, 0.9, 0.16),
				Position = Vector3.new(x, HUB_TOP + 0.45, z),
				Color = Color3.fromRGB(70, 150, 80),
				Material = Enum.Material.Grass,
				CanCollide = false,
				CastShadow = false,
			})
			newPart({
				Name = "Blüte",
				Shape = Enum.PartType.Ball,
				Size = Vector3.new(0.6, 0.6, 0.6),
				Position = Vector3.new(x, HUB_TOP + 1.0, z),
				Color = color,
				Material = Enum.Material.SmoothPlastic,
				CanCollide = false,
				CastShadow = false,
			})
		end
	end
end

local function buildSawmill()
	local station = Vector3.new(-12, 0, -12)

	-- Leuchtende Verkaufsplatte mit Prompt
	local pad =
		createDisc("SaegewerkPad", station.X, station.Z, 4.6, HUB_TOP + 0.12, COLOR_WOOD_GLOW, Enum.Material.Neon, 0.1)
	TweenService:Create(pad, TweenInfo.new(1.4, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), {
		Transparency = 0.35,
	}):Play()

	local prompt = makePrompt(pad, "Holz verkaufen", "Sägewerk", 12)
	sellPrompts[prompt] = true

	-- Hütte
	newPart({
		Name = "SaegewerkHuette",
		Size = Vector3.new(7, 5.2, 6),
		CFrame = CFrame.new(-16.6, 2.6, -16.6) * CFrame.Angles(0, math.pi * 0.25, 0),
		Color = COLOR_WOOD_DARK,
		Material = Enum.Material.WoodPlanks,
	})
	newPart({
		Name = "SaegewerkDach",
		Size = Vector3.new(8.2, 0.6, 6),
		CFrame = CFrame.new(-16.6, 5.7, -16.6) * CFrame.Angles(0, math.pi * 0.25, 0),
		Color = Color3.fromRGB(150, 72, 55),
		Material = Enum.Material.SmoothPlastic,
	})
	-- Sägeblatt
	local bladePos = Vector3.new(-14.6, 3.0, -14.6)
	newPart({
		Name = "Saegeblatt",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.22, 4.4, 4.4),
		CFrame = CFrame.new(bladePos) * CFrame.Angles(0, math.rad(-45), 0),
		Color = Color3.fromRGB(205, 215, 225),
		Material = Enum.Material.Metal,
		Reflectance = 0.15,
	})

	-- Holzstapel
	local pile = Vector3.new(-16.6, 0, -10.4)
	for _, spot in ipairs({
		{ 0, 1.0, -1.5 },
		{ 0, 1.0, 0 },
		{ 0, 1.0, 1.5 },
		{ 0.2, 2.15, -0.75 },
		{ -0.2, 2.15, 0.75 },
	}) do
		newPart({
			Name = "Stamm",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(5.2, 1.35, 1.35),
			Position = Vector3.new(pile.X + spot[1], spot[2], pile.Z + spot[3]),
			Color = Color3.fromRGB(150, 104, 64),
			Material = Enum.Material.Wood,
		})
	end

	-- Schild
	local signPos = Vector3.new(-12, 8.0, -12)
	for _, side in ipairs({ -1, 1 }) do
		local postOffset = Vector3.new(-0.707, 0, -0.707) * 3.6 + Vector3.new(0.707, 0, -0.707) * side * 3.4
		newPart({
			Name = "Schildpfosten",
			Size = Vector3.new(0.45, 6.4, 0.45),
			Position = Vector3.new(-12 + postOffset.X, 3.2, -12 + postOffset.Z),
			Color = COLOR_WOOD_DARK,
			Material = Enum.Material.Wood,
			CanCollide = false,
		})
	end
	local sellBoard = newPart({
		Name = "SaegewerkSchild",
		Size = Vector3.new(9.8, 3.2, 0.4),
		CFrame = CFrame.lookAt(signPos, Vector3.new(0, 8.0, 0)),
		Color = COLOR_PANEL,
		Material = Enum.Material.SmoothPlastic,
		CanCollide = false,
	})
	addSignGui(sellBoard, "SÄGEWERK", "Verkaufe dein Holz [E]", COLOR_WOOD_GLOW)
end

local function buildShopStall()
	local base = newPart({
		Name = "ShopTresen",
		Size = Vector3.new(6.2, 2.6, 2.6),
		CFrame = CFrame.new(13, HUB_TOP + 1.3, -13) * CFrame.Angles(0, -math.pi * 0.25, 0),
		Color = Color3.fromRGB(55, 140, 110),
		Material = Enum.Material.SmoothPlastic,
	})
	local prompt = makePrompt(base, "Shop öffnen", "Holzfäller-Shop", 11)
	shopPrompts[prompt] = true

	local corner = Vector3.new(0.707, 0, -0.707)
	local roofCenter = Vector3.new(13, HUB_TOP + 6.4, -13) + corner * 1.6
	newPart({
		Name = "ShopDach",
		Size = Vector3.new(8.4, 0.5, 4.8),
		CFrame = CFrame.new(roofCenter) * CFrame.Angles(0, -math.pi * 0.25, 0),
		Color = Color3.fromRGB(225, 85, 75),
		Material = Enum.Material.SmoothPlastic,
		CanCollide = false,
	})
	newPart({
		Name = "ShopDachStreifen",
		Size = Vector3.new(8.5, 0.22, 1.5),
		CFrame = CFrame.new(roofCenter + Vector3.new(0, 0.3, 0)) * CFrame.Angles(0, -math.pi * 0.25, 0),
		Color = Color3.fromRGB(250, 250, 255),
		Material = Enum.Material.SmoothPlastic,
		CanCollide = false,
	})
	local counterCenter = Vector3.new(13, HUB_TOP + 2.9, -13) + corner * 0.6
	for _, side in ipairs({ -1, 1 }) do
		newPart({
			Name = "ShopPfosten",
			Size = Vector3.new(0.45, 6.2, 0.45),
			Position = Vector3.new(
				counterCenter.X - corner.X * 2.2 + 0.707 * 0 + side * 3.2,
				HUB_TOP + 3.1,
				counterCenter.Z - corner.Z * 2.2 - side * 3.2
			),
			Color = COLOR_WOOD_DARK,
			Material = Enum.Material.Wood,
			CanCollide = false,
		})
	end
	local signPos = Vector3.new(13.5, HUB_TOP + 8.4, -13.5) + corner * 1.2
	local shopBoard = newPart({
		Name = "ShopSchild",
		Size = Vector3.new(8.4, 2.9, 0.4),
		CFrame = CFrame.lookAt(signPos, Vector3.new(0, signPos.Y, 0)),
		Color = COLOR_PANEL,
		Material = Enum.Material.SmoothPlastic,
		CanCollide = false,
	})
	addSignGui(shopBoard, "SHOP", "Axt, Rucksack, Säge & Zonen [E]", COLOR_ACCENT)
end

-- ---------------------------------------------------------------------------
-- Zonen
-- ---------------------------------------------------------------------------

local function buildZone(layout, zoneIndex)
	local key = layout.key
	local conf = GameConfig.Zones[key]
	local dir = layout.dir
	local perp = Vector3.new(-dir.Z, 0, dir.X)
	local center = dir * ZONE_DISTANCE

	createDisc("Boden_" .. key, center.X, center.Z, ZONE_RADIUS, 0.04, layout.ground, layout.groundMaterial)

	-- Weg vom Camp bis durch die Zone
	createBeamBox("Weg_" .. key, dir, 56, 68, 8, PATH_TOP, 0.7, COLOR_PATH, Enum.Material.WoodPlanks)

	-- Laternen am Weg vor dem Tor
	for _, side in ipairs({ -1, 1 }) do
		acrossBox(
			"Laternenpfosten",
			dir,
			38,
			side * 5.6,
			HUB_TOP + 3.0,
			6.0,
			0.4,
			0.4,
			COLOR_WOOD_DARK,
			Enum.Material.Wood
		)
		local lampPos = dir * 38 + perp * (side * 5.6) + Vector3.new(0, 6.4, 0)
		newPart({
			Name = "Laterne",
			Shape = Enum.PartType.Ball,
			Size = Vector3.new(1.2, 1.2, 1.2),
			Position = lampPos,
			Color = Color3.fromRGB(255, 225, 150),
			Material = Enum.Material.Neon,
			CanCollide = false,
			CastShadow = false,
		})
	end

	-- Gesperrter Durchgang (nur bei kostenpflichtigen Zonen)
	local gate = nil
	local gatePosts = {}
	local gatePrompt = nil
	local gatePosition = dir * GATE_DISTANCE + Vector3.new(0, HUB_TOP + 3.4, 0)
	if conf.unlockCost > 0 then
		gate = acrossBox(
			"Gesperrt_" .. key,
			dir,
			GATE_DISTANCE,
			0,
			HUB_TOP + 3.4,
			6.8,
			9.4,
			0.8,
			layout.accent,
			Enum.Material.Neon,
			0.4
		)
		gatePosts = {
			acrossBox(
				"TorPfosten",
				dir,
				GATE_DISTANCE,
				-5.3,
				HUB_TOP + 3.6,
				7.2,
				1.5,
				1.5,
				COLOR_WOOD_DARK,
				Enum.Material.Wood
			),
			acrossBox(
				"TorPfosten",
				dir,
				GATE_DISTANCE,
				5.3,
				HUB_TOP + 3.6,
				7.2,
				1.5,
				1.5,
				COLOR_WOOD_DARK,
				Enum.Material.Wood
			),
		}
		gatePrompt = makePrompt(
			gate,
			"Freischalten",
			conf.name .. " · " .. GameConfig.formatNumber(conf.unlockCost) .. " Coins",
			10
		)
		gatePrompts[gatePrompt] = key
	end

	-- Schild am Camp
	local signBase = dir * 21.0 + perp * 6.6
	local signPos = Vector3.new(signBase.X, HUB_TOP + 3.8, signBase.Z)
	local board = newPart({
		Name = "Schild_" .. key,
		Size = Vector3.new(6.8, 3.8, 0.4),
		CFrame = CFrame.lookAt(signPos, Vector3.new(signPos.X - dir.X, signPos.Y, signPos.Z - dir.Z)),
		Color = COLOR_PANEL,
		Material = Enum.Material.SmoothPlastic,
		CanCollide = false,
	})
	newPart({
		Name = "Schildpfosten",
		Size = Vector3.new(0.6, 3.8, 0.6),
		Position = Vector3.new(signBase.X, HUB_TOP + 1.9, signBase.Z),
		Color = COLOR_WOOD_DARK,
		Material = Enum.Material.Wood,
		CanCollide = false,
	})
	local statusText = "Gesperrt · " .. GameConfig.formatNumber(conf.unlockCost) .. " Coins"
	if conf.unlockCost <= 0 then
		statusText = "Offen · Viel Holz!"
	end
	local signStatus = addSignGui(board, string.upper(conf.name), statusText, layout.accent)
	if conf.unlockCost <= 0 then
		signStatus.TextColor3 = Color3.fromRGB(150, 255, 180)
	end

	-- Deko-Baeume am Zonenrand
	local decorKind = (key == "pine") and "fir" or "round"
	local decorLeaf = nil
	local decorLeaf2 = nil
	local decorTrunk = nil
	if key == "pine" then
		decorLeaf = Color3.fromRGB(38, 104, 74)
		decorLeaf2 = Color3.fromRGB(50, 124, 86)
	elseif key == "mist" then
		decorLeaf = Color3.fromRGB(78, 120, 140)
		decorLeaf2 = Color3.fromRGB(100, 145, 165)
		decorTrunk = Color3.fromRGB(60, 64, 82)
	elseif key == "gold" then
		decorLeaf = Color3.fromRGB(230, 180, 60)
		decorLeaf2 = Color3.fromRGB(255, 220, 110)
		decorTrunk = Color3.fromRGB(170, 120, 50)
	end
	for index, spot in ipairs(DECOR_SPOTS) do
		local pos = center + dir * spot[2] + perp * spot[1]
		createDecorTree(pos.X, pos.Z, 0.9 + (index % 2) * 0.15, decorKind, decorLeaf, decorLeaf2, decorTrunk)
	end

	-- Zonen-Deko (Streuung mit fester Formel, damit alles reproduzierbar ist)
	for index = 1, 18 do
		local s = ((index * 37 + zoneIndex * 11) % 58) - 29
		local f = ((index * 71 + zoneIndex * 23) % 60) - 30
		local radial = math.sqrt(s * s + f * f)
		local inCorridor = math.abs(s) < 7 and f < -22
		if radial > 5 and radial < 29 and not inCorridor then
			local pos = center + dir * f + perp * s
			if key == "clearing" then
				local colors = {
					Color3.fromRGB(255, 230, 110),
					Color3.fromRGB(255, 150, 190),
					Color3.fromRGB(190, 160, 255),
				}
				newPart({
					Name = "Blüte",
					Shape = Enum.PartType.Ball,
					Size = Vector3.new(0.7, 0.7, 0.7),
					Position = Vector3.new(pos.X, 0.55, pos.Z),
					Color = colors[(index % #colors) + 1],
					Material = Enum.Material.SmoothPlastic,
					CanCollide = false,
					CastShadow = false,
				})
			elseif key == "pine" then
				if index % 2 == 0 then
					newPart({
						Name = "Stein",
						Shape = Enum.PartType.Ball,
						Size = Vector3.new(2.0 + (index % 3) * 0.5, 1.3, 1.8),
						Position = Vector3.new(pos.X, 0.7, pos.Z),
						Color = Color3.fromRGB(140, 146, 150),
						Material = Enum.Material.Slate,
						CanCollide = false,
					})
				else
					newPart({
						Name = "Pilzstiel",
						Size = Vector3.new(0.35, 1.1, 0.35),
						Position = Vector3.new(pos.X, 0.55, pos.Z),
						Color = Color3.fromRGB(240, 232, 215),
						Material = Enum.Material.SmoothPlastic,
						CanCollide = false,
					})
					newPart({
						Name = "Pilzhut",
						Shape = Enum.PartType.Ball,
						Size = Vector3.new(1.2, 0.7, 1.2),
						Position = Vector3.new(pos.X, 1.2, pos.Z),
						Color = Color3.fromRGB(215, 95, 70),
						Material = Enum.Material.SmoothPlastic,
						CanCollide = false,
					})
				end
			elseif key == "mist" then
				if index % 3 == 0 then
					newPart({
						Name = "Nebel",
						Shape = Enum.PartType.Ball,
						Size = Vector3.new(11 + (index % 3) * 3, 1.4, 9 + (index % 2) * 3),
						Position = Vector3.new(pos.X, 0.9, pos.Z),
						Color = Color3.fromRGB(215, 232, 245),
						Material = Enum.Material.SmoothPlastic,
						Transparency = 0.8,
						CanCollide = false,
						CastShadow = false,
					})
				else
					newPart({
						Name = "LeuchtpilzStiel",
						Size = Vector3.new(0.35, 1.3, 0.35),
						Position = Vector3.new(pos.X, 0.65, pos.Z),
						Color = Color3.fromRGB(190, 195, 215),
						Material = Enum.Material.SmoothPlastic,
						CanCollide = false,
					})
					newPart({
						Name = "LeuchtpilzHut",
						Shape = Enum.PartType.Ball,
						Size = Vector3.new(1.3, 0.8, 1.3),
						Position = Vector3.new(pos.X, 1.4, pos.Z),
						Color = (index % 2 == 0) and Color3.fromRGB(170, 120, 255) or Color3.fromRGB(90, 220, 230),
						Material = Enum.Material.Neon,
						CanCollide = false,
						CastShadow = false,
					})
				end
			elseif key == "gold" then
				newPart({
					Name = "Goldklumpen",
					Shape = Enum.PartType.Ball,
					Size = Vector3.new(1.0 + (index % 3) * 0.5, 0.9 + (index % 2) * 0.4, 1.0 + (index % 2) * 0.4),
					Position = Vector3.new(pos.X, 0.6, pos.Z),
					Color = Color3.fromRGB(255, 212, 80),
					Material = Enum.Material.Neon,
					CanCollide = false,
					CastShadow = false,
				})
			end
		end
	end

	-- Faellbare Baeume
	for index, spot in ipairs(TREE_SPOTS) do
		local speciesIds = conf.species
		local speciesId = speciesIds[((index - 1) % #speciesIds) + 1]
		local pos = center + dir * spot[2] + perp * spot[1]
		table.insert(treeSpawns, {
			zone = key,
			speciesId = speciesId,
			x = pos.X,
			z = pos.Z,
			rotY = math.rad((index * 37 + zoneIndex * 53) % 360),
		})
	end

	areaObjects[key] = {
		layout = layout,
		conf = conf,
		accent = layout.accent,
		dir = dir,
		gate = gate,
		gatePosts = gatePosts,
		gatePrompt = gatePrompt,
		gatePosition = gatePosition,
		signStatus = signStatus,
	}
end

local function buildWalls()
	-- Aeusserer Ring, damit niemand aus der Welt laeuft.
	local outerSegments = 64
	local outerRadius = WORLD_RADIUS
	for index = 1, outerSegments do
		local angle = (index - 0.5) * math.pi * 2 / outerSegments
		local x = math.cos(angle) * outerRadius
		local z = math.sin(angle) * outerRadius
		createInvisibleWall(Vector3.new(x, 12, z), Vector3.new(14.2, 26, 1.0), -(angle + math.pi * 0.5))
	end
	-- Unsichtbare Ringe um die vier Zonen (mit Luecke am Eingang).
	for _, layout in ipairs(ZONE_LAYOUTS) do
		local dir = layout.dir
		local perp = Vector3.new(-dir.Z, 0, dir.X)
		local center = dir * ZONE_DISTANCE
		local radius = ZONE_RADIUS - 0.6
		local segments = 40
		for index = 1, segments do
			local angle = (index - 0.5) * math.pi * 2 / segments
			local rel = Vector3.new(math.cos(angle), 0, math.sin(angle)) * radius
			local open = rel:Dot(-dir) > radius - 4.5 and math.abs(rel:Dot(perp)) < 4.6
			if not open then
				local position = center + rel + Vector3.new(0, 9, 0)
				createInvisibleWall(position, Vector3.new(7.4, 18, 0.8), -(angle + math.pi * 0.5))
			end
		end
	end
end

-- Baut die Welt und gibt die Referenzen fuer die Spiel-Logik zurueck.
function WorldBuilder.build()
	setupLighting()
	buildGround()
	buildSawmill()
	buildShopStall()
	for zoneIndex, layout in ipairs(ZONE_LAYOUTS) do
		buildZone(layout, zoneIndex)
	end
	buildWalls()

	-- Weiche Wolken ueber der Welt
	for index = 1, 8 do
		local x = -170 + index * 44
		local z = -80 + (index * 57) % 160
		local y = 56 + (index % 3) * 7
		createCloud(x, y, z, 1.1 + (index % 2) * 0.4)
	end

	return {
		areaObjects = areaObjects,
		sellPrompts = sellPrompts,
		shopPrompts = shopPrompts,
		gatePrompts = gatePrompts,
		treeSpawns = treeSpawns,
	}
end

function WorldBuilder.unlockFx(position, color)
	return unlockFx(position, color)
end

return WorldBuilder
