#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
W="$PWD/../../build-vision"
F="$W/deps/LiveKitWebRTC.xcframework/macos-arm64_x86_64"
for H in "$W"/*/dm/host; do break; done
clang -fobjc-arc -I "$H" -framework Foundation Tests/RoomHost.m -o "$W/room-host-test"
"$W/room-host-test"
clang -fmodules -fobjc-arc -F "$F" -c App/RoomPeer.m -o "$W/peer.o"
for G in "$W"/*/dm/ios/tests/pad_geometry/UIKit/UIKit.h; do break; done
for profile in "$W"/frameworks/DmGame*.framework/profile.tsv; do break; done
export DM_PROFILE="$profile"
export DM_PAD_LAYOUT_PORTRAIT=3d
clang -fobjc-arc -I "$W/project" -I "$(dirname "$(dirname "$G")")" -c App/PhoneLayout.m -o "$W/layout.o"
clang -fobjc-arc -framework Foundation -framework CoreGraphics Tests/Layout.m "$W/layout.o" -o "$W/layout-test"
"$W/layout-test" "$DM_PROFILE"
swiftc -import-objc-header App/RoomPeer.h -F "$F" -Xlinker -rpath -Xlinker "$F" \
  -framework LiveKitWebRTC -framework QuartzCore -framework Metal -framework CoreVideo \
  App/Pad.swift App/RoomProtocol.swift App/RoomServer.swift "$W/peer.o" "$W/layout.o" Tests/RoomLoopback.swift -o "$W/loopback"
"$W/loopback" "$@"
