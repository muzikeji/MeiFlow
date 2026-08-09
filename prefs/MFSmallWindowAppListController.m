#import "MFSmallWindowAppListController.h"

#import "../SmallWindow/MFSmallWindowAppCatalog.h"
#import <Preferences/PSSpecifier.h>

static NSString * const MFSmallWindowAppListBundleIdentifierProperty =
    @"MFSmallWindowBundleIdentifier";

@interface MFSmallWindowAppListController ()

@property (nonatomic, strong) MFSmallWindowAppCatalog *appCatalog;

@end

@implementation MFSmallWindowAppListController

- (instancetype)init {
    self = [super init];
    if (self != nil) {
        _appCatalog = MFSmallWindowAppCatalog.sharedCatalog;
    }
    return self;
}

- (NSArray *)specifiers {
    if (_specifiers != nil) {
        return _specifiers;
    }
    [self.appCatalog reload];
    NSMutableArray<PSSpecifier *> *specifiers = [NSMutableArray array];
    PSSpecifier *group = [PSSpecifier groupSpecifierWithName:
        @"小窗快捷应用（临时入口）"];
    [group setProperty:
        @"当前先开放微信、抖音和 QQ。这里与底角启动器读取同一份有序目录；关闭全部开关会保留空列表，不会自动恢复默认。"
              forKey:PSFooterTextGroupKey];
    [specifiers addObject:group];

    for (NSDictionary<NSString *, NSString *> *application
            in self.appCatalog.knownApplications) {
        NSString *bundleIdentifier =
            application[MFSmallWindowAppCatalogBundleIdentifierKey];
        NSString *displayName =
            application[MFSmallWindowAppCatalogDisplayNameKey];
        if (bundleIdentifier.length == 0 || displayName.length == 0) {
            continue;
        }
        PSSpecifier *specifier = [PSSpecifier
            preferenceSpecifierNamed:displayName
                             target:self
                                set:@selector(setApplicationEnabled:specifier:)
                                get:@selector(applicationEnabled:)
                             detail:Nil
                               cell:PSSwitchCell
                               edit:Nil];
        specifier.identifier = bundleIdentifier;
        [specifier setProperty:bundleIdentifier
                        forKey:MFSmallWindowAppListBundleIdentifierProperty];
        [specifiers addObject:specifier];
    }
    _specifiers = specifiers;
    return _specifiers;
}

- (void)viewWillAppear:(BOOL)animated {
    [self.appCatalog reload];
    [super viewWillAppear:animated];
    [self reloadSpecifiers];
}

- (NSNumber *)applicationEnabled:(PSSpecifier *)specifier {
    NSString *bundleIdentifier = [specifier
        propertyForKey:MFSmallWindowAppListBundleIdentifierProperty];
    return @([self.appCatalog
        isBundleIdentifierEnabled:bundleIdentifier ?: @""]);
}

- (void)setApplicationEnabled:(NSNumber *)value
                    specifier:(PSSpecifier *)specifier {
    NSString *bundleIdentifier = [specifier
        propertyForKey:MFSmallWindowAppListBundleIdentifierProperty];
    NSError *error = nil;
    BOOL succeeded = [self.appCatalog
        setBundleIdentifier:bundleIdentifier ?: @""
                    enabled:value.boolValue
                      error:&error];
    if (succeeded) {
        return;
    }
    [self reloadSpecifier:specifier animated:YES];
    UIAlertController *alert = [UIAlertController
        alertControllerWithTitle:@"无法保存小窗应用"
                         message:error.localizedDescription ?: @"偏好设置写入失败。"
                  preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"好"
                                             style:UIAlertActionStyleDefault
                                           handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

@end
