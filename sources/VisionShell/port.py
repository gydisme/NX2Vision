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
static char remoteOwner;
static uint64_t remoteButtons, visionKeys;
static BOOL visionPaused;
""")
    s = replace_one(s, 'return waiting || pad_slot_mask(&g_slots) != 0;',
                  'return waiting || (pad_slot_mask(&g_slots) & (g_slots.owner[1] == &remoteOwner ? ~2u : ~0u)) != 0;')
    s = replace_one(s, '*a = *b = 0;', '*a = !!(remoteButtons & DM_BTN_A); *b = !!(remoteButtons & DM_BTN_B);')
    # Prompt and game use the same Nintendo label / position mapping.
    s = replace_one(s, '*a |= g.buttonA.isPressed; *b |= g.buttonB.isPressed;',
                    'uint64_t m = pad_map_apply(&g_padmap, dm_pad_face(g)); *a |= !!(m & DM_BTN_A); *b |= !!(m & DM_BTN_B);')
    marker = "    if (cp_poll()) return;   // the controller applet"
    if s.count(marker) != 2: raise ValueError("Review physical controller callbacks")
    s = s.replace(marker, """    if (visionPaused) return;
    if (p == 0) visionKeys = pad_map_apply(&g_padmap, m);
""" + marker)
    s = replace_one(s, 'static void pads_release(void) {', """static void pads_release(void) {
    visionKeys = 0;
    if (g_slots.owner[1] == &remoteOwner) { remoteButtons = 0; dm_pad_set_player(1, 0, 0, 0, 0, 0); }""")
    Path(pad).write_text(s + host('PhysicalPad') + host('RoomPad'))
    # The stock host folds unreported pads into player one in single-player
    # titles. Keep a guest isolated while the game waits for multiplayer.
    hid = Path('../host/hle_hid.c')
    s = (engine/'dm/host/hle_hid.c').read_text()
    s = replace_one(s, 'static uint32_t merged_players(void) {', 'static uint32_t physical_merge(void) {')
    s = insert(s, 'static uint32_t pad_sources(int p) {', """
static _Atomic int guestConnected;
void dm_room_guest(int on) { atomic_store(&guestConnected, on); }
int dm_room_supports_guest(void) { return reported(1); }
static uint32_t merged_players(void) {
    return physical_merge() & (atomic_load(&guestConnected) ? ~2u : ~0u);
}
""")
    hid.write_text(s)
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
