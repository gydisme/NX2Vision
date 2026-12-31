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
    if (!g_slots.owner[0]) return -1;
    if (paused) return 0;
    if (g_held[0]) {
        read_pad(g_held[0]);
    } else {
        for (s2_pad *d = dm_switch2_pads(); d; d = d->next)
            if (s2pad_player(d) == 0) { s2pad_read(d); break; }
    }
    return (int)(visionKeys & 0xffff);
}
