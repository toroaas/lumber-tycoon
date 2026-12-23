# Holzfäller-Tycoon: Chop a Tree

Ein eigenständiges, sofort spielbares Roblox-Holzfäller-Spiel für das Konto **toroaas** (Tobi).
Auf Deutsch, für Kinder und Jugendliche, allein oder mit Freunden spielbar.

- **Experience:** noch nicht angelegt (macht Tobi selbst – siehe Abschnitt „Veröffentlichen“)
- **Place-Datei:** `dist/LumberTycoon.rbxlx` (wird mit `python3 build/build_rbxlx.py` erzeugt, nicht eingecheckt)

## Spielprinzip

1. Du spawst im **Holzfäller-Camp**. Vor dir stehen ein Lagerfeuer, das **Sägewerk** (links)
   und der **Shop** (rechts). Vier Wege führen zu vier Waldzonen.
2. Lauf zu einem Baum. Über dem Baum schwebt sein Name und ein **Fortschrittsbalken**,
   am Stamm erscheint der **Proximity-Prompt „Schlagen“ (Taste E)**. Jeder Schlag schickt
   ein **Holzstück** zum Spieler fliegen und füllt deinen Rucksack. Nach einigen Schlägen
   **fällt der Baum um** und gibt zusätzliche **Holzstämme**.
3. Gefällte Bäume **wachsen nach einigen Sekunden nach** – es ist immer etwas zu tun.
4. Am **Sägewerk** verkaufst du dein ganzes Holz mit einem Griff für Coins.
5. Im **Shop** (Knopf unten links, Taste **B** oder am Shop-Stand) kaufst du Upgrades und
   schaltest weitere Zonen frei. Der Fortschritt wird automatisch gespeichert.

### Zonen (4) und Baumarten (12)

Jede Zone hat drei Baumarten mit eigenen Farben und eigener Form (rund oder Nadelbaum).
Festere Bäume brauchen mehr Schläge, geben aber viel mehr Holz.

| Zone | Freischalten | Nachwuchs | Bäume (Schläge · Holz/Schlag · Stämme beim Fällen) | Ertrag im Schnitt (Stufe 0) |
| --- | --- | --- | --- | --- |
| Lichtung | frei | 8 s | Eiche (6 · 2 · 4), Birke (5 · 2 · 3), Buche (7 · 2 · 5) | 16 Holz = 64 Coins |
| Nadelwald | 300 Coins | 10 s | Fichte (8 · 4 · 10), Kiefer (9 · 4 · 12), Tanne (7 · 5 · 10) | 45 Holz = 180 Coins |
| Nebelwald | 2.500 Coins | 12 s | Nebelulme (11 · 8 · 24), Moosahorn (12 · 8 · 28), Schatteneiche (10 · 9 · 22) | 116 Holz = 464 Coins |
| Goldwald | 20.000 Coins | 14 s | Goldbuche (14 · 18 · 56), Glitzerzypresse (15 · 18 · 60), Königseiche (13 · 20 · 52) | 317 Holz = 1.267 Coins |

Hinweis: Bäume sind in der Zone fest verteilt; welcher der drei Arten ein Baum ist, wird
beim Fällen ausgelost (siehe `GameConfig.rollSpecies`, wird vom Server genutzt).

### Upgrades (je 10 Stufen, Preise steigen)

| Upgrade | Wirkung pro Stufe | Stufe 0 | Stufe 10 | Startkosten | Faktor |
| --- | --- | --- | --- | --- | --- |
| Bessere Axt | Schlag alle 0,80 s → 0,30 s, ×1,0 → ×2,5 Holz pro Schlag und Stamm | 0,80 s · ×1,0 | 0,30 s · ×2,5 | 60 Coins | ×1,62 |
| Größerer Rucksack | +15 Holz Tragekapazität | 30 Holz | 180 Holz | 50 Coins | ×1,55 |
| Schärfere Säge | Verkaufspreis pro Holz | 4 Coins | 12 Coins | 70 Coins | ×1,60 |

Holz pro Schlag = `max(1, runden(Baumart.woodPerHit × Axt-Faktor))`, Stämme beim Fällen
genauso mit `fellBonus`. Verkauf = `Holz × Preis pro Holz`. Sparen und Upgrades kaufen
lohnt sich: Mit Axt und Säge auf Stufe 10 bringt ein Lichtungsbaum rund 480 Coins.

## Steuerung

- Laufen: `W A S D` / Pfeiltasten / Stick
- Baum schlagen: am Baum **E** (Proximity-Prompt, auch auf Handy/Tablet antippen)
- Holz verkaufen: an der leuchtenden Platte am Sägewerk **E**
- Shop: Knopf unten links, **B** oder am Shop-Stand **E**
- Schließen: **X** im Shop, nochmal **B** oder **Esc**

## Was liegt wo

```
src/
  ReplicatedStorage/GameConfig.luau                        -> ModuleScript "GameConfig"
  ServerScriptService/TreeBuilder.luau                     -> ModuleScript "TreeBuilder"
  ServerScriptService/WorldBuilder.luau                    -> ModuleScript "WorldBuilder"
  ServerScriptService/GameServer.server.luau               -> Script "GameServer"
  StarterPlayer/StarterPlayerScripts/GameClient.client.luau -> LocalScript "GameClient"
build/build_rbxlx.py                                       -> baut dist/LumberTycoon.rbxlx aus src/
dist/LumberTycoon.rbxlx                                    -> Build-Ergebnis (in .gitignore)
```

- **GameConfig** (ModuleScript): gemeinsame Daten für Server und Client – 4 Zonen, 12
  Baumarten (Name, Farben, Form, Schläge, Holz pro Schlag, Stämme, Nachwuchszeit),
  3 Upgrades, Formeln (Kosten, Kapazität, Schlagpause, Holz-Faktor, Preis pro Holz,
  Verkaufswert, `rollSpecies`) und Zahlenformat mit Tausenderpunkt.
- **WorldBuilder** (ModuleScript): baut die Welt zur Laufzeit mit `Instance.new`:
  Wiese, Camp mit Spawn, Lagerfeuer, Kisten und Begrüßungsschild; Sägewerk mit Hütte,
  Sägeblatt, Holzstapel, leuchtender Verkaufsplatte und Schild; Shop-Stand mit Dach und
  Schild; vier Zonen mit eigenem Boden, Weg, Laternen, gesperrtem Tor mit ProximityPrompt,
  Schild am Camp, Deko-Bäumen und Zonen-Deko (Blumen, Steine, Pilze, Nebelschwaden,
  Leuchtpilze, Goldklumpen); unsichtbare Grenzen um die Welt und um jede Zone; Wolken;
  Licht. Liefert die Baumstandorte an den Server. Enthält außerdem den Freischalt-Effekt.
- **TreeBuilder** (ModuleScript): baut für jeden Baum ein Modell (Stamm, Krone bzw.
  Nadelstufen, Namensschild mit Fortschrittsbalken als `BillboardGui`, ProximityPrompt),
  lässt den Baum beim Fällen per Tween umkippen und ausblenden und erzeugt die fliegenden
  Holzstücke.
- **GameServer** (Script): Remotes (`Events`, `Actions`), Leaderstats `Coins` und `Holz`,
  Bäume pflanzen und nachwachsen lassen, Schlag-Prüfung (Pause je Axt-Stufe, Entfernung,
  Zonen-Freischaltung, Rucksack voll), Stämme beim Fällen, Verkauf am Sägewerk, Upgrades,
  Zonen freischalten (Tor öffnen, Schild umschreiben), DataStore `LumberTycoon_v1`
  (Schlüssel `Player_<UserId>`) mit Fallback, Autosave alle 120 s, `BindToClose`.
- **GameClient** (LocalScript): GUI im Glas-Look (dunkle halbtransparente Panels, runde
  Ecken, feine Leuchtränder): Coins-/Holz-Panel mit Fortschrittsbalken, Zonen-Liste,
  Shop-Panel (Upgrades + Zonen), Tipp-Leiste, schwebende **„+Holz“-Popups**, Karten für
  „Baum gefällt!“ und „Verkauft!“, Toasts für Hinweise und Fehler, Soundeffekte über
  eingebaute `rbxasset://sounds/...`.
- **build/build_rbxlx.py**: erzeugt die `.rbxlx` (Roblox XML Version 4) mit allen Services
  und den Skripten, prüft XML, Services, Skripte und dass keine Geheimnisse enthalten sind.
  Die Datei beginnt direkt mit `<roblox ...>` und endet exakt mit `</roblox>` – der
  Upload-Parser der Asset-API lehnt sonst mit „Place Content Corrupted“ ab.

## Bauen und prüfen

Voraussetzungen: Python 3.9 oder neuer, keine weiteren Pakete.

```bash
python3 build/build_rbxlx.py            # erzeugt dist/LumberTycoon.rbxlx
stylua src                              # Formatierung (falls installiert)
luau-compile src/ReplicatedStorage/GameConfig.luau > /dev/null
luau-compile src/ServerScriptService/TreeBuilder.luau > /dev/null
luau-compile src/ServerScriptService/WorldBuilder.luau > /dev/null
luau-compile src/ServerScriptService/GameServer.server.luau > /dev/null
luau-compile src/StarterPlayer/StarterPlayerScripts/GameClient.client.luau > /dev/null
```

## Speichern

Gespeichert werden Coins, Upgrade-Stufen (Axt, Rucksack, Säge), freigeschaltete Zonen,
das getragene Holz, `totalFelled` und `totalSold` im DataStore `LumberTycoon_v1` unter
`Player_<UserId>`. Gespeichert wird beim Verlassen, alle 120 Sekunden und beim
Herunterfahren (`BindToClose`). Klappt DataStore nicht, läuft das Spiel mit Sitzungsdaten
weiter; die GUI zeigt dann „Speichern nicht verfügbar – Fortschritt gilt nur für diese
Sitzung“.

## Veröffentlichen (macht Tobi selbst)

Die neue Experience wird **nicht** von der API angelegt; dafür ist kein API-Key im Repo
und keiner nötig.

### Weg über den Browser (empfohlen)

1. https://create.roblox.com/dashboard/creations öffnen → **Create** → neue Experience
   anlegen (Konto toroaas).
2. Im Creator Hub die Experience öffnen → **Places** → neues Place → **Open in Studio**.
3. In Roblox Studio die Datei `dist/LumberTycoon.rbxlx` über **File → Open from File**
   öffnen (oder den Inhalt des neuen Places damit ersetzen: alles markieren, löschen,
   dann `File → Insert from File` bzw. die `.rbxlx` als Place öffnen und **File → Publish
   to Roblox** auf die neue Experience).
4. Name auf **Holzfäller-Tycoon: Chop a Tree** setzen (EN: *Lumber Tycoon: Chop a Tree*).
5. Beschreibung einfügen (Vorschlag):
   > Schnapp dir die Axt und werd zum Holzfäller-Profi!
   > • Schlage auf Bäume ein – jeder Schlag bringt Holz, und wenn der Baum fällt, gibt es extra Stämme.
   > • Verkaufe dein Holz am Sägewerk für Coins.
   > • Kauf dir eine bessere Axt, einen größeren Rucksack und eine schärfere Säge.
   > • Schalte Nadelwald, Nebelwald und Goldwald frei – dort warten riesige Bäume und viel mehr Ertrag!
   > • Dein Fortschritt wird automatisch gespeichert.
   >
   > Viel Spaß beim Holzfällen!
6. Unter **Settings → Permissions / Visibility** auf **Public** stellen (ggf. Alters-Fragebogen).
7. Kurz selbst im Client starten und prüfen: Baum schlagen, Popup „+Holz“, Baum fällt um,
   Verkauf am Sägewerk, Shop, Zone freischalten.

### Alternativ per Open-Cloud-API

Falls du doch den API-Weg nimmst: Der Key wird **nie** ins Repo geschrieben, sondern nur
als HTTP-Header `x-api-key` benutzt (`$ROBLOX_API_KEY`).

```bash
# 1) Neue Experience anlegen (Scope universe:write) – liefert universeId und rootPlaceId
curl -X POST "https://apis.roblox.com/universes/v1/universes/create" \
  -H "x-api-key: $ROBLOX_API_KEY" -H "Content-Type: application/json" \
  -d '{"templatePlaceId": 95206881, "isPublish": false}'

# 2) Place veröffentlichen (multipart)
curl -X PATCH "https://apis.roblox.com/assets/v1/assets/<placeId>" \
  -H "x-api-key: $ROBLOX_API_KEY" \
  -F 'request={"assetId":<placeId>,"assetType":"Place","published":true};type=application/json' \
  -F "fileContent=@dist/LumberTycoon.rbxlx;type=application/octet-stream"
# -> {"operationId": "..."}  danach:
curl -H "x-api-key: $ROBLOX_API_KEY" "https://apis.roblox.com/assets/v1/operations/<operationId>"
# -> "done": true, "response": { "revisionId": "...", "revisionCreateTime": "..." }
```

Name, Beschreibung und Sichtbarkeit (Public) gehen nur im Browser.

## Sicherheit

- Kein API-Key, kein Token und keine `roblox.md` im Repo (`.gitignore` schützt zusätzlich).
- Das Build-Skript bricht ab, wenn die Place-Datei `x-api-key`, `roblox_key` oder eine lange
  token-artige Zeichenkette enthält.

## Bekannte Grenzen

- Gebaut ohne Roblox Studio und ohne Roblox-Laufzeit. Geprüft: Luau-Syntax (`luau-compile`
  für alle 5 Skripte), Lint (`luau-analyze`), Formatierung (`stylua`), Rechenlogik in
  `GameConfig` (Standalone-Luau-Tests: 12 Baumarten, Kostenreihen, Kapazität, Schlagpause,
  Holz-Faktor, Stämme, Preis pro Holz, Verkaufswert, Artenauswahl, Zahlenformat → 92 Tests
  grün) und der Bau der Place-Datei (`build/build_rbxlx.py`). Ein echter Probelauf im
  Roblox-Client war hier nicht möglich.
- Soundeffekte nutzen eingebaute Roblox-Sounds (`rbxasset://sounds/...`). Falls ein Sound
  auf einem Gerät fehlt, bleibt er stumm – das Spiel läuft weiter.
- Die Axt ist nicht als Werkzeug in der Hand dargestellt; der Schlag wird über Prompt,
  Sound, fliegendes Holzstück und Baum-Balken gezeigt.
- Bäume sind in der Welt geteilt: Fällt ein Spieler einen Baum, wächst er für alle nach.
