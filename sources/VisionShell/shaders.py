"""Rebuild the game's shader library with a separate native visionOS chain."""
from framework import *
def shaders(tid):
    dm = OUT/tid/'dm'
    seed = SUPPORT/'nxnative/build-seeds'/tid
    old = json.loads((selected()[tid]/'game.manifest.json').read_text())
    meta = json.loads((seed/'seed.json').read_text())
    if (meta['title_id'],meta['pkg_ver'],'b-'+meta['chain']) != (tid,old['package_version'],old['chain']):
        raise ValueError('Need a matching build seed')
    os.chdir(dm)
    for f in (seed/'shader/tables').glob('*.tsv'):
        shutil.copyfile(f,dm/'games'/tid/f.name)
    compiler = Path('ios/tools/ios_metal.py')
    compiler.write_text(compiler.read_text().replace('iphoneos','xros').replace(
        "'-mios-version-min=18.0'", "'-target'").replace(
        "IOS_FLAGS = [IOS_MIN_FLAG, '-fmetal", "IOS_FLAGS = [IOS_MIN_FLAG, 'air64-apple-xros26.0', '-fmetal"))
    lock = Path('gfx/tools/tool_lock.py')
    lock.write_text(lock.read_text().replace("'iphoneos'","'xros'"))
    py = sys.executable
    run(py,lock,'--update-lock')
    run(py,'gfx/tools/dmsh_chain.py','--header')
    chain = 'b-'+run(py,'gfx/tools/dmsh_chain.py')
    work = OUT/tid/'shader'
    os.environ.update(DM_GAME=tid,DM_ROOT=str(work),IOSOUT=str(work/'vision'),DMSH_TARGETS='ios',J='6')
    subprocess.run([py,'gfx/tools/dmsh_build.py',seed/'shader/pkg',work/'cache'],check=True)
    print('visionOS',chain)

if __name__ == '__main__':
    shaders(sys.argv[1])
