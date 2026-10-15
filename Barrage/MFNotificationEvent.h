#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface MFNotificationEvent : NSObject

@property (nonatomic, copy, readonly) NSString *eventIdentifier;
@property (nonatomic, copy, readonly) NSString *sectionIdentifier;
@property (nonatomic, copy, readonly) NSString *appDisplayName;
@property (nonatomic, copy, readonly) NSString *title;
@property (nonatomic, copy, readonly) NSString *message;
@property (nonatomic, copy, readonly) NSDate *date;
// Composed in SpringBoard: the line to show, and the App-name-only line for
// a captured screen. Empty on events from an older SpringBoard.
@property (nonatomic, copy, readonly) NSString *displayLine;
@property (nonatomic, copy, readonly) NSString *privateLine;

- (instancetype)initWithEventIdentifier:(NSString *)eventIdentifier
                       sectionIdentifier:(NSString *)sectionIdentifier
                          appDisplayName:(NSString *)appDisplayName
                             displayLine:(NSString *)displayLine
                             privateLine:(NSString *)privateLine
                                    date:(NSDate *)date;

- (instancetype)init NS_UNAVAILABLE;
- (instancetype)initWithEventIdentifier:(NSString *)eventIdentifier
                       sectionIdentifier:(NSString *)sectionIdentifier
                          appDisplayName:(NSString *)appDisplayName
                                   title:(nullable NSString *)title
                                 message:(nullable NSString *)message
                                    date:(nullable NSDate *)date NS_DESIGNATED_INITIALIZER;

@end

NS_ASSUME_NONNULL_END
