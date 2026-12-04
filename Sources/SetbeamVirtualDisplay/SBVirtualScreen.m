#import "SetbeamVirtualDisplay.h"

// Selector declarations only. These classes are never referenced by symbol, so a missing
// class cannot stop the app from loading.
@interface CGVirtualDisplayDescriptor : NSObject
@property (retain, nonatomic) dispatch_queue_t queue;
@property (retain, nonatomic) NSString *name;
@property (nonatomic) unsigned int maxPixelsHigh;
@property (nonatomic) unsigned int maxPixelsWide;
@property (nonatomic) CGSize sizeInMillimeters;
@property (nonatomic) unsigned int serialNum;
@property (nonatomic) unsigned int productID;
@property (nonatomic) unsigned int vendorID;
@end

@interface CGVirtualDisplayMode : NSObject
- (instancetype)initWithWidth:(NSUInteger)width height:(NSUInteger)height refreshRate:(CGFloat)refreshRate;
@end

@interface CGVirtualDisplaySettings : NSObject
@property (retain, nonatomic) NSArray *modes;
@property (nonatomic) unsigned int hiDPI;
@end

@interface CGVirtualDisplay : NSObject
@property (readonly, nonatomic) CGDirectDisplayID displayID;
- (instancetype)initWithDescriptor:(CGVirtualDisplayDescriptor *)descriptor;
- (BOOL)applySettings:(CGVirtualDisplaySettings *)settings;
@end

static NSString *SBLastFailure = @"none";

@implementation SBVirtualScreen {
    id _display;
}

+ (NSString *)lastFailure { return SBLastFailure; }

+ (BOOL)isSupported {
    Class descriptor = NSClassFromString(@"CGVirtualDisplayDescriptor");
    Class mode = NSClassFromString(@"CGVirtualDisplayMode");
    Class settings = NSClassFromString(@"CGVirtualDisplaySettings");
    Class display = NSClassFromString(@"CGVirtualDisplay");
    return descriptor && mode && settings && display
        && [descriptor instancesRespondToSelector:@selector(setMaxPixelsWide:)]
        && [descriptor instancesRespondToSelector:@selector(setSerialNum:)]
        && [mode instancesRespondToSelector:@selector(initWithWidth:height:refreshRate:)]
        && [settings instancesRespondToSelector:@selector(setHiDPI:)]
        && [display instancesRespondToSelector:@selector(initWithDescriptor:)]
        && [display instancesRespondToSelector:@selector(applySettings:)]
        && [display instancesRespondToSelector:@selector(displayID)];
}

- (nullable instancetype)initWithName:(NSString *)name
                             vendorID:(uint32_t)vendorID
                            productID:(uint32_t)productID
                               serial:(uint32_t)serial
                           pixelsWide:(NSUInteger)pixelsWide
                           pixelsHigh:(NSUInteger)pixelsHigh
                                hiDPI:(BOOL)hiDPI
                  sizeInMillimeters:(CGSize)size {
    if (!(self = [super init])) return nil;
    if (![SBVirtualScreen isSupported] || pixelsWide == 0 || pixelsHigh == 0) { SBLastFailure = @"arguments"; return nil; }
    NSUInteger scale = hiDPI ? 2 : 1;
    @try {
        CGVirtualDisplayDescriptor *descriptor = [[NSClassFromString(@"CGVirtualDisplayDescriptor") alloc] init];
        descriptor.queue = dispatch_get_main_queue();
        descriptor.name = name;
        descriptor.maxPixelsWide = (unsigned int)pixelsWide;
        descriptor.maxPixelsHigh = (unsigned int)pixelsHigh;
        descriptor.sizeInMillimeters = size;
        descriptor.vendorID = vendorID;
        descriptor.productID = productID;
        descriptor.serialNum = serial;

        CGVirtualDisplay *display = [[NSClassFromString(@"CGVirtualDisplay") alloc] initWithDescriptor:descriptor];
        if (!display || display.displayID == kCGNullDirectDisplay) { SBLastFailure = @"create"; return nil; }

        CGVirtualDisplaySettings *settings = [[NSClassFromString(@"CGVirtualDisplaySettings") alloc] init];
        settings.hiDPI = hiDPI ? 1 : 0;
        settings.modes = @[[[NSClassFromString(@"CGVirtualDisplayMode") alloc]
                            initWithWidth:pixelsWide / scale height:pixelsHigh / scale refreshRate:60]];
        if (![display applySettings:settings]) { SBLastFailure = @"settings"; return nil; }
        _display = display;
        _displayID = display.displayID;
    } @catch (NSException *exception) {
        SBLastFailure = @"exception";
        return nil;
    }
    return self;
}

@end
