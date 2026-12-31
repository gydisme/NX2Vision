void dm_room_guest(int on);
int dm_room_supports_guest(void);

// Remote input owns a real P2 slot, but never counts as a physical pad for P1.

__attribute__((used, visibility("default")))
int dm_vision_player(int connected, uint64_t buttons, int32_t lx, int32_t ly, int32_t rx, int32_t ry) {
    if (!g_view || g_merge) return 0;
    if (!connected) {
        if (g_slots.owner[1] == &remoteOwner) {
            remoteButtons = 0;
            dm_pad_set_player(1, 0, 0, 0, 0, 0);
            g_slots.owner[1] = NULL;
            dm_pad_players(pad_slot_mask(&g_slots));
            dm_room_guest(0);
            cp_poll();
        }
        return 1;
    }
    if (g_slots.owner[1] && g_slots.owner[1] != &remoteOwner) return 0;
    if (!g_slots.owner[1]) {
        dm_room_guest(1);
        g_slots.owner[1] = &remoteOwner;
        dm_pad_players(pad_slot_mask(&g_slots));
    }
    int blocked = vision_unavailable();
    remoteButtons = blocked ? 0 : buttons & 0xffff;
    int supported = dm_room_supports_guest();
    int prompt = !blocked && cp_poll();
    if (blocked || prompt || !supported)
        dm_pad_set_player(1, 0, 0, 0, 0, 0);
    else
        dm_pad_set_player(1, remoteButtons, lx, ly, rx, ry);
    return blocked ? 3 : prompt ? 4 : supported ? 1 : 2;
}
