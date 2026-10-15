#import "MFNotificationEvent.h"

static NSString *MFSanitizedNotificationText(NSString *value) {
    if (![value isKindOfClass:NSString.class]) {
        return @"";
    }

    return [[value stringByReplacingOccurrencesOfString:@"\r" withString:@" "]
        stringByReplacingOccurrencesOfString:@"\n" withString:@" "];
}

@implementation MFNotificationEvent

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
        _title = MFSanitizedNotificationText(title);
        _message = MFSanitizedNotificationText(message);
        _date = [date copy] ?: [NSDate date];
        _displayLine = @"";
        _privateLine = @"";
    }
    return self;
}

- (instancetype)initWithEventIdentifier:(NSString *)eventIdentifier
                       sectionIdentifier:(NSString *)sectionIdentifier
                          appDisplayName:(NSString *)appDisplayName
                             displayLine:(NSString *)displayLine
                             privateLine:(NSString *)privateLine
                                    date:(NSDate *)date {
    self = [self initWithEventIdentifier:eventIdentifier sectionIdentifier:sectionIdentifier
                          appDisplayName:appDisplayName title:@"" message:@"" date:date];
    if (self) {
        _displayLine = MFSanitizedNotificationText(displayLine);
        _privateLine = MFSanitizedNotificationText(privateLine);
    }
    return self;
}

@end
