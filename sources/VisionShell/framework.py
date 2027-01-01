"""Build a native visionOS FH from the selected shell game's own data and matching host."""
from pathlib import Path
import json, os, re, shutil, subprocess, sys

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / 'build-vision'
SUPPORT = Path.home() / 'Library/Application Support'
SHELL = SUPPORT / 'NX2Apple/shell'
TOOLS = Path('/Applications/NX2Apple.app/Contents/Resources/tools/bin')
os.environ['PATH'] = str(TOOLS) + ':' + os.environ['PATH']

def run(*args):
    return subprocess.check_output(args, text=True).strip()

def selected():
    return {row[0]: Path(row[1]) for row in (line.split('\t') for line in
            (SHELL/'project/frameworks.txt').read_text().splitlines() if line)}

def embed(binary, manifest):
    # Only carry over gen_embed.py's game sections. All host code is recompiled.
    commands = run('xcrun','otool','-l',binary)
    asm, flags = [], []
    for name, segment, size, offset in re.findall(
        r'sectname (\S+)\s+segname (\S+)\s+addr \S+\s+size (\S+)\s+offset (\d+)', commands):
        if segment.startswith('__DM') and name == '__img':
            flags.append(f'-Wl,-segprot,{segment},rw,rw')
        elif not (segment == '__TEXT' and name.startswith('__dm') or
                  segment == '__DATA' and name == '__dm_nro_tab'):
            continue
        align = 3 if segment == '__DATA' else 14
        asm.extend([f'.section {segment},{name}', f'.p2align {align}',
                    f'.incbin "{binary}", {offset}, {size}'])
    if len(flags) != len(manifest['modules']) + bool(manifest['nro_count']):
        raise ValueError('Unexpected FH module layout')
    Path('Gen/embed.S').write_text('\n'.join(asm)+'\n')
    return ' '.join(flags)

def prepare(tid):
    fw = selected()[tid]
    info = json.loads((fw/'game.manifest.json').read_text())
    if info['title_id'] != tid or info['loader'] != 'FH' or info['gfx_api'] != 'nvn':
        raise ValueError('Expected an NVN FH for ' + tid)
    name = info['framework_executable']
    matches = [e for e in (SHELL.parent/'engine').iterdir()
               if (e/'dm/gfx/nvn/dmsh_chain.h').is_file() and
               '"'+info['chain'][2:]+'"' in (e/'dm/gfx/nvn/dmsh_chain.h').read_text()]
    if len(matches) != 1:
        raise ValueError('Need one matching installed engine for '+info['chain'])
    base = OUT/tid
    if not base.exists():
        subprocess.run(['cp','-cR',matches[0],base],check=True)
    if (base/'.engine-id').read_text() != (matches[0]/'.engine-id').read_text():
        raise ValueError('Different engine in '+str(base))
    seed = SUPPORT/'nxnative/build-seeds'/tid
    meta = json.loads((seed/'seed.json').read_text())
    if (meta['title_id'],meta['pkg_ver'],'b-'+meta['chain']) != (tid,info['package_version'],info['chain']):
        raise ValueError('Need a matching build seed for '+tid)
    if meta['profile_kind'] == 'provisional':
        shutil.copytree(seed/'profile'/tid,base/'dm/games'/tid,dirs_exist_ok=True)
    os.chdir(base/'dm/ios')
    from port import port
    port(matches[0])
    os.environ.update(GAME=tid,DM_GAME=tid,DM_BUNDLE_ID='org.nxnative.vision',DM_DISPLAY_NAME=info['name'],
                      DM_APP_VERSION=info['display_version'],DM_SCHEME_NAME=name)
    gen = Path('Gen')
    if gen.exists(): shutil.rmtree(gen)
    (gen/'framework').mkdir(parents=True)
    for res in ['dm','profile.tsv','game.manifest.json']:
        subprocess.run(['cp','-cR',fw/res,gen/'framework'/res],check=True)
    script = Path('../gfx/tools/host_msl.py')
    s = script.read_text().replace("choices=['macosx', 'iphoneos']", "choices=['macosx', 'xros']")
    s = re.sub(r"\(\[f'-m.*?else \[\]\)", "['-target','air64-apple-xros26.0']",s)
    script.write_text(s)
    Path('tools/gen_vision.py').write_text(Path('tools/gen_build.py').read_text().replace('iphoneos','xros'))
    config = run(sys.executable,'tools/gen_vision.py','../host','Gen').replace("HEADER_SEARCH_PATHS = ", 'HEADER_SEARCH_PATHS = "$(SRCROOT)/Sources" ')
    flags = embed(fw/name, info)
    tag = run(sys.executable,'tools/gen_objc_namespace.py','--print-tag','--game',tid,
              '--framework-name',name,'--header','Gen/framework/objc_namespace.h',
              '--exports','Gen/framework/exported_symbols.txt','../host','../gfx','Sources','framework')
    with (gen/'framework/exported_symbols.txt').open('a') as f:
        f.write('\n_dm_vision_root\n_dm_vision_physical\n_dm_vision_sound\n_dm_room_source\n_dm_vision_player\n_dm_vision_pcm\n_dm_vision_capture\n')
    (gen/'dm.xcconfig').write_text(config+'\nOTHER_LDFLAGS = $(inherited) $(DM_FRAMEWORKS) '+flags+'\nDM_NS_TAG = '+tag+'\n')
    yml = Path('project-framework.yml').read_text()
    target = yml[yml.index('  DmShellGame:'):yml.index('\nschemes:')]
    target = target.replace('platform: iOS','platform: visionOS').replace('apple-a18','apple-m1')
    target = target.replace('PRODUCT_NAME: DmGame', 'PRODUCT_NAME: '+name)
    target = target.replace('.DmGame\n','.'+name+'\n')
    Path('vision.yml').write_text('name: Game\noptions:\n  deploymentTarget:\n    visionOS: "26.0"\ntargets:\n'+target)
    run('xcodegen','generate','-s','vision.yml')

if __name__ == '__main__':
    prepare(sys.argv[1])
