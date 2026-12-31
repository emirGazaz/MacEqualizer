#import <Foundation/Foundation.h>
NS_ASSUME_NONNULL_BEGIN
@interface Audio : NSObject
- (nullable NSString *)start;
- (void)stop;
- (void)setBand:(int)index gain:(int)db;
- (BOOL)routeValid;
- (BOOL)observeOutputs:(void (^)(void))handler;
@property (readonly) int32_t errorCode;
@property (readonly) NSString *outputUID;
@property (readonly) NSDictionary<NSString *, NSString *> *outputs;
@end
NS_ASSUME_NONNULL_END
