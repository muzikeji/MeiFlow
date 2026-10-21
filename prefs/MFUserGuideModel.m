#import "MFUserGuideModel.h"

static BOOL MFUserGuideStringsValid(id value) {
    if (![value isKindOfClass:NSArray.class] || [value count] == 0) return NO;
    for (id item in value) {
        if (![item isKindOfClass:NSString.class] || [item length] == 0) return NO;
    }
    return YES;
}

@interface MFUserGuidePage ()
- (nullable instancetype)initWithDictionary:(NSDictionary *)dictionary;
@end

@implementation MFUserGuidePage

- (instancetype)initWithDictionary:(NSDictionary *)dictionary {
    if (![dictionary isKindOfClass:NSDictionary.class]) return nil;
    NSString *title = dictionary[@"title"];
    NSString *lead = dictionary[@"lead"];
    if (![title isKindOfClass:NSString.class] || title.length == 0) return nil;
    if (![lead isKindOfClass:NSString.class] || lead.length == 0) return nil;
    id items = dictionary[@"items"];
    id sections = dictionary[@"sections"];
    BOOL hasItems = MFUserGuideStringsValid(items);
    BOOL hasSections = NO;
    if ([sections isKindOfClass:NSArray.class] && [sections count] > 0) {
        hasSections = YES;
        for (id section in sections) {
            NSString *sectionTitle = [section isKindOfClass:NSDictionary.class] ? section[@"title"] : nil;
            if (![sectionTitle isKindOfClass:NSString.class] || sectionTitle.length == 0 ||
                !MFUserGuideStringsValid(section[@"items"])) {
                hasSections = NO;
                break;
            }
        }
    }
    // Exactly one of the two: a page is a list or a grouped list, never both or neither.
    if (hasItems == hasSections) return nil;
    self = [super init];
    if (self != nil) {
        _title = [title copy];
        _lead = [lead copy];
        _items = hasItems ? [items copy] : @[];
        NSMutableArray *normalized = [NSMutableArray array];
        if (hasSections) {
            for (NSDictionary *section in sections) {
                [normalized addObject:@{ @"title": section[@"title"], @"items": section[@"items"] }];
            }
        }
        _sections = [normalized copy];
    }
    return self;
}

@end

@implementation MFUserGuideModel

+ (instancetype)modelWithDictionary:(NSDictionary *)dictionary {
    if (![dictionary isKindOfClass:NSDictionary.class]) return nil;
    id version = dictionary[@"version"];
    if (![version isKindOfClass:NSNumber.class] || [version integerValue] < 1) return nil;
    id pages = dictionary[@"pages"];
    if (![pages isKindOfClass:NSArray.class] || [pages count] == 0) return nil;
    NSMutableArray<MFUserGuidePage *> *parsed = [NSMutableArray arrayWithCapacity:[pages count]];
    for (id page in pages) {
        MFUserGuidePage *item = [[MFUserGuidePage alloc] initWithDictionary:page];
        if (item == nil) return nil;
        [parsed addObject:item];
    }
    MFUserGuideModel *model = [[self alloc] init];
    if (model != nil) {
        model->_version = [version integerValue];
        model->_pages = [parsed copy];
    }
    return model;
}

- (NSString *)primaryButtonTitleForPageAtIndex:(NSUInteger)index {
    return index + 1 < self.pages.count ? @"下一页" : @"开始使用";
}

- (BOOL)shouldPresentAutomaticallyAfterSeenVersion:(NSInteger)seenVersion {
    return seenVersion < self.version;
}

@end
