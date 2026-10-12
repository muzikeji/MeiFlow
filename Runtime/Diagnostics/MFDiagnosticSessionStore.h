#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// Queue-confined persistence, independent from UIKit and all business owners.
@interface MFDiagnosticSessionStore : NSObject
- (instancetype)initWithDirectory:(NSString *)directory;
- (NSDictionary *)status;
- (NSDictionary *)startAt:(NSDate *)date requestIdentifier:(NSString *)request identity:(NSDictionary *)identity;
- (NSDictionary *)stopAt:(NSDate *)date sessionIdentifier:(NSString *)identifier reason:(NSString *)reason;
- (void)finishStopAt:(NSDate *)date;
- (void)appendDeviceLine:(NSString *)line standardError:(BOOL)standardError receivedAt:(NSDate *)date;
- (BOOL)appendDeviceData:(NSData *)data standardError:(BOOL)standardError;
- (NSDictionary *)readReport:(NSString *)identifier file:(NSString *)file offset:(NSUInteger)offset;
- (void)recordSourceState:(NSDictionary *)state;
- (BOOL)deleteReport:(NSString *)identifier;
- (NSArray<NSDictionary *> *)reports;
- (NSDictionary *)readReport:(NSString *)identifier offset:(NSUInteger)offset;
- (nullable NSDictionary *)reportForIdentifier:(NSString *)identifier;
- (void)collectCrashReports;
@end
NS_ASSUME_NONNULL_END
