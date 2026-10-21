#import <Preferences/PSSpecifier.h>
#import <roothide.h>

static char MFSettingsIconTraitRegistrationKey;

static BOOL MFIsMeiFlowSettingsCell(PSTableCell *cell) {
    return [[cell.specifier propertyForKey:@"id"] isEqual:@"com.xcode.meiflow.preferences"];
}

static UIImage *MFSettingsImageForCell(PSTableCell *cell) {
    if (!MFIsMeiFlowSettingsCell(cell)) return nil;
    NSString *name = cell.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark
        ? @"icon" : @"icon-dark";
    // Load only the resources. Entry visibility and navigation never depend on
    // eagerly loading a custom bundle controller or the preferences executable.
    NSBundle *bundle = [NSBundle bundleWithPath:jbroot(@"/Library/PreferenceBundles/MeiFlowPrefs.bundle")];
    if (bundle == nil) return nil;
    return [UIImage imageNamed:name inBundle:bundle compatibleWithTraitCollection:cell.traitCollection];
}

static void MFRefreshSettingsIcon(PSTableCell *cell) {
    UIImage *image = MFSettingsImageForCell(cell);
    if (image != nil) cell.icon = image;
}

static void MFObserveSettingsIcon(PSTableCell *cell) {
    if (!MFIsMeiFlowSettingsCell(cell)) return;
    // 1.0.2: the trait registration exists from iOS 17. On iOS 16 the
    // PSTableCell traitCollectionDidChange: hook (Tweak.xm) refreshes the icon.
    if (@available(iOS 17.0, *)) {
        if (objc_getAssociatedObject(cell, &MFSettingsIconTraitRegistrationKey) == nil) {
            id registration = [cell registerForTraitChanges:@[UITraitUserInterfaceStyle.class, UITraitDisplayScale.class]
                withHandler:^(id<UITraitEnvironment> environment, __unused UITraitCollection *previous) {
                    // Cells can be reused for another preference. Recheck the exact
                    // entry at delivery instead of retaining its previous identity.
                    MFRefreshSettingsIcon((PSTableCell *)environment);
                }];
            objc_setAssociatedObject(cell, &MFSettingsIconTraitRegistrationKey, registration, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
    }
    MFRefreshSettingsIcon(cell);
}
