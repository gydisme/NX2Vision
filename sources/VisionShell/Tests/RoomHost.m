#import <Foundation/Foundation.h>
#include <assert.h>
#include "dm_input.h"
#include <stdint.h>
#include <stdatomic.h>

#include "../Host/RoomAudio.inc"

@interface MockWindow : NSObject
@property(readonly) MockWindow *viewIfLoaded;
@property(readonly) BOOL isBeingDismissed;
@property(readonly) MockWindow *rootViewController, *window, *presentedViewController;
@end
@implementation MockWindow
- (MockWindow *)viewIfLoaded {return self;}
- (BOOL)isBeingDismissed {return NO;}
- (MockWindow *)rootViewController { return self; }
- (MockWindow *)window { return self; }
- (MockWindow *)presentedViewController { return nil; }
@end

static MockWindow *g_view;
static int g_merge, joined, supported, held, mask;
static struct { void *owner[8]; } g_slots;
static char remoteOwner;
static uint64_t remoteButtons;
#include "ctrl_prompt.h"
static uint64_t physicalKeys, visionKeys;
static int g_s2_off, visionPaused;
static int front_ios_quit_blocks_input(void) {return 0;}
typedef MockWindow UIViewController;
static ctrl_prompt prompt;
static int cp_poll(void) {
    int a = !!((remoteButtons | physicalKeys) & DM_BTN_A);
    int b = !!((remoteButtons | physicalKeys) & DM_BTN_B);
    return cp_step(&prompt,2,1,a,b,0,0) != CP_IDLE;
}

static int pad_slot_mask(void *slots) {return (g_slots.owner[0] ? 1 : 0) | (g_slots.owner[1] ? 2 : 0);}
void dm_pad_players(uint32_t value) {mask=value;}
static uint64_t primary;
void dm_pad_set_player(int slot, uint64_t buttons, int a, int b, int c, int d) {
    if (!slot) { primary = buttons; return; }
    assert(slot == 1);
    held = buttons;
}
void dm_room_guest(int on) {joined=on;}
int dm_room_supports_guest(void) {return supported;}
static int *g_held[8];
typedef struct s2_pad {struct s2_pad *next;} s2_pad;
static s2_pad *dm_switch2_pads(void) {return NULL;}
static int s2pad_player(s2_pad *d) {return 0;}
static void s2pad_read(s2_pad *d) {abort();}
static void read_pad(int *device) {
    assert(device && device==g_slots.owner[0]);
    if (visionPaused) return;
    visionKeys=physicalKeys;
    if (!cp_poll()) dm_pad_set_player(0,visionKeys,0,0,0,0);
}
static void pads_release(void) {primary=held=0;}
static void pads_reread(void) {if (g_held[0]) read_pad(g_held[0]);}
#include "../Host/PhysicalPad.inc"
#include "../Host/RoomPad.inc"

int main(void) {
    @autoreleasepool {
        g_view=[MockWindow new];
        int other=1;
        g_slots.owner[0]=&other;
        g_slots.owner[1]=&other;
        assert(!dm_vision_player(1,1,0,0,0,0));
        assert(!joined && g_slots.owner[1]==&other);
        g_slots.owner[1]=NULL;
        assert(dm_vision_player(1,1,0,0,0,0)==2 && !held && joined && mask==3);
        supported=1;
        assert(dm_vision_player(1,0x10002,0,0,0,0)==1 && held==2);
        g_s2_off = 1;
        assert(dm_vision_player(1,DM_BTN_A,0,0,0,0)==3 && !held);
        g_s2_off = 0;
        assert(dm_vision_player(1,DM_BTN_A,0,0,0,0)==1 && held==DM_BTN_A);
        for (int player = 0; player < 2; player++) for (int confirm = 0; confirm < 2; confirm++) {
            uint64_t press = confirm ? DM_BTN_A : DM_BTN_B;
            physicalKeys = remoteButtons = 0;
            cp_open(&prompt,2,4,2,0,0);
            physicalKeys = player ? 0 : press;
            assert(dm_vision_player(1,player ? press : 0,0,0,0,0)==4);
            assert(!held && prompt.ok == confirm && prompt.phase == CP_SETTLE);
            physicalKeys = 0;
            assert(dm_vision_player(1,0,0,0,0,0)==1 && !held && prompt.phase == CP_IDLE);
        }
        assert(dm_vision_player(1,DM_BTN_B,0,0,0,0)==1 && held==DM_BTN_B);
        puts("PASS: real ctrl_prompt.h P1 and P2 A confirm/B cancel, release, overlay suspension and resumption");
        g_held[0] = &other;
        physicalKeys = DM_BTN_A;
        assert(dm_vision_physical(1)==DM_BTN_A && primary==DM_BTN_A && held==DM_BTN_B);
        assert(dm_vision_physical(0)==0 && !primary && !held);
        assert(dm_vision_physical(1)==DM_BTN_A && primary==DM_BTN_A);
        assert(dm_vision_player(1,DM_BTN_B,0,0,0,0)==1 && held==DM_BTN_B && primary==DM_BTN_A);
        g_held[0]=NULL; g_slots.owner[0]=NULL;
        assert(dm_vision_physical(1)==-1 && held==DM_BTN_B);
        physicalKeys=DM_BTN_RIGHT;
        g_slots.owner[0]=g_held[0]=&other;
        assert(dm_vision_physical(1)==DM_BTN_RIGHT && primary==DM_BTN_RIGHT);
        assert(joined && held==2 && mask==3 && g_slots.owner[1]==&remoteOwner);
        puts("PASS: mock physical P1 poll, simultaneous separate P2, overlay resume and P1 reconnect");
        assert(dm_vision_player(0,0,0,0,0,0) && !held && !joined && mask==1 && g_slots.owner[0]==&other);
        int16_t in[1920], out[480];
        for(int i=0;i<1920;i++) in[i]=(int16_t)i;
        assert(!dm_vision_pcm(out));
        room_audio(in,960,2);
        assert(dm_vision_pcm(out)==480 && out[0]==1 && out[479]==1917);
        room_audio(in,960,2);
        dm_vision_pcm(NULL);
        assert(!dm_vision_pcm(out));
        puts("PASS: mock host P2 slot conflict, single-player gate, mask, disconnect and PCM downmix/reset");
    }
}
