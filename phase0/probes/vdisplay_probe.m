// Re-test of the CGVirtualDisplay finding with the run loop pumped and the
// object kept alive. Uses Apple's private CGVirtualDisplay API, for this probe
// only. Needs no permission and changes nothing that outlives the process.
//
// Build: clang -fobjc-arc -framework Foundation -framework CoreGraphics \
//          phase0/probes/vdisplay_probe.m -o /tmp/vdisplay_probe
// Run:   /tmp/vdisplay_probe
#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
#include <stdio.h>

@interface CGVirtualDisplayDescriptor : NSObject
@property(retain) dispatch_queue_t queue;
@property(retain) NSString *name;
@property unsigned int maxPixelsWide, maxPixelsHigh;
@property CGSize sizeInMillimeters;
@property unsigned int productID, vendorID, serialNum;
@end
@interface CGVirtualDisplayMode : NSObject
- (instancetype)initWithWidth:(unsigned)w height:(unsigned)h refreshRate:(double)r;
@end
@interface CGVirtualDisplaySettings : NSObject
@property(retain) NSArray *modes;
@property unsigned int hiDPI;
@end
@interface CGVirtualDisplay : NSObject
- (instancetype)initWithDescriptor:(CGVirtualDisplayDescriptor *)d;
- (BOOL)applySettings:(CGVirtualDisplaySettings *)s;
@property(readonly) CGDirectDisplayID displayID;
@end

static void listOnline(const char *label) {
    CGDirectDisplayID ids[16]; uint32_t n = 0;
    CGError e = CGGetOnlineDisplayList(16, ids, &n);
    printf("%s: CGGetOnlineDisplayList err=%d count=%u:", label, e, n);
    for (uint32_t i = 0; i < n; i++)
        printf(" %u(%zux%zu)", ids[i], CGDisplayPixelsWide(ids[i]), CGDisplayPixelsHigh(ids[i]));
    printf("\n");
}

int main(void) {
    @autoreleasepool {
        listOnline("before");
        CGVirtualDisplayDescriptor *d = [CGVirtualDisplayDescriptor new];
        d.queue = dispatch_get_main_queue();
        d.name = @"VNCLumos probe";
        d.maxPixelsWide = 1920; d.maxPixelsHigh = 1080;
        d.sizeInMillimeters = CGSizeMake(527, 296);
        d.vendorID = 0xEEEE; d.productID = 0x1234; d.serialNum = 1;

        CGVirtualDisplay *vd = [[CGVirtualDisplay alloc] initWithDescriptor:d];
        if (!vd) { printf("initWithDescriptor returned nil\n"); return 2; }
        printf("created displayID=%u\n", vd.displayID);

        CGVirtualDisplaySettings *s = [CGVirtualDisplaySettings new];
        s.hiDPI = 0;
        s.modes = @[[[CGVirtualDisplayMode alloc] initWithWidth:1920 height:1080 refreshRate:60]];
        printf("applySettings: %s\n", [vd applySettings:s] ? "YES" : "NO");

        for (int i = 1; i <= 5; i++) {
            [[NSRunLoop mainRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:1.0]];
            char lbl[32]; snprintf(lbl, sizeof lbl, "after %ds", i);
            listOnline(lbl);
        }
        printf("releasing display\n");
        vd = nil;
    }
    return 0;
}
