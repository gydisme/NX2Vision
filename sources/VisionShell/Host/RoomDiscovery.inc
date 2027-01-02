// The notification can precede the input profile. Reconcile only when the
// inventory changes or the current input object needs its handler restored.
static void roomDiscoverControllers(void) {
    static NSString *lastRoster;
    NSArray<GCController *> *now = GCController.controllers;
    NSMutableString *roster = [NSMutableString stringWithFormat:@"count=%lu", (unsigned long)now.count];
    BOOL reconcile = NO;
    for (GCController *controller in now) {
        int slot = pad_slot_of(&g_slots, (__bridge const void *)controller);
        BOOL usable = pad_usable(controller);
        [roster appendFormat:@" [%@ extended=%d usable=%d slot=%d]",
            roomCategory(controller) ?: @"unknown", controller.extendedGamepad != nil, usable, slot + 1];
        if (!usable) continue;
        if (slot < 0) {
            if (!g_press_to_join && pad_slot_mask(&g_slots) != (1u << DM_PLAYERS) - 1) reconcile = YES;
            continue;
        }
        GCExtendedGamepad *pad = controller.extendedGamepad;
        BOOL listening = pad ? pad.valueChangedHandler != nil : controller.input.elementValueDidChangeHandler != nil;
        if (!listening && pad_listen(controller)) {
            roomResetSource(slot);
            roomSourceGeneration[slot]++;
            read_pad(controller);
        }
    }
    for (int slot = 0; slot < DM_PLAYERS; slot++) {
        if (g_held[slot] && [now indexOfObjectIdenticalTo:g_held[slot]] == NSNotFound) reconcile = YES;
    }
    if (![lastRoster isEqualToString:roster]) {
        LOG("GameController inventory %s", roster.UTF8String);
        lastRoster = [roster copy];
    }
    if (reconcile) [g_view padsChanged:nil];
}
