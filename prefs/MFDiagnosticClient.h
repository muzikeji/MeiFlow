#import <Foundation/Foundation.h>
NS_ASSUME_NONNULL_BEGIN
@interface MFDiagnosticClient : NSObject
+ (void)request:(NSDictionary *)request completion:(void (^)(NSDictionary *response))completion;
+ (void)exportReport:(NSDictionary *)report completion:(void (^)(NSURL * _Nullable archive,NSError * _Nullable error))completion;
@end
NS_ASSUME_NONNULL_END
