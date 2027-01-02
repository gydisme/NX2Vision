#import "PhoneLayout.h"
#import "DmPadGeometry.h"

static int mode(const char *value) {
    if (!value) return -1;
    if (!strcmp(value,"3d") || !strcmp(value,"full") || !strcmp(value,"1")) return 1;
    if (!strcmp(value,"2d") || !strcmp(value,"0")) return 0;
    if (!strcmp(value,"tap") || !strcmp(value,"2")) return 2;
    return -1;
}

static NSArray *box(CGPoint p, CGFloat width, CGFloat height) {
    return @[@(round(p.x)), @(round(p.y)), @(round(width)), @(round(height))];
}
static NSArray *circle(CGPoint p, CGFloat r) { return box(p, 2*r, 2*r); }
static NSArray *rect(CGRect r) {
    return box(CGPointMake(CGRectGetMidX(r), CGRectGetMidY(r)), r.size.width, r.size.height);
}
static NSDictionary *controls(DmPadGeo g, BOOL full) {
    NSMutableDictionary *items = [NSMutableDictionary dictionary];
    items[@"stick"] = circle(g.stick, g.stickR);
    items[@"menu"] = circle(g.swap, g.swapR);
    NSArray *shoulders = @[@"8", @"6", @"9", @"7"];
    for (int i = 0; i < 4; i++) {
        items[@(i).stringValue] = circle(g.faceKey[i], g.faceR);
        items[shoulders[i]] = circle(g.drop[i], g.dropR[i]);
    }
    items[@"11"] = rect(g.pill[DM_PAD_MINUS]);
    items[@"10"] = rect(g.pill[DM_PAD_PLUS]);
    if (full) {
        items[@"4"] = circle(g.click[0], g.clickR);
        items[@"5"] = circle(g.click[1], g.clickR);
        items[@"dpad"] = circle(g.dpad, g.dpadR);
    }
    return items;
}

@interface PhoneLayout ()
@property(atomic, readwrite) BOOL quality;
@end
@implementation PhoneLayout {
    NSString *_game;
    DmPadLayout _layout;
    DmPadOptions _options[2];
    int _landscape, _portrait;
}
- (instancetype)init {
    if (!(self = [super init])) return nil;
    NSString *path = @(getenv("DM_PROFILE") ?: "");
    NSString *folder = path.stringByDeletingLastPathComponent.lastPathComponent.stringByDeletingPathExtension;
    if (folder.length == 22 && [folder hasPrefix:@"DmGame"]) {
        NSString *tid = [folder substringFromIndex:6].uppercaseString;
        NSCharacterSet *hex = [NSCharacterSet characterSetWithCharactersInString:@"0123456789ABCDEF"];
        if ([tid rangeOfCharacterFromSet:hex.invertedSet].location == NSNotFound) _game = tid;
    }
    _landscape = mode(getenv("DM_PROF_PAD_LAYOUT"));
    _portrait = mode(getenv("DM_PAD_LAYOUT_PORTRAIT"));
    if (_landscape < 0) {
        NSString *profile = [NSString stringWithContentsOfFile:path encoding:NSUTF8StringEncoding error:nil];
        for (NSString *line in [profile componentsSeparatedByCharactersInSet:NSCharacterSet.newlineCharacterSet]) {
            if ([line hasPrefix:@"pad_layout\t"]) _landscape = mode([line substringFromIndex:11].UTF8String);
        }
        if (_landscape < 0) _landscape = 0;
    }
    dm_pad_layout_parse(getenv("DM_TOUCH_LAYOUT"), &_layout);
    const char *size = getenv("DM_TOUCH_SIZE"), *stick = getenv("DM_TOUCH_STICK");
    const char *ps = getenv("DM_TOUCH_SIZE_PORTRAIT"), *pt = getenv("DM_TOUCH_STICK_PORTRAIT");
    _options[0] = (DmPadOptions){dm_pad_size_scale(size), dm_pad_stick_place(stick), &_layout};
    _options[1] = (DmPadOptions){dm_pad_size_scale(ps && *ps ? ps : size),
                               dm_pad_stick_place(pt && *pt ? pt : stick), &_layout};
    return self;
}
- (NSData *)reply:(NSData *)request {
    if (request.length > 160) return nil;
    NSArray *a = [NSJSONSerialization JSONObjectWithData:request options:0 error:nil];
    if (![a isKindOfClass:NSArray.class] || (a.count != 7 && a.count != 8)) return nil;
    for (NSNumber *n in a) {
        if (![n isKindOfClass:NSNumber.class] || !isfinite(n.doubleValue) ||
            n.doubleValue < 0 || n.doubleValue > 65535) return nil;
    }
    CGFloat w = [a[1] doubleValue], h = [a[2] doubleValue];
    UIEdgeInsets safe = UIEdgeInsetsMake([a[3] doubleValue], [a[4] doubleValue],
                                         [a[5] doubleValue], [a[6] doubleValue]);
    if (MAX(w,h) > 8192 || w-safe.left-safe.right < 160 || h-safe.top-safe.bottom < 120 ||
        MAX(safe.top,safe.bottom) > h/4) return nil;
    if (a.count == 8 && ![a[7] isEqual:@0] && ![a[7] isEqual:@1]) return nil;
    self.quality = a.count == 7 || [a[7] boolValue];
    CGRect bounds = CGRectMake(0,0,w,h);
    DmLayout screen = dm_layout(bounds, safe, NO, CGRectNull, 16./9.);
    BOOL split = screen.separated;
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    NSNumber *saved = [defaults objectForKey:split ? @"DmPadLayoutSplit" : @"DmPadLayout"];
    if (!saved && split && _portrait < 0) saved = [defaults objectForKey:@"DmPadLayout"];
    int current = saved ? saved.intValue : (split && _portrait >= 0 ? _portrait : _landscape);
    DmPadOptions opts = _options[split ? 1 : 0];
    int snapshot = self.hostLayout - 1;
    int live = snapshot & 3;
    BOOL custom = snapshot >= 0x80 && snapshot <= 0xff;
    DmPadLayout arrangement;
    BOOL useSnapshot = ((snapshot >= 0 && snapshot <= 6) || custom) && live <= 2;
    if (useSnapshot) {
        current = live;
        BOOL hostSplit = (snapshot & 4) != 0;
        opts = _options[hostSplit ? 1 : 0];
        if (hostSplit != split) {
            arrangement = _layout;
            for (int mode = 0; mode < 2; ++mode) {
                int from = (hostSplit ? DM_PAD_SET_2D_SPLIT : DM_PAD_SET_2D) + mode;
                int to = (split ? DM_PAD_SET_2D_SPLIT : DM_PAD_SET_2D) + mode;
                memcpy(arrangement.dx[to], _layout.dx[from], sizeof arrangement.dx[to]);
                memcpy(arrangement.dy[to], _layout.dy[from], sizeof arrangement.dy[to]);
            }
            opts.layout = &arrangement;
        }
    }
    NSMutableDictionary *result = [@{
        @"id":a[0], @"game":_game ?: @"unknown", @"mode":@(current), @"video":rect(screen.game),
        @"layouts":@[controls(dm_pad_geo(bounds, safe, screen, NO, opts), NO),
                     controls(dm_pad_geo(bounds, safe, screen, YES, opts), YES)]
    } mutableCopy];
    if (useSnapshot && custom && current != 2) result[@"controls"] = @((snapshot >> 3) & 15);
    return [NSJSONSerialization dataWithJSONObject:result options:NSJSONWritingSortedKeys error:nil];
}
@end
