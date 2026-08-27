#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSUInteger, MFSmallWindowQuickItemKind) {
    MFSmallWindowQuickItemKindApplication = 0,
    MFSmallWindowQuickItemKindFunction
};

/// Immutable presentation/action descriptor. Persistence stores only
/// `identifier`; every open rebuilds the descriptor from current device state.
@interface MFSmallWindowQuickItem : NSObject

@property (nonatomic, copy, readonly) NSString *identifier;
@property (nonatomic, assign, readonly) MFSmallWindowQuickItemKind kind;
@property (nonatomic, copy, readonly) NSString *displayName;
@property (nonatomic, copy, readonly) NSString *sectionIdentifier;
@property (nonatomic, copy, readonly, nullable) NSString *bundleIdentifier;
@property (nonatomic, copy, readonly, nullable) NSString *functionIdentifier;
@property (nonatomic, copy, readonly, nullable) NSString *systemImageName;

+ (instancetype)applicationWithIdentifier:(NSString *)identifier
                          bundleIdentifier:(NSString *)bundleIdentifier
                               displayName:(NSString *)displayName
                         sectionIdentifier:(NSString *)sectionIdentifier;

+ (instancetype)functionWithIdentifier:(NSString *)identifier
                     functionIdentifier:(NSString *)functionIdentifier
                            displayName:(NSString *)displayName
                      sectionIdentifier:(NSString *)sectionIdentifier
                        systemImageName:(NSString *)systemImageName;

@end

NS_ASSUME_NONNULL_END
