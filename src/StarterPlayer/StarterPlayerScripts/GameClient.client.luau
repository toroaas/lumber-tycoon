-- GameClient (LocalScript in StarterPlayer/StarterPlayerScripts)
-- Baut die GUI im Glas-Look (Coins, Holz, Zonen, Shop, Popups) und spielt
-- Soundeffekte. Die Welt und die Baum-Prompts kommen vom Server.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local GameConfig = require(ReplicatedStorage:WaitForChild("GameConfig"))

local remotes = ReplicatedStorage:WaitForChild("Remotes")
local eventsRemote = remotes:WaitForChild("Events")
local actionsRemote = remotes:WaitForChild("Actions")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

-- Wird unten gefuellt; hier vorwaerts deklariert, damit Klick-Handler ihn lesen koennen.
local currentState = nil

-- ---------------------------------------------------------------------------
-- Farben, Schriften, Sounds
-- ---------------------------------------------------------------------------

local COLOR_GLASS = Color3.fromRGB(14, 24, 20)
local COLOR_ROW = Color3.fromRGB(26, 44, 34)
local COLOR_ACCENT = Color3.fromRGB(120, 225, 140)
local COLOR_GOLD = Color3.fromRGB(255, 205, 80)
local COLOR_WOOD = Color3.fromRGB(240, 185, 105)
local COLOR_TEXT = Color3.fromRGB(255, 255, 255)
local COLOR_SOFT = Color3.fromRGB(190, 215, 200)
local COLOR_OK = Color3.fromRGB(44, 160, 95)
local COLOR_OPEN = Color3.fromRGB(40, 130, 95)
local COLOR_LOCKED = Color3.fromRGB(66, 86, 76)
local COLOR_MAX = Color3.fromRGB(195, 140, 35)
local COLOR_EDGE = Color3.fromRGB(170, 235, 190)
local COLOR_WARN = Color3.fromRGB(255, 130, 110)

local FONT_BLACK = Enum.Font.GothamBlack
local FONT_BOLD = Enum.Font.GothamBold
local FONT_MEDIUM = Enum.Font.GothamMedium

-- Eingebaute Roblox-Sounds (rbxasset), damit keine eigenen Audio-Assets noetig sind.
local SOUND_IDS = {
	chop = "rbxasset://sounds/swordslash.wav",
	fell = "rbxasset://sounds/snap.mp3",
	collect = "rbxasset://sounds/action_fetch.mp3",
	sell = "rbxasset://sounds/action_fetch.mp3",
	upgrade = "rbxasset://sounds/switch3.wav",
	unlock = "rbxasset://sounds/electronicpingshort.wav",
	denied = "rbxasset://sounds/impact_generic.mp3",
	click = "rbxasset://sounds/clickfast.wav",
}

local function playSound(name, volume, speed)
	local soundId = SOUND_IDS[name]
	if not soundId then
		return
	end
	local sound = Instance.new("Sound")
	sound.SoundId = soundId
	sound.Volume = volume or 0.5
	sound.PlaybackSpeed = speed or 1
	sound.Parent = SoundService
	SoundService:PlayLocalSound(sound)
	task.delay(5, function()
		if sound.Parent then
			sound:Destroy()
		end
	end)
end

-- ---------------------------------------------------------------------------
-- GUI-Hilfsfunktionen
-- ---------------------------------------------------------------------------

local function new(className, props, parent)
	local instance = Instance.new(className)
	for key, value in pairs(props) do
		instance[key] = value
	end
	instance.Parent = parent
	return instance
end

local function addCorner(parent, radius)
	return new("UICorner", { CornerRadius = UDim.new(0, radius or 14) }, parent)
end

local function addStroke(parent, color, thickness, transparency)
	return new("UIStroke", {
		Color = color or COLOR_EDGE,
		Thickness = thickness or 1.5,
		Transparency = transparency or 0.3,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	}, parent)
end

local function glassFrame(props, parent, radius, strokeColor, strokeTransparency)
	props.BackgroundColor3 = props.BackgroundColor3 or COLOR_GLASS
	props.BackgroundTransparency = props.BackgroundTransparency or 0.2
	props.BorderSizePixel = 0
	local frame = new("Frame", props, parent)
	addCorner(frame, radius or 18)
	addStroke(frame, strokeColor or COLOR_EDGE, 1.8, strokeTransparency or 0.3)
	return frame
end

local function addLabel(props, parent)
	props.BackgroundTransparency = 1
	props.TextColor3 = props.TextColor3 or COLOR_TEXT
	props.Font = props.Font or FONT_BOLD
	props.Text = props.Text or ""
	props.TextScaled = props.TextScaled == nil and true or props.TextScaled
	props.TextWrapped = props.TextWrapped == true
	return new("TextLabel", props, parent)
end

local function setZIndex(instance, zIndex)
	instance.ZIndex = zIndex
	for _, descendant in ipairs(instance:GetDescendants()) do
		if descendant:IsA("GuiObject") then
			descendant.ZIndex = zIndex
		end
	end
end

local function makeGlassButton(props, parent)
	local radius = props.CornerRadius or 12
	props.CornerRadius = nil
	props.BackgroundColor3 = props.BackgroundColor3 or COLOR_OK
	props.BorderSizePixel = 0
	props.AutoButtonColor = true
	props.Text = props.Text or ""
	props.TextColor3 = props.TextColor3 or COLOR_TEXT
	props.Font = props.Font or FONT_BLACK
	props.TextScaled = true
	local button = new("TextButton", props, parent)
	addCorner(button, radius)
	addStroke(button, COLOR_TEXT, 1.4, 0.7)
	return button
end

local function formatDecimal(value, digits)
	return (string.format("%." .. digits .. "f", value):gsub("%.", ","))
end

-- ---------------------------------------------------------------------------
-- ScreenGui und HUD
-- ---------------------------------------------------------------------------

local screenGui = new("ScreenGui", {
	Name = "LumberTycoonGui",
	ResetOnSpawn = false,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
}, playerGui)

-- Statuspanel oben links: Coins, Holz, gefällte Bäume
local statusPanel = glassFrame({
	Name = "StatusPanel",
	Position = UDim2.fromOffset(16, 16),
	Size = UDim2.fromOffset(348, 112),
}, screenGui, 20, COLOR_ACCENT, 0.25)

local coinDot = new("Frame", {
	Name = "CoinDot",
	Position = UDim2.fromOffset(16, 12),
	Size = UDim2.fromOffset(30, 30),
	BackgroundColor3 = COLOR_GOLD,
	BorderSizePixel = 0,
}, statusPanel)
addCorner(coinDot, 999)
addLabel({
	Name = "CoinLetter",
	Position = UDim2.fromScale(0, 0),
	Size = UDim2.fromScale(1, 1),
	Text = "C",
	Font = FONT_BLACK,
	TextColor3 = Color3.fromRGB(70, 45, 0),
}, coinDot)

local coinsLabel = addLabel({
	Name = "CoinsLabel",
	Position = UDim2.fromOffset(56, 6),
	Size = UDim2.new(1, -72, 0, 42),
	Text = "0 Coins",
	Font = FONT_BLACK,
	TextColor3 = COLOR_GOLD,
	TextXAlignment = Enum.TextXAlignment.Left,
}, statusPanel)

local woodLabel = addLabel({
	Name = "WoodLabel",
	Position = UDim2.fromOffset(18, 54),
	Size = UDim2.new(1, -36, 0, 22),
	Text = "Holz: 0 / 30   ·   Bäume gefällt: 0",
	Font = FONT_BOLD,
	TextColor3 = COLOR_TEXT,
	TextXAlignment = Enum.TextXAlignment.Left,
}, statusPanel)

local woodBarBg = new("Frame", {
	Name = "WoodBarBg",
	Position = UDim2.fromOffset(18, 84),
	Size = UDim2.new(1, -36, 0, 12),
	BackgroundColor3 = Color3.fromRGB(42, 62, 50),
	BackgroundTransparency = 0.1,
	BorderSizePixel = 0,
}, statusPanel)
addCorner(woodBarBg, 7)

local woodFill = new("Frame", {
	Name = "WoodFill",
	Position = UDim2.fromScale(0, 0),
	Size = UDim2.fromScale(0, 1),
	BackgroundColor3 = COLOR_WOOD,
	BorderSizePixel = 0,
}, woodBarBg)
addCorner(woodFill, 7)

local saveLabel = addLabel({
	Name = "SaveLabel",
	Position = UDim2.fromOffset(20, 134),
	Size = UDim2.fromOffset(480, 20),
	Text = "",
	Font = FONT_MEDIUM,
	TextColor3 = COLOR_SOFT,
	TextScaled = false,
	TextSize = 13,
	TextXAlignment = Enum.TextXAlignment.Left,
}, screenGui)

-- Zonen-Panel oben rechts
local zonePanel = glassFrame({
	Name = "ZonePanel",
	AnchorPoint = Vector2.new(1, 0),
	Position = UDim2.new(1, -16, 0, 16),
	Size = UDim2.fromOffset(228, 164),
	BackgroundTransparency = 0.26,
}, screenGui, 18, COLOR_EDGE, 0.4)

addLabel({
	Name = "ZoneTitle",
	Position = UDim2.fromOffset(16, 10),
	Size = UDim2.new(1, -32, 0, 22),
	Text = "ZONEN",
	Font = FONT_BLACK,
	TextColor3 = COLOR_ACCENT,
	TextXAlignment = Enum.TextXAlignment.Left,
}, zonePanel)

local zoneRows = {}
for index, zoneKey in ipairs(GameConfig.ZoneOrder) do
	local conf = GameConfig.Zones[zoneKey]
	local rowY = 38 + (index - 1) * 29
	local dot = new("Frame", {
		Name = "Dot_" .. zoneKey,
		Position = UDim2.fromOffset(16, rowY + 7),
		Size = UDim2.fromOffset(13, 13),
		BackgroundColor3 = conf.accent,
		BorderSizePixel = 0,
	}, zonePanel)
	addCorner(dot, 999)
	addLabel({
		Name = "Name_" .. zoneKey,
		Position = UDim2.fromOffset(36, rowY),
		Size = UDim2.new(1, -120, 0, 26),
		Text = conf.name,
		Font = FONT_BOLD,
		TextColor3 = COLOR_TEXT,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, zonePanel)
	local statusLabel = addLabel({
		Name = "Status_" .. zoneKey,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -14, 0, rowY),
		Size = UDim2.fromOffset(90, 26),
		Text = "gesperrt",
		Font = FONT_BOLD,
		TextColor3 = COLOR_SOFT,
		TextXAlignment = Enum.TextXAlignment.Right,
	}, zonePanel)
	zoneRows[zoneKey] = statusLabel
end

-- Shop-Knopf unten links
local shopButton = makeGlassButton({
	Name = "ShopButton",
	AnchorPoint = Vector2.new(0, 1),
	Position = UDim2.new(0, 16, 1, -16),
	Size = UDim2.fromOffset(176, 52),
	BackgroundColor3 = Color3.fromRGB(36, 120, 86),
	Text = "SHOP  [B]",
	CornerRadius = 16,
}, screenGui)

-- Tipp-Leiste unten mittig
local tipBar = glassFrame({
	Name = "TipBar",
	AnchorPoint = Vector2.new(0.5, 1),
	Position = UDim2.new(0.5, 0, 1, -22),
	Size = UDim2.fromOffset(520, 48),
	BackgroundTransparency = 0.16,
}, screenGui, 16, COLOR_ACCENT, 0.2)

addLabel({
	Name = "TipText",
	Position = UDim2.fromScale(0, 0),
	Size = UDim2.fromScale(1, 1),
	Text = "Tipp: Lauf zu einem Baum und drücke E zum Schlagen. Verkaufe dein Holz am Sägewerk.",
	Font = FONT_BOLD,
	TextColor3 = COLOR_TEXT,
}, tipBar)

local tipHidden = false
local function hideTip()
	if tipHidden then
		return
	end
	tipHidden = true
	tipBar.Visible = false
end
task.delay(30, hideTip)

-- ---------------------------------------------------------------------------
-- Shop-Panel (Upgrades + Zonen)
-- ---------------------------------------------------------------------------

local SHOP_WIDTH = 490
local SHOP_HEIGHT = 660

local shopPanel = glassFrame({
	Name = "ShopPanel",
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.5),
	Size = UDim2.fromOffset(SHOP_WIDTH, SHOP_HEIGHT),
	BackgroundTransparency = 0.08,
	Visible = false,
}, screenGui, 24, COLOR_ACCENT, 0.1)

addLabel({
	Name = "ShopTitle",
	Position = UDim2.fromOffset(26, 16),
	Size = UDim2.fromOffset(200, 40),
	Text = "SHOP",
	Font = FONT_BLACK,
	TextColor3 = COLOR_ACCENT,
	TextXAlignment = Enum.TextXAlignment.Left,
}, shopPanel)

local shopCoinsLabel = addLabel({
	Name = "ShopCoins",
	AnchorPoint = Vector2.new(1, 0),
	Position = UDim2.new(1, -74, 0, 18),
	Size = UDim2.fromOffset(210, 36),
	Text = "0 Coins",
	Font = FONT_BLACK,
	TextColor3 = COLOR_GOLD,
	TextXAlignment = Enum.TextXAlignment.Right,
}, shopPanel)

local shopCloseButton = makeGlassButton({
	Name = "CloseButton",
	AnchorPoint = Vector2.new(1, 0),
	Position = UDim2.new(1, -16, 0, 14),
	Size = UDim2.fromOffset(44, 44),
	BackgroundColor3 = Color3.fromRGB(70, 86, 76),
	Text = "X",
	CornerRadius = 13,
}, shopPanel)

addLabel({
	Name = "UpgradeSection",
	Position = UDim2.fromOffset(26, 74),
	Size = UDim2.new(1, -52, 0, 22),
	Text = "UPGRADES",
	Font = FONT_BLACK,
	TextColor3 = COLOR_SOFT,
	TextXAlignment = Enum.TextXAlignment.Left,
}, shopPanel)

local upgradeRows = {}

for index, key in ipairs(GameConfig.UpgradeOrder) do
	local upgrade = GameConfig.Upgrades[key]
	local row = glassFrame({
		Name = "UpgradeRow_" .. key,
		Position = UDim2.fromOffset(20, 102 + (index - 1) * 88),
		Size = UDim2.new(1, -40, 0, 80),
		BackgroundColor3 = COLOR_ROW,
		BackgroundTransparency = 0.12,
	}, shopPanel, 14, COLOR_EDGE, 0.62)

	local nameLabel = addLabel({
		Name = "Name",
		Position = UDim2.fromOffset(14, 8),
		Size = UDim2.new(1, -176, 0, 26),
		Text = upgrade.name,
		Font = FONT_BOLD,
		TextColor3 = COLOR_TEXT,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, row)

	local infoLabel = addLabel({
		Name = "Info",
		Position = UDim2.fromOffset(14, 40),
		Size = UDim2.new(1, -176, 0, 24),
		Text = "Stufe 0/" .. upgrade.maxLevel,
		Font = FONT_MEDIUM,
		TextColor3 = COLOR_SOFT,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, row)

	local button = makeGlassButton({
		Name = "BuyButton",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -12, 0.5, 0),
		Size = UDim2.fromOffset(146, 50),
		Text = "",
		CornerRadius = 12,
	}, row)

	button.MouseButton1Click:Connect(function()
		actionsRemote:FireServer({ type = "buy", id = key })
		playSound("click", 0.3, 1.15)
	end)

	upgradeRows[key] = {
		button = button,
		infoLabel = infoLabel,
		nameLabel = nameLabel,
	}
end

addLabel({
	Name = "ZoneSection",
	Position = UDim2.fromOffset(26, 378),
	Size = UDim2.new(1, -52, 0, 22),
	Text = "ZONEN",
	Font = FONT_BLACK,
	TextColor3 = COLOR_SOFT,
	TextXAlignment = Enum.TextXAlignment.Left,
}, shopPanel)

local zoneShopRows = {}
local zoneShopIndex = 0

for _, zoneKey in ipairs(GameConfig.ZoneOrder) do
	local conf = GameConfig.Zones[zoneKey]
	if conf.unlockCost > 0 then
		zoneShopIndex += 1
		local row = glassFrame({
			Name = "ZoneRow_" .. zoneKey,
			Position = UDim2.fromOffset(20, 406 + (zoneShopIndex - 1) * 68),
			Size = UDim2.new(1, -40, 0, 60),
			BackgroundColor3 = COLOR_ROW,
			BackgroundTransparency = 0.12,
		}, shopPanel, 14, COLOR_EDGE, 0.62)

		local nameLabel = addLabel({
			Name = "Name",
			Position = UDim2.fromOffset(14, 6),
			Size = UDim2.new(1, -180, 0, 24),
			Text = conf.name,
			Font = FONT_BOLD,
			TextColor3 = COLOR_TEXT,
			TextXAlignment = Enum.TextXAlignment.Left,
		}, row)

		local taglineLabel = addLabel({
			Name = "Tagline",
			Position = UDim2.fromOffset(14, 32),
			Size = UDim2.new(1, -180, 0, 20),
			Text = conf.tagline,
			Font = FONT_MEDIUM,
			TextColor3 = COLOR_SOFT,
			TextXAlignment = Enum.TextXAlignment.Left,
		}, row)

		local button = makeGlassButton({
			Name = "UnlockButton",
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -12, 0.5, 0),
			Size = UDim2.fromOffset(146, 42),
			Text = "",
			CornerRadius = 11,
		}, row)

		button.MouseButton1Click:Connect(function()
			if currentState and currentState.zones and currentState.zones[zoneKey] then
				return
			end
			actionsRemote:FireServer({ type = "unlock", zone = zoneKey })
			playSound("click", 0.3, 1.15)
		end)

		zoneShopRows[zoneKey] = {
			button = button,
			nameLabel = nameLabel,
			taglineLabel = taglineLabel,
		}
	end
end

setZIndex(shopPanel, 3)

-- ---------------------------------------------------------------------------
-- Ergebnis-Popup (Baum gefällt / verkauft) als Karten-Warteschlange
-- ---------------------------------------------------------------------------

local resultCard = glassFrame({
	Name = "ResultCard",
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.28),
	Size = UDim2.fromOffset(440, 150),
	BackgroundTransparency = 0.14,
	Visible = false,
}, screenGui, 22, COLOR_WOOD, 0.05)

local resultStroke = resultCard:FindFirstChildOfClass("UIStroke")

local cardCaption = addLabel({
	Name = "Caption",
	Position = UDim2.fromOffset(0, 12),
	Size = UDim2.new(1, 0, 0, 22),
	Text = "BAUM GEFÄLLT!",
	Font = FONT_BOLD,
	TextColor3 = COLOR_WOOD,
}, resultCard)

local cardName = addLabel({
	Name = "CardName",
	Position = UDim2.fromOffset(20, 36),
	Size = UDim2.new(1, -40, 0, 54),
	Text = "",
	Font = FONT_BLACK,
	TextColor3 = COLOR_TEXT,
}, resultCard)

local cardDetail = addLabel({
	Name = "Detail",
	Position = UDim2.fromOffset(0, 98),
	Size = UDim2.new(1, 0, 0, 26),
	Text = "",
	Font = FONT_BOLD,
	TextColor3 = COLOR_WOOD,
}, resultCard)

setZIndex(resultCard, 5)

local cardQueue = {}
local cardBusy = false

local function processNextCard()
	if #cardQueue == 0 then
		cardBusy = false
		resultCard.Visible = false
		return
	end
	cardBusy = true
	local card = table.remove(cardQueue, 1)

	if card.kind == "fell" then
		local accent = Color3.fromRGB(255, 205, 80)
		resultStroke.Color = accent
		cardCaption.Text = "BAUM GEFÄLLT!"
		cardCaption.TextColor3 = accent
		cardName.Text = card.name or "Baum"
		cardName.TextColor3 = COLOR_TEXT
		if (card.bonus or 0) > 0 then
			cardDetail.Text = "+" .. GameConfig.formatNumber(card.bonus) .. " Holz Stämme extra"
			cardDetail.TextColor3 = accent
		else
			cardDetail.Text = "Rucksack voll – Stämme passen nicht mehr rein"
			cardDetail.TextColor3 = COLOR_SOFT
		end
	elseif card.kind == "sold" then
		resultStroke.Color = COLOR_GOLD
		cardCaption.Text = "VERKAUFT!"
		cardCaption.TextColor3 = COLOR_GOLD
		cardName.Text = "+" .. GameConfig.formatNumber(card.total or 0) .. " Coins"
		cardName.TextColor3 = COLOR_GOLD
		cardDetail.Text = GameConfig.formatNumber(card.wood or 0)
			.. " Holz · je "
			.. tostring(card.price or 0)
			.. " Coins"
		cardDetail.TextColor3 = COLOR_TEXT
	end

	resultCard.Visible = true
	resultCard.Size = UDim2.fromOffset(370, 130)
	resultCard.Position = UDim2.fromScale(0.5, 0.33)
	TweenService:Create(resultCard, TweenInfo.new(0.24, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
		Size = UDim2.fromOffset(440, 150),
		Position = UDim2.fromScale(0.5, 0.28),
	}):Play()

	task.delay(1.75, function()
		if cardBusy then
			resultCard.Visible = false
			processNextCard()
		end
	end)
end

local function pushCard(card)
	table.insert(cardQueue, card)
	if not cardBusy then
		processNextCard()
	end
end

-- Schwebende "+Holz"-Popups
local function showWoodPopup(text, color)
	local popup = addLabel({
		Name = "HolzPopup",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 150, 0.56, 0),
		Size = UDim2.fromOffset(230, 42),
		Text = text,
		Font = FONT_BLACK,
		TextColor3 = color or COLOR_WOOD,
		ZIndex = 7,
	}, screenGui)
	local stroke = new("UIStroke", {
		Color = Color3.fromRGB(20, 30, 24),
		Thickness = 2,
		Transparency = 0.25,
	}, popup)
	local target = UDim2.new(0.5, 150 + math.random(-26, 26), 0.56, -58)
	TweenService:Create(popup, TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Position = target,
		TextTransparency = 1,
	}):Play()
	TweenService:Create(stroke, TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Transparency = 1,
	}):Play()
	task.delay(0.95, function()
		if popup.Parent then
			popup:Destroy()
		end
	end)
end

-- Toast oben mittig (Hinweise, Fehler, Erfolge)
local toastFrame = glassFrame({
	Name = "Toast",
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.new(0.5, 0, 0, 92),
	Size = UDim2.fromOffset(580, 46),
	BackgroundTransparency = 0.12,
	Visible = false,
}, screenGui, 16, COLOR_GOLD, 0.2)

local toastLabel = addLabel({
	Name = "ToastText",
	Position = UDim2.new(0, 14, 0, 0),
	Size = UDim2.new(1, -28, 1, 0),
	Text = "",
	Font = FONT_BOLD,
	TextColor3 = COLOR_TEXT,
}, toastFrame)
setZIndex(toastFrame, 6)

local toastToken = 0
local toastTween = nil

local function showToast(text, color, duration)
	toastToken += 1
	local token = toastToken
	toastLabel.Text = text
	toastLabel.TextColor3 = color or COLOR_TEXT
	toastFrame.Size = UDim2.fromOffset(580, 46)
	toastFrame.Position = UDim2.new(0.5, 0, 0, 80)
	toastFrame.Visible = true
	if toastTween then
		toastTween:Cancel()
	end
	toastTween = TweenService:Create(toastFrame, TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Position = UDim2.new(0.5, 0, 0, 92),
	})
	toastTween:Play()
	task.delay(duration or 2.2, function()
		if token == toastToken and toastFrame.Visible then
			toastFrame.Visible = false
		end
	end)
end

-- ---------------------------------------------------------------------------
-- Zustand verwalten
-- ---------------------------------------------------------------------------

currentState = nil
local shopOpen = false

local function updateState(state)
	if type(state) ~= "table" then
		return
	end
	currentState = state

	coinsLabel.Text = GameConfig.formatNumber(state.coins or 0) .. " Coins"
	shopCoinsLabel.Text = GameConfig.formatNumber(state.coins or 0) .. " Coins"
	woodLabel.Text = "Holz: "
		.. GameConfig.formatNumber(state.wood or 0)
		.. " / "
		.. GameConfig.formatNumber(state.capacity or 0)
		.. "   ·   Bäume gefällt: "
		.. GameConfig.formatNumber(state.totalFelled or 0)

	local capacity = math.max(1, state.capacity or 1)
	local fraction = math.clamp((state.wood or 0) / capacity, 0, 1)
	woodFill.Size = UDim2.fromScale(fraction, 1)
	if (state.wood or 0) >= capacity then
		woodFill.BackgroundColor3 = COLOR_WARN
	else
		woodFill.BackgroundColor3 = COLOR_WOOD
	end

	if state.dataStoreOk then
		saveLabel.Text = "Fortschritt wird automatisch gespeichert"
		saveLabel.TextColor3 = Color3.fromRGB(150, 235, 180)
	else
		saveLabel.Text = "Speichern nicht verfügbar – Fortschritt gilt nur für diese Sitzung"
		saveLabel.TextColor3 = Color3.fromRGB(255, 190, 120)
	end

	local coins = state.coins or 0
	local levels = state.levels or {}
	local costs = state.costs or {}

	for _, key in ipairs(GameConfig.UpgradeOrder) do
		local row = upgradeRows[key]
		if row then
			local upgrade = GameConfig.Upgrades[key]
			local level = levels[key] or 0
			local cost = costs[key]
			local effectText
			if key == "axe" then
				effectText = formatDecimal(GameConfig.getChopCooldown(level), 2)
					.. " s pro Schlag · ×"
					.. formatDecimal(GameConfig.getWoodMultiplier(level), 1)
					.. " Holz"
			elseif key == "bag" then
				effectText = "Platz für " .. GameConfig.getCapacity(level) .. " Holz"
			else
				effectText = GameConfig.getPricePerWood(level) .. " Coins pro Holz"
			end
			row.infoLabel.Text = "Stufe " .. level .. "/" .. upgrade.maxLevel .. " · " .. effectText
			if cost == nil then
				row.button.Text = "MAX"
				row.button.BackgroundColor3 = COLOR_MAX
				row.button.TextColor3 = COLOR_TEXT
			else
				row.button.Text = GameConfig.formatNumber(cost) .. " Coins"
				if coins >= cost then
					row.button.BackgroundColor3 = COLOR_OK
					row.button.TextColor3 = COLOR_TEXT
				else
					row.button.BackgroundColor3 = COLOR_LOCKED
					row.button.TextColor3 = COLOR_SOFT
				end
			end
		end
	end

	local zones = state.zones or {}
	for _, zoneKey in ipairs(GameConfig.ZoneOrder) do
		local shopRow = zoneShopRows[zoneKey]
		if shopRow then
			local conf = GameConfig.Zones[zoneKey]
			if zones[zoneKey] then
				shopRow.button.Text = "OFFEN"
				shopRow.button.BackgroundColor3 = COLOR_OPEN
				shopRow.button.TextColor3 = Color3.fromRGB(220, 255, 235)
			else
				local cost = conf.unlockCost
				shopRow.button.Text = GameConfig.formatNumber(cost) .. " Coins"
				if coins >= cost then
					shopRow.button.BackgroundColor3 = COLOR_GOLD
					shopRow.button.TextColor3 = Color3.fromRGB(45, 30, 5)
				else
					shopRow.button.BackgroundColor3 = COLOR_LOCKED
					shopRow.button.TextColor3 = COLOR_SOFT
				end
			end
		end

		local statusLabel = zoneRows[zoneKey]
		if statusLabel then
			if zones[zoneKey] then
				statusLabel.Text = "offen"
				statusLabel.TextColor3 = Color3.fromRGB(150, 245, 175)
			else
				statusLabel.Text = "gesperrt"
				statusLabel.TextColor3 = COLOR_SOFT
			end
		end
	end
end

local function setShopOpen(open)
	shopOpen = open
	shopPanel.Visible = open
	if open and currentState then
		updateState(currentState)
	end
end

-- ---------------------------------------------------------------------------
-- Spiel-Ereignisse
-- ---------------------------------------------------------------------------

local function onHit(payload)
	hideTip()
	playSound("chop", 0.42, 0.9 + math.random() * 0.2)
	showWoodPopup("+" .. tostring(payload.wood or 0) .. " Holz", COLOR_WOOD)
end

local function onFell(payload)
	hideTip()
	pushCard({
		kind = "fell",
		name = payload.name,
		bonus = payload.bonus or 0,
	})
	playSound("fell", 0.65, 0.85)
	task.delay(0.08, function()
		playSound("collect", 0.5, 0.9)
	end)
	if (payload.bonus or 0) > 0 then
		task.delay(0.12, function()
			showWoodPopup("+" .. tostring(payload.bonus) .. " Holz Stämme", COLOR_GOLD)
		end)
	end
end

local function onSold(payload)
	pushCard({
		kind = "sold",
		wood = payload.wood or 0,
		total = payload.total or 0,
		price = payload.price or 0,
	})
	playSound("sell", 0.6, 1)
	task.delay(0.12, function()
		playSound("click", 0.35, 1.5)
	end)
end

local function onFeedback(payload)
	local kind = payload.kind
	if kind == "upgrade" then
		local upgrade = GameConfig.Upgrades[payload.upgrade]
		local upgradeName = upgrade and upgrade.name or "Upgrade"
		showToast(upgradeName .. " ist jetzt Stufe " .. tostring(payload.level) .. "!", Color3.fromRGB(150, 255, 180))
		playSound("upgrade", 0.6, 1.15)
	elseif kind == "unlock" then
		showToast(
			(payload.name or "Zone") .. " ist jetzt offen! Viel Spaß beim Fällen!",
			Color3.fromRGB(150, 255, 180)
		)
		playSound("unlock", 0.6, 1.1)
		task.delay(0.15, function()
			playSound("upgrade", 0.45, 1.25)
		end)
	elseif kind == "denied" then
		showToast(
			"Zu wenig Coins! Du brauchst " .. GameConfig.formatNumber(payload.cost or 0) .. " Coins.",
			Color3.fromRGB(255, 130, 130)
		)
		playSound("denied", 0.45, 0.9)
	elseif kind == "full" then
		showToast("Rucksack voll! Verkaufe dein Holz am Sägewerk.", Color3.fromRGB(255, 175, 95))
		playSound("denied", 0.45, 0.9)
	elseif kind == "empty" then
		showToast("Du hast kein Holz. Fälle zuerst ein paar Bäume!", COLOR_SOFT)
		playSound("click", 0.3, 0.7)
	elseif kind == "max" then
		local upgrade = GameConfig.Upgrades[payload.upgrade]
		local upgradeName = upgrade and upgrade.name or "Dieses Upgrade"
		showToast(upgradeName .. " ist schon auf der Maximalstufe!", COLOR_GOLD)
		playSound("click", 0.35, 0.8)
	elseif kind == "locked" then
		showToast("Diese Zone ist noch gesperrt. Schalte sie im Shop frei!", Color3.fromRGB(255, 175, 95))
		playSound("denied", 0.4, 0.9)
	elseif kind == "already" then
		showToast("Diese Zone ist schon offen!", COLOR_SOFT)
		playSound("click", 0.3, 0.9)
	end
end

eventsRemote.OnClientEvent:Connect(function(payload)
	if type(payload) ~= "table" then
		return
	end
	local kind = payload.type
	if kind == "state" then
		updateState(payload.state)
	elseif kind == "hit" then
		onHit(payload)
	elseif kind == "fell" then
		onFell(payload)
	elseif kind == "sold" then
		onSold(payload)
	elseif kind == "feedback" then
		onFeedback(payload)
	elseif kind == "shop" then
		setShopOpen(true)
	end
end)

-- ---------------------------------------------------------------------------
-- Eingaben und Knoepfe
-- ---------------------------------------------------------------------------

shopButton.MouseButton1Click:Connect(function()
	setShopOpen(not shopOpen)
	playSound("click", 0.3, 1.15)
end)

shopCloseButton.MouseButton1Click:Connect(function()
	setShopOpen(false)
	playSound("click", 0.3, 0.9)
end)

UserInputService.InputBegan:Connect(function(input, gameProcessed)
	if UserInputService:GetFocusedTextBox() then
		return
	end
	if input.KeyCode == Enum.KeyCode.B then
		setShopOpen(not shopOpen)
		playSound("click", 0.3, 1.15)
		return
	end
	if input.KeyCode == Enum.KeyCode.Escape and shopOpen then
		setShopOpen(false)
		playSound("click", 0.3, 0.9)
		return
	end
	if gameProcessed then
		return
	end
end)

-- Ersten Spielstand anfragen. Der Server sendet ihn ausserdem von selbst.
actionsRemote:FireServer({ type = "hello" })
task.delay(1.6, function()
	if currentState == nil then
		actionsRemote:FireServer({ type = "hello" })
	end
end)
