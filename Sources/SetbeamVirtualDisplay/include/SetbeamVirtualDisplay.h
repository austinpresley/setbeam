#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>

NS_ASSUME_NONNULL_BEGIN

/// One extra display of this Mac, owned by the object. macOS removes the display when
/// the object is released or the process exits.
///
/// CoreGraphics' virtual display classes are undocumented. They are looked up at run time,
/// so Setbeam still launches if a macOS release removes or changes them; creation then
/// returns nil and `isSupported` is NO.
@interface SBVirtualScreen : NSObject

+ (BOOL)isSupported;

/// The step at which the most recent creation on this thread failed, for the session log.
+ (NSString *)lastFailure;

/// `pixelsWide` and `pixelsHigh` are the backing pixels. With `hiDPI`, the display's
/// default mode is half that size in points at 2x. `vendorID`, `productID` and `serial`
/// determine the display UUID, so equal values give the same UUID across launches.
- (nullable instancetype)initWithName:(NSString *)name
                             vendorID:(uint32_t)vendorID
                            productID:(uint32_t)productID
                               serial:(uint32_t)serial
                           pixelsWide:(NSUInteger)pixelsWide
                           pixelsHigh:(NSUInteger)pixelsHigh
                                hiDPI:(BOOL)hiDPI
                  sizeInMillimeters:(CGSize)size;

- (instancetype)init NS_UNAVAILABLE;

@property (nonatomic, readonly) CGDirectDisplayID displayID;

@end

NS_ASSUME_NONNULL_END
