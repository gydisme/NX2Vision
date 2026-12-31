// Interleaved PCM16 at 48 kHz. Never allocate, wait or start networking on RemoteIO.
enum { room_capacity = 4096 };
static int16_t roomSamples[room_capacity];
static _Atomic unsigned roomHead, roomTail;
static _Atomic int roomListening;
static atomic_flag roomProducer = ATOMIC_FLAG_INIT;
static void room_audio(const int16_t *src, unsigned frames, int ch) {
    if (!atomic_load(&roomListening) || !src || ch < 1 || ch > 8 || atomic_flag_test_and_set(&roomProducer)) return;
    unsigned pos = atomic_load(&roomHead);
    if (frames <= room_capacity - (pos - atomic_load(&roomTail))) {
        for (unsigned i = 0; i < frames; ++i, src += ch) {
            int sum = 0;
            for (int j = 0; j < ch; ++j) sum += src[j];
            roomSamples[pos++ % room_capacity] = (int16_t)(sum / ch);
        }
        atomic_store(&roomHead, pos);
    }
    atomic_flag_clear(&roomProducer);
}

__attribute__((used, visibility("default")))
int dm_vision_pcm(int16_t *out) {
    if (!out) {
        atomic_store(&roomListening, 0);
        atomic_store(&roomTail, atomic_load(&roomHead));
        return 0;
    }
    atomic_store(&roomListening, 1);
    unsigned tail = atomic_load(&roomTail), count = atomic_load(&roomHead) - tail;
    if (count < 960) return 0;
    if (count > 2880) tail += count - 960;
    // One 20 ms packet of mono PCM at 24 kHz.
    for (int i = 0; i < 480; ++i, tail += 2)
        out[i] = (roomSamples[tail % room_capacity] + roomSamples[(tail+1) % room_capacity]) / 2;
    atomic_store(&roomTail, tail);
    return 480;
}
