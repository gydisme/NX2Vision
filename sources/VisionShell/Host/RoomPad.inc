void dm_room_managed(int);
int dm_room_reported(int);
void dm_room_clear(void);

// Bits 32/33 are motion edges, 34...36 distinguish Joy-Con profiles,
// 37/38 report Apple sensor capability, 39 identifies the standard sideways
// shoulder aliases, and 40...63 identify the occupant.
__attribute__((used, visibility("default")))
const char *dm_room_source(int slot, uint64_t *buttons) {
    if (!g_view || g_merge || slot < 0 || slot >= DM_PLAYERS) return NULL;
    // ROOM_DISCOVERY
    if (!g_slots.owner[slot]) {
        roomResetSource(slot);
        return NULL;
    }
    *buttons = roomEdges[slot] | ((uint64_t)atomic_exchange(&roomMotionEvents[slot],0) << 32);
    *buttons |= (uint64_t)(roomSourceGeneration[slot] & 0xffffff) << 40;
    roomEdges[slot] = 0;
    // ROOM_CATEGORY
    return g_slots.last[slot];
}
static uint32_t roomEpoch;

// 10 commits the whole map, 0 restores stock behavior. Network snapshots
// address the primary or secondary of a seat only after the host assigns it.
__attribute__((used, visibility("default")))
int dm_vision_player(int op, uint64_t buttons, int32_t lx, int32_t ly, int32_t rx, int32_t ry) {
    if (!g_view || g_merge) return 0;
    // ROOM_LAYOUT
    if (op == 29) return atomic_exchange(&roomTouchMotionEvents, 0);
    if (op >= 21 && op <= 28) {
        pthread_mutex_lock(&roomSensorLock);
        dm_room_reset_imu(op-21);
        pthread_mutex_unlock(&roomSensorLock);
        return 1;
    }
    if (op >= 31 && op <= 38) return dm_room_reported(op-31);
    if (op == 10 || op == 0) {
        int managed = op == 10, paused = managed && lx;
        uint64_t map = managed ? buttons : 0;
        uint32_t modes = managed ? (uint32_t)ly : 0, rights = managed ? (uint32_t)rx : 0;
        if (managed == roomManaged && map == roomSeats && paused == roomPaused &&
            roomModes == modes && roomRights == rights && roomEpoch == (uint32_t)ry) return 1;
        pthread_mutex_lock(&roomSensorLock);
        roomPaused = 1;
        roomManaged = managed;
        roomSeats = map;
        roomModes = modes;
        roomRights = rights;
        roomEpoch = ry;
        memset(roomRemote,0,sizeof roomRemote);
        dm_room_clear();
        uint32_t mask = 0;
        for (int i = 0; i < DM_PLAYERS; ++i) {
            if (roomPrimary(i)) mask |= 1u << i;
            dm_room_reset_imu(i);
            dm_joy_attach(i,0);
        }
        dm_room_managed(managed);
        pthread_mutex_unlock(&roomSensorLock);
        // ROOM_DOCK
        dm_pad_players(managed ? mask : pad_slot_mask(&g_slots));
        for (int i = 0; i < DM_PLAYERS; ++i)
            if (roomPrimary(i) && roomMode(i)) dm_joy_attach(i,roomMode(i));
        [g_view updateControlsVisibility];
        roomPaused = paused;
        if (!paused) { publish(); pads_reread(); cp_poll(); }
        return 1;
    }
    int secondary = op > 10;
    int p = op - (secondary ? 11 : 1);
    if (p < 0 || p >= DM_PLAYERS || !roomManaged) return 0;
    if (secondary ? roomRight(p)!=15 || roomMode(p)!=3 : roomPrimary(p)!=255) return 0;
    int blocked = roomPaused || vision_unavailable();
    uint64_t b = blocked ? 0 : (buttons & 0xffff);
    roomRemote[secondary][p] = b;
    int prompt = !blocked && cp_poll();
    int supported = dm_room_reported(p);
    if (blocked || prompt || !supported) roomOutput(p,secondary,0,0,0,0,0);
    else roomOutput(p,secondary,b,lx,ly,rx,ry);
    return blocked ? 3 : prompt ? 4 : supported ? 1 : 2;
}
