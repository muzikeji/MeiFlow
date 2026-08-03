#import "NBNotificationEvent.h"

static NSString *NBSanitizedNotificationText(NSString *value) {
    if (![value isKindOfClass:NSString.class]) {
        return @"";
    }

    return [[value stringByReplacingOccurrencesOfString:@"\r" withString:@" "]
        stringByReplacingOccurrencesOfString:@"\n" withString:@" "];
}

@implementation NBNotificationEvent

- (instancetype)initWithEventIdentifier:(NSString *)eventIdentifier
                       sectionIdentifier:(NSString *)sectionIdentifier
                          appDisplayName:(NSString *)appDisplayName
                                   title:(NSString *)title
                                 message:(NSString *)message
                                    date:(NSDate *)date {
    self = [super init];
    if (self) {
        _eventIdentifier = [eventIdentifier copy];
        _sectionIdentifier = [sectionIdentifier copy];
        _appDisplayName = [appDisplayName copy];
        _title = NBSanitizedNotificationText(title);
        _message = NBSanitizedNotificationText(message);
        _date = [date copy] ?: [NSDate date];
    }
    return self;
}

@end
