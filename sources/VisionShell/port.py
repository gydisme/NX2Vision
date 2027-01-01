"""Apply the visionOS platform differences only inside the isolated host copy."""
from pathlib import Path
import re

def host(name):
    return (Path(__file__).parent / 'Host' / (name+'.inc')).read_text()

def replace_one(text, before, replacement):
    if text.count(before) != 1:
        raise ValueError("Review visionOS host hook: " + before)
    return text.replace(before, replacement)

def insert(text, before, addition):
    return replace_one(text, before, addition + before)

def room_hooks(engine, s, vision=False, dock=False):
    s = s.replace('dm_pad_set_player(', 'roomPhysical(').replace('dm_input_set(', 'roomTouch(')
    s = s.replace('dm_pad_players(', 'roomPlayers(')
    s = replace_one(s, '#include "motion_apple.h"', """#include <stdatomic.h>
static void roomPadMotion(int, const float *, const float *);
static void roomPadClear(int);
#define dm_motion_set roomPadMotion
#define dm_motion_clear roomPadClear
#include "motion_apple.h"
#undef dm_motion_set
#undef dm_motion_clear""")
    s = insert(s, 'static void publish(void) {', host('RoomRouting'))
    s = replace_one(s, 'dm_motion_set_switch(0, as, ws);', 'roomSensor(1, as, ws);')
    s = insert(s, 'static const dm_switch2_front g_s2front =', """
static int roomSwitchSlot(s2_pad *d) {
    int slot = s2pad_player(d);
    return roomManaged && slot >= 0 ? roomSeat(slot+2) : slot;
}
""")
    s = replace_one(s,'s2pad_read, s2pad_player, s2pad_blocked','s2pad_read, roomSwitchSlot, s2pad_blocked')
    s = replace_one(s,'static int s2pad_blocked(void) { return g_s2_off', 'static int s2pad_blocked(void) { return roomPaused || g_s2_off')
    s = replace_one(s, '*a = *b = 0;', '''*a = *b = 0;
    for (int i = 0; i < DM_PLAYERS; ++i) {
        *a |= !!((roomRemote[0][i] | roomRemote[1][i]) & DM_BTN_A); *b |= !!((roomRemote[0][i] | roomRemote[1][i]) & DM_BTN_B);
    }''')
    s = replace_one(s, 'static void pads_release(void) {', '''static void pads_release(void) {
    memset(roomRemote, 0, sizeof roomRemote);
    if (roomManaged) dm_room_clear();''')
    marker = '    if (cp_poll()) return;   // the controller applet'
    if s.count(marker) != 2: raise ValueError('Review controller callbacks')
    s = s.replace(marker, '''    uint64_t mapped = pad_map_apply(&g_padmap, m);
    roomEdges[p] |= mapped & ~roomHeld[p]; roomHeld[p] = mapped;
    if (roomManaged && (roomPaused || roomSeat(p+2) < 0)) return;
''' + ('''    if (visionPaused) return;
    if ((roomManaged ? roomSeat(p+2) : p) == 0) visionKeys = mapped;
''' if vision else '') + marker)
    if not vision:
        keyboard = '_kbHidden' if 'BOOL hidden = _padConnected || _kbHidden;' in s else '_keyboard != nil'
        s = replace_one(s, f'BOOL hidden = _padConnected || {keyboard};',
                        f'BOOL hidden = roomManaged ? roomSeat(1) < 0 : _padConnected || {keyboard};')
        if keyboard != '_kbHidden':
            s = replace_one(s, '(_padOff && _layout.onTV)', '(_padOff && _layout.onTV && !roomManaged)')
    hid = Path('../host/hle_hid.c')
    h = (engine/'dm/host/hle_hid.c').read_text()
    h = replace_one(h, 'static uint32_t merged_players(void) {', 'static uint32_t physical_merge(void) {')
    h = replace_one(h, 'static uint64_t single_joy_fold(uint32_t style, uint64_t buttons, int32_t a[4]) {',
                    'static uint64_t room_fold(uint32_t style, uint64_t buttons, int32_t a[4], int horiz) {')
    h = replace_one(h, '    int horiz = atomic_load_explicit(&g_hold_type, memory_order_relaxed) == JOY_HOLD_HORIZONTAL;', '')
    h = replace_one(h, 'b = single_joy_fold(shown, b, a);', """if (!roomManaged || !joy_active(pl)) {
            b = room_fold(shown,b,a,atomic_load(&g_hold_type) == JOY_HOLD_HORIZONTAL);
        } else if (shown == STYLE_JOYRIGHT) {
            a[2] = a[0]; a[3] = a[1]; a[0] = a[1] = 0;
        }""")
    h = h.replace('!p && g_phone_mode', '!roomManaged && !p && g_phone_mode')
    h += host('RoomHid')
    hid.write_text(insert(h, 'static uint32_t pad_sources(int p) {', '''
static _Atomic int roomManaged;
void dm_room_managed(int on) { roomManaged = on; }
int dm_room_reported(int p) { return reported(p); }
void dm_room_clear(void) {
    dm_input_set(0,0,0,0,0);
    atomic_store(&g_latch,0); atomic_store(&g_peek_latch,0);
    for (int i = 0; i < DM_PLAYERS; ++i) {
        dm_pad_set_player(i,0,0,0,0,0);
        atomic_store(&g_pad_latch[i],0);
    }
}
static uint32_t merged_players(void) { return roomManaged ? 0 : physical_merge(); }
'''))
    remote = replace_one(host('RoomPad'), '// ROOM_CATEGORY', """
    NSString *profile = g_held[slot].productCategory;
    if ([profile isEqualToString:@"Nintendo Switch Joy-Con (L)"]) *buttons |= 1ull << 34;
    if ([profile isEqualToString:@"Nintendo Switch Joy-Con (R)"]) *buttons |= 1ull << 35;""")
    remote = replace_one(remote, '// ROOM_DOCK', """static int roomDocked;
        extern void dm_set_opmode(int);
        int needsDock = (modes & 3) || (ROOM_RHYTHM && (mask & ~1u));
        if (needsDock && dm_opmode() == 0) {
            roomDocked = 1; dm_set_opmode(1); dm_gamepad_opmode_changed();
        } else if (!needsDock && roomDocked) {
            roomDocked = 0; dm_set_opmode(0); dm_gamepad_opmode_changed();
        }""".replace('ROOM_RHYTHM', str(int(dock))))
    return 'void dm_room_clear(void);\n' + s + remote

def port(engine):
    def source(file):
        return (engine/'dm/ios'/file).read_text()
    cheats = 'Sources/GameMenuCheats.swift'
    Path(cheats).write_text(re.sub(r'^.*\.keyboardDismissMode =.*$', '', source(cheats), flags=re.M))
    front = 'Sources/front_ios.m'
    s = source(front)
    s = re.sub(r'    UIScreen \*screen = .*?;\n    CGFloat scale = .*?;',
               '    CGFloat scale = MAX(self.traitCollection.displayScale, 1);',s)
    s = s.replace('UIScreen.mainScreen.bounds.size','self.view.bounds.size')
    s = s.replace('g_tv.windowScene.screen.nativeScale','g_tv.traitCollection.displayScale')
    s = s.replace('#if defined(__IPHONE_27_0)   // compiled only with an SDK that has the scene accessory API','#if !TARGET_OS_VISION')
    s = re.sub(r'    UIInterfaceOrientationMask m = front_ios_app_orientations\(\).*?\n}', '\n}',s,flags=re.S)
    s = re.sub(r'^.*(?:UIScreenBrightnessDidChangeNotification|UIScreenModeDidChangeNotification).*$', '',s,flags=re.M)
    s = s.replace('UIScreen.mainScreen.brightness','-1')
    s = s.replace('CGRect b = UIScreen.mainScreen.nativeBounds;', 'CGRect b = (CGRect){.size = g_layer.drawableSize};')
    s = re.sub(r'static void hdr_screen_for\(UIScreen \*s\);.*?\n}',
               'static void screen_refresh(void) { atomic_store(&g_screen_hz, 60); }',s,flags=re.S)
    s = re.sub(r'static void hdr_screen_for\(UIScreen \*s\) \{.*?\nstatic void hdr_screen\(void\) [^\n]+',
               'static void hdr_screen(void) { mtl_present_edr(1, 1); }',s,flags=re.S)
    Path(front).write_text(s + host('Sound'))
    glue = 'framework/ShellGlue.m'
    Path(glue).write_text(source(glue)+'''
__attribute__((used, visibility("default")))
UIViewController *dm_vision_root(void) { return front_ios_root(); }
''')
    pad = 'Sources/DmGamepad.m'
    s = re.sub(r'^.*_touchFeedback\b.*$', '', source(pad), flags=re.M)
    # Keep native game touch/menu interaction, but never create a P1 overlay.
    s = replace_one(s, 'BOOL hidden = _padConnected || _keyboard != nil;', 'BOOL hidden = YES;')
    s = insert(s, 'static void publish(void) {', """
static uint64_t visionKeys;
static BOOL visionPaused;
""")
    # Prompt and game use the same Nintendo label / position mapping.
    s = replace_one(s, '*a |= g.buttonA.isPressed; *b |= g.buttonB.isPressed;',
                    'uint64_t m = pad_map_apply(&g_padmap, dm_pad_face(g)); *a |= !!(m & DM_BTN_A); *b |= !!(m & DM_BTN_B);')
    Path(pad).write_text(room_hooks(engine, s + host('PhysicalPad'), vision=True))
    audio = Path('../host/hle_audio.c')
    s = (engine/'dm/host/hle_audio.c').read_text()
    s = insert(s, 'static OSStatus au_render(', host('RoomAudio'))
    s = insert(s, '    return noErr;\n}\n// A route check', '''
    if (a->dev_ch > 0)
        room_audio(bl->mBuffers[0].mData, bl->mBuffers[0].mDataByteSize/(sizeof(int16_t)*a->dev_ch), a->dev_ch);
''')
    audio.write_text(s)
    # Temporal MetalFX is unavailable. Keep the engine's bilinear path, including usage transitions.
    nvn = Path('../gfx/nvn/nvn_mtl.m')
    s = (engine/'dm/gfx/nvn/nvn_mtl.m').read_text()
    s = re.sub(r'static dlss_scaler \*dlss_scaler_for\(.*?\n}', '',s,flags=re.S)
    s = re.sub(r'static int dlss_stage_inputs\(.*?\n}', '',s,flags=re.S)
    s = re.sub(r'static int dlss_motion_to_input\(.*?\n}', '',s,flags=re.S)
    start = s.index('static void dlss_eval(const p_dlss *c) {')
    stop = s.index('\n}',start)
    body = s[start:stop]
    body = body[:body.index('    // Diagnostic DM_NVN_DLSS_BILINEAR')] + body[body.rindex('    if (!e) {')+len('    if (!e) {'):body.index('        return;\n    }\n    id<MTL4FXTemporalScaler>')]
    s = s[:start]+body+s[stop:]
    s = insert(s, "// The present's picture drawn into an offscreen texture", host('RoomFrame'))
    s = insert(s, '    int fx_kind = kind == PRESENT_METALFX;', '    RoomDone sharedPicture = room_encode(cb, show, crop);\n')
    s = insert(s, '        present_completed(ticket, alloc_i, f, fx_kind, pq_ev, pin_serial);',
               '        if (sharedPicture) sharedPicture(!f.error);\n')
    nvn.write_text(s.replace('id<MTL4FXTemporalScaler> sc;', 'id sc;'))
