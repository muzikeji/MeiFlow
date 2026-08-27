- (void)showStartupPlaceholderForBundleIdentifier:
        (NSString *)bundleIdentifier {
    MFSmallWindowStartupRole role =
        MFSmallWindowStartupRoleForContext(self.context);
    [self.context.startupPlaceholderController
        showForBundleIdentifier:bundleIdentifier role:role];
    MFSmallWindowService *root = self.routerMode ? self : self.router;
    [self.context.startupPlaceholderController
        setSystemSwitcherVisuallyOccluded:
            root.switcherVisualOcclusionActive];
}

- (void)reconcileStartupPlaceholderForBundleIdentifier:
        (NSString *)bundleIdentifier
                                           nativeHostSize:(CGSize)nativeHostSize
                                                presenter:
        (MFSmallWindowShellPresenter *)presenter {
    MFSmallWindowStartupRole role =
        MFSmallWindowStartupRoleForContext(self.context);
    NSDictionary<NSString *, id> *alignment =
        [self.context.startupPlaceholderController
            reconcileForBundleIdentifier:bundleIdentifier
                           nativeHostSize:nativeHostSize
                                    role:role
                               presenter:presenter];
    if (alignment == nil) {
        return;
    }
    NSLog(@"[MeiFlow] startup-placeholder stage=geometry-reconciled bundle=%@ aligned=%d placeholderDelta=%.3f shellDelta=%.3f target=%@ shell=%@",
          bundleIdentifier,
          [alignment[@"aligned"] boolValue],
          [alignment[@"placeholderFrameDeltaMaxPoints"] doubleValue],
          [alignment[@"shellFrameDeltaMaxPoints"] doubleValue],
          alignment[@"targetContentFrame"] ?: @"",
          alignment[@"actualShellFrame"] ?: @"");
    [self recordReportEvent:@"startup-placeholder-geometry-reconciled"
                    details:@{
        @"bundleIdentifier": bundleIdentifier ?: @"",
        @"alignment": alignment,
        @"metadata": self.context.startupPlaceholderController.metadata ?: @{}
    }
                   terminal:NO];
}

- (void)hideStartupPlaceholder {
    [self.context.startupPlaceholderController hideAnimated:NO];
}

- (void)hideStartupPlaceholderAnimated:(BOOL)animated {
    [self.context.startupPlaceholderController hideAnimated:animated];
}

