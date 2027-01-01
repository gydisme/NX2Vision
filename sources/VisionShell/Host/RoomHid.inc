// Managed seats own their motion history, including the two separate streams
// an application can request for a JoyDual controller.
void dm_room_imu(int p, int side, const float *acc, const float *rot, int phone) {
    if (p < 0 || p >= DM_PLAYERS) return;
    if (side < 0 || side == 0 || atomic_load(&g_joy_sides[p]) == 2)
        motion_set_to(&g_motion[p], p, acc, rot, phone, 0);
    if (side == 0 || side == 1) {
        atomic_fetch_or(&g_joy_reported[p], 1u << side);
        motion_set_to(&g_joy_motion[p][side], p, acc, rot, phone, 0);
    }
}
void dm_room_reset_imu(int p) {
    if (p < 0 || p >= DM_PLAYERS) return;
    dm_motion_clear(p);
    dm_motion_clear_hid(p);
    for (int s = 0; s < 2; ++s) {
        live_motion *m = &g_joy_motion[p][s];
        pthread_mutex_lock(&m->mu);
        m->last_ns = m->received_ns = 0;
        m->count = 0;
        motion_rest_reset(&m->rest);
        pthread_mutex_unlock(&m->mu);
    }
    atomic_store(&g_joy_reported[p],0);
}
void dm_room_half(int p, int right, uint64_t b, int32_t x, int32_t y, int32_t u, int32_t v) {
    int32_t axes[] = {x,y,u,v};
    uint64_t keys = room_fold(right ? STYLE_JOYRIGHT : STYLE_JOYLEFT, b, axes, 1);
    if (b & (DM_BTN_ZL | DM_BTN_ZR)) keys |= right ? DM_BTN_R : DM_BTN_L;
    dm_joy_set(p,right,keys,axes[2*right],axes[2*right+1]);
}
