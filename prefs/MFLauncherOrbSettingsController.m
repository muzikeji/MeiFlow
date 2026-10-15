#import "MFLauncherOrbSettingsController.h"

#import "MFLauncherOrbImagePicker.h"

#import <Preferences/PSSpecifier.h>

@interface MFLauncherOrbSettingsController ()
@property (nonatomic, strong, nullable) MFLauncherOrbImagePicker *orbImagePicker;
@end

// A plist button's action is loaded into buttonAction; the raw key may or
// may not stay in the properties.
static BOOL MFSpecifierHasButtonAction(PSSpecifier *specifier, NSString *action) {
    return (specifier.buttonAction != NULL &&
            [NSStringFromSelector(specifier.buttonAction) isEqualToString:action]) ||
        [[specifier propertyForKey:@"action"] isEqual:action];
}

@implementation MFLauncherOrbSettingsController

- (NSArray *)specifiers {
    if (_specifiers == nil) {
        [super specifiers];
        PSSpecifier *change = [self specifierWithButtonAction:@"chooseLauncherOrbImage"];
        [change setProperty:[MFLauncherOrbImagePicker currentPreviewImage] forKey:@"iconImage"];
    }
    return _specifiers;
}

- (PSSpecifier *)specifierWithButtonAction:(NSString *)action {
    for (PSSpecifier *specifier in _specifiers) {
        if (MFSpecifierHasButtonAction(specifier, action)) return specifier;
    }
    return nil;
}

- (void)refreshPreview {
    PSSpecifier *change = [self specifierWithButtonAction:@"chooseLauncherOrbImage"];
    if (change == nil) return;
    [change setProperty:[MFLauncherOrbImagePicker currentPreviewImage] forKey:@"iconImage"];
    [self reloadSpecifier:change animated:NO];
}

- (UIView *)sourceViewForAction:(NSString *)action {
    PSSpecifier *specifier = [self specifierWithButtonAction:action];
    return specifier != nil && [self respondsToSelector:@selector(cachedCellForSpecifier:)] ?
        [self cachedCellForSpecifier:specifier] : nil;
}

- (MFLauncherOrbImagePicker *)newPicker {
    __weak typeof(self) weakSelf = self;
    return [[MFLauncherOrbImagePicker alloc] initWithPresenter:self completion:^(BOOL changed) {
        weakSelf.orbImagePicker = nil;
        if (changed) [weakSelf refreshPreview];
    }];
}

// Button actions take no argument: LauncherOrb.plist names them without a
// colon, like every other settings button (MFSettingsActionSelectorTests).
- (void)chooseLauncherOrbImage {
    if (self.orbImagePicker != nil) return;
    self.orbImagePicker = [self newPicker];
    [self.orbImagePicker presentFromSourceView:[self sourceViewForAction:@"chooseLauncherOrbImage"]];
}

- (void)resetLauncherOrbImage {
    if (self.orbImagePicker != nil) return;
    self.orbImagePicker = [self newPicker];
    [self.orbImagePicker confirmResetFromSourceView:[self sourceViewForAction:@"resetLauncherOrbImage"]];
}

@end
