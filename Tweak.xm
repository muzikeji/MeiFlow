#import <Foundation/Foundation.h>
#import "Runtime/MFConstants.h"
#import <UIKit/UIKit.h>
#import <BulletinBoard/BBBulletin.h>
#import <BulletinBoard/BBServer.h>
#import <objc/message.h>
#import <objc/runtime.h>

#import "Runtime/MFRuntimeSupport.h"
#import "Runtime/MFFactoryReset.h"
#import "Barrage/MFAppRegistry.h"
#import "Barrage/MFBarrageEventBridge.h"
#import "Runtime/MFKeyboardClientRuntime.h"
#import "Barrage/MFForegroundBarrageClient.h"
#import "Barrage/MFNotificationEvent.h"
#import "QuickReply/MFPlatformQuickReplyTransport.h"
#import "QuickReply/MFQuickReplyPlatform.h"
#import "QuickReply/MFQuickSessionDockCoordinator.h"
#import "QuickReply/MFQQNotificationServiceIdentityProbe.h"
#import "QuickReply/MFWeChatNotificationServiceIdentityProbe.h"
#import "QuickReply/MFPlatformQuickReplyRuntime.h"
#import "QuickReply/MFWeChatQuickReplyProbe.h"
#import "SmallWindow/Presentation/MFKeyboardCarrierController.h"
#import "SmallWindow/Service/MFSmallWindowService.h"
#import "SmallWindow/Service/MFSmallWindowEnvironment.h"
#import "Runtime/MFSceneStateBridge.h"
#import "Runtime/MFAppClientPolicy.h"
#import "Runtime/MFCameraAccessState.h"
#import "Runtime/MFExternalApplicationDiagnostics.h"
#import "Runtime/MFAppLifecycleDiagnostics.h"
#import "Runtime/MFSystemPresentationDiagnostics.h"
#import "Barrage/MFAppSceneStatePublisher.h"
#import "Barrage/MFBarrageComposer.h"
#import "Barrage/MFBarrageCoalescer.h"
#import "Barrage/MFBarragePreferences.h"
#import "SmallWindow/Interaction/MFNotificationSmallWindowController.h"

static NSSet<NSString *> *MFTargetSectionIDs;
static NSDate *MFLoadedAt;

// The App's own "Show Previews" (BBSectionInfo showsMessagePreview) when
// BulletinBoard exposes it with the expected ABI; previews are assumed
// allowed otherwise, and the route is logged once.
// The names BulletinBoard gives the section-info accessor and the preview
// flag differ between iOS releases; every candidate is checked by type
// encoding before it is called, and the route taken is logged.
static id MFBulletinSectionInfo(BBServer *server, NSString *sectionID, NSString **routeOut) {
    if (server == nil || sectionID == nil) {
        if (routeOut) *routeOut = @"no-server";
        return nil;
    }
    Class serverClass = [server class];
    // iOS 17.1.1 BBServer (probed on the test device): _sectionInfoForSectionID:effective:,
    // _sectionInfoForSectionID:, ivar _sectionInfoByID. The effective info resolves a
    // per-App "default" preview setting against the global one, so it comes first.
    SEL effectiveSelector = sel_registerName("_sectionInfoForSectionID:effective:");
    Method effectiveMethod = class_getInstanceMethod(serverClass, effectiveSelector);
    const char *effectiveTypes = effectiveMethod == NULL ? NULL : method_getTypeEncoding(effectiveMethod);
    if (effectiveTypes != NULL && (strcmp(effectiveTypes, "@28@0:8@16B24") == 0 || strcmp(effectiveTypes, "@28@0:8@16c24") == 0)) {
        id info = ((id (*)(id, SEL, id, BOOL))objc_msgSend)(server, effectiveSelector, sectionID, YES);
        if (info != nil) {
            if (routeOut) *routeOut = @"effective";
            return info;
        }
    }
    static const char *const singleArgSelectors[] = {
        "_sectionInfoForSectionID:", "sectionInfoForSectionID:", "_effectiveSectionInfoForSectionID:",
    };
    for (size_t index = 0; index < sizeof(singleArgSelectors) / sizeof(singleArgSelectors[0]); index++) {
        SEL selector = sel_registerName(singleArgSelectors[index]);
        Method method = class_getInstanceMethod(serverClass, selector);
        if (method == NULL || strcmp(method_getTypeEncoding(method), "@24@0:8@16") != 0) continue;
        id info = ((id (*)(id, SEL, id))objc_msgSend)(server, selector, sectionID);
        if (info != nil) {
            if (routeOut) *routeOut = @(singleArgSelectors[index]);
            return info;
        }
    }
    static const char *const ivarNames[] = { "_sectionInfoByID", "_sectionInfosByID", "_sectionInfoBySectionID" };
    for (size_t index = 0; index < sizeof(ivarNames) / sizeof(ivarNames[0]); index++) {
        Ivar ivar = class_getInstanceVariable(serverClass, ivarNames[index]);
        const char *types = ivar == NULL ? NULL : ivar_getTypeEncoding(ivar);
        if (types == NULL || types[0] != '@') continue;
        id table = object_getIvar(server, ivar);
        if (![table isKindOfClass:NSDictionary.class]) continue;
        id info = ((NSDictionary *)table)[sectionID];
        if (info != nil) {
            if (routeOut) *routeOut = @(ivarNames[index]);
            return info;
        }
    }
    if (routeOut) *routeOut = @"section-info-unavailable";
    return nil;
}

static NSInteger MFSectionInfoContentPreviewSetting(id info) {
    SEL selector = sel_registerName("contentPreviewSetting");
    Method method = info == nil ? NULL : class_getInstanceMethod([info class], selector);
    const char *types = method == NULL ? NULL : method_getTypeEncoding(method);
    if (types == NULL || (strcmp(types, "q16@0:8") != 0 && strcmp(types, "i16@0:8") != 0)) return -1;
    return ((NSInteger (*)(id, SEL))objc_msgSend)(info, selector);
}

static BOOL MFSectionInfoShowsPreview(id info, NSString **routeOut) {
    SEL previewSelector = sel_registerName("showsMessagePreview");
    Method previewMethod = info == nil ? NULL : class_getInstanceMethod([info class], previewSelector);
    const char *types = previewMethod == NULL ? NULL : method_getTypeEncoding(previewMethod);
    if (types != NULL && (strcmp(types, "B16@0:8") == 0 || strcmp(types, "c16@0:8") == 0)) {
        if (routeOut) *routeOut = @"showsMessagePreview";
        return ((BOOL (*)(id, SEL))objc_msgSend)(info, previewSelector);
    }
    SEL settingsSelector = sel_registerName("sectionInfoSettings");
    Method settingsMethod = info == nil ? NULL : class_getInstanceMethod([info class], settingsSelector);
    if (settingsMethod != NULL && strcmp(method_getTypeEncoding(settingsMethod), "@16@0:8") == 0) {
        id settings = ((id (*)(id, SEL))objc_msgSend)(info, settingsSelector);
        Method nested = settings == nil ? NULL : class_getInstanceMethod([settings class], previewSelector);
        const char *nestedTypes = nested == NULL ? NULL : method_getTypeEncoding(nested);
        if (nestedTypes != NULL && (strcmp(nestedTypes, "B16@0:8") == 0 || strcmp(nestedTypes, "c16@0:8") == 0)) {
            if (routeOut) *routeOut = @"sectionInfoSettings.showsMessagePreview";
            return ((BOOL (*)(id, SEL))objc_msgSend)(settings, previewSelector);
        }
    }
    if (routeOut) *routeOut = @"preview-getter-unavailable";
    return YES;
}

// The route names the section-info source and the preview getter, then the
// content preview setting as a number (-1 when unreadable).
static BOOL MFBulletinSectionShowsPreview(BBServer *server, NSString *sectionID, NSString **routeOut) {
    NSString *infoRoute = @"";
    id info = MFBulletinSectionInfo(server, sectionID, &infoRoute);
    if (info == nil) {
        if (routeOut) *routeOut = infoRoute;
        return YES;
    }
    NSString *previewRoute = @"";
    BOOL shows = MFSectionInfoShowsPreview(info, &previewRoute);
    if (routeOut) {
        *routeOut = [NSString stringWithFormat:@"%@/%@/setting=%ld", infoRoute, previewRoute,
                     (long)MFSectionInfoContentPreviewSetting(info)];
    }
    return shows;
}

static NSString *MFSingleLine(NSString *value) {
    if (![value isKindOfClass:NSString.class]) {
        return @"";
    }

    return [[value stringByReplacingOccurrencesOfString:@"\r" withString:@" "]
        stringByReplacingOccurrencesOfString:@"\n" withString:@" "];
}

static NSString *MFStableBulletinFallbackIdentifier(NSString *sectionID,
                                                     NSDate *date) {
    NSTimeInterval seconds = date != nil ? date.timeIntervalSince1970 :
        NSDate.date.timeIntervalSince1970;
    return [NSString stringWithFormat:@"%@-%0.0f", sectionID ?: @"",
                                      floor(seconds * 1000.0)];
}

static BOOL MFShouldStartForegroundClient(NSString *bundleIdentifier) {
    return MFShouldStartApplicationSceneClient(bundleIdentifier,
        NSBundle.mainBundle.bundlePath.pathExtension,NSClassFromString(@"UIApplication") != Nil) &&
        ![bundleIdentifier hasPrefix:@"com.apple."];
}

// Burst coalescing: a sender's first notification publishes at once, the
// ones inside the window become one summary; an App that published four
// barrages inside the window summarizes further senders as a whole.
static const NSTimeInterval MFBarrageCoalesceWindowSeconds = 2.5;
static const NSUInteger MFBarrageMaximumSendersPerWindow = 4;

// The preview permission seen with each App's latest notification, read by a
// summary that publishes later, off BBServer's queue.
static NSMutableDictionary<NSString *, NSNumber *> *MFBarragePreviewBySection(void) {
    static NSMutableDictionary<NSString *, NSNumber *> *previews;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ previews = [NSMutableDictionary dictionary]; });
    return previews;
}

// The bulletins behind the barrages on screen, kept briefly so a tap can route
// to the conversation with the same identity challenge the pull-down uses.
static const NSTimeInterval MFBarrageRecentBulletinSeconds = 120.0;
static const NSUInteger MFBarrageRecentBulletinLimit = 64;
static NSMutableDictionary<NSString *, NSDictionary *> *MFBarrageRecentBulletins(void) {
    static NSMutableDictionary<NSString *, NSDictionary *> *table;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ table = [NSMutableDictionary dictionary]; });
    return table;
}

static void MFBarrageRememberBulletin(NSString *eventIdentifier, id bulletin, NSString *sectionID, BOOL conversationGoal) {
    if (eventIdentifier.length == 0 || sectionID.length == 0) return;
    NSDate *now = [NSDate date];
    NSMutableDictionary<NSString *, NSDictionary *> *table = MFBarrageRecentBulletins();
    @synchronized (table) {
        for (NSString *key in table.allKeys) {
            if ([now timeIntervalSinceDate:table[key][@"date"]] > MFBarrageRecentBulletinSeconds) [table removeObjectForKey:key];
        }
        while (table.count >= MFBarrageRecentBulletinLimit) {
            NSString *oldest = nil;
            for (NSString *key in table) {
                if (oldest == nil || [table[key][@"date"] compare:table[oldest][@"date"]] == NSOrderedAscending) oldest = key;
            }
            [table removeObjectForKey:oldest];
        }
        table[eventIdentifier] = @{@"section": sectionID, @"date": now, @"conversationGoal": @(conversationGoal),
                                   @"bulletin": bulletin ?: NSNull.null};
    }
}

static NSDictionary *MFBarrageRecalledBulletin(NSString *eventIdentifier) {
    if (eventIdentifier.length == 0) return nil;
    NSMutableDictionary<NSString *, NSDictionary *> *table = MFBarrageRecentBulletins();
    @synchronized (table) {
        NSDictionary *entry = table[eventIdentifier];
        if (entry == nil || [[NSDate date] timeIntervalSinceDate:entry[@"date"]] > MFBarrageRecentBulletinSeconds) return nil;
        return entry;
    }
}

static void MFPublishBarrageSummary(NSString *sectionID, NSString *sender, NSUInteger count,
                                    NSString *latestDisplayLine, NSString *latestPrivateLine,
                                    id latestPayload, NSDate *latestDate) {
    MFBarragePreferences *preferences = MFBarragePreferences.sharedPreferences;
    if (!preferences.enabled || ![preferences sourceEnabledForSectionIdentifier:sectionID]) {
        NSLog(@"[MeiFlow] barrage event=summary-skip section=%@ count=%lu reason=%@", sectionID,
              (unsigned long)count, preferences.enabled ? @"source-off" : @"disabled");
        return;
    }
    BOOL previewAllowed = YES;
    @synchronized (MFBarragePreviewBySection()) {
        NSNumber *cached = MFBarragePreviewBySection()[sectionID];
        if (cached != nil) previewAllowed = cached.boolValue;
    }
    NSString *appDisplayName = MFDisplayNameForSectionIdentifier(sectionID);
    // A lone follow-up shows its own line; two or more become a count.
    BOOL single = count == 1 && latestDisplayLine.length > 0;
    NSString *displayLine = single ? latestDisplayLine
        : MFBarrageComposeSummaryLine(appDisplayName, sender, count, preferences.displayFormat,
                                      previewAllowed, preferences.maximumCharacters);
    NSString *privateLine = single && latestPrivateLine.length > 0 ? latestPrivateLine
        : MFBarragePrivateLineWithCount(appDisplayName, count);
    NSDate *now = [NSDate date];
    NSString *eventIdentifier = [NSString stringWithFormat:@"%@/summary/%0.0f", sectionID,
                                 floor(now.timeIntervalSince1970 * 1000.0)];
    NSLog(@"[MeiFlow] barrage event=summary section=%@ count=%lu senderShown=%d single=%d lineChars=%lu latestAgeMilliseconds=%.0f",
          sectionID, (unsigned long)count, (int)(sender.length > 0), (int)single, (unsigned long)displayLine.length,
          latestDate != nil ? [now timeIntervalSinceDate:latestDate] * 1000.0 : 0.0);
    [MFBarrageEventBridge publishEvent:@{
        @"eventIdentifier": eventIdentifier,
        @"sectionIdentifier": sectionID,
        @"appDisplayName": appDisplayName,
        @"displayLine": displayLine,
        @"privateLine": privateLine,
        @"date": now,
        @"barrageConfiguration": [preferences renderingConfiguration]
    }];
    // One sender's summary opens that conversation; an App-level one opens the App.
    MFBarrageRememberBulletin(eventIdentifier, latestPayload, sectionID, sender.length > 0);
}

static MFBarrageCoalescer *MFBarrageCoalescerShared(void) {
    static MFBarrageCoalescer *shared;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        dispatch_queue_t queue = dispatch_queue_create("com.xcode.meiflow.barrage-coalescer", DISPATCH_QUEUE_SERIAL);
        shared = [[MFBarrageCoalescer alloc] initWithWindow:MFBarrageCoalesceWindowSeconds
                                   maximumSendersPerWindow:MFBarrageMaximumSendersPerWindow
                                                     queue:queue
                                              flushHandler:^(NSString *sectionID, NSString *sender, NSUInteger count,
                                                             NSString *latestDisplayLine, NSString *latestPrivateLine,
                                                             id latestPayload, NSDate *latestDate) {
            MFPublishBarrageSummary(sectionID, sender, count, latestDisplayLine, latestPrivateLine, latestPayload, latestDate);
        }];
    });
    return shared;
}

static void MFLogBulletin(BBServer *server, BBBulletin *bulletin, unsigned long long destinations) {
    NSString *sectionID = bulletin.sectionID;
    if (![MFTargetSectionIDs containsObject:sectionID]) {
        return;
    }
    MFBarragePreferences *preferences = MFBarragePreferences.sharedPreferences;
    if (!preferences.enabled || ![preferences sourceEnabledForSectionIdentifier:sectionID]) {
        NSLog(@"[MeiFlow] barrage event=skip bulletinID=%@ reason=%@ section=%@",
              MFSingleLine(bulletin.bulletinID), preferences.enabled ? @"source-off" : @"disabled", sectionID);
        return;
    }

    NSLog(@"[MeiFlow] event=bulletin section=%@ destinations=%llu bulletinID=%@ publicationDate=%@",
          sectionID,
          destinations,
          MFSingleLine(bulletin.bulletinID),
          bulletin.publicationDate ?: bulletin.date);

    if (destinations == 2) {
        NSLog(@"[MeiFlow] barrage event=skip bulletinID=%@ reason=notification-center-only destinations=%llu",
              MFSingleLine(bulletin.bulletinID),
              destinations);
        return;
    }

    NSDate *publicationDate = bulletin.publicationDate ?: bulletin.date;
    if (publicationDate != nil && [publicationDate compare:MFLoadedAt] == NSOrderedAscending) {
        NSLog(@"[MeiFlow] barrage event=skip bulletinID=%@ reason=published-before-load publicationDate=%@ loadedAt=%@",
              MFSingleLine(bulletin.bulletinID),
              publicationDate,
              MFLoadedAt);
        return;
    }

    NSString *eventIdentifier = bulletin.bulletinID;
    if (eventIdentifier.length == 0) {
        eventIdentifier = MFStableBulletinFallbackIdentifier(
            sectionID, publicationDate);
    }

    // SpringBoard composes the one line the App will show; the title and
    // message themselves never leave this process.
    NSString *previewRoute = @"";
    BOOL previewAllowed = MFBulletinSectionShowsPreview(server, sectionID, &previewRoute);
    NSString *appDisplayName = MFDisplayNameForSectionIdentifier(sectionID);
    NSString *displayLine = MFBarrageComposeLine(appDisplayName, bulletin.title, bulletin.message,
                                                 preferences.displayFormat, previewAllowed,
                                                 preferences.maximumCharacters);
    NSString *privateLine = MFBarragePrivateLine(appDisplayName);
    NSLog(@"[MeiFlow] barrage event=compose bulletinID=%@ section=%@ format=%@ previewAllowed=%d previewRoute=%@ lineChars=%lu",
          MFSingleLine(eventIdentifier), sectionID, MFBarrageDisplayFormatName(preferences.displayFormat),
          previewAllowed, previewRoute, (unsigned long)displayLine.length);
    @synchronized (MFBarragePreviewBySection()) {
        MFBarragePreviewBySection()[sectionID] = @(previewAllowed);
    }
    NSString *sender = [MFSingleLine(bulletin.title)
        stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (![MFBarrageCoalescerShared() admitSectionIdentifier:sectionID
                                                    sender:sender.length > 0 ? sender : appDisplayName
                                               displayLine:displayLine
                                               privateLine:privateLine
                                                   payload:bulletin
                                                      date:[NSDate date]]) {
        NSLog(@"[MeiFlow] barrage event=coalesce bulletinID=%@ section=%@ pending=%lu",
              MFSingleLine(eventIdentifier), sectionID, (unsigned long)MFBarrageCoalescerShared().pendingCount);
        return;
    }
    MFBarrageRememberBulletin(eventIdentifier, bulletin, sectionID, YES);
    [MFBarrageEventBridge publishEvent:@{
        @"eventIdentifier": eventIdentifier,
        @"sectionIdentifier": sectionID,
        @"appDisplayName": appDisplayName,
        @"displayLine": displayLine,
        @"privateLine": privateLine,
        @"date": publicationDate ?: [NSDate date],
        @"barrageConfiguration": [preferences renderingConfiguration]
    }];
}

%group MFUIKitKeyboardExternalizationHooks

%hook UITextEffectsWindow

- (CGSize)keyboardScreenReferenceSize {
    return [MFKeyboardClientRuntime
        keyboardScreenReferenceSizeUsingOriginal:%orig];
}

%end

%hook UIWindowScene

- (CGRect)_referenceBounds {
    CGRect original = %orig;
    [MFKeyboardClientRuntime observeReferenceBoundsForScene:self
                                                  original:original];
    return original;
}

%end

%hook _UIRemoteKeyboards

- (CGFloat)intersectionHeightForWindowScene:(UIWindowScene *)windowScene
                    isLocalMinimumHeightOut:(BOOL *)isLocalMinimumHeightOut
                     ignoreHorizontalOffset:(BOOL)ignoreHorizontalOffset {
    return [MFKeyboardClientRuntime
        intersectionHeightForRemoteKeyboards:self
                                  windowScene:windowScene
                                     original:%orig];
}

%end

%end

%group MFSpringBoardHooks

%hook BBServer

- (void)publishBulletin:(BBBulletin *)bulletin destinations:(unsigned long long)destinations {
    %orig;
    [[MFNotificationSmallWindowController sharedController]
        observePublishedBulletin:bulletin
        sectionIdentifier:bulletin.sectionID];
    MFLogBulletin(self, bulletin, destinations);
}

%end

%hook SBNotificationBannerDestination

- (void)notificationRequestPresenter:(id)requestPresenter
              shouldTransitionToStage:(NSInteger)stage
                            forTrigger:(NSInteger)trigger
                       completionBlock:(void (^)(BOOL))completionBlock {
    BOOL consumed = [[MFNotificationSmallWindowController sharedController]
        handleBannerTransitionForRequestPresenter:requestPresenter
                                            stage:stage
                                          trigger:trigger];
    if (!consumed) {
        %orig;
        return;
    }
    if (completionBlock != nil) {
        completionBlock(NO);
    }
}

%end

%end

%group MFSpringBoardKeyboardCarrierHooks

%hook _UIKeyboardLayerHostView

- (void)layoutSubviews {
    %orig;
    [[MFKeyboardCarrierController sharedController]
        registerKeyboardLayerHostViewCandidate:(UIView *)self];
}

- (void)didMoveToWindow {
    %orig;
    [[MFKeyboardCarrierController sharedController]
        registerKeyboardLayerHostViewCandidate:(UIView *)self];
}

%end

%end

#include "Runtime/MFSettingsIconHooks.inc"

%group MFSettingsIconHooks
%hook PSTableCell

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier specifier:(PSSpecifier *)specifier {
    PSTableCell *cell = %orig;
    MFObserveSettingsIcon(cell);
    return cell;
}

- (void)refreshCellContentsWithSpecifier:(PSSpecifier *)specifier {
    %orig;
    MFObserveSettingsIcon(self);
}

- (UIImage *)getLazyIcon {
    UIImage *image = MFSettingsImageForCell(self);
    return image ?: %orig;
}

%end
%end

%ctor {
    @autoreleasepool {
        if (!MFMeiFlowCurrentOperatingSystemIsSupported()) {
            NSOperatingSystemVersion version =
                NSProcessInfo.processInfo.operatingSystemVersion;
            NSLog(@"[MeiFlow] runtime-support event=process-skipped process=%@ bundle=%@ actual=%ld.%ld.%ld required=%@ failClosed=1",
                  NSProcessInfo.processInfo.processName,
                  NSBundle.mainBundle.bundleIdentifier ?: @"",
                  (long)version.majorVersion,
                  (long)version.minorVersion,
                  (long)version.patchVersion,
                  MFMeiFlowSupportedOperatingSystemVersion);
            return;
        }
        NSString *bundleIdentifier = NSBundle.mainBundle.bundleIdentifier;
        MFPrepareFactoryResetForProcess(bundleIdentifier ?: @"");
        if (![bundleIdentifier isEqualToString:@"com.apple.springboard"]) {
            NSString *processName =
                NSProcessInfo.processInfo.processName ?: @"";
            NSString *bundlePathExtension =
                NSBundle.mainBundle.bundlePath.pathExtension.lowercaseString ?:
                @"";
            if (MFQQNotificationServiceProcessIdentityMatches(
                    bundleIdentifier ?: @"",
                    processName,
                    bundlePathExtension)) {
                [[MFQQNotificationServiceIdentityProbe sharedProbe]
                    installIfPossible];
                return;
            }
            if (MFWeChatNotificationServiceProcessIdentityMatches(
                    bundleIdentifier ?: @"",
                    processName,
                    bundlePathExtension)) {
                [[MFWeChatNotificationServiceIdentityProbe sharedProbe]
                    installIfPossible];
                return;
            }
            if ([bundleIdentifier isEqualToString:@"com.apple.Preferences"]) {
                %init(MFSettingsIconHooks);
                return;
            }
            if (MFShouldStartApplicationSceneClient(bundleIdentifier,bundlePathExtension,
                    NSClassFromString(@"UIApplication") != Nil)) {
                [MFAppSceneStatePublisher start];
                [MFAppLifecycleDiagnostics start];
                [MFKeyboardClientRuntime
                    startForBundleIdentifier:bundleIdentifier];
                %init(MFUIKitKeyboardExternalizationHooks);
            }
            if (MFShouldStartForegroundClient(bundleIdentifier)) {
                [MFForegroundBarrageClient start];
            }
            switch (MFQuickReplyPlatformFromBundleIdentifier(
                        bundleIdentifier)) {
                case MFQuickReplyPlatformWeChat:
                    [[MFWeChatQuickReplyProbe sharedProbe] start];
                    break;
                case MFQuickReplyPlatformQQ:
                case MFQuickReplyPlatformDouyin:
                    [[MFPlatformQuickReplyRuntime sharedRuntime] start];
                    break;
                case MFQuickReplyPlatformUnknown:
                    break;
            }
            return;
        }

        [MFCameraAccessState registerSpringBoardProvider];
        [MFCameraAccessState publishEntries:@[] enabled:NO];
        [MFExternalApplicationDiagnostics installHooksIfNeeded];
        MFLoadedAt = [NSDate date];
        MFTargetSectionIDs = MFMonitoredSectionIdentifiers();
        // Loads the cache and starts observing the settings page's change notice.
        (void)MFBarragePreferences.sharedPreferences;
    (void)MFBarrageCoalescerShared();
        [MFBarrageEventBridge startSpringBoardServer];
        [MFBarrageEventBridge setFullscreenEligibilityProvider:^BOOL(NSString *bundle) {
            return [[MFSmallWindowService sharedService] allowsFullscreenBarrageForBundleIdentifier:bundle];
        }];
        // A tapped barrage: the notification behind it opens its conversation in a
        // Lightweight window; the system notification action never runs.
        [MFBarrageEventBridge setOpenRequestHandler:^(NSDictionary<NSString *, id> *request) {
            NSString *eventIdentifier = request[@"eventIdentifier"];
            NSDictionary *entry = MFBarrageRecalledBulletin(eventIdentifier);
            NSString *section = entry[@"section"];
            BOOL known = entry != nil && [section isEqualToString:request[@"sectionIdentifier"]];
            id bulletin = [entry[@"bulletin"] isKindOfClass:NSNull.class] ? nil : entry[@"bulletin"];
            BOOL conversationGoal = [entry[@"conversationGoal"] boolValue] && bulletin != nil;
            NSLog(@"[MeiFlow] barrage event=open-request id=%@ section=%@ known=%d conversationGoal=%d",
                  MFSingleLine(eventIdentifier), request[@"sectionIdentifier"], (int)known, (int)conversationGoal);
            if (!known) return;
            [[MFNotificationSmallWindowController sharedController] openBarrageBulletin:bulletin
                                                                      sectionIdentifier:section
                                                                       conversationGoal:conversationGoal];
        }];
        for (NSNotificationName name in @[MFSystemMainTransitionPrepareDidObserveNotification,
                MFSystemAppSwitcherActiveStateDidChangeNotification, MFSceneStateDidChangeNotification]) {
            [NSNotificationCenter.defaultCenter addObserverForName:name object:nil queue:NSOperationQueue.mainQueue
                usingBlock:^(__unused NSNotification *note) { [MFBarrageEventBridge refreshFullscreenEligibility]; }];
        }
        [MFPlatformQuickReplyTransport startSpringBoardServerState];
        [[MFQuickSessionDockCoordinator sharedCoordinator] start];
        [[MFKeyboardCarrierController sharedController] start];
        %init(MFSpringBoardHooks);
        if (NSClassFromString(@"_UIKeyboardLayerHostView") != Nil) {
            %init(MFSpringBoardKeyboardCarrierHooks);
        }

        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
                                     (int64_t)(2.0 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            [[MFSmallWindowService sharedService] start];
            [MFExternalApplicationDiagnostics setNativeRouter:[[MFNativeApplicationRouter alloc]
                initWithHost:[MFSmallWindowService sharedService]]];
            [MFExternalApplicationDiagnostics installHooksIfNeeded];
            [MFSystemPresentationDiagnostics writeSnapshot];
        });

        NSLog(@"[MeiFlow] loaded in %@; monitoring %@",
              NSProcessInfo.processInfo.processName,
              MFTargetSectionIDs);
    }
}
