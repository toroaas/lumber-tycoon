-- TreeBuilder (ModuleScript in ServerScriptService)
-- Baut die faellbaren Baeume (Modell, Fortschrittsbalken, ProximityPrompt),
-- laesst sie umfallen und erzeugt die fliegenden Holzstuecke beim Schlagen.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage:WaitForChild("GameConfig"))

local TreeBuilder = {}

local COLOR_PANEL = Color3.fromRGB(14, 24, 20)
local COLOR_WOOD_GLOW = Color3.fromRGB(240, 185, 105)
local COLOR_ACCENT = Color3.fromRGB(120, 225, 140)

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

-- Ein Holzstueck, das beim Schlag vom Baum zum Spieler fliegt.
local function createWoodChip(fromPosition, toPosition, color)
	local startOffset =
		Vector3.new((math.random() - 0.5) * 1.4, (math.random() - 0.5) * 1.2, (math.random() - 0.5) * 1.4)
	local chip = newPart({
		Name = "Holzstueck",
		Size = Vector3.new(0.62, 0.3, 0.42),
		CFrame = CFrame.new(fromPosition + startOffset)
			* CFrame.Angles(math.random() * 3, math.random() * 3, math.random() * 3),
		Color = color or Color3.fromRGB(190, 135, 82),
		Material = Enum.Material.Wood,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		CastShadow = false,
	})
	local target = CFrame.new(toPosition) * CFrame.Angles(math.random() * 6, math.random() * 6, math.random() * 6)
	TweenService:Create(chip, TweenInfo.new(0.38, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
		CFrame = target,
		Size = Vector3.new(0.26, 0.14, 0.2),
	}):Play()
	task.delay(0.42, function()
		if chip.Parent then
			chip:Destroy()
		end
	end)
end

-- ---------------------------------------------------------------------------
-- Faellbarer Baum (eigenes Modell pro Baum, damit er fallen kann)
-- ---------------------------------------------------------------------------

local function addTreePart(model, props, pivot, localCFrame)
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide = false
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.CastShadow = false
	part.Size = props.Size
	part.CFrame = pivot * localCFrame
	part.Color = props.Color
	part.Material = props.Material or Enum.Material.SmoothPlastic
	if props.Shape then
		part.Shape = props.Shape
	end
	if props.Name then
		part.Name = props.Name
	end
	if props.CastShadow ~= nil then
		part.CastShadow = props.CastShadow
	end
	part.Parent = model
	return part
end

local function makeTreeBillboard(anchor, species, accent)
	local billboard = Instance.new("BillboardGui")
	billboard.Name = "BaumAnzeige"
	billboard.Size = UDim2.fromOffset(170, 48)
	billboard.LightInfluence = 0
	billboard.MaxDistance = 110
	billboard.Parent = anchor

	local bg = Instance.new("Frame")
	bg.Name = "Hintergrund"
	bg.Size = UDim2.fromScale(1, 1)
	bg.BackgroundColor3 = COLOR_PANEL
	bg.BackgroundTransparency = 0.18
	bg.BorderSizePixel = 0
	bg.Parent = billboard

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 12)
	corner.Parent = bg

	local stroke = Instance.new("UIStroke")
	stroke.Color = accent
	stroke.Thickness = 2
	stroke.Transparency = 0.15
	stroke.Parent = bg

	local title = Instance.new("TextLabel")
	title.Name = "Name"
	title.Position = UDim2.new(0, 4, 0, 3)
	title.Size = UDim2.new(1, -8, 0, 20)
	title.BackgroundTransparency = 1
	title.Font = Enum.Font.GothamBold
	title.Text = species.name
	title.TextColor3 = Color3.fromRGB(255, 255, 255)
	title.TextScaled = true
	title.Parent = bg

	local barBg = Instance.new("Frame")
	barBg.Name = "Balken"
	barBg.Position = UDim2.new(0, 10, 0, 27)
	barBg.Size = UDim2.new(1, -20, 0, 11)
	barBg.BackgroundColor3 = Color3.fromRGB(40, 62, 50)
	barBg.BorderSizePixel = 0
	barBg.Parent = bg
	local barCorner = Instance.new("UICorner")
	barCorner.CornerRadius = UDim.new(0, 6)
	barCorner.Parent = barBg

	local fill = Instance.new("Frame")
	fill.Name = "Fuellung"
	fill.Size = UDim2.fromScale(1, 1)
	fill.BackgroundColor3 = COLOR_WOOD_GLOW
	fill.BorderSizePixel = 0
	fill.Parent = barBg
	local fillCorner = Instance.new("UICorner")
	fillCorner.CornerRadius = UDim.new(0, 6)
	fillCorner.Parent = fill

	return billboard, fill
end

-- Erzeugt einen neuen, faellbaren Baum. Gibt { model, prompt, fill, billboard, pivot } zurueck.
function TreeBuilder.spawnTree(species, x, z, rotY)
	local conf = GameConfig.Zones[species.zone]
	local accent = (conf and conf.accent) or COLOR_ACCENT
	local model = Instance.new("Model")
	model.Name = "Baum_" .. species.name
	local pivot = CFrame.new(x, 0, z) * CFrame.Angles(0, rotY or 0, 0)
	local h = species.trunkHeight
	local r = species.canopyRadius

	local trunkWidth = 1.5
	if species.shape == "fir" then
		trunkWidth = 1.3
	elseif species.id == "clearing_birch" then
		trunkWidth = 0.95
	end
	local trunkMaterial = Enum.Material.Wood
	if species.zone == "gold" then
		trunkMaterial = Enum.Material.Metal
	end
	local leafMaterial = Enum.Material.Grass
	if species.neon then
		leafMaterial = Enum.Material.Neon
	elseif species.zone == "mist" then
		leafMaterial = Enum.Material.SmoothPlastic
	end

	local trunk = addTreePart(model, {
		Name = "Stamm",
		Size = Vector3.new(trunkWidth, h, trunkWidth),
		Color = species.trunkColor,
		Material = trunkMaterial,
		CastShadow = true,
	}, pivot, CFrame.new(0, h * 0.5, 0))

	local topY
	if species.shape == "fir" then
		for layer = 1, 4 do
			local layerRadius = r * (1 - 0.2 * (layer - 1))
			local y = h * (0.58 + 0.16 * (layer - 1))
			addTreePart(model, {
				Name = "Nadeln",
				Shape = Enum.PartType.Ball,
				Size = Vector3.new(layerRadius * 2, layerRadius * 1.6, layerRadius * 2),
				Color = (layer % 2 == 1) and species.leafColor or species.leafColor2,
				Material = leafMaterial,
			}, pivot, CFrame.new(0, y, 0))
		end
		topY = h * 1.24
	else
		local blobs = {
			{ Vector3.new(0, h + 0.5, 0), 1.1 },
			{ Vector3.new(r * 0.72, h - 0.3, r * 0.25), 0.8 },
			{ Vector3.new(-r * 0.68, h - 0.2, -r * 0.28), 0.82 },
			{ Vector3.new(r * 0.08, h + 0.1, -r * 0.72), 0.78 },
			{ Vector3.new(-r * 0.14, h + 0.2, r * 0.7), 0.76 },
			{ Vector3.new(0, h + r * 0.8, 0), 0.7 },
		}
		for index, blob in ipairs(blobs) do
			local radius = r * blob[2]
			addTreePart(model, {
				Name = "Blätter",
				Shape = Enum.PartType.Ball,
				Size = Vector3.new(radius * 2, radius * 1.8, radius * 2),
				Color = (index % 2 == 0) and species.leafColor2 or species.leafColor,
				Material = leafMaterial,
			}, pivot, CFrame.new(blob[1]))
		end
		topY = h + r * 1.85
	end

	local anchor = addTreePart(model, {
		Name = "Anzeige",
		Size = Vector3.new(0.2, 0.2, 0.2),
		Color = Color3.fromRGB(255, 255, 255),
	}, pivot, CFrame.new(0, topY + 1.3, 0))
	anchor.Transparency = 1
	anchor.CanQuery = false
	anchor.CanTouch = false

	local billboard, fill = makeTreeBillboard(anchor, species, accent)

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "SchlagenPrompt"
	prompt.ActionText = "Schlagen"
	prompt.ObjectText = species.name
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 11
	prompt.RequiresLineOfSight = false
	prompt.Parent = trunk

	model.Parent = Workspace

	return {
		model = model,
		prompt = prompt,
		fill = fill,
		billboard = billboard,
		pivot = pivot,
		trunk = trunk,
	}
end

-- Laesst den Baum umfallen, blendet ihn aus und entfernt das Modell.
-- Der Server erzeugt danach mit WorldBuilder.spawnTree einen neuen Baum.
function TreeBuilder.fellTree(tree)
	local model = tree.model
	local pivot = tree.pivot
	if tree.prompt then
		tree.prompt.Enabled = false
	end
	if tree.billboard then
		tree.billboard.Enabled = false
	end
	if not model or not pivot or not model.Parent then
		return
	end

	-- 82 Grad um die lokale X-Achse: der Baum kippt nach vorne (lokal +Z).
	local fallRotation = pivot * CFrame.Angles(math.rad(82), 0, 0)
	for _, part in ipairs(model:GetDescendants()) do
		if part:IsA("BasePart") then
			local relative = pivot:Inverse() * part.CFrame
			TweenService:Create(part, TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
				CFrame = fallRotation * relative,
			}):Play()
		end
	end

	task.delay(1.1, function()
		if not model.Parent then
			return
		end
		for _, part in ipairs(model:GetDescendants()) do
			if part:IsA("BasePart") and part.Name ~= "Anzeige" then
				TweenService:Create(part, TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
					Transparency = 1,
				}):Play()
			end
		end
		task.delay(0.55, function()
			if model.Parent then
				model:Destroy()
			end
		end)
	end)
end

function TreeBuilder.updateTreeBar(tree, fraction)
	if tree.fill then
		tree.fill.Size = UDim2.fromScale(math.clamp(fraction, 0, 1), 1)
	end
end

function TreeBuilder.spawnWoodChip(fromPosition, toPosition, color)
	return createWoodChip(fromPosition, toPosition, color)
end

return TreeBuilder
