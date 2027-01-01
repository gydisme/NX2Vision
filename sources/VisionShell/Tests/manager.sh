#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
dir=$(mktemp -d)
trap 'rm -r "$dir"' EXIT
sed '/^import SwiftUI/d; /^struct SharedInvite/,$d' App/Room.swift >"$dir/Model.swift"
cat Tests/Manager.swift >>"$dir/Model.swift"
swiftc -parse-as-library App/Pad.swift App/RoomProtocol.swift "$dir/Model.swift" -o "$dir/check"
"$dir/check"
