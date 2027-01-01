"""Build into build-phone only. Nothing is signed or installed automatically."""

import hashlib
import json
import plistlib
import subprocess
import sys

from hosts import HERE, OUT, library, prepare, run, sections
from project import controller_page, generate


def digest(path):
    with path.open("rb") as file:
        return hashlib.file_digest(file, "sha256").hexdigest()


def check(app):
    info, rows = library()
    plist = plistlib.loads((app / "Info.plist").read_bytes())
    assert (
        plist["CFBundleIdentifier"] == info["bundleID"]
        and plist["NSLocalNetworkUsageDescription"]
    )
    assert {f.name for f in (app / "Frameworks").glob("DmGame*.framework")} == {
        f.name for f in rows.values()
    }
    page = controller_page().encode()
    assert (app / "Controller.html").read_bytes() == page and b"Vision Pro" not in page
    assert "LiveKitWebRTC" in run("otool", "-L", app / "DmShell")
    assert "platform IOS" in run(
        "xcrun",
        "vtool",
        "-show-build",
        app / "Frameworks/LiveKitWebRTC.framework/LiveKitWebRTC",
    )
    for tid, fw in rows.items():
        dst = app / "Frameworks" / fw.name
        binary = dst / fw.stem
        original = fw / fw.stem
        assert sections(binary) == sections(original)
        exports = run("nm", "-gU", binary)
        assert "_dm_room_source" in exports
        assert all(
            "_dm_vision_" + s in exports
            for s in ["capture", "pcm", "player"]
        )
        reference = OUT / "frameworks" / fw.name / fw.stem
        assert reference.is_file()
        assert (
            run("dwarfdump", "--uuid", binary).split()[1]
            == run("dwarfdump", "--uuid", reference).split()[1]
        )
        for file in ["game.manifest.json", "profile.tsv"]:
            assert digest(dst / file) == digest(fw / file)
        meta = json.loads((dst / "game.manifest.json").read_bytes())
        assert meta["title_id"] == tid
        assert (fw / "msl").exists() == (dst / "msl").exists()
        if (fw / "msl").exists():
            for file in (fw / "msl").rglob("*.img"):
                assert digest(file) == digest(dst / file.relative_to(fw))
        print(
            "PASS:",
            tid,
            meta["chain"],
            "packaged iOS binary, matching modules, manifest, profile, shader payloads",
        )
    print(
        "PASS: common iOS app, original bundle, host frameworks, WebRTC and iPhone guest page",
        plist["CFBundleShortVersionString"],
    )


def main():
    if not __debug__:
        raise SystemExit("Run Python without -O so build checks are enabled.")
    _, rows = library()
    OUT.mkdir(exist_ok=True)
    for tid in rows:
        prepare(tid)
    project = OUT / "project"
    generate(project, use_staged=True)
    derived = OUT / "dd"
    subprocess.run(
        [
            "xcodebuild",
            "-project",
            "DmShell.xcodeproj",
            "-scheme",
            "DmShell",
            "-configuration",
            "Release",
            "-destination",
            "generic/platform=iOS",
            "-derivedDataPath",
            derived,
            "CODE_SIGNING_ALLOWED=NO",
            "build",
        ],
        cwd=project,
        check=True,
    )
    app = derived / "Build/Products/Release-iphoneos/DmShell.app"
    check(app)
    subprocess.run([sys.executable, HERE / "Tests/localizations.py", app], check=True)
    print("Open in Xcode:", project / "DmShell.xcodeproj")


if __name__ == "__main__":
    main()
