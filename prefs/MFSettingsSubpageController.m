#import "MFSettingsSubpageController.h"

#import <Preferences/PSSpecifier.h>

@implementation MFSettingsSubpageController

- (NSArray *)specifiers {
    if (_specifiers == nil) {
        NSString *name = [self.specifier propertyForKey:@"MFPlistName"];
        _specifiers = [self loadSpecifiersFromPlistName:name.length > 0 ? name : @"Root" target:self];
    }
    return _specifiers;
}

@end
