"""Check the built visionOS application, native FH entry points and every shader payload."""
from framework import *
import hashlib, plistlib

def sections(file):
    result = {}
    out = run('xcrun','otool','-l',file)
    with file.open('rb') as f:
        for name, segment, size, offset in re.findall(
                r'sectname (\S+)\s+segname (\S+)\s+addr \S+\s+size (\S+)\s+offset (\d+)',out):
            if segment.startswith('__DM') or (segment == '__TEXT' and name.startswith('__dm')) or name == '__dm_nro_tab':
                f.seek(int(offset))
                result[segment,name] = hashlib.sha256(f.read(int(size,16))).hexdigest()
    return result

def check_app(derived="dd"):
    app = OUT/derived/'Build/Products/Release-xros/NX2Vision.app'
    info = plistlib.loads((app/'Info.plist').read_bytes())
    assert 'NSHandsTrackingUsageDescription' not in info and info['UIDeviceFamily'] == [7]
    exe = app/info['CFBundleExecutable']
    assert 'platform VISIONOS' in run('xcrun','vtool','-show-build',exe)
    assert '_dm_shell_return_to_library' in run('nm','-gU',exe)
    assert (app/'Assets.car').exists()
    assert (app/'Controller.html').read_bytes() == Path('App/Controller.html').read_bytes()
    rtc = app/'Frameworks/LiveKitWebRTC.framework/LiveKitWebRTC'
    assert 'platform VISIONOS' in run('xcrun','vtool','-show-build',rtc)
    assert 'LiveKitWebRTC.framework/LiveKitWebRTC' in run('otool','-L',exe)
    print('PASS: bundled mobile controller page and visionOS WebRTC framework')
    print('PASS: visionOS shell, version',info['CFBundleVersion'],'physical controller only, no hand tracking permission, icon, return callback')
    games = list((app/'Frameworks').glob('DmGame*.framework'))
    assert games
    for fw in games:
        meta = json.loads((fw/'game.manifest.json').read_text())
        tid = meta['title_id']
        original = selected()[tid]
        exe = fw/fw.stem
        assert 'platform VISIONOS' in run('xcrun','vtool','-show-build',exe)
        exports = run('nm','-gU',exe)
        for symbol in ('dm_glue_version','dmgame_image_marker','dm_glue_start_game','dm_glue_focus_event','dm_vision_root','dm_vision_physical','dm_vision_sound','dm_vision_player','dm_room_source','dm_vision_pcm','dm_vision_capture'):
            assert '_'+symbol in exports
        data = sections(exe)
        assert data and data == sections(original/fw.stem)
        print('PASS:',tid,meta['display_version'],'visionOS FH exports and',len(data),'unchanged module sections')
        dm = OUT/tid/'dm'
        chain = meta['chain']
        assert chain == 'b-'+run(sys.executable,dm/'gfx/tools/dmsh_chain.py')
        for name in ('c1_full.tsv','cb_extent.tsv'):
            assert chain in (fw/'dm'/name).open().readline()
        sys.path.insert(0,str(dm/'tools'))
        import shader_lib
        library = shader_lib.view(fw/'msl'/(chain+'.img'))
        keys = {row.split('\t')[3] for row in (fw/'dm/shader_map.tsv').read_text().splitlines()
                if row and not row.startswith('#') and not row.startswith('package\t')}
        libs = list(library.glob('*.metallib'))
        assert keys and {k+'_b.metallib' for k in keys} <= {f.name for f in libs}
        for f in libs:
            contents = f.read_bytes()
            assert contents.startswith(b'MTLB') and b'-apple-xros26.0' in contents, f.name
        print('PASS:',chain,len(keys),'shader keys,',len(libs),'native visionOS libraries')
        images = [ROOT/'games'/meta['name']/(meta['name']+'.img'),ROOT/'games'/tid/'romfs.img']
        image = next((p for p in images if p.is_file()),None)
        if image: print(run(OUT/'identity-check',fw/'game.manifest.json',image))
        else: print('No local image for',tid)

if __name__ == '__main__':
    os.chdir(Path(__file__).resolve().parent)
    run('swiftc','App/Pad.swift','App/RoomProtocol.swift','Tests/main.swift','-o',OUT/'check-pad')
    print(run(OUT/'check-pad'))
    run('swiftc',OUT/'project/Identity.swift','Tests/IdentityCheck.swift','-o',OUT/'identity-check')
    check_app()
