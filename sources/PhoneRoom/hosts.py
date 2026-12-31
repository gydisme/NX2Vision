"""Port the LAN hooks to the matching iOS hosts, leaving the shared engines intact."""

import json
import os
import shutil
import subprocess
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
V = HERE.parent / "VisionShell"
sys.path.insert(1, str(V))
from framework import SHELL, SUPPORT, embed, run, selected
from port import host, insert, replace_one
from verify import sections

OUT = ROOT / "build-phone"


def library():
    info = json.loads((SHELL / "shell.json").read_text())
    rows = selected()
    if not rows or {g["titleID"]: Path(g["framework"]) for g in info["games"]} != rows:
        raise ValueError("Shell library and project do not match")
    for tid, path in rows.items():
        if len(tid) != 16 or any(c not in "0123456789ABCDEF" for c in tid):
            raise ValueError(f"Invalid title ID: {tid}")
        if path.name != f"DmGame{tid}.framework":
            raise ValueError(f"Unexpected framework name for {tid}")
    return info, rows


def hooks(engine, tid):
    pad = Path("Sources/DmGamepad.m")
    s = (engine / "dm/ios" / pad).read_text()
    s = insert(
        s,
        "static pad_slots g_slots;",
        "static char remoteOwner;\nstatic uint64_t remoteButtons;\n",
    )
    s = replace_one(
        s,
        "return waiting || pad_slot_mask(&g_slots) != 0;",
        "return waiting || (pad_slot_mask(&g_slots) & (g_slots.owner[1] == &remoteOwner ? ~2u : ~0u)) != 0;",
    )
    s = replace_one(
        s,
        "*a = *b = 0;",
        "*a = !!(remoteButtons & DM_BTN_A); *b = !!(remoteButtons & DM_BTN_B);",
    )
    s = replace_one(
        s,
        "static void pads_release(void) {",
        """static void pads_release(void) {
    if (g_slots.owner[1] == &remoteOwner) { remoteButtons = 0; dm_pad_set_player(1, 0, 0, 0, 0, 0); }""",
    )
    s += """
static int vision_unavailable(void) {
    if (!g_view.window || g_s2_off || front_ios_quit_blocks_input()) return 1;
    UIViewController *panel = g_view.window.rootViewController.presentedViewController;
    return panel && panel.viewIfLoaded.window && !panel.isBeingDismissed;
}
"""
    remote = host("RoomPad")
    # Rhythm Heaven's multiplayer menu expects No.1, not Handheld.
    # Use the engine's TV transition, restoring the old mode on disconnect.
    if tid == "0100D9F01D474000":
        remote = "void dm_set_opmode(int);\nstatic int roomDocked;\n" + remote
        remote = replace_one(
            remote,
            "        dm_room_guest(1);",
            """        if (dm_opmode() == 0) {
            roomDocked = 1; dm_set_opmode(1); dm_gamepad_opmode_changed();
        }
        dm_room_guest(1);""",
        )
        remote = replace_one(
            remote,
            "            dm_room_guest(0);",
            """            dm_room_guest(0);
            if (roomDocked) { roomDocked = 0; dm_set_opmode(0); dm_gamepad_opmode_changed(); }""",
        )
    pad.write_text(s + remote)
    hid = Path("../host/hle_hid.c")
    s = (engine / "dm/host/hle_hid.c").read_text()
    s = replace_one(
        s,
        "static uint32_t merged_players(void) {",
        "static uint32_t physical_merge(void) {",
    )
    hid.write_text(
        insert(
            s,
            "static uint32_t pad_sources(int p) {",
            """
static _Atomic int guestConnected;
void dm_room_guest(int on) { atomic_store(&guestConnected, on); }
int dm_room_supports_guest(void) { return reported(1); }
static uint32_t merged_players(void) {
    return physical_merge() & (atomic_load(&guestConnected) ? ~2u : ~0u);
}
""",
        )
    )
    s = (engine / "dm/host/hle_audio.c").read_text()
    s = insert(s, "static OSStatus au_render(", host("RoomAudio"))
    s = insert(
        s,
        "    return noErr;\n}\n// A route check",
        """
    if (a->dev_ch > 0)
        room_audio(bl->mBuffers[0].mData, bl->mBuffers[0].mDataByteSize/(sizeof(int16_t)*a->dev_ch), a->dev_ch);
""",
    )
    Path("../host/hle_audio.c").write_text(s)
    s = (engine / "dm/gfx/nvn/nvn_mtl.m").read_text()
    s = insert(
        s, "// The present's picture drawn into an offscreen texture", host("RoomFrame")
    )
    s = insert(
        s,
        "    int fx_kind = kind == PRESENT_METALFX;",
        "    RoomDone sharedPicture = room_encode(cb, show, crop);\n",
    )
    s = insert(
        s,
        "        present_completed(ticket, alloc_i, f, fx_kind, pq_ev, pin_serial);",
        "        if (sharedPicture) sharedPicture(!f.error);\n",
    )
    Path("../gfx/nvn/nvn_mtl.m").write_text(s)


def prepare(tid):
    lib, rows = library()
    fw = rows[tid]
    info = json.loads((fw / "game.manifest.json").read_text())
    name = info["framework_executable"]
    assert fw.name == name + ".framework" == "DmGame" + tid + ".framework"
    assert (info["title_id"], info["loader"], info["gfx_api"]) == (tid, "FH", "nvn")
    engines = [
        e
        for e in (SHELL.parent / "engine").iterdir()
        if (e / "dm/gfx/nvn/dmsh_chain.h").is_file()
        and '"' + info["chain"][2:] + '"' in (e / "dm/gfx/nvn/dmsh_chain.h").read_text()
    ]
    if len(engines) != 1:
        raise ValueError(
            f"Expected one installed engine matching {info['chain']} for {tid}"
        )
    engine = engines[0]
    seed = SUPPORT / "nxnative/build-seeds" / tid
    meta = json.loads((seed / "seed.json").read_text())
    assert (meta["title_id"], meta["pkg_ver"], "b-" + meta["chain"]) == (
        tid,
        info["package_version"],
        info["chain"],
    )
    base = OUT / tid
    if base.is_symlink():
        raise ValueError("Build directory must not be a symbolic link")
    if not base.exists():
        run("cp", "-cR", engine, base)
    assert (base / ".engine-id").read_bytes() == (engine / ".engine-id").read_bytes()
    if (
        meta["profile_kind"] in ("provisional", "derived")
        and (seed / "profile" / tid).is_dir()
    ):
        shutil.copytree(
            seed / "profile" / tid, base / "dm/games" / tid, dirs_exist_ok=True
        )
    os.chdir(base / "dm/ios")
    hooks(engine, tid)
    os.environ.update(
        GAME=tid,
        DM_GAME=tid,
        DM_BUNDLE_ID=lib["bundleID"],
        DM_DISPLAY_NAME=info["name"],
        DM_APP_VERSION=info["display_version"],
        DM_SCHEME_NAME=name,
        DM_TEAM_ID=lib["team"],
    )
    gen = Path("Gen")
    if gen.exists():
        shutil.rmtree(gen)
    (gen / "framework").mkdir(parents=True)
    for res in ["dm", "profile.tsv", "game.manifest.json"]:
        run("cp", "-cR", fw / res, gen / "framework" / res)
    config = run(sys.executable, "tools/gen_build.py", "../host", "Gen").replace(
        "HEADER_SEARCH_PATHS = ", 'HEADER_SEARCH_PATHS = "$(SRCROOT)/Sources" '
    )
    flags = embed(fw / name, info)
    tag = run(
        sys.executable,
        "tools/gen_objc_namespace.py",
        "--print-tag",
        "--game",
        tid,
        "--framework-name",
        name,
        "--header",
        "Gen/framework/objc_namespace.h",
        "--exports",
        "Gen/framework/exported_symbols.txt",
        "../host",
        "../gfx",
        "Sources",
        "framework",
    )
    with (gen / "framework/exported_symbols.txt").open("a") as f:
        f.write("\n_dm_vision_player\n_dm_vision_pcm\n_dm_vision_capture\n")
    (gen / "dm.xcconfig").write_text(
        config
        + "\nOTHER_LDFLAGS = $(inherited) $(DM_FRAMEWORKS) "
        + flags
        + "\nDM_NS_TAG = "
        + tag
        + "\n"
    )
    yml = Path("project-framework.yml").read_text()
    target = yml[yml.index("  DmShellGame:") : yml.index("\nschemes:")]
    target = target.replace("PRODUCT_NAME: DmGame", "PRODUCT_NAME: " + name).replace(
        ".DmGame\n", "." + name + "\n"
    )
    Path("room.yml").write_text(
        'name: Game\noptions:\n  deploymentTarget:\n    iOS: "26.0"\ntargets:\n'
        + target
    )
    run("xcodegen", "generate", "-s", "room.yml")
    print(
        tid,
        info["display_version"],
        info["package_version"],
        info["chain"],
        engine.name,
        flush=True,
    )
    log = OUT / (tid + ".log")
    with log.open("w") as f:
        subprocess.run(
            [
                "xcodebuild",
                "-project",
                "Game.xcodeproj",
                "-target",
                "DmShellGame",
                "-sdk",
                "iphoneos",
                "-configuration",
                "Release",
                "CODE_SIGNING_ALLOWED=NO",
                "-jobs",
                "7",
            ],
            stdout=f,
            stderr=subprocess.STDOUT,
            check=True,
        )
    binary = Path("build/Release-iphoneos") / fw.name / name
    assert "platform IOS" in run("xcrun", "vtool", "-show-build", binary)
    syms = run("nm", "-gU", binary)
    assert all("_dm_vision_" + s in syms for s in ["capture", "pcm", "player"])
    a, b = sections(fw / name), sections(binary)
    assert len(a) >= len(info["modules"]) * 3 and a == b
    dest = OUT / "frameworks" / fw.name
    dest.parent.mkdir(exist_ok=True)
    if dest.exists():
        shutil.rmtree(dest)
    run("cp", "-cR", fw, dest)
    shutil.copy2(binary, dest / name)
    if (dest / "_CodeSignature").is_dir():
        shutil.rmtree(dest / "_CodeSignature")
    print(
        "PASS:",
        tid,
        len(a),
        "identical game sections, native iOS room exports",
        flush=True,
    )


if __name__ == "__main__":
    OUT.mkdir(exist_ok=True)
    for tid in sys.argv[1:] or library()[1]:
        prepare(tid)
