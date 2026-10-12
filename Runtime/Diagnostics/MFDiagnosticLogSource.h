#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN
/// A system-wide unified-log stream. No process, subsystem, or feature predicate.
/// All callbacks and state changes are confined to the supplied serial queue.
@interface MFDiagnosticLogSource : NSObject
@property (nonatomic, copy, nullable) void (^rawHandler)(NSData *data,BOOL standardError);
@property (nonatomic, copy, nullable) void (^lineHandler)(NSString *line, BOOL standardError);
@property (nonatomic, copy, nullable) void (^exitHandler)(int status);
@property (nonatomic, readonly) pid_t processIdentifier;
- (instancetype)initWithQueue:(dispatch_queue_t)queue;
- (BOOL)startWithError:(NSError **)error;
- (void)stop;
#if defined(MF_DIAGNOSTIC_TESTING)
- (BOOL)startExecutable:(NSString *)path arguments:(NSArray<NSString *> *)arguments error:(NSError **)error;
#endif
@end
NS_ASSUME_NONNULL_END
