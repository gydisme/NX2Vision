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

def room_hooks(engine, s, vision=False, dock=False, sports_joydual=False):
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
    s = s.replace('pad_slot_take(&g_slots, ', 'roomClaim(&g_slots, ')
    s = s.replace('pad_slot_take_lowest(&g_slots, ', 'roomClaimLowest(&g_slots, ')
    s = insert(s, 'static void publish(void) {', host('RoomRouting'))
    s = insert(s, 'static GCControllerLiveInput *pad_live_input(GCController *c) {', host('RoomControllerProfile'))
    s = replace_one(s, '    NSString *category = c.productCategory;\n    if ([category isEqualToString:@"Nintendo Switch Joy-Con (L)"]',
                    '    NSString *category = roomCategory(c);\n    if ([category isEqualToString:@"Nintendo Switch Joy-Con (L)"]')
    s = replace_one(s, 'return pad_live_stick(input) || input.buttons[GCInputButtonA] || input.buttons[GCInputButtonX];',
                    'return roomHasControls(input);')
    s = replace_one(s, '![now containsObject:g_held[p]]',
                    '[now indexOfObjectIdenticalTo:g_held[p]] == NSNotFound')
    s = replace_one(s, '        BOOL usable = pad_usable(c);', """        BOOL usable = pad_usable(c);
        LOG("GameController %s category=%s usable=%d", gone ? "disconnected" : "connected",
            roomCategory(c).UTF8String ?: "unknown", usable);""")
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
    s = s.replace(marker, '''    roomEdges[p] |= m & ~roomHeld[p]; roomHeld[p] = m;
    if (roomManaged && (roomPaused || roomSeat(p+2) < 0)) return;
''' + ('''    if (visionPaused) return;
    if ((roomManaged ? roomSeat(p+2) : p) == 0) visionKeys = m;
''' if vision else '') + marker)
    if not vision:
        s = replace_one(s, '@implementation DmMenuButton\n',
                        '@implementation DmMenuButton { NSUInteger _roomMenuGeneration; }\n')
        s = replace_one(s,
                        '[(DmGamepad *)self.superview menuOpen:YES];',
                        '''[(DmGamepad *)self.superview menuOpen:YES];
    ++_roomMenuGeneration;
    [NSNotificationCenter.defaultCenter postNotificationName:@"DMGearMenuWillDisplay" object:self];''')
        s = replace_one(s,
                        '[(DmGamepad *)self.superview menuOpen:NO];',
                        '''[(DmGamepad *)self.superview menuOpen:NO];
    NSUInteger generation = _roomMenuGeneration;
    void (^finished)(void) = ^{
        if (generation == self->_roomMenuGeneration)
            [NSNotificationCenter.defaultCenter postNotificationName:@"DMGearMenuDidDismiss" object:self];
    };
    if (a) [a addCompletion:finished];
    else dispatch_async(dispatch_get_main_queue(), finished);''')
        if '- (int)padLayout {' in s:
            s = insert(s, '- (int)padLayout {', '''
- (int)roomLayoutSnapshot {
    return 1 + [self padLayout] + (_layout.separated ? 4 : 0);
}
''')
        else:
            s = insert(s, '- (BOOL)tapMode {', '''
// This host configures controls independently instead of offering 2D/3D.
- (int)roomLayoutSnapshot {
    int controls = self.leftStickOn | (self.dpadOn << 1) |
                   (self.rightStickOn << 2) | (self.stickClicksOn << 3);
    return 1 + (0x80 | (controls << 3) | (_layout.separated ? 4 : 0) | (_tap ? 2 : 1));
}
''')
        s = insert(s, '- (int)roomLayoutSnapshot {', '- (BOOL)roomOnTV { return _layout.onTV; }\n')
        keyboard = '_kbHidden' if 'BOOL hidden = _padConnected || _kbHidden;' in s else '_keyboard != nil'
        s = replace_one(s, f'BOOL hidden = _padConnected || {keyboard};',
                        f'BOOL hidden = roomManaged ? roomSeat(1) < 0 : _padConnected || {keyboard};')
        if keyboard != '_kbHidden':
            # With the game view on the TV, the gear can be the iPad's only
            # visible control. Keep it reachable when a physical pad hides touch.
            s = replace_one(s, ' || (_padOff && _layout.onTV)', '')
            s = insert(s, '    BOOL splitChanged = _layout.separated != layout.separated;',
                       '    BOOL displayChanged = _layout.onTV != layout.onTV;\n')
            s = replace_one(s, '    [self updateControlsVisibility];\n    [self setNeedsLayout];',
                            '    [self updateControlsVisibility];\n'
                            '    if (displayChanged) [self showMenu];\n'
                            '    [self setNeedsLayout];')
            s = replace_one(s, 'CGFloat target = _menuMode == DmMenuModeFade ? 0 : K_MENU_IDLE_ALPHA;',
                            'CGFloat target = _menuMode == DmMenuModeFade && !_layout.onTV ? 0 : K_MENU_IDLE_ALPHA;')
    hid = Path('../host/hle_hid.c')
    h = (engine/'dm/host/hle_hid.c').read_text()
    if 'static _Atomic uint32_t g_single_mask;' in h:
        if sports_joydual:
            # Keep the JoyDual discovery/connection from the older Sports
            # path. The partial report repeatedly reopened controller setup.
            # Keep the single physical half upright inside the shared state.
            h = insert(h, '    if (!single_joy_style(shown) && atomic_load(&g_hold_type) == 1) {', '''
    if (roomManaged && shown == STYLE_JOYDUAL && (sides == 1 || sides == 2)) {
        *b |= jb;
        a[2 * side] = pick(a[2 * side], jx);
        a[2 * side + 1] = pick(a[2 * side + 1], jy);
        return;
    }
''')
            h = replace_one(h, '    } else b &= 0xffffull;\n    stick_circle(a);',
                            '    } else b &= roomManaged && shown == STYLE_JOYDUAL ? 0x0f00ffffull : 0xffffull;\n    stick_circle(a);')
        else:
            # Older hosts discard the single half when the game only allows
            # JoyDual. Keep that half's buttons, stick and connection state.
            for kind in ('LEFT', 'RIGHT'):
                style = 'STYLE_JOY' + kind
                h = replace_one(h, f'if (r.kind == KIND_{kind} && !(joy_supported(pl) & {style}))',
                                f'if (r.kind == KIND_{kind} && !(joy_supported(pl) & '
                                f'({style} | (roomManaged ? STYLE_JOYDUAL : 0))))')
            h = insert(h, '    switch (r.kind) {\n    case KIND_PAD: return pad_style(id);', '''
    if (roomManaged && (r.kind == KIND_LEFT || r.kind == KIND_RIGHT)) {
        uint32_t own = r.kind == KIND_LEFT ? STYLE_JOYLEFT : STYLE_JOYRIGHT;
        uint32_t supported = joy_supported(r.pad);
        if (!(supported & own) && (supported & STYLE_JOYDUAL))
            return STYLE_JOYDUAL | (two & STYLE_JOYDUAL2);
    }
''')
        h = replace_one(h, '    stick_circle(a);\n    s->lx = a[0]; s->ly = a[1]; s->rx = a[2]; s->ry = a[3];\n    s->buttons = (b & 0x0f00ffffull)',
                        '    if (roomManaged && atomic_load(&g_hold)) { b = 0; memset(a,0,sizeof a); }\n'
                        '    stick_circle(a);\n    s->lx = a[0]; s->ly = a[1]; s->rx = a[2]; s->ry = a[3];\n    s->buttons = (b & 0x0f00ffffull)')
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
    remote = replace_one(host('RoomPad'), '// ROOM_DISCOVERY', '''
    // A GameController profile can change before its connection notification.
    if (slot == 0) roomDiscoverControllers();''')
    remote = replace_one(remote, '// ROOM_CATEGORY', """
    NSString *profile = roomCategory(g_held[slot]);
    if ([profile isEqualToString:@"Nintendo Switch Joy-Con (L)"]) *buttons |= 1ull << 34;
    if ([profile isEqualToString:@"Nintendo Switch Joy-Con (R)"]) *buttons |= 1ull << 35;
    if ([profile isEqualToString:@"Nintendo Switch Joy-Con (L/R)"]) *buttons |= 1ull << 36;
    if (g_held[slot]) {
        GCController *controller = g_held[slot];
        BOOL sideways = !controller.extendedGamepad && (*buttons & (3ull << 34));
        const char *customMap = sideways ? getenv("DM_PAD_MAP") : NULL;
        roomRailAliases[slot] = sideways && !controller.physicalInputProfile.hasRemappedElements &&
            !(customMap && *customMap) && !controller.input.buttons[GCInputLeftTrigger] &&
            !controller.input.buttons[GCInputRightTrigger];
        if (roomRailAliases[slot]) *buttons |= 1ull << 39;
        *buttons |= 1ull << 37;
        GCMotion *motion = controller.motion;
        if (motion.hasRotationRate) *buttons |= 1ull << 38;
        unsigned joyConProfile = (*buttons >> 34) & 7u;
        if (joyConProfile || roomMotionFlags[slot]) {
            unsigned flags = (motion != nil) | (motion.hasRotationRate << 1) |
                             (motion.hasGravityAndUserAcceleration << 2) | (motion.hasAttitude << 3) |
                             (joyConProfile << 4) | ((unsigned)sideways << 7);
            if (roomMotionFlags[slot] != flags + 1) {
                BOOL profileChanged = !roomMotionFlags[slot] || ((roomMotionFlags[slot] - 1) >> 4) != (flags >> 4);
                if (sideways && profileChanged) {
                    GCControllerLiveInput *input = controller.input;
                    GCControllerLiveInput *raw = input.unmappedInput;
                    LOG("Joy-Con slot %d sideways input aliases=%s unmapped=%s", slot+1,
                        roomInputAliases(input).UTF8String, roomInputAliases(raw).UTF8String);
                }
                if (motion.hasRotationRate && !motion.valueChangedHandler) dm_motion_attach(controller,slot);
                roomMotionFlags[slot] = flags + 1;
                LOG("Joy-Con slot %d category=%s sideways=%d motion object=%u gyro=%u acceleration=%u attitude=%u handler=%d",
                    slot+1, profile.UTF8String ?: "unavailable", sideways,
                    flags & 1, flags >> 1 & 1, flags >> 2 & 1, flags >> 3 & 1,
                    motion.valueChangedHandler != nil);
            }
        }
    }""")
    remote = host('RoomDiscovery') + '''
static NSString *roomInputAliases(GCControllerLiveInput *input) {
    if (!input) return @"unavailable";
    NSMutableSet<NSString *> *keys = [NSMutableSet set];
    for (id<GCPhysicalInputElement> element in input.elements) [keys unionSet:element.aliases];
    return [[keys.allObjects sortedArrayUsingSelector:@selector(compare:)] componentsJoinedByString:@","];
}
''' + remote
    if not vision:
        remote = replace_one(remote, '// ROOM_LAYOUT', 'if (op == 39) return [g_view roomLayoutSnapshot];\n    if (op == 40) return [g_view roomOnTV];')
    remote = replace_one(remote, '// ROOM_DOCK', """static int roomDocked;
        extern void dm_set_opmode(int);
        int needsDock = modes != 0 || (ROOM_RHYTHM && (mask & ~1u));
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
