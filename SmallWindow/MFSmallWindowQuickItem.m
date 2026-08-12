#import "MFSmallWindowQuickItem.h"

@interface MFSmallWindowQuickItem ()

@property (nonatomic, copy, readwrite) NSString *identifier;
@property (nonatomic, assign, readwrite) MFSmallWindowQuickItemKind kind;
@property (nonatomic, copy, readwrite) NSString *displayName;
@property (nonatomic, copy, readwrite) NSString *sectionIdentifier;
@property (nonatomic, copy, readwrite, nullable) NSString *bundleIdentifier;
@property (nonatomic, copy, readwrite, nullable) NSString *functionIdentifier;
@property (nonatomic, copy, readwrite, nullable) NSString *systemImageName;

@end

@implementation MFSmallWindowQuickItem

+ (instancetype)applicationWithIdentifier:(NSString *)identifier
                          bundleIdentifier:(NSString *)bundleIdentifier
                               displayName:(NSString *)displayName
                         sectionIdentifier:(NSString *)sectionIdentifier {
    MFSmallWindowQuickItem *item = [self new];
    item.identifier = identifier;
    item.kind = MFSmallWindowQuickItemKindApplication;
    item.bundleIdentifier = bundleIdentifier;
    item.displayName = displayName;
    item.sectionIdentifier = sectionIdentifier;
    return item;
}

+ (instancetype)functionWithIdentifier:(NSString *)identifier
                     functionIdentifier:(NSString *)functionIdentifier
                            displayName:(NSString *)displayName
                      sectionIdentifier:(NSString *)sectionIdentifier
                        systemImageName:(NSString *)systemImageName {
    MFSmallWindowQuickItem *item = [self new];
    item.identifier = identifier;
    item.kind = MFSmallWindowQuickItemKindFunction;
    item.functionIdentifier = functionIdentifier;
    item.displayName = displayName;
    item.sectionIdentifier = sectionIdentifier;
    item.systemImageName = systemImageName;
    return item;
}

@end
