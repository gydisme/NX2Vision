#import "../App/PhoneLayout.h"

static NSDictionary *request(PhoneLayout *layout, NSString *json) {
    NSData *data = [layout reply:[json dataUsingEncoding:NSUTF8StringEncoding]];
    return data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
}
int main(int argc, char **argv) {
    @autoreleasepool {
        setenv("DM_PROFILE",argv[1],1);
        setenv("DM_PAD_LAYOUT_PORTRAIT","3d",1);
        NSString *wide = @"[1,844,390,0,0,0,0]";
        PhoneLayout *plain = [PhoneLayout new];
        NSDictionary *base = request(plain,wide);
        assert([base[@"game"] length] == 16 && ![base[@"game"] isEqual:@"unknown"]);
        assert([base[@"mode"] intValue] == 0);
        assert([request(plain,@"[2,390,844,44,0,34,0]")[@"mode"] intValue] == 1);
        assert(!request(plain,@"[1,0,0,0,0,0,0]") && !request(plain,@"[1,400,400,{},[],0,0]"));
        assert(!request(plain,@"[1,400,400,0,0,0,399]") && !request(plain,@"{}"));
        assert(plain.quality);
        assert(request(plain,@"[3,844,390,0,0,0,0,0]") && !plain.quality);
        assert(!request(plain,@"[3,844,390,0,0,0,0,2]") && !plain.quality);
        assert(request(plain,@"[3,844,390,0,0,0,0,1]") && plain.quality);
        setenv("DM_TOUCH_SIZE","small",1);
        setenv("DM_TOUCH_STICK","higher",1);
        setenv("DM_TOUCH_LAYOUT","1;2d/face:-4,0",1);
        NSDictionary *custom = request([PhoneLayout new],wide)[@"layouts"][0];
        NSDictionary *built = base[@"layouts"][0];
        assert([custom[@"stick"][1] intValue] < [built[@"stick"][1] intValue]);
        assert([custom[@"0"][2] intValue] < [built[@"0"][2] intValue]);
        assert([custom[@"0"][0] intValue] < [built[@"0"][0] intValue]-20);
        [NSUserDefaults.standardUserDefaults registerDefaults:@{@"DmPadLayout":@1,@"DmPadLayoutSplit":@0}];
        assert([request(plain,wide)[@"mode"] intValue] == 1);
        assert([request(plain,@"[2,390,844,44,0,34,0]")[@"mode"] intValue] == 0);
        puts("PASS: geometry, profile, size, stick, custom face, portrait, live saved modes, invalid input");
    }
}
