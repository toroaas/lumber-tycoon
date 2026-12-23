-- GameServer (Script in ServerScriptService)
-- Spiel-Logik: Bäume fällen, Holz sammeln, am Sägewerk verkaufen, Shop
-- (Axt, Rucksack, Säge), Zonen freischalten, Leaderstats und Spielstände.
-- Die Welt baut WorldBuilder, die Baeume baut TreeBuilder.

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage:WaitForChild("GameConfig"))
local TreeBuilder = require(script.Parent:WaitForChild("TreeBuilder"))
local WorldBuilder = require(script.Parent:WaitForChild("WorldBuilder"))

-- ---------------------------------------------------------------------------
-- Einstellungen
-- ---------------------------------------------------------------------------

local DATASTORE_NAME = "LumberTycoon_v1"
local AUTOSAVE_INTERVAL = 120
local MAX_COINS = 2000000000
local MAX_CHOP_DISTANCE = 16

-- ---------------------------------------------------------------------------
-- Remotes (werden zur Laufzeit in ReplicatedStorage erstellt)
-- ---------------------------------------------------------------------------

local remotesFolder = Instance.new("Folder")
remotesFolder.Name = "Remotes"
remotesFolder.Parent = ReplicatedStorage

local function makeRemote(className, name)
	local remote = Instance.new(className)
	remote.Name = name
	remote.Parent = remotesFolder
	return remote
end

local eventsRemote = makeRemote("RemoteEvent", "Events")
local actionsRemote = makeRemote("RemoteEvent", "Actions")

-- ---------------------------------------------------------------------------
-- Laufzeit-Zustand
-- ---------------------------------------------------------------------------

local playerData = {} -- [Player] = Spielstand
local chopCooldown = {} -- [Player] = os.clock()
local sellCooldown = {} -- [Player] = os.clock()
local buyCooldown = {} -- [Player] = os.clock()
local shopCooldown = {} -- [Player] = os.clock()

local trees = {} -- Liste aller faellbaren Baeume
local sellPrompts = {} -- [ProximityPrompt] = true
local shopPrompts = {} -- [ProximityPrompt] = true
local gatePrompts = {} -- [ProximityPrompt] = zoneKey
local areaObjects = {} -- [zoneKey] = Welt-Referenzen

local dataStore = nil
local dataStoreOk = false
local dataStoreChecked = false

-- Vorwaertsdeklarationen: werden in Prompt-Callbacks benutzt und erst weiter
-- unten gefuellt.
local chopTree
local sellAll
local buyUpgrade
local unlockArea

-- ---------------------------------------------------------------------------
-- Spielstand (DataStore mit Fallback)
-- ---------------------------------------------------------------------------

local function defaultData()
	return {
		coins = 0,
		axeLevel = 0,
		bagLevel = 0,
		sawLevel = 0,
		zones = { clearing = true, pine = false, mist = false, gold = false },
		wood = 0,
		totalFelled = 0,
		totalSold = 0,
	}
end

local function sanitizeData(raw)
	local data = defaultData()
	if type(raw) ~= "table" then
		return data
	end

	local function safeInt(value, maxValue)
		if type(value) ~= "number" or value ~= value then
			return 0
		end
		return math.clamp(math.floor(value), 0, maxValue or 1000000000)
	end

	data.coins = safeInt(raw.coins, MAX_COINS)
	data.axeLevel = math.clamp(safeInt(raw.axeLevel, 10), 0, GameConfig.Upgrades.axe.maxLevel)
	data.bagLevel = math.clamp(safeInt(raw.bagLevel, 10), 0, GameConfig.Upgrades.bag.maxLevel)
	data.sawLevel = math.clamp(safeInt(raw.sawLevel, 10), 0, GameConfig.Upgrades.saw.maxLevel)
	data.totalFelled = safeInt(raw.totalFelled, 1000000000)
	data.totalSold = safeInt(raw.totalSold, 1000000000)
	data.wood = math.min(safeInt(raw.wood, 1000000000), GameConfig.getCapacity(data.bagLevel))

	if type(raw.zones) == "table" then
		for zoneKey in pairs(GameConfig.Zones) do
			data.zones[zoneKey] = (zoneKey == "clearing") or raw.zones[zoneKey] == true
		end
	end

	return data
end

local function initDataStore()
	local success, result = pcall(function()
		return DataStoreService:GetDataStore(DATASTORE_NAME)
	end)
	if success and result then
		dataStore = result
		dataStoreOk = true
	else
		dataStore = nil
		dataStoreOk = false
		warn("[LumberTycoon] DataStore nicht verfuegbar, nutze Sitzungsdaten: " .. tostring(result))
	end
	dataStoreChecked = true
end

local function loadData(player)
	local data = defaultData()
	if not dataStore then
		dataStoreOk = false
		return data
	end
	local success, result = pcall(function()
		return dataStore:GetAsync("Player_" .. player.UserId)
	end)
	if success then
		dataStoreOk = true
		data = sanitizeData(result)
	else
		dataStoreOk = false
		warn("[LumberTycoon] Laden fehlgeschlagen fuer " .. player.Name .. ": " .. tostring(result))
	end
	return data
end

local function saveData(player, data)
	if not dataStore then
		return false
	end
	local zonesCopy = {}
	for zoneKey, unlocked in pairs(data.zones) do
		zonesCopy[zoneKey] = unlocked == true
	end
	local success, err = pcall(function()
		dataStore:SetAsync("Player_" .. player.UserId, {
			coins = data.coins,
			axeLevel = data.axeLevel,
			bagLevel = data.bagLevel,
			sawLevel = data.sawLevel,
			zones = zonesCopy,
			wood = data.wood,
			totalFelled = data.totalFelled,
			totalSold = data.totalSold,
		})
	end)
	if not success then
		dataStoreOk = false
		warn("[LumberTycoon] Speichern fehlgeschlagen fuer " .. player.Name .. ": " .. tostring(err))
	end
	return success
end

-- ---------------------------------------------------------------------------
-- Zustand, Leaderstats und Feedback
-- ---------------------------------------------------------------------------

local function sendEvent(player, payload)
	if player and player.Parent then
		eventsRemote:FireClient(player, payload)
	end
end

local function sendFeedback(player, payload)
	payload.type = "feedback"
	sendEvent(player, payload)
end

local function updateLeaderstats(player, data)
	local stats = player:FindFirstChild("leaderstats")
	if not stats then
		return
	end
	local coinsValue = stats:FindFirstChild("Coins")
	if coinsValue then
		coinsValue.Value = math.min(2147483647, data.coins)
	end
	local woodValue = stats:FindFirstChild("Holz")
	if woodValue then
		woodValue.Value = math.min(2147483647, data.wood)
	end
end

local function buildState(player)
	local data = playerData[player]
	if not data then
		return nil
	end
	local levels = {
		axe = data.axeLevel,
		bag = data.bagLevel,
		saw = data.sawLevel,
	}
	local costs = {}
	for _, key in ipairs(GameConfig.UpgradeOrder) do
		costs[key] = GameConfig.getUpgradeCost(key, levels[key])
	end
	local zonesCopy = {}
	for zoneKey, unlocked in pairs(data.zones) do
		zonesCopy[zoneKey] = unlocked == true
	end
	return {
		coins = data.coins,
		wood = data.wood,
		capacity = GameConfig.getCapacity(data.bagLevel),
		levels = levels,
		costs = costs,
		zones = zonesCopy,
		totalFelled = data.totalFelled,
		totalSold = data.totalSold,
		dataStoreOk = dataStoreOk,
		dataStoreChecked = dataStoreChecked,
	}
end

local function sendState(player)
	local state = buildState(player)
	if state then
		sendEvent(player, { type = "state", state = state })
	end
end

-- ---------------------------------------------------------------------------
-- Bäume
-- ---------------------------------------------------------------------------

local function spawnTreeModel(tree)
	local species = GameConfig.Species[tree.speciesId]
	if not species then
		return
	end
	local handle = TreeBuilder.spawnTree(species, tree.x, tree.z, tree.rotY)
	tree.model = handle.model
	tree.prompt = handle.prompt
	tree.fill = handle.fill
	tree.billboard = handle.billboard
	tree.pivot = handle.pivot
	tree.trunk = handle.trunk
	tree.alive = true
	tree.hits = 0
	TreeBuilder.updateTreeBar(tree, 1)
	local prompt = handle.prompt
	if prompt then
		prompt.Triggered:Connect(function(player)
			chopTree(player, tree)
		end)
	end
end

function chopTree(player, tree)
	local data = playerData[player]
	if not data or not tree or not tree.alive then
		return
	end
	local species = GameConfig.Species[tree.speciesId]
	if not species then
		return
	end
	if not data.zones[tree.zone] then
		sendFeedback(player, { kind = "locked", zone = tree.zone })
		return
	end

	-- Blickdichte Pause zwischen zwei Schlaegen (etwas Toleranz fuer Latenz).
	local now = os.clock()
	local cooldown = GameConfig.getChopCooldown(data.axeLevel) * 0.75
	if chopCooldown[player] and now - chopCooldown[player] < cooldown then
		return
	end

	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root then
		return
	end
	local offset = root.Position - Vector3.new(tree.x, root.Position.Y, tree.z)
	if offset.Magnitude > MAX_CHOP_DISTANCE then
		return
	end

	local capacity = GameConfig.getCapacity(data.bagLevel)
	if data.wood >= capacity then
		sendFeedback(player, { kind = "full" })
		return
	end

	chopCooldown[player] = now
	tree.hits += 1

	local gain = math.min(GameConfig.getWoodPerHit(species, data.axeLevel), capacity - data.wood)
	data.wood += gain

	local hitPosition = Vector3.new(tree.x + (math.random() - 0.5) * 1.1, 3.4, tree.z + (math.random() - 0.5) * 1.1)
	TreeBuilder.spawnWoodChip(hitPosition, root.Position + Vector3.new(0, 1.4, 0), species.trunkColor)

	sendEvent(player, {
		type = "hit",
		wood = gain,
		name = species.name,
		hits = tree.hits,
		maxHits = species.hits,
		zone = tree.zone,
	})

	if tree.hits >= species.hits then
		-- Baum faellt und gibt zusaetzliche Holzstämme.
		tree.alive = false
		TreeBuilder.updateTreeBar(tree, 0)
		local bonus = math.min(GameConfig.getFellBonus(species, data.axeLevel), capacity - data.wood)
		data.wood += bonus
		data.totalFelled += 1

		if tree.prompt then
			tree.prompt.Enabled = false
		end
		TreeBuilder.fellTree(tree)
		tree.model = nil
		tree.prompt = nil
		tree.fill = nil
		tree.billboard = nil
		tree.pivot = nil
		tree.trunk = nil

		updateLeaderstats(player, data)
		sendEvent(player, {
			type = "fell",
			name = species.name,
			bonus = bonus,
			zone = tree.zone,
			totalFelled = data.totalFelled,
		})
		sendState(player)

		local respawnTime = GameConfig.Zones[tree.zone].respawnTime
		task.delay(respawnTime, function()
			if tree.alive then
				return
			end
			spawnTreeModel(tree)
		end)
	else
		TreeBuilder.updateTreeBar(tree, 1 - tree.hits / species.hits)
		updateLeaderstats(player, data)
		sendState(player)
	end
end

-- ---------------------------------------------------------------------------
-- Verkaufen, Upgrades, Zonen
-- ---------------------------------------------------------------------------

function sellAll(player)
	local data = playerData[player]
	if not data then
		return
	end
	local now = os.clock()
	if sellCooldown[player] and now - sellCooldown[player] < 0.35 then
		return
	end
	sellCooldown[player] = now

	local wood = data.wood
	if wood <= 0 then
		sendFeedback(player, { kind = "empty" })
		return
	end

	local price = GameConfig.getPricePerWood(data.sawLevel)
	local total = GameConfig.getSellValue(wood, data.sawLevel)
	data.wood = 0
	data.coins = math.min(MAX_COINS, data.coins + total)
	data.totalSold += wood
	updateLeaderstats(player, data)

	sendEvent(player, { type = "sold", wood = wood, total = total, price = price })
	sendState(player)
end

function buyUpgrade(player, upgradeKey)
	local data = playerData[player]
	if not data or type(upgradeKey) ~= "string" then
		return
	end
	local upgrade = GameConfig.Upgrades[upgradeKey]
	if not upgrade then
		return
	end
	local now = os.clock()
	if buyCooldown[player] and now - buyCooldown[player] < 0.15 then
		return
	end
	buyCooldown[player] = now

	local level = data[upgradeKey .. "Level"]
	local cost = GameConfig.getUpgradeCost(upgradeKey, level)
	if cost == nil then
		sendFeedback(player, { kind = "max", upgrade = upgradeKey })
		return
	end
	if data.coins < cost then
		sendFeedback(player, { kind = "denied", upgrade = upgradeKey, cost = cost })
		return
	end

	data.coins -= cost
	data[upgradeKey .. "Level"] = level + 1
	sendFeedback(player, {
		kind = "upgrade",
		upgrade = upgradeKey,
		level = level + 1,
		cost = cost,
	})
	sendState(player)
end

function unlockArea(player, zoneKey)
	local data = playerData[player]
	local areaObj = areaObjects[zoneKey]
	local conf = GameConfig.Zones[zoneKey]
	if not data or not conf then
		return
	end
	if data.zones[zoneKey] then
		sendFeedback(player, { kind = "already", zone = zoneKey })
		return
	end
	local cost = conf.unlockCost
	if data.coins < cost then
		sendFeedback(player, { kind = "denied", zone = zoneKey, cost = cost })
		return
	end

	data.coins -= cost
	data.zones[zoneKey] = true

	if areaObj then
		if areaObj.gatePrompt then
			areaObj.gatePrompt:Destroy()
			areaObj.gatePrompt = nil
		end
		if areaObj.gate and areaObj.gate.Parent then
			areaObj.gate:Destroy()
		end
		areaObj.gate = nil
		if areaObj.gatePosts then
			for _, post in ipairs(areaObj.gatePosts) do
				if post.Parent then
					post:Destroy()
				end
			end
			areaObj.gatePosts = {}
		end
		if areaObj.signStatus and areaObj.signStatus.Parent then
			areaObj.signStatus.Text = "Offen · Viel Holz!"
			areaObj.signStatus.TextColor3 = Color3.fromRGB(150, 255, 180)
		end
		WorldBuilder.unlockFx(areaObj.gatePosition, areaObj.accent)
	end

	updateLeaderstats(player, data)
	sendFeedback(player, { kind = "unlock", zone = zoneKey, name = conf.name })
	sendState(player)
end

-- ---------------------------------------------------------------------------
-- Spieler-Ereignisse
-- ---------------------------------------------------------------------------

local function onCharacterAdded(player)
	local character = player.Character
	if not character then
		return
	end
	local humanoid = character:WaitForChild("Humanoid", 8)
	if humanoid then
		humanoid.WalkSpeed = 18
		humanoid.BreakJointsOnDeath = false
	end
	task.delay(0.6, function()
		if playerData[player] then
			sendState(player)
		end
	end)
end

local function onPlayerAdded(player)
	local stats = Instance.new("Folder")
	stats.Name = "leaderstats"
	stats.Parent = player

	local coinsValue = Instance.new("IntValue")
	coinsValue.Name = "Coins"
	coinsValue.Value = 0
	coinsValue.Parent = stats

	local woodValue = Instance.new("IntValue")
	woodValue.Name = "Holz"
	woodValue.Value = 0
	woodValue.Parent = stats

	local data = loadData(player)
	playerData[player] = data
	updateLeaderstats(player, data)

	player.CharacterAdded:Connect(function()
		onCharacterAdded(player)
	end)
	if player.Character then
		task.spawn(onCharacterAdded, player)
	end

	task.delay(0.8, function()
		if playerData[player] then
			sendState(player)
		end
	end)
end

Players.PlayerAdded:Connect(onPlayerAdded)
for _, player in ipairs(Players:GetPlayers()) do
	task.spawn(onPlayerAdded, player)
end

Players.PlayerRemoving:Connect(function(player)
	local data = playerData[player]
	if data then
		saveData(player, data)
	end
	playerData[player] = nil
	chopCooldown[player] = nil
	sellCooldown[player] = nil
	buyCooldown[player] = nil
	shopCooldown[player] = nil
end)

actionsRemote.OnServerEvent:Connect(function(player, payload)
	if type(payload) ~= "table" then
		return
	end
	local kind = payload.type
	if kind == "hello" then
		sendState(player)
	elseif kind == "buy" then
		buyUpgrade(player, payload.id)
	elseif kind == "unlock" then
		unlockArea(player, payload.zone)
	end
end)

-- ---------------------------------------------------------------------------
-- Start: Welt bauen, Baeume pflanzen, Prompt-Callbacks verbinden, DataStore
-- ---------------------------------------------------------------------------

local world = WorldBuilder.build()
areaObjects = world.areaObjects
sellPrompts = world.sellPrompts
shopPrompts = world.shopPrompts
gatePrompts = world.gatePrompts

for _, spawnInfo in ipairs(world.treeSpawns) do
	local tree = {
		zone = spawnInfo.zone,
		speciesId = spawnInfo.speciesId,
		x = spawnInfo.x,
		z = spawnInfo.z,
		rotY = spawnInfo.rotY,
		alive = false,
		hits = 0,
	}
	table.insert(trees, tree)
	spawnTreeModel(tree)
end

for prompt in pairs(sellPrompts) do
	prompt.Triggered:Connect(function(player)
		sellAll(player)
	end)
end

for prompt in pairs(shopPrompts) do
	prompt.Triggered:Connect(function(player)
		local now = os.clock()
		if shopCooldown[player] and now - shopCooldown[player] < 0.4 then
			return
		end
		shopCooldown[player] = now
		sendEvent(player, { type = "shop" })
	end)
end

for prompt, zoneKey in pairs(gatePrompts) do
	prompt.Triggered:Connect(function(player)
		unlockArea(player, zoneKey)
	end)
end

initDataStore()

task.spawn(function()
	while true do
		task.wait(AUTOSAVE_INTERVAL)
		for player, data in pairs(playerData) do
			if player.Parent then
				saveData(player, data)
			end
		end
	end
end)

game:BindToClose(function()
	for player, data in pairs(playerData) do
		if player.Parent then
			saveData(player, data)
		end
	end
	if #Players:GetPlayers() > 0 then
		task.wait(1)
	end
end)
