#!/usr/bin/env python3
from framework import *
import argparse, plistlib
from datetime import datetime, timezone
from shaders import shaders

LAUNCHER = ROOT
FRONT = LAUNCHER/'frontend-ios'
PROJECT = OUT/'project'

def stage(tid):
    dm = OUT/tid/'dm'
    name = 'DmGame'+tid+'.framework'
    product = dm/'ios/build/Release-xros'/name
    info = json.loads((product/'game.manifest.json').read_text())
    chain = 'b-'+run(sys.executable,dm/'gfx/tools/dmsh_chain.py')
    image = OUT/tid/'shader/vision'/(chain+'.img')
    if not image.exists() or info['title_id'] != tid: raise ValueError('Missing vision shader image or mismatched game')
    fw = OUT/'frameworks'/name
    fw.parent.mkdir(exist_ok=True)
    if fw.exists(): shutil.rmtree(fw)
    subprocess.run(['cp','-cR',product,fw],check=True)
    (fw/'msl').mkdir(exist_ok=True)
    subprocess.run(['cp','-c',image,fw/'msl'/image.name],check=True)
    for filename in ['c1_full.tsv','cb_extent.tsv']:
        table = dm/'games'/tid/filename
        if chain not in table.open().readline(): raise ValueError('Mismatched table: '+filename)
        shutil.copyfile(table,fw/'dm'/filename)
    for filename in ['icon.png','AppIcon.png','banner.jpg']:
        if (selected()[tid]/filename).is_file(): shutil.copyfile(selected()[tid]/filename,fw/filename)
    info['chain'] = chain
    info['built_at'] = datetime.now(timezone.utc).strftime('%Y-%m-%dT%H:%M:%SZ')
    (fw/'game.manifest.json').write_text(json.dumps(info,indent=2,ensure_ascii=False)+'\n')
    return fw

def icons():
    # Reuse the existing vector artwork as separate visionOS icon layers.
    assets = Path('Assets.xcassets')
    stack = assets/'AppIcon.solidimagestack'
    info = dict(author='xcode',version=1)
    def metadata(path, **fields):
        path.mkdir(exist_ok=True,parents=True)
        (path/'Contents.json').write_text(json.dumps(dict(info=info, **fields)))
    metadata(assets)
    layers = []
    for name in ['nx','bar','background']:
        layer = stack/(name+'.solidimagestacklayer')
        layers.append(dict(filename=layer.name))
        metadata(layer)
        images = layer/'Content.imageset'
        metadata(images,images=[dict(filename=name+'.png',idiom='vision',scale='2x')])
        svg = images/(name+'.svg')
        if name == 'background':
            svg.write_text('<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024"><rect width="1024" height="1024" fill="#151515"/></svg>')
        else:
            shutil.copyfile(FRONT/'AppIcon.icon/Assets'/svg.name,svg)
        run('sips','-s','format','png',svg,'--out',svg.with_suffix('.png'))
        svg.unlink()
    metadata(stack,layers=layers)

def project(games):
    PROJECT.mkdir(exist_ok=True)
    os.chdir(PROJECT)
    icons()
    if not Path('App').exists(): Path('App').symlink_to(Path(__file__).resolve().parent/'App')
    for file in ['ShellGlue.h','SegSnap.h']:
        shutil.copyfile(FRONT/'Shell/App'/file, file)
    # Use the exact same placement and fitting rules as the bundled game hosts.
    for name in ['DmLayout.h','DmPadGeometry.h']:
        headers = {(OUT/fw.stem[6:]/'dm/ios/Sources'/name).read_bytes() for fw in games}
        if len(headers) != 1: raise ValueError('Game hosts disagree on '+name)
        Path(name).write_bytes(headers.pop())
    # The data index and its split-file search are iOS library features. Only import the identity readers.
    identity = (FRONT/'Sources/ShellHost/RomfsIdentity.swift').read_text()
    Path('Identity.swift').write_text('import Foundation\nimport Darwin\n'+identity[identity.index('public struct RomfsTrailer'):identity.index('/// The `*.img` files under')])
    if not Path('dm').exists(): subprocess.run(['cp','-cR',SHELL/'project/Gen/dm','dm'],check=True)
    entitlement = 'com.apple.developer.kernel.increased-memory-limit'
    shared = plistlib.loads((SHELL/'project/Gen/DmShell.entitlements').read_bytes())
    Path('Vision.entitlements').write_bytes(plistlib.dumps({entitlement:True} if shared.get(entitlement) else {}))
    pbx = (SHELL/'project/DmShell.xcodeproj/project.pbxproj').read_text()
    def setting(key):
        return re.search(r'\b'+key+r' = ([^;]+);',pbx)[1].strip('"')
    version = re.search(r'appVersion = "([\d.]+)"',(LAUNCHER/'frontend/Sources/NXModel/AppUpdateStore.swift').read_text())[1]
    deps = [dict(framework=str(fw),embed=True,link=False,codeSign=True) for fw in games]
    from rtc import framework
    deps.append(dict(framework=str(framework(OUT)),embed=True,codeSign=True))
    props = dict(CFBundleDisplayName='NX2Vision',CFBundleShortVersionString=version,CFBundleVersion=version,
        UIApplicationSceneManifest={'UIApplicationSupportsMultipleScenes':True},
        UIFileSharingEnabled=True,LSSupportsOpeningDocumentsInPlace=True,
        NSBluetoothAlwaysUsageDescription='連接遊戲控制器。',NSPhotoLibraryAddUsageDescription='儲存遊戲截圖。',
        NSLocalNetworkUsageDescription='邀請同一 Wi-Fi 的朋友接收遊戲畫面、聲音及操作第二支手把。',NSBonjourServices=['_http._tcp'],
        GCSupportedGameControllers=[dict(ProfileName='ExtendedGamepad')])
    settings = dict(PRODUCT_BUNDLE_IDENTIFIER=setting('PRODUCT_BUNDLE_IDENTIFIER')+'.vision',DEVELOPMENT_TEAM=setting('DEVELOPMENT_TEAM'),
        PRODUCT_NAME='NX2Vision', ASSETCATALOG_COMPILER_APPICON_NAME='AppIcon', SWIFT_VERSION='5.0', CODE_SIGN_STYLE='Automatic',
        CODE_SIGN_ENTITLEMENTS='Vision.entitlements', ENABLE_DEBUG_DYLIB='NO',
        SWIFT_OBJC_BRIDGING_HEADER='App/Bridge.h', HEADER_SEARCH_PATHS='$(SRCROOT)',
        OTHER_LDFLAGS='$(inherited) -Wl,-u,_dm_shell_return_to_library -Wl,-export_dynamic',
        ENABLE_BITCODE='NO', STRIP_BITCODE_FROM_COPIED_FILES='NO')
    target = dict(type='application',platform='visionOS',settings=settings,
        sources=['App','Identity.swift','Assets.xcassets',dict(path='dm',type='folder',buildPhase='resources')],
        dependencies=deps, info=dict(path='Info.plist',properties=props))
    spec = dict(name='NX2Vision', options=dict(deploymentTarget=dict(visionOS='26.0')),targets={'NX2Vision':target})
    Path('project.yml').write_text(json.dumps(spec,indent=2))
    run('xcodegen','generate')
    subprocess.run(['xcodebuild','-project','NX2Vision.xcodeproj','-scheme','NX2Vision','-destination','generic/platform=visionOS',
        '-configuration','Release','-derivedDataPath',OUT/'dd','CODE_SIGNING_ALLOWED=NO','build'],check=True)

if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('games',nargs='+',choices=selected().keys())
    parser.add_argument('--stage-only',action='store_true',help='Reuse locally compiled visionOS frameworks and shaders')
    args = parser.parse_args()
    OUT.mkdir(exist_ok=True)
    games=[]
    for game in args.games:
        if not args.stage_only:
            prepare(game)
            shaders(game)
            os.chdir(OUT/game/'dm/ios')
            subprocess.run(['xcodebuild','-project','Game.xcodeproj','-target','DmShellGame','-sdk','xros','-configuration',
                'Release','CODE_SIGNING_ALLOWED=NO','-jobs','7'],check=True)
        games.append(stage(game))
    project(games)
