#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface NBNotificationEvent : NSObject

@property (nonatomic, copy, readonly) NSString *eventIdentifier;
@property (nonatomic, copy, readonly) NSString *sectionIdentifier;
@property (nonatomic, copy, readonly) NSString *appDisplayName;
@property (nonatomic, copy, readonly) NSString *title;
@property (nonatomic, copy, readonly) NSString *message;
@property (nonatomic, copy, readonly) NSDate *date;

- (instancetype)init NS_UNAVAILABLE;
- (instancetype)initWithEventIdentifier:(NSString *)eventIdentifier
                       sectionIdentifier:(NSString *)sectionIdentifier
                          appDisplayName:(NSString *)appDisplayName
                                   title:(nullable NSString *)title
                                 message:(nullable NSString *)message
                                    date:(nullable NSDate *)date NS_DESIGNATED_INITIALIZER;

@end

NS_ASSUME_NONNULL_END
