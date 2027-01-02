#!/bin/sh
set -eu
cd "$(dirname "$0")/../../.."
O="$PWD/build-phone"
V="$PWD/sources/VisionShell"
P="$O/project/RoomShell"
F="${RTC_MAC:-$PWD/build-vision/deps/LiveKitWebRTC.xcframework/macos-arm64_x86_64}"
if [ ! -d "$F/LiveKitWebRTC.framework" ]; then
  echo "Set RTC_MAC to the macos-arm64_x86_64 directory of the pinned LiveKitWebRTC XCFramework." >&2
  exit 1
fi
for G in "$O"/*/dm/ios/tests/pad_geometry/UIKit/UIKit.h; do break; done
for profile in "$O"/frameworks/DmGame*.framework/profile.tsv; do break; done
export DM_PROFILE="${DM_PROFILE:-$profile}"
export DM_PAD_LAYOUT_PORTRAIT=3d
test -f "$P/Controller.html" && test -f "$DM_PROFILE" || exit 1
mkdir -p "$O/test-room"
cd "$O/test-room"
test -e App || ln -s "$P" App
clang -fmodules -fobjc-arc -F "$F" -c App/RoomPeer.m -o peer.o
clang -fobjc-arc -I App -I "${PAD_STUBS:-$(dirname "$(dirname "$G")")}" -c App/PhoneLayout.m -o layout.o
clang -fobjc-arc -framework Foundation -framework CoreGraphics "$V/Tests/Layout.m" layout.o -o layout-test
./layout-test "$DM_PROFILE"
swiftc -import-objc-header App/RoomPeer.h -F "$F" -Xlinker -rpath -Xlinker "$F" \
  -framework AudioToolbox -framework LiveKitWebRTC -framework QuartzCore -framework Metal -framework CoreVideo \
  App/Pad.swift App/RoomProtocol.swift App/RoomServer.swift peer.o layout.o "$V/Tests/RoomLoopback.swift" -o loopback
./loopback --lan
./loopback --lan --portrait
