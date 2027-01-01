#import "Bridge.h"
#import "ShellGlue.h"
#import "SegSnap.h"
#import <dlfcn.h>

typedef UIViewController *(*GameRoot)(void);
static dm_glue_focus_fn focus;
static int (*soundOutput)(int);
int GameSound(int manual) { return soundOutput ? soundOutput(manual) : 0; }
static int (*physical)(int);
int GamePhysical(int active) { return physical ? physical(active) : -1; }
typedef int (*RemoteInput)(int,uint64_t,int32_t,int32_t,int32_t,int32_t);
static RemoteInput remote;
static const char *(*source)(int, uint64_t *);
NSString *GameSource(int slot, uint64_t *buttons) {
    const char *name = source ? source(slot,buttons) : NULL;
    return name ? ([NSString stringWithUTF8String:name] ?: @"Gamepad") : nil;
}
static void (*capture)(RoomTarget);
static int (*audioPacket)(int16_t *);

BOOL GameHasController(GCController *removing) {
    for (GCController *c in GCController.controllers) {
        if (c == removing) continue;
        if (c.extendedGamepad) return YES;
        if ([c.productCategory isEqualToString:@"Nintendo Switch Joy-Con (L)"] ||
            [c.productCategory isEqualToString:@"Nintendo Switch Joy-Con (R)"]) {
            GCControllerLiveInput *v = c.input;
            if (v.dpads[GCInputLeftThumbstick] || v.dpads[GCInputDirectionPad] ||
                v.buttons[GCInputButtonA] || v.buttons[GCInputButtonX]) return YES;
        }
    }
    return NO;
}
int GameSeat(int connected, uint64_t b, int32_t lx, int32_t ly, int32_t rx, int32_t ry) {
    return remote ? remote(connected,b,lx,ly,rx,ry) : 0;
}
void GameStream(NSArray<RoomPeer *> *peers) {
    RoomUsePeers(peers);
    BOOL peer = peers.count > 0;
    if (capture) capture(peer ? RoomNextFrame : NULL);
    if (!peer && audioPacket) audioPacket(NULL);
}
NSData *GameAudio(void) {
    int16_t samples[480];
    if (!audioPacket || audioPacket(samples) != 480) return nil;
    return [NSData dataWithBytes:samples length:sizeof samples];
}
static void (^didExit)(void);
static DmSegSnap *active;
static NSMutableDictionary<NSValue *, NSMutableData *> *images;
static NSMutableDictionary<NSString *,NSString *> *previous;

// The host expects the same entry point as ShellMain.m. Save snapshots per loaded image.
static void restore(void) {
    GameStream(nil);
    capture = NULL;
    remote = NULL;
    source = NULL;
    audioPacket = NULL;
    focus = NULL;
    physical = NULL;
    soundOutput = NULL;
    if (active) {
        dm_seg_snap_restore(active);
        dm_seg_snap_restore(active+1);
        active = NULL;
    }
    NSDictionary *environment = NSProcessInfo.processInfo.environment;
    for (NSString *key in environment) {
        if ([key hasPrefix:@"DM_"] && !previous[key]) unsetenv(key.UTF8String);
    }
    for (NSString *key in previous) setenv(key.UTF8String,previous[key].UTF8String,1);
    previous = nil;
}
__attribute__((used,visibility("default")))
void dm_shell_return_to_library(void) {
    if (!active) return;
    void (^finish)(void) = didExit;
    didExit = nil;
    restore();
    if (finish) finish();
}
void GameFocus(int event) { if (focus) focus(event); }
static UIViewController *fail(NSError **error, NSString *message) {
    if (error) *error = [NSError errorWithDomain:@"VisionShell" code:1 userInfo:@{NSLocalizedDescriptionKey: message}];
    return nil;
}

UIViewController *StartGame(NSURL *fw, NSDictionary<NSString *,NSString *> *env,
                            NSArray<NSString *> *args, void (^onExit)(void), NSError **error) {
    if (active || args.count < 3) return fail(error,@"無法啟動另一款遊戲");
    previous = [NSMutableDictionary new];
    NSDictionary *environment = NSProcessInfo.processInfo.environment;
    for (NSString *key in environment) {
        if ([key hasPrefix:@"DM_"]) {
            previous[key] = environment[key];
            unsetenv(key.UTF8String);
        }
    }
    for (NSString *key in env) setenv(key.UTF8String,env[key].UTF8String,1);
    NSURL *exe = [fw URLByAppendingPathComponent:fw.lastPathComponent.stringByDeletingPathExtension];
    void *handle = dlopen(exe.fileSystemRepresentation, RTLD_LAZY|RTLD_LOCAL);
    if (!handle) {
        NSString *reason = @(dlerror() ?: "Unable to load game");
        restore();
        return fail(error,reason);
    }
    Dl_info image;
    void *marker = dlsym(handle,"dmgame_image_marker");
    const int *version = dlsym(handle,"dm_glue_version");
    dm_glue_start_fn start = (dm_glue_start_fn)dlsym(handle,"dm_glue_start_game");
    GameRoot root = (GameRoot)dlsym(handle,"dm_vision_root");
    focus = (dm_glue_focus_fn)dlsym(handle,"dm_glue_focus_event");
    soundOutput = (int (*)(int))dlsym(handle,"dm_vision_sound");
    physical = (int (*)(int))dlsym(handle,"dm_vision_physical");
    source = dlsym(handle,"dm_room_source");
    remote = (RemoteInput)dlsym(handle,"dm_vision_player");
    capture = (void (*)(RoomTarget))dlsym(handle,"dm_vision_capture");
    audioPacket = (int (*)(int16_t *))dlsym(handle,"dm_vision_pcm");
    if (!marker || !dladdr(marker,&image) || !image.dli_fbase || !version || *version != DM_GLUE_VERSION ||
        !start || !root || !focus || !physical || !soundOutput || !remote || !capture || !audioPacket) {
        restore();
        return fail(error,@"請重新建置 visionOS 遊戲框架");
    }
    if (!images) images = [NSMutableDictionary new];
    NSValue *key = [NSValue valueWithPointer:image.dli_fbase];
    if (!images[key]) {
        images[key] = [NSMutableData dataWithLength:2*sizeof(DmSegSnap)];
        DmSegSnap *snap = images[key].mutableBytes;
        dm_seg_snap_save(image.dli_fbase,"__DATA",snap);
        dm_seg_snap_save(image.dli_fbase,"__DATA_DIRTY",snap+1);
    } else {
        dlclose(handle); // Keep the original reference for the lifetime of the app.
    }
    active = images[key].mutableBytes;
    const char *argv[args.count + 1];
    for (NSUInteger i=0;i<args.count;i++) argv[i] = args[i].UTF8String;
    argv[args.count] = NULL;
    const char *why = start(argv,(int)args.count,image.dli_fbase);
    if (why) {
        NSString *message = @(why);
        restore();
        return fail(error,message);
    }
    didExit = [onExit copy];
    return root();
}
