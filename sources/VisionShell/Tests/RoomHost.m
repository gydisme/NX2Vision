#import <Foundation/Foundation.h>
#include <assert.h>
#include "dm_input.h"
#include "pad_slots.h"
#include <stdint.h>
#include <stdatomic.h>
#include <pthread.h>

#include "../Host/RoomAudio.inc"

@interface MockWindow : NSObject
@property(readonly) MockWindow *viewIfLoaded;
@property(readonly) BOOL isBeingDismissed;
@property(readonly) MockWindow *rootViewController, *window, *presentedViewController;
@end
@implementation MockWindow
- (void)updateControlsVisibility {}
- (MockWindow *)viewIfLoaded {return self;}
- (BOOL)isBeingDismissed {return NO;}
- (MockWindow *)rootViewController { return self; }
- (MockWindow *)window { return self; }
- (MockWindow *)presentedViewController { return nil; }
@end

static MockWindow *g_view;
static int g_merge, joined, supported, held, mask;
static pad_slots g_slots;
#include "../Host/RoomRouting.inc"
#define remoteButtons roomRemote[0][1]
static void publish(void) {}
void dm_input_set(uint64_t b, int a, int c, int d, int e) {}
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

void dm_pad_players(uint32_t value) {mask=value;}
static uint64_t primary, extra[8];
void dm_pad_set_player(int slot, uint64_t buttons, int a, int b, int c, int d) {
    if (!slot) { primary = buttons; return; }
    if (slot > 1) {extra[slot]=buttons; return;}
    held = buttons;
}
static uint64_t sides[8][2];
static uint32_t style[8];
static float gyro[8][2];
static int recentered = -1;
void dm_room_clear(void) {primary=held=0; memset(extra,0,sizeof extra);memset(sides,0,sizeof sides);}
void dm_joy_attach(int p, uint32_t value) { style[p] = value; }
void dm_joy_set(int p,int right,uint64_t b,int32_t x,int32_t y) { sides[p][right]=b; }
void dm_room_half(int p,int right,int upright,uint64_t b,int32_t x,int32_t y,int32_t u,int32_t v) { sides[p][right]=b; }
void dm_motion_set(int p,const float *a,const float *r) { gyro[p][0] = r[0]; }
void dm_motion_set_switch(int p,const float *a,const float *r) { gyro[p][0] = r[0]; }
void dm_room_imu(int p,int right,const float *a,const float *r,int phone) { gyro[p][right==1] = r[0]; }
void dm_room_reset_imu(int p) { recentered = p; gyro[p][0]=gyro[p][1]=0; }

void dm_room_managed(int on) {joined=on;}
int dm_room_reported(int p) {return supported;}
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
        assert(!dm_vision_player(2,1,0,0,0,0));
        assert(!joined && g_slots.owner[1]==&other);
        g_slots.owner[1]=NULL;
        assert(dm_vision_player(10,0xff02,0,0,0,0));
        assert(dm_vision_player(2,1,0,0,0,0)==2 && !held && joined && mask==3);
        supported=1;
        assert(dm_vision_player(2,0x10002,0,0,0,0)==1 && held==2);
        g_s2_off = 1;
        assert(dm_vision_player(2,DM_BTN_A,0,0,0,0)==3 && !held);
        g_s2_off = 0;
        assert(dm_vision_player(2,DM_BTN_A,0,0,0,0)==1 && held==DM_BTN_A);
        for (int player = 0; player < 2; player++) for (int confirm = 0; confirm < 2; confirm++) {
            uint64_t press = confirm ? DM_BTN_A : DM_BTN_B;
            physicalKeys = remoteButtons = 0;
            cp_open(&prompt,2,4,2,0,0);
            physicalKeys = player ? 0 : press;
            assert(dm_vision_player(2,player ? press : 0,0,0,0,0)==4);
            assert(!held && prompt.ok == confirm && prompt.phase == CP_SETTLE);
            physicalKeys = 0;
            assert(dm_vision_player(2,0,0,0,0,0)==1 && !held && prompt.phase == CP_IDLE);
        }
        assert(dm_vision_player(2,DM_BTN_B,0,0,0,0)==1 && held==DM_BTN_B);
        puts("PASS: real ctrl_prompt.h P1 and P2 A confirm/B cancel, release, overlay suspension and resumption");
        g_held[0] = &other;
        physicalKeys = DM_BTN_A;
        assert(dm_vision_physical(1)==DM_BTN_A && primary==DM_BTN_A && held==DM_BTN_B);
        assert(dm_vision_physical(0)==0 && !primary && !held);
        assert(dm_vision_physical(1)==DM_BTN_A && primary==DM_BTN_A);
        assert(dm_vision_player(2,DM_BTN_B,0,0,0,0)==1 && held==DM_BTN_B && primary==DM_BTN_A);
        g_held[0]=NULL; g_slots.owner[0]=NULL;
        assert(dm_vision_physical(1)==-1 && held==DM_BTN_B);
        physicalKeys=DM_BTN_RIGHT;
        g_slots.owner[0]=g_held[0]=&other;
        assert(dm_vision_physical(1)==DM_BTN_RIGHT && primary==DM_BTN_RIGHT);
        assert(joined && held==2 && mask==3 && !g_slots.owner[1]);
        puts("PASS: mock physical P1 poll, simultaneous separate P2, overlay resume and P1 reconnect");
        assert(dm_vision_player(0,0,0,0,0,0) && !held && !joined && mask==1 && g_slots.owner[0]==&other);
        g_held[0]=NULL;
        assert(dm_vision_player(10,0xffff0201,0,0,0,0));
        roomTouch(1,0,0,0,0); roomPhysical(0,2,0,0,0,0);
        assert(dm_vision_player(3,4,0,0,0,0) && dm_vision_player(4,8,0,0,0,0));
        assert(mask==15 && primary==1 && held==2 && extra[2]==4 && extra[3]==8);
        assert(!dm_vision_player(2,8,0,0,0,0));
        assert(dm_vision_player(10,0xffff0102,1,0,0,0));
        roomTouch(4,0,0,0,0); roomPhysical(0,8,0,0,0,0);
        assert(!primary && !held && !extra[2] && !extra[3]);
        assert(dm_vision_player(10,0xffff0102,0,0,0,0));
        roomTouch(4,0,0,0,0); roomPhysical(0,8,0,0,0,0);
        assert(primary==8 && held==4);
        puts("PASS: P1 touch, local P2, remote P3/P4, pause, swap and reserved-seat enforcement");
        assert(dm_vision_player(10,0x02ffffffffffffffull,0,3<<14,3<<28,0));
        assert(mask==255 && style[7]==3);
        for(int i=1; i<=7; i++) assert(dm_vision_player(i,1<<i,0,0,0,0));
        assert(!dm_vision_player(8,1,0,0,0,0) && extra[6]==128);
        roomPhysical(0,1,0,0,0,0);
        roomPhysical(1,2,0,0,0,0);
        assert(sides[7][0]==1 && sides[7][1]==2);
        float a[]={0,0,-1}, l[]={1,0,0}, r[]={-2,0,0};
        roomPadMotion(0,a,l); roomPadMotion(1,a,r);
        assert(gyro[7][0]==1 && gyro[7][1]==-2 && roomMotionEvents[1]==3);
        assert(dm_vision_player(28,0,0,0,0,0));
        assert(recentered==7 && !gyro[7][0] && !gyro[7][1]);
        assert(dm_vision_player(10,0xff00000000000000ull,0,3<<14,(int32_t)0xf0000000u,0));
        assert(dm_vision_player(8,32,0,0,0,0) && dm_vision_player(18,64,0,0,0,0));
        assert(sides[7][0]==32 && sides[7][1]==64);
        roomPadMotion(0,a,l);
        assert(!gyro[7][0] && !gyro[0][0]);
        assert(dm_vision_player(10,0x0000000000000201ull,0,2<<2,0,0));
        roomPadMotion(0,a,r);
        assert(gyro[1][1]==-2 && style[1]==2);
        assert(dm_vision_player(10,0x0000000000000201ull,1,2<<2,0,0));
        roomPadMotion(0,a,r);
        assert(!gyro[1][1] && !gyro[7][1]);
        puts("PASS: 8 occupied, P8 dual source and independent motion, recenter, pause, standby rejection and remote halves");
        assert(dm_vision_player(10,0x0000000000000102ull,0,2<<2,0,0));
        roomSensor(1,a,r);
        assert(gyro[1][1]==-2 && style[1]==2);
        assert(dm_vision_player(29,0,0,0,0,0)==3 && !dm_vision_player(29,0,0,0,0,0));
        assert(dm_vision_player(22,0,0,0,0,0) && !gyro[1][1]);
        assert(dm_vision_player(10,0x0000000000000102ull,1,2<<2,0,0));
        roomSensor(1,a,r);
        assert(!gyro[1][1] && dm_vision_player(29,0,0,0,0,0)==3);
        puts("PASS: iPhone touch gyro follows its Joy-Con R seat, can recenter, and detects motion while paused");
        assert(dm_vision_player(10,0x0202,0,1|(2<<2)|(3<<16),0xee,0));
        roomPhysical(0,DM_BTN_LEFT|DM_BTN_ZL|DM_BTN_A|DM_BTN_ZR,450,650,-320,-560);
        assert(sides[0][0]==(DM_BTN_LEFT|DM_BTN_ZL) && sides[1][1]==(DM_BTN_A|DM_BTN_ZR));
        assert(!sides[0][1] && !sides[1][0]);
        roomPadMotion(0,a,r);
        assert(!gyro[0][0] && !gyro[0][1] && !gyro[1][0] && !gyro[1][1]);
        assert(dm_vision_player(10,2,0,3,0,0));
        roomPadMotion(0,a,r);
        assert(gyro[0][0]==-2 && !gyro[0][1]);
        uint64_t oldSource = 0, newSource = 0;
        assert(dm_room_source(0,&oldSource));
        roomHeld[0] = roomEdges[0] = DM_BTN_A;
        roomMotionEvents[0] = 3;
        assert(pad_slot_free(&g_slots,&other) == 0);
        assert(roomClaimLowest(&g_slots,&other,"Joy-Con R") == 0);
        assert(dm_room_source(0,&newSource) && (newSource >> 40) != (oldSource >> 40));
        assert(!(newSource & 0x3ffffffffull) && !roomHeld[0]);
        puts("PASS: combined input separates into two seats, no duplicate gyro, source generation advances on reconnect");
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
