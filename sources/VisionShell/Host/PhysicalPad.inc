// P1 is the engine's real controller in slot zero. Read the current profile
// as well as receiving GC callbacks, including after focus returns from AirDrop.
static int vision_unavailable(void) {
    if (!g_view.window || g_s2_off || front_ios_quit_blocks_input()) return 1;
    UIViewController *panel = g_view.window.rootViewController.presentedViewController;
    return panel && panel.viewIfLoaded.window && !panel.isBeingDismissed;
}

__attribute__((used, visibility("default")))
int dm_vision_physical(int active) {
    if (!g_view) return -1;
    BOOL paused = !active || vision_unavailable();
    if (paused != visionPaused) {
        visionPaused = paused;
        visionKeys = 0;
        if (paused) pads_release();
        else pads_reread();
    }
    int slot = roomManaged ? roomPrimary(0)-2 : 0;
    if (slot < 0 || slot >= DM_PLAYERS || !g_slots.owner[slot]) return -1;
    if (paused) return 0;
    if (g_held[slot]) {
        read_pad(g_held[slot]);
    } else {
        for (s2_pad *d = dm_switch2_pads(); d; d = d->next)
            if (s2pad_player(d) == slot) { s2pad_read(d); break; }
    }
    return (int)(visionKeys & 0xffff);
}
