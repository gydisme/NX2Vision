// Also recognize the short accessory names when the category is generic.
// Only accept known single halves and system pairs. Never infer a side from a seat.
static NSString *roomCategory(GCController *controller) {
    NSString *category = controller.productCategory;
    if ([category hasPrefix:@"Nintendo Switch Joy-Con ("]) return category;
    for (NSString *name in @[category ?: @"", controller.vendorName ?: @""]) {
        if ([name isEqualToString:@"Joy-Con (L)"]) return @"Nintendo Switch Joy-Con (L)";
        if ([name isEqualToString:@"Joy-Con (R)"]) return @"Nintendo Switch Joy-Con (R)";
        if ([name isEqualToString:@"Joy-Con (L/R)"]) return @"Nintendo Switch Joy-Con (L/R)";
    }
    return category;
}

static BOOL roomHasControls(GCControllerLiveInput *input) {
    return input.dpads[GCInputLeftThumbstick] || input.dpads[GCInputDirectionPad] ||
           input.buttons[GCInputButtonA] || input.buttons[GCInputButtonB] ||
           input.buttons[GCInputButtonX] || input.buttons[GCInputButtonY];
}
