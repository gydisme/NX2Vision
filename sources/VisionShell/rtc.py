"""Fetch the pinned upstream XCFramework, checking SwiftPM's release digest before extraction."""
import hashlib, subprocess
from pathlib import Path

VERSION = '150.7871.10'
DIGEST = '8a521ec9ce843b143310c92260077717d3ddb4df82c21f3d99da92c455b7dd60'
URL = f'https://github.com/livekit/webrtc-xcframework/releases/download/{VERSION}/LiveKitWebRTC.xcframework.zip'

def framework(out):
    deps = out/'deps'
    deps.mkdir(exist_ok=True)
    root = deps/'LiveKitWebRTC.xcframework'
    stamp = deps/'rtc.version'
    platforms = ['xros-arm64','xros-arm64-simulator','macos-arm64_x86_64']
    if stamp.exists() and stamp.read_text() == DIGEST and all(
        (root/p/'LiveKitWebRTC.framework/LiveKitWebRTC').exists() for p in platforms):
        return root
    archive = deps/'rtc.zip'
    if not archive.exists():
        temp = deps/'rtc.partial'
        subprocess.run(['curl','--fail','--location','--retry','2','--silent','--show-error',URL,'-o',temp],check=True)
        temp.replace(archive)
    with archive.open('rb') as f:
        if hashlib.file_digest(f,'sha256').hexdigest() != DIGEST:
            raise ValueError('Mismatched LiveKitWebRTC download. Remove build-vision/deps/rtc.zip and retry.')
    subprocess.run(['unzip','-qo',archive,'*/Info.plist',*[f'*/{p}/LiveKitWebRTC.framework/*' for p in platforms],
                    '-d',deps],check=True)
    stamp.write_text(DIGEST)
    return root
