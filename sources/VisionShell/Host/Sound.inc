
// Retry only a failed activation after the system has ended an interruption.
// A manual request also covers missed notifications or a stalled output unit.
__attribute__((used, visibility("default")))
int dm_vision_sound(int manual) {
    if (!g_layer || atomic_load(&g_quitting) || g_audio_bg) return 0;
    if (!manual && (g_audio_intr || !g_session_off)) return 0;
    front_ios_audio_session();
    if (g_session_off) return -1;
    // Reuse the normal foreground path. Preserve the game's queued samples,
    // player assignments and LAN session; do not change system volume.
    dm_audio_suspend(1);
    g_audio_intr = 0;
    front_ios_audio_apply();
    return 1;
}
