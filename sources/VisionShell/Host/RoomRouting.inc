// A byte per primary input. Zero is vacant, 1 touch, 2...9 physical, 255 network.
// A right-source nibble of 14 means the seat uses one half of a system
// combined controller. Zero in dual mode means one source supplies both.
enum { ROOM_VIRTUAL_HALF = 14 };
static const uint64_t roomLeftButtons = DM_BTN_LEFT | DM_BTN_UP | DM_BTN_DOWN | DM_BTN_RIGHT |
    DM_BTN_L | DM_BTN_ZL | DM_BTN_LS | DM_BTN_MINUS | DM_BTN_LSL | DM_BTN_LSR;
_Static_assert(DM_PLAYERS == 8, "review seat encoding");
static _Atomic uint64_t roomSeats;
static _Atomic uint32_t roomRights, roomModes;
static _Atomic int roomManaged, roomPaused;
static uint64_t roomRemote[2][DM_PLAYERS], roomHeld[DM_PLAYERS], roomEdges[DM_PLAYERS];
static _Atomic unsigned roomMotionEvents[DM_PLAYERS];
static _Atomic unsigned roomTouchMotionEvents;
static int roomRailAliases[DM_PLAYERS];
static uint32_t roomSourceGeneration[DM_PLAYERS];
static unsigned roomMotionFlags[DM_PLAYERS];
static pthread_mutex_t roomSensorLock = PTHREAD_MUTEX_INITIALIZER;
void dm_room_imu(int, int, const float *, const float *, int);
void dm_room_reset_imu(int);
void dm_room_half(int, int, int, uint64_t, int32_t, int32_t, int32_t, int32_t);
static int roomMode(int p) { return (roomModes >> (2*p)) & 3; }
static int roomUpright(int p) {
    return roomMode(p) == 3 || ((roomModes >> (16+p)) & 1);
}
static int roomPrimary(int p) { return (roomSeats >> (8*p)) & 255; }
static int roomRight(int p) { return (roomRights >> (4*p)) & 15; }
static int roomSeat(int source) {
    for (int p = 0; p < DM_PLAYERS; p++)
        if (roomPrimary(p) == source || roomRight(p) == source) return p;
    return -1;
}

static void roomOutput(int p, int secondary, uint64_t b, int32_t x, int32_t y, int32_t u, int32_t v) {
    int mode = roomMode(p);
    if (!mode) {
        dm_pad_set_player(p,b,x,y,u,v);
        return;
    }
    if (mode == 3 && roomRight(p) == 0) {
        // The OS may expose an already paired controller as a single extended profile.
        dm_joy_set(p,0,b & roomLeftButtons,x,y);
        dm_joy_set(p,1,b & ~roomLeftButtons,u,v);
    } else {
        int right = mode == 2 || secondary;
        int source = secondary ? roomRight(p) : roomPrimary(p);
        int upright = roomUpright(p);
        if (upright && source >= 2 && source < DM_PLAYERS+2 && roomRailAliases[source-2]) {
            // On the sideways Apple profile, the only available shoulders are SL and SR.
            uint64_t rails = b & (DM_BTN_L | DM_BTN_R);
            b &= ~(DM_BTN_L | DM_BTN_R);
            if (rails & DM_BTN_L) b |= right ? DM_BTN_R : DM_BTN_L;
            if (rails & DM_BTN_R) b |= right ? DM_BTN_ZR : DM_BTN_ZL;
        }
        dm_room_half(p,right,upright,b,x,y,u,v);
    }
    dm_pad_set_player(p,b & DM_BTN_SHAKE,0,0,0,0);
}

static void roomLocal(int source, uint64_t b, int32_t x, int32_t y, int32_t u, int32_t v) {
    if (!roomManaged) {
        if (source == 1) dm_input_set(b,x,y,u,v);
        else dm_pad_set_player(source-2,b,x,y,u,v);
        return;
    }
    int p = roomSeat(source);
    if (p < 0 || roomPaused) return;
    if (roomRight(p) != ROOM_VIRTUAL_HALF) {
        roomOutput(p,roomRight(p)==source,b,x,y,u,v);
        return;
    }
    for (int seat = 0; seat < DM_PLAYERS; seat++) {
        if (roomPrimary(seat) != source || roomRight(seat) != ROOM_VIRTUAL_HALF) continue;
        int right = roomMode(seat) == 2;
        uint64_t keys = b & (right ? ~roomLeftButtons : roomLeftButtons);
        int32_t sx = right ? u : x, sy = right ? v : y;
        if (roomUpright(seat)) dm_joy_set(seat,right,keys,sx,sy);
        else dm_room_half(seat,right,0,keys,sx,sy,0,0);
    }
}
static void roomTouch(uint64_t b, int32_t x, int32_t y, int32_t u, int32_t v) {
    roomLocal(1,b,x,y,u,v);
}
static void roomPhysical(int p, uint64_t b, int32_t x, int32_t y, int32_t u, int32_t v) {
    roomLocal(p+2,b,x,y,u,v);
}
static void roomPlayers(uint32_t mask) {
    if (!roomManaged) dm_pad_players(mask);
}

// Motion callbacks may run off the main queue. Don't publish a sample from
// the old table after the UI has reassigned or recentered a controller.
static void roomSensor(int source, const float *acc, const float *rot) {
    float power = rot[0]*rot[0]+rot[1]*rot[1]+rot[2]*rot[2];
    if (source > 1) {
        atomic_fetch_or(&roomMotionEvents[source-2], power > 1.0f ? 3u : 1u);
    } else {
        atomic_fetch_or(&roomTouchMotionEvents, power > 1.0f ? 3u : 1u);
    }
    pthread_mutex_lock(&roomSensorLock);
    if (!roomManaged) {
        if (source == 1) dm_motion_set_switch(0,acc,rot);
        else dm_motion_set(source-2,acc,rot);
    } else if (!roomPaused) {
        int p = roomSeat(source);
        if (p >= 0 && roomRight(p) != ROOM_VIRTUAL_HALF) {
            int mode = roomMode(p);
            int shared = source > 1 && mode == 3 && !roomRight(p);
            int side = !mode || shared ? -1 : mode == 2 || roomRight(p)==source;
            dm_room_imu(p,side,acc,rot,source == 1);
            if (source == 1 && mode == 3 && !roomRight(p)) dm_room_imu(p,1,acc,rot,1);
        }
    }
    pthread_mutex_unlock(&roomSensorLock);
}
static void roomResetSource(int slot) {
    roomRailAliases[slot] = 0;
    roomHeld[slot] = roomEdges[slot] = 0;
    roomMotionEvents[slot] = 0;
    roomMotionFlags[slot] = 0;
}

static int roomClaimSlot(pad_slots *slots, const void *owner, const char *name, int lowest) {
    int slot = pad_slot_of(slots, owner);
    if (slot >= 0) return slot;
    slot = lowest ? pad_slot_take_lowest(slots, owner, name) : pad_slot_take(slots, owner, name);
    if (slot >= 0) {
        roomResetSource(slot);
        roomSourceGeneration[slot]++;
    }
    return slot;
}
static int roomClaim(pad_slots *slots, const void *owner, const char *name) { return roomClaimSlot(slots,owner,name,0); }
static int roomClaimLowest(pad_slots *slots, const void *owner, const char *name) { return roomClaimSlot(slots,owner,name,1); }

static void roomPadMotion(int slot, const float *acc, const float *rot) {
    roomSensor(slot+2,acc,rot);
}
static void roomPadClear(int slot) {
    pthread_mutex_lock(&roomSensorLock);
    int p = roomManaged ? roomSeat(slot+2) : slot;
    if (p >= 0) dm_room_reset_imu(p);
    if (slot >= 0 && slot < DM_PLAYERS) roomMotionEvents[slot] = 0;
    pthread_mutex_unlock(&roomSensorLock);
}
