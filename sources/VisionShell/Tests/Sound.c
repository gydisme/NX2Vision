#include <assert.h>
#include <stdatomic.h>
#include <stdio.h>
static int g_layer = 1, g_audio_intr, g_audio_bg, g_session_off;
static _Atomic int g_quitting;
static int activationFails, calls, suspended, restarts;
static void front_ios_audio_session(void) { calls++; g_session_off = activationFails; }
static void dm_audio_suspend(int value) { suspended = value; }
static void front_ios_audio_apply(void) {
    assert(suspended && !g_audio_intr && !g_audio_bg && !g_session_off);
    restarts++;
    dm_audio_suspend(0);
}
#include "../Host/Sound.inc"
int main(void) {
    assert(!dm_vision_sound(0) && !calls);
    g_audio_intr = 1;
    assert(!dm_vision_sound(0) && !calls);
    activationFails = 1;
    assert(dm_vision_sound(1) == -1 && !restarts && g_audio_intr);
    g_audio_intr = activationFails = 0;
    assert(dm_vision_sound(0) == 1 && restarts == 1 && !suspended);
    assert(dm_vision_sound(1) == 1 && restarts == 2);
    g_audio_bg = 1;
    assert(!dm_vision_sound(1));
    g_audio_bg = 0; g_quitting = 1;
    assert(!dm_vision_sound(1) && restarts == 2);
    puts("PASS: simulated audio activation failure, delayed retry, manual restart, background and quit guards");
}
