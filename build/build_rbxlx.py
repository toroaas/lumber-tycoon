#!/usr/bin/env python3
"""Baut dist/LumberTycoon.rbxlx aus den Luau-Quellen unter src/.

Das Skript erzeugt eine vollstaendige Roblox-Place-Datei (XML, Version 4) mit
allen wichtigen Services. Die Welt selbst wird zur Laufzeit von GameServer
per Instance.new gebaut, deshalb bleibt die XML klein.

Zuordnung der Quellen:
    src/ReplicatedStorage/*.luau                          -> ModuleScript in ReplicatedStorage
    src/ServerScriptService/*.server.luau                 -> Script in ServerScriptService
    src/StarterPlayer/StarterPlayerScripts/*.client.luau  -> LocalScript in StarterPlayerScripts
    (*.luau ohne .server/.client wird immer ein ModuleScript.)

Aufruf:
    python3 build/build_rbxlx.py [--out PFAD]
"""

from __future__ import annotations

import argparse
import re
import sys
import xml.etree.ElementTree as ET
from pathlib import Path
from xml.sax.saxutils import escape

ROOT = Path(__file__).resolve().parent.parent
SRC = ROOT / "src"
DEFAULT_OUT = ROOT / "dist" / "LumberTycoon.rbxlx"

# Services, die jede Roblox-Place-Datei haben sollte (Reihenfolge = XML-Reihenfolge).
SERVICE_ORDER = [
    "Workspace",
    "Lighting",
    "ReplicatedFirst",
    "ReplicatedStorage",
    "ServerScriptService",
    "ServerStorage",
    "StarterPlayer",
    "StarterGui",
    "SoundService",
    "Teams",
    "Players",
]

# Diese Zeichenketten duerfen niemals in einer veroeffentlichten Place-Datei landen.
FORBIDDEN_MARKERS = ["x-api-key", "roblox_key"]
# Lange Base64-/Token-artige Zeichenketten (z. B. ein versehentlich eingefuegter API-Key).
TOKEN_PATTERN = re.compile(r"[A-Za-z0-9+/=_-]{100,}")


class XmlBuilder:
    def __init__(self) -> None:
        self._next_ref = 0

    def ref(self) -> str:
        value = f"RBX{self._next_ref}"
        self._next_ref += 1
        return value


def cdata(text: str) -> str:
    return "<![CDATA[" + text.replace("]]>", "]]]]><![CDATA[>") + "]]>"


def script_class_and_name(path: Path) -> tuple[str, str]:
    name = path.name
    if name.endswith(".server.luau"):
        return "Script", name[: -len(".server.luau")]
    if name.endswith(".client.luau"):
        return "LocalScript", name[: -len(".client.luau")]
    if name.endswith(".luau"):
        return "ModuleScript", name[: -len(".luau")]
    raise ValueError(f"Kein Luau-Skript: {path}")


def script_item(builder: XmlBuilder, path: Path, indent: int) -> str:
    cls, name = script_class_and_name(path)
    source = path.read_text(encoding="utf-8").replace("\r\n", "\n")
    if not source.strip():
        raise ValueError(f"Leere Quelldatei: {path}")
    pad = "\t" * indent
    lines = [
        f'{pad}<Item class="{cls}" referent="{builder.ref()}">',
        f"{pad}\t<Properties>",
        f'{pad}\t\t<string name="Name">{escape(name)}</string>',
        f'{pad}\t\t<ProtectedString name="Source">{cdata(source)}</ProtectedString>',
    ]
    if cls in ("Script", "LocalScript"):
        lines.append(f'{pad}\t\t<bool name="Disabled">false</bool>')
    lines += [
        f"{pad}\t</Properties>",
        f"{pad}</Item>",
    ]
    return "\n".join(lines)


def container_children(builder: XmlBuilder, directory: Path, indent: int) -> list[str]:
    """Erzeugt XML fuer alle Ordner und Skripte in einem Verzeichnis."""
    if not directory.is_dir():
        return []
    items: list[str] = []
    entries = sorted(directory.iterdir(), key=lambda p: (p.is_file(), p.name.lower()))
    for entry in entries:
        if entry.is_dir():
            pad = "\t" * indent
            children = container_children(builder, entry, indent + 1)
            lines = [
                f'{pad}<Item class="Folder" referent="{builder.ref()}">',
                f"{pad}\t<Properties>",
                f'{pad}\t\t<string name="Name">{escape(entry.name)}</string>',
                f"{pad}\t</Properties>",
                *children,
                f"{pad}</Item>",
            ]
            items.append("\n".join(lines))
        elif entry.suffix == ".luau":
            items.append(script_item(builder, entry, indent))
    return items


def service_item(
    builder: XmlBuilder,
    cls: str,
    props: list[str] | None = None,
    children: list[str] | None = None,
) -> str:
    lines = [
        f'\t<Item class="{cls}" referent="{builder.ref()}">',
        "\t\t<Properties>",
        f'\t\t\t<string name="Name">{cls}</string>',
        *(props or []),
        "\t\t</Properties>",
        *(children or []),
        "\t</Item>",
    ]
    return "\n".join(lines)


def color3(name: str, r: int, g: int, b: int) -> str:
    return (
        f'\t\t\t<Color3 name="{name}">'
        f"<R>{r / 255:.6f}</R><G>{g / 255:.6f}</G><B>{b / 255:.6f}</B>"
        "</Color3>"
    )


def lighting_props() -> list[str]:
    return [
        color3("Ambient", 120, 120, 140),
        '\t\t\t<bool name="GlobalShadows">true</bool>',
        '\t\t\t<float name="Brightness">2.4</float>',
        '\t\t\t<float name="ClockTime">13.5</float>',
        '\t\t\t<float name="EnvironmentDiffuseScale">0.6</float>',
        '\t\t\t<float name="EnvironmentSpecularScale">0.6</float>',
        color3("FogColor", 190, 225, 255),
        '\t\t\t<float name="FogEnd">800</float>',
        '\t\t\t<float name="FogStart">300</float>',
        '\t\t\t<float name="GeographicLatitude">35</float>',
        color3("OutdoorAmbient", 175, 175, 195),
        '\t\t\t<float name="ShadowSoftness">0.3</float>',
    ]


def build_document() -> str:
    builder = XmlBuilder()
    services: list[str] = []

    for service in SERVICE_ORDER:
        if service == "Lighting":
            services.append(service_item(builder, service, lighting_props()))
        elif service == "ReplicatedStorage":
            children = container_children(builder, SRC / "ReplicatedStorage", 2)
            services.append(service_item(builder, service, children=children))
        elif service == "ServerScriptService":
            children = container_children(builder, SRC / "ServerScriptService", 2)
            services.append(service_item(builder, service, children=children))
        elif service == "StarterPlayer":
            scripts = container_children(builder, SRC / "StarterPlayer" / "StarterPlayerScripts", 3)
            scripts_container = service_item(builder, "StarterPlayerScripts", children=scripts)
            character_scripts = service_item(builder, "StarterCharacterScripts")
            services.append(
                service_item(builder, service, children=[scripts_container, character_scripts])
            )
        else:
            services.append(service_item(builder, service))

    # Wichtig: Die Datei beginnt direkt mit <roblox ...> (keine XML-Declaration)
    # und endet exakt mit </roblox> (kein Zeilenumbruch danach). Der Upload-Parser
    # der Roblox-Asset-API lehnt sonst die Place-Datei als "Place Content Corrupted" ab.
    header = [
        '<roblox xmlns:xmime="http://www.w3.org/2005/05/xmlmime"'
        ' xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance"'
        ' xsi:noNamespaceSchemaLocation="http://www.roblox.com/roblox.xsd" version="4">',
        '\t<Meta name="ExplicitAutoJoints">true</Meta>',
        "\t<External>null</External>",
        "\t<External>nil</External>",
    ]
    footer = ["</roblox>"]
    return "\n".join(header + services + footer)


def validate(document: str) -> dict:
    root = ET.fromstring(document)
    if root.tag != "roblox" or root.attrib.get("version") != "4":
        raise ValueError("Wurzel-Element ist kein Roblox-XML Version 4")

    top_items = root.findall("Item")
    services = [item.attrib.get("class") for item in top_items]
    missing = [name for name in SERVICE_ORDER if name not in services]
    if missing:
        raise ValueError(f"Fehlende Services: {missing}")

    refs = [item.attrib.get("referent") for item in root.iter("Item")]
    if len(refs) != len(set(refs)):
        raise ValueError("Doppelte Referenten in der XML")

    scripts = []
    for item in root.iter("Item"):
        cls = item.attrib.get("class")
        if cls not in ("Script", "LocalScript", "ModuleScript"):
            continue
        props = item.find("Properties")
        name = props.findtext("string[@name='Name']")
        source = props.findtext("ProtectedString[@name='Source']") or ""
        path = get_service_path(root, item)
        if not source.strip():
            raise ValueError(f"Skript ohne Quelltext: {path}")
        scripts.append({"class": cls, "path": f"{path}/{name}", "chars": len(source)})

    if not scripts:
        raise ValueError("Keine Skripte in der Place-Datei")

    for marker in FORBIDDEN_MARKERS:
        if marker in document:
            raise ValueError(f"Verbotene Zeichenkette in der Place-Datei gefunden: {marker}")
    if TOKEN_PATTERN.search(document):
        raise ValueError("Token-artige Zeichenkette in der Place-Datei gefunden")

    return {"services": services, "scripts": scripts, "items": len(refs)}


def get_service_path(root: ET.Element, target: ET.Element) -> str:
    """Baut einen lesbaren Pfad wie StarterPlayer/StarterPlayerScripts."""
    path_parts: list[str] = []

    def walk(item: ET.Element, trail: list[str]) -> bool:
        name = item.findtext("Properties/string[@name='Name']") or item.attrib.get("class", "?")
        current = trail + [name]
        if item is target:
            path_parts.extend(current[:-1])
            return True
        for child in item.findall("Item"):
            if walk(child, current):
                return True
        return False

    for top in root.findall("Item"):
        if walk(top, []):
            break
    return "/".join(path_parts)


def main() -> int:
    parser = argparse.ArgumentParser(description="Baut die Roblox-Place-Datei (.rbxlx).")
    parser.add_argument("--out", type=Path, default=DEFAULT_OUT, help="Zielpfad der .rbxlx")
    args = parser.parse_args()

    document = build_document()
    info = validate(document)

    out_path: Path = args.out
    out_path.parent.mkdir(parents=True, exist_ok=True)
    out_path.write_bytes(document.encode("utf-8"))

    raw = out_path.read_bytes()
    if not raw.startswith(b"<roblox ") or not raw.endswith(b"</roblox>"):
        raise ValueError("Place-Datei muss mit <roblox beginnen und mit </roblox> enden")

    print(f"Place-Datei geschrieben: {out_path}")
    print(f"Groesse: {len(document.encode('utf-8'))} Bytes, {info['items']} Items")
    print(f"Services: {', '.join(info['services'])}")
    for script in info["scripts"]:
        print(f"  {script['class']:<13} {script['path']} ({script['chars']} Zeichen)")
    print("Validierung: OK (XML wohlgeformt, alle Services vorhanden, keine Geheimnisse)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
