-- GameConfig (ModuleScript in ReplicatedStorage)
-- Gemeinsame Werte fuer Server und Client: Zonen, Baumarten, Upgrades und
-- Formeln. So koennen Server und GUI nie auseinanderlaufen.

local GameConfig = {}

GameConfig.GameTitle = "Holzfäller-Tycoon: Chop a Tree"

-- Zonen (von leicht bis schwer). "respawnTime" = Sekunden, bis ein gefällter
-- Baum nachwaechst.
GameConfig.ZoneOrder = { "clearing", "pine", "mist", "gold" }

GameConfig.Zones = {
	clearing = {
		name = "Lichtung",
		tagline = "Weiche Bäume, leichter Start",
		unlockCost = 0,
		respawnTime = 8,
		accent = Color3.fromRGB(120, 225, 140),
		species = {},
	},
	pine = {
		name = "Nadelwald",
		tagline = "Zähe Nadelbäume, viel mehr Holz",
		unlockCost = 300,
		respawnTime = 10,
		accent = Color3.fromRGB(95, 190, 255),
		species = {},
	},
	mist = {
		name = "Nebelwald",
		tagline = "Dichter Nebel, dicke Stämme",
		unlockCost = 2500,
		respawnTime = 12,
		accent = Color3.fromRGB(190, 140, 255),
		species = {},
	},
	gold = {
		name = "Goldwald",
		tagline = "Leuchtende Goldbäume, riesiger Ertrag",
		unlockCost = 20000,
		respawnTime = 14,
		accent = Color3.fromRGB(255, 205, 80),
		species = {},
	},
}

-- Baumarten: pro Zone drei Arten (4 x 3 = 12).
-- hits = Schläge bis der Baum fällt, woodPerHit = Holz pro Schlag,
-- fellBonus = zusaetzliche Holzstämme beim Fällen.
GameConfig.Species = {}

local function makeSpecies(
	id,
	zone,
	name,
	hits,
	woodPerHit,
	fellBonus,
	trunk,
	leafA,
	leafB,
	trunkHeight,
	canopyRadius,
	shape,
	neon
)
	local species = {
		id = id,
		zone = zone,
		name = name,
		hits = hits,
		woodPerHit = woodPerHit,
		fellBonus = fellBonus,
		trunkColor = Color3.fromRGB(trunk[1], trunk[2], trunk[3]),
		leafColor = Color3.fromRGB(leafA[1], leafA[2], leafA[3]),
		leafColor2 = Color3.fromRGB(leafB[1], leafB[2], leafB[3]),
		trunkHeight = trunkHeight,
		canopyRadius = canopyRadius,
		shape = shape or "round",
		neon = neon == true,
	}
	GameConfig.Species[id] = species
	table.insert(GameConfig.Zones[zone].species, id)
	return species
end

-- Lichtung
makeSpecies(
	"clearing_oak",
	"clearing",
	"Eiche",
	6,
	2,
	4,
	{ 120, 84, 54 },
	{ 76, 170, 84 },
	{ 104, 196, 96 },
	7,
	3.3,
	"round",
	false
)
makeSpecies(
	"clearing_birch",
	"clearing",
	"Birke",
	5,
	2,
	3,
	{ 235, 232, 220 },
	{ 150, 210, 90 },
	{ 180, 228, 110 },
	8.5,
	2.6,
	"round",
	false
)
makeSpecies(
	"clearing_beech",
	"clearing",
	"Buche",
	7,
	2,
	5,
	{ 140, 98, 66 },
	{ 210, 140, 60 },
	{ 235, 170, 70 },
	7.5,
	3.2,
	"round",
	false
)

-- Nadelwald
makeSpecies(
	"pine_spruce",
	"pine",
	"Fichte",
	8,
	4,
	10,
	{ 96, 64, 42 },
	{ 36, 110, 70 },
	{ 48, 135, 84 },
	10,
	3.3,
	"fir",
	false
)
makeSpecies(
	"pine_pine",
	"pine",
	"Kiefer",
	9,
	4,
	12,
	{ 132, 88, 56 },
	{ 56, 130, 76 },
	{ 72, 155, 90 },
	11,
	3.0,
	"fir",
	false
)
makeSpecies(
	"pine_fir",
	"pine",
	"Tanne",
	7,
	5,
	10,
	{ 86, 58, 40 },
	{ 30, 96, 72 },
	{ 42, 120, 88 },
	9.5,
	3.5,
	"fir",
	false
)

-- Nebelwald
makeSpecies(
	"mist_elm",
	"mist",
	"Nebelulme",
	11,
	8,
	24,
	{ 74, 76, 96 },
	{ 80, 150, 160 },
	{ 110, 180, 185 },
	10,
	4.1,
	"round",
	false
)
makeSpecies(
	"mist_maple",
	"mist",
	"Moosahorn",
	12,
	8,
	28,
	{ 64, 82, 70 },
	{ 90, 190, 130 },
	{ 120, 215, 160 },
	10.5,
	4.0,
	"round",
	false
)
makeSpecies(
	"mist_oak",
	"mist",
	"Schatteneiche",
	10,
	9,
	22,
	{ 52, 56, 84 },
	{ 130, 100, 220 },
	{ 160, 135, 245 },
	9.5,
	4.3,
	"round",
	true
)

-- Goldwald
makeSpecies(
	"gold_beech",
	"gold",
	"Goldbuche",
	14,
	18,
	56,
	{ 214, 160, 60 },
	{ 255, 205, 70 },
	{ 255, 230, 130 },
	11,
	4.5,
	"round",
	true
)
makeSpecies(
	"gold_cypress",
	"gold",
	"Glitzerzypresse",
	15,
	18,
	60,
	{ 230, 180, 80 },
	{ 255, 185, 50 },
	{ 255, 215, 100 },
	13,
	3.8,
	"fir",
	true
)
makeSpecies(
	"gold_king",
	"gold",
	"Königseiche",
	13,
	20,
	52,
	{ 190, 130, 44 },
	{ 255, 220, 90 },
	{ 255, 245, 170 },
	12,
	5.0,
	"round",
	true
)

-- Upgrades: Stufen 0 bis maxLevel (10). Kosten wachsen pro Stufe.
GameConfig.UpgradeOrder = { "axe", "bag", "saw" }

GameConfig.Upgrades = {
	axe = {
		name = "Bessere Axt",
		shortDescription = "Schnellere Schläge, mehr Holz pro Schlag",
		baseCost = 60,
		growth = 1.62,
		maxLevel = 10,
	},
	bag = {
		name = "Größerer Rucksack",
		shortDescription = "+15 Holz Tragekapazität pro Stufe",
		baseCost = 50,
		growth = 1.55,
		maxLevel = 10,
	},
	saw = {
		name = "Schärfere Säge",
		shortDescription = "+20 % Verkaufspreis pro Stufe",
		baseCost = 70,
		growth = 1.6,
		maxLevel = 10,
	},
}

GameConfig.BaseCapacity = 30
GameConfig.CapacityPerLevel = 15
GameConfig.BaseChopCooldown = 0.8
GameConfig.ChopCooldownPerLevel = 0.05
GameConfig.MinChopCooldown = 0.3
GameConfig.WoodMultiplierPerAxeLevel = 0.15
GameConfig.BasePricePerWood = 4
GameConfig.PricePerSawLevel = 0.2

-- Kosten fuer die naechste Stufe. nil bedeutet: Maximalstufe erreicht.
function GameConfig.getUpgradeCost(key, currentLevel)
	local upgrade = GameConfig.Upgrades[key]
	if not upgrade then
		return nil
	end
	currentLevel = math.max(0, math.floor(currentLevel or 0))
	if currentLevel >= upgrade.maxLevel then
		return nil
	end
	return math.floor(upgrade.baseCost * (upgrade.growth ^ currentLevel) + 0.5)
end

-- Tragekapazitaet (Holz) fuer den Rucksack.
function GameConfig.getCapacity(level)
	level = math.max(0, math.floor(level or 0))
	return GameConfig.BaseCapacity + GameConfig.CapacityPerLevel * level
end

-- Sekunden zwischen zwei Schlägen.
function GameConfig.getChopCooldown(axeLevel)
	axeLevel = math.max(0, math.floor(axeLevel or 0))
	return math.max(
		GameConfig.MinChopCooldown,
		GameConfig.BaseChopCooldown - GameConfig.ChopCooldownPerLevel * axeLevel
	)
end

-- Holz-Faktor pro Schlag (Axt).
function GameConfig.getWoodMultiplier(axeLevel)
	axeLevel = math.max(0, math.floor(axeLevel or 0))
	return 1 + GameConfig.WoodMultiplierPerAxeLevel * axeLevel
end

-- Holz, das ein Schlag auf diese Baumart gibt.
function GameConfig.getWoodPerHit(species, axeLevel)
	if not species then
		return 1
	end
	return math.max(1, math.floor(species.woodPerHit * GameConfig.getWoodMultiplier(axeLevel) + 0.5))
end

-- Zusaetzliche Holzstämme, wenn der Baum fällt.
function GameConfig.getFellBonus(species, axeLevel)
	if not species then
		return 1
	end
	return math.max(1, math.floor(species.fellBonus * GameConfig.getWoodMultiplier(axeLevel) + 0.5))
end

-- Verkaufspreis pro Holz am Sägewerk.
function GameConfig.getPricePerWood(sawLevel)
	sawLevel = math.max(0, math.floor(sawLevel or 0))
	return math.floor(GameConfig.BasePricePerWood * (1 + GameConfig.PricePerSawLevel * sawLevel) + 0.5)
end

-- Gesamtwert einer Holzmenge am Sägewerk.
function GameConfig.getSellValue(wood, sawLevel)
	wood = math.max(0, math.floor(wood or 0))
	return wood * GameConfig.getPricePerWood(sawLevel)
end

-- Waehlt eine Baumart einer Zone. randomValue (0..1) ist optional (fuer Tests).
function GameConfig.rollSpecies(zoneKey, randomValue)
	local zone = GameConfig.Zones[zoneKey]
	if not zone or #zone.species == 0 then
		return nil
	end
	local roll = math.clamp(randomValue or math.random(), 0, 0.999999)
	local index = math.floor(roll * #zone.species) + 1
	return GameConfig.Species[zone.species[index]]
end

-- Zahl mit Punkt als Tausendertrenner, z. B. 12345 -> "12.345".
function GameConfig.formatNumber(amount)
	local negative = amount < 0
	local text = tostring(math.abs(math.floor((amount or 0) + 0.5)))
	local result = ""
	while #text > 3 do
		result = "." .. string.sub(text, -3) .. result
		text = string.sub(text, 1, -4)
	end
	result = text .. result
	if negative then
		result = "-" .. result
	end
	return result
end

return GameConfig
