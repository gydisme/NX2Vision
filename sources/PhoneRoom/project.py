"""Generate the iOS project without mutating the signed Mac application."""

import hashlib
import os
import plistlib
import re
import shutil

from hosts import HERE, OUT, ROOT, SHELL, V, library, run
from port import replace_one


def limit_slices(root, arch):
    plist = root / "Info.plist"
    spec = plistlib.loads(plist.read_bytes())
    spec["AvailableLibraries"] = [
        item for item in spec["AvailableLibraries"] if item["LibraryIdentifier"] in arch
    ]
    assert len(spec["AvailableLibraries"]) == len(arch)
    for item in spec["AvailableLibraries"]:
        item.pop("DebugSymbolsPath", None)
    data = plistlib.dumps(spec)
    if data != plist.read_bytes():
        plist.write_bytes(data)
    return root


def ios_rtc():
    import rtc  # hosts adds the shared VisionShell modules to the import path.

    deps = OUT / "deps"
    deps.mkdir(exist_ok=True)
    root = deps / "LiveKitWebRTC.xcframework"
    stamp = deps / "rtc.version"
    arch = ["ios-arm64", "ios-arm64_x86_64-simulator"]
    if (
        stamp.exists()
        and stamp.read_text() == rtc.DIGEST
        and all(
            (root / p / "LiveKitWebRTC.framework/LiveKitWebRTC").is_file() for p in arch
        )
    ):
        return limit_slices(root, arch)
    archive = deps / "rtc.zip"
    run(
        "curl",
        "--fail",
        "--location",
        "--retry",
        "2",
        "--silent",
        "--show-error",
        rtc.URL,
        "-o",
        archive,
    )
    with archive.open("rb") as f:
        if hashlib.file_digest(f, "sha256").hexdigest() != rtc.DIGEST:
            raise ValueError("LiveKitWebRTC archive digest mismatch")
    run(
        "unzip",
        "-qo",
        archive,
        "LiveKitWebRTC.xcframework/Info.plist",
        *[f"*/{p}/LiveKitWebRTC.framework/*" for p in arch],
        "-d",
        deps,
    )
    stamp.write_text(rtc.DIGEST)
    archive.unlink()
    return limit_slices(root, arch)


P = SHELL / "project"


def shell(source):
    s = '#import "PhoneBridge.h"\n' + source.read_text()
    s = replace_one(
        s, "    g_present = present;", "    PhoneRoomLoad(h);\n    g_present = present;"
    )
    s = replace_one(
        s,
        "    shell_arm_picture_stretch(window);",
        "    shell_arm_picture_stretch(window);\n    [PhoneRoomHost installIn:window];",
    )
    s = replace_one(
        s,
        "        shell_disarm_picture_stretch();",
        """        [PhoneRoomHost returnToLibrary];
        PhoneRoomUnload();
        shell_disarm_picture_stretch();""",
    )
    s = replace_one(
        s,
        "g_app_resigned = 1; if (g_boot_ok)",
        "[PhoneRoomHost active:NO]; g_app_resigned = 1; if (g_boot_ok)",
    )
    s = replace_one(
        s,
        "g_app_bg = 1; if (g_boot_ok)",
        "[PhoneRoomHost background]; g_app_bg = 1; if (g_boot_ok)",
    )
    s = replace_one(
        s,
        "g_app_resigned = 0; if (g_boot_ok)",
        "[PhoneRoomHost active:YES]; g_app_resigned = 0; if (g_boot_ok)",
    )
    s = replace_one(
        s, "static int is_physical_pad(GCController *c) {",
        (V / "Host/RoomControllerProfile.inc").read_text() + "static int is_physical_pad(GCController *c) {",
    )
    s = replace_one(
        s, "return c && (c.extendedGamepad != nil || c.microGamepad != nil);",
        """if (c.extendedGamepad || c.microGamepad) return YES;
    NSString *category = roomCategory(c);
    return ([category isEqualToString:@"Nintendo Switch Joy-Con (L)"] ||
            [category isEqualToString:@"Nintendo Switch Joy-Con (R)"]) && roomHasControls(c.input);""",
    )
    return s


def controller_page():
    page = (V / "App/Controller.html").read_text()
    return page.replace("Vision Pro", "主機").replace("NX2Vision", "NX2Apple")


def generate(dest, use_staged=False):
    info, rows = library()
    if dest != P:
        dest.mkdir(exist_ok=True, parents=True)
        for name in ["Gen", "frameworks.txt", ".shell-stamp.json"]:
            if not (dest / name).exists():
                run("cp", "-cR", P / name, dest / name)
    package = (P / "frontend-ios").resolve()
    old = plistlib.loads((dest / "Gen/Info.plist").read_bytes())
    assert old.get("CFBundleIdentifier") in (
        info["bundleID"],
        "$(PRODUCT_BUNDLE_IDENTIFIER)",
    )
    env = {
        "DM_BUNDLE_ID": info["bundleID"],
        "DM_TEAM_ID": info["team"],
        "DM_SHELL_NAME": old["CFBundleDisplayName"],
        "DM_APP_VERSION": old["CFBundleShortVersionString"],
        "DM_SHELL_PACKAGE": str(package),
    }
    app = plistlib.loads((package.parents[1] / "Info.plist").read_bytes())
    env["DM_APP_VERSION"] = app["CFBundleShortVersionString"]
    os.environ.update(env)
    rtcpath = ios_rtc()
    assert (rtcpath / "ios-arm64/LiveKitWebRTC.framework/LiveKitWebRTC").is_file()
    local = dest / "RoomShell"
    local.mkdir(exist_ok=True)
    shutil.copytree(package / "Shell/App", local, dirs_exist_ok=True)
    # NX2Apple #2022. Only backport to the exact vulnerable shell header.
    snapshot = local / "SegSnap.h"
    if hashlib.sha256(snapshot.read_bytes()).hexdigest() == "eb3f4acda36d8fee9d25d5956c825d9b9c0718006d355ab5160a242fb6cf5d9b":
        shutil.copy2(ROOT / "frontend-ios/Shell/App/SegSnap.h", snapshot)
    (local / "ShellMain.m").write_text(shell(package / "Shell/App/ShellMain.m"))
    with (local / "Shell-Bridging-Header.h").open("a") as f:
        f.write('\n#import "PhoneBridge.h"\n')
    shutil.copytree(HERE / "App", local, dirs_exist_ok=True)
    for name in [
        "Room.swift",
        "Seats.swift",
        "RoomServer.swift",
        "RoomProtocol.swift",
        "Pad.swift",
        "RoomPeer.h",
        "RoomMedia.h",
        "RoomEncoder.h",
        "RoomPeer.m",
        "PhoneLayout.h",
        "PhoneLayout.m",
    ]:
        shutil.copy2(V / "App" / name, local / name)
    (local / "Controller.html").write_text(controller_page())
    for name in ["DmLayout.h", "DmPadGeometry.h"]:
        header = OUT / next(iter(rows)) / "dm/ios/Sources" / name
        if header.exists():
            shutil.copy2(header, local / name)
        elif not (local / name).is_file():
            raise FileNotFoundError(header)
    template = (P / "project.yml").read_text()
    if "      - path: RoomShell " not in template:
        template = replace_one(
            template, "      - path: Shell ", "      - path: RoomShell "
        )
        template = replace_one(
            template,
            "      SWIFT_OBJC_BRIDGING_HEADER: Shell/",
            "      SWIFT_OBJC_BRIDGING_HEADER: RoomShell/",
        )
        template = replace_one(
            template,
            "    dependencies:\n",
            '    dependencies:\n      - framework: "'
            + str(rtcpath)
            + '"\n        embed: true\n        codeSign: true\n',
        )
        template = re.sub(
            "(?m)^        NSLocalNetworkUsageDescription: .*$",
            '        NSLocalNetworkUsageDescription: "Share gameplay and audio with other players on your Wi-Fi network."',
            template,
        )
    else:
        # A developer may already have generated a local RoomShell project.
        template = re.sub(
            r'(?m)^      - framework: ".*?/LiveKitWebRTC.xcframework"$',
            lambda _: f'      - framework: "{rtcpath}"',
            template,
        )
    for path in rows.values():
        assert str(path) in template
        if use_staged:
            template = template.replace(str(path), str(OUT / "frameworks" / path.name))
    (dest / "project.yml").write_text(template)
    os.chdir(dest)
    run("xcodegen", "generate", "-q")
    plist = dest / "Gen/Info.plist"
    data = plistlib.loads(plist.read_bytes())
    for key in ["DMChain", "DMCommit"]:
        if key in old:
            data[key] = old[key]
    plist.write_bytes(plistlib.dumps(data))
    pbx = (dest / "DmShell.xcodeproj/project.pbxproj").read_text()
    assert env["DM_BUNDLE_ID"] in pbx and env["DM_TEAM_ID"] in pbx
    print(
        "PASS: generated",
        dest.name,
        "iOS shell",
        env["DM_APP_VERSION"],
        len(rows),
        "games, original signing identity",
    )


if __name__ == "__main__":
    generate(OUT / "project", use_staged=True)
