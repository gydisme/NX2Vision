"""Verify key coverage against both the menu code and the upstream host catalog."""

import json
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
APP = ROOT / "sources/PhoneRoom/App"
SHARED = ROOT / "sources/VisionShell/App"
HOST = ROOT / "frontend-ios/Sources/ShellHost/Resources/Localizable.xcstrings"


def check(folder):
    sources = [
        APP / "PhoneRoomHost.swift",
        SHARED / "Room.swift",
        SHARED / "Seats.swift",
        SHARED / "RoomServer.swift",
    ]
    keys = {
        key
        for source in sources
        for key in re.findall(r'(?:menuText|roomText)\("([^"]+)"', source.read_text())
    }
    catalog = json.loads(HOST.read_bytes())
    languages = set(catalog["strings"]["Take Screenshot"]["localizations"])
    tables = {p.parent.stem: p for p in folder.glob("*.lproj/RoomMenu.strings")}
    if set(tables) != languages:
        raise ValueError(f"Host and room languages differ: {set(tables) ^ languages}")
    for lang, path in tables.items():
        data = json.loads(
            subprocess.check_output(["plutil", "-convert", "json", "-o", "-", path])
        )
        if set(data) != keys or not all(value.strip() for value in data.values()):
            raise ValueError(
                f"{lang}: empty or unmatched string keys {keys ^ set(data)}"
            )
        if lang == "en" and any(key != value for key, value in data.items()):
            raise ValueError("English must match the fallback text")
    print(
        f"PASS: {len(keys)} room strings in {len(languages)} host languages ({folder.name})"
    )


if __name__ == "__main__":
    check(APP)
    for arg in sys.argv[1:]:
        check(Path(arg))
