#import "MFStartupUnderlayShield.h"

@interface MFStartupUnderlayWindowCandidate : NSObject
@property (nonatomic, strong) UIWindow *window;
@property (nonatomic, assign) NSUInteger index;
@end

@implementation MFStartupUnderlayWindowCandidate
@end

static NSString *MFUnderlayToken(id object) {
    return object == nil ? @"" : [NSString stringWithFormat:
        @"%p", (__bridge void *)object];
}

UIView *MFStartupUnderlayShieldCreateView(
        UIWindowScene *scene,
        UIWindow *coverWindow,
        CGRect coverBounds,
        NSDictionary<NSString *, id> **diagnostics) {
    if (scene == nil || coverWindow == nil || CGRectIsEmpty(coverBounds)) {
        if (diagnostics != NULL) {
            *diagnostics = @{
                @"available": @NO,
                @"reason": @"invalid-input",
                @"privateWallpaperClassGuessed": @NO,
                @"privateSelectorInvoked": @NO
            };
        }
        return nil;
    }

    NSMutableArray<MFStartupUnderlayWindowCandidate *> *eligible =
        [NSMutableArray array];
    UIWindow *homeWindow = nil;
    NSUInteger index = 0;
    for (UIWindow *candidate in scene.windows) {
        BOOL sameScreen = candidate.screen == nil ||
            coverWindow.screen == nil || candidate.screen == coverWindow.screen;
        BOOL visible = candidate != coverWindow && sameScreen &&
            !candidate.hidden && candidate.alpha > 0.01 &&
            candidate.windowLevel < coverWindow.windowLevel &&
            !CGRectIsEmpty(candidate.bounds);
        if (!visible) {
            index += 1;
            continue;
        }
        MFStartupUnderlayWindowCandidate *entry =
            [MFStartupUnderlayWindowCandidate new];
        entry.window = candidate;
        entry.index = index;
        [eligible addObject:entry];
        if (candidate.isKeyWindow) {
            homeWindow = candidate;
        }
        index += 1;
    }
    if (homeWindow == nil) {
        for (MFStartupUnderlayWindowCandidate *entry in eligible) {
            UIWindow *candidate = entry.window;
            BOOL coversDisplay = CGRectIntersectsRect(
                candidate.frame, coverBounds) &&
                CGRectGetWidth(candidate.frame) >=
                    CGRectGetWidth(coverBounds) * 0.95 &&
                CGRectGetHeight(candidate.frame) >=
                    CGRectGetHeight(coverBounds) * 0.95;
            if (coversDisplay &&
                (homeWindow == nil || candidate.windowLevel >
                    homeWindow.windowLevel)) {
                homeWindow = candidate;
            }
        }
    }
    if (homeWindow == nil) {
        if (diagnostics != NULL) {
            *diagnostics = @{
                @"available": @NO,
                @"reason": @"home-window-unresolved",
                @"eligibleWindowCount": @(eligible.count),
                @"privateWallpaperClassGuessed": @NO,
                @"privateSelectorInvoked": @NO
            };
        }
        return nil;
    }

    NSArray<MFStartupUnderlayWindowCandidate *> *ordered =
        [eligible sortedArrayUsingComparator:
            ^NSComparisonResult(MFStartupUnderlayWindowCandidate *first,
                                MFStartupUnderlayWindowCandidate *second) {
        if (first.window.windowLevel < second.window.windowLevel) {
            return NSOrderedAscending;
        }
        if (first.window.windowLevel > second.window.windowLevel) {
            return NSOrderedDescending;
        }
        if (first.index < second.index) {
            return NSOrderedAscending;
        }
        if (first.index > second.index) {
            return NSOrderedDescending;
        }
        return NSOrderedSame;
    }];

    UIView *shield = [[UIView alloc] initWithFrame:coverBounds];
    shield.backgroundColor = UIColor.clearColor;
    shield.userInteractionEnabled = NO;
    shield.clipsToBounds = YES;
    NSMutableArray<NSDictionary<NSString *, id> *> *candidateDetails =
        [NSMutableArray array];
    NSUInteger snapshotCount = 0;
    NSUInteger lowerSnapshotCount = 0;
    BOOL homeSnapshotCreated = NO;
    for (MFStartupUnderlayWindowCandidate *entry in ordered) {
        UIWindow *candidate = entry.window;
        BOOL selectedForComposite = candidate.windowLevel <=
            homeWindow.windowLevel;
        UIView *snapshot = nil;
        CGRect sceneFrame = CGRectZero;
        NSString *exceptionName = @"";
        if (selectedForComposite) {
            @try {
                sceneFrame = [candidate convertRect:candidate.bounds
                                  toCoordinateSpace:scene.coordinateSpace];
                if (CGRectIsEmpty(sceneFrame)) {
                    sceneFrame = candidate.frame;
                }
                snapshot = [candidate snapshotViewAfterScreenUpdates:NO];
            } @catch (NSException *exception) {
                snapshot = nil;
                exceptionName = exception.name ?: @"";
            }
        }
        BOOL snapshotCreated = snapshot != nil &&
            CGRectIntersectsRect(sceneFrame, coverBounds);
        if (snapshotCreated) {
            snapshot.frame = sceneFrame;
            snapshot.alpha = candidate.alpha;
            snapshot.userInteractionEnabled = NO;
            [shield addSubview:snapshot];
            snapshotCount += 1;
            if (candidate.windowLevel < homeWindow.windowLevel) {
                lowerSnapshotCount += 1;
            }
            if (candidate == homeWindow) {
                homeSnapshotCreated = YES;
            }
        }
        NSDictionary<NSString *, id> *details = @{
            @"index": @(entry.index),
            @"token": MFUnderlayToken(candidate),
            @"class": NSStringFromClass(candidate.class) ?: @"",
            @"windowLevel": @(candidate.windowLevel),
            @"frame": NSStringFromCGRect(candidate.frame),
            @"sceneFrame": NSStringFromCGRect(sceneFrame),
            @"bounds": NSStringFromCGRect(candidate.bounds),
            @"alpha": @(candidate.alpha),
            @"keyWindow": @(candidate.isKeyWindow),
            @"rootControllerClass":
                candidate.rootViewController == nil ? @"" :
                    NSStringFromClass(candidate.rootViewController.class),
            @"selectedForComposite": @(selectedForComposite),
            @"snapshotCreated": @(snapshotCreated),
            @"exceptionName": exceptionName,
            @"privateClassMatched": @NO,
            @"privateSelectorInvoked": @NO
        };
        [candidateDetails addObject:details];
        NSLog(@"[MeiFlow] small-window evidence stage=startup-underlay-candidate-v168 index=%lu class=%@ token=%@ level=%.3f frame=%@ sceneFrame=%@ key=%d selected=%d snapshot=%d root=%@ exception=%@ privateClassMatched=0 privateSelectorInvoked=0",
              (unsigned long)entry.index,
              NSStringFromClass(candidate.class) ?: @"",
              MFUnderlayToken(candidate),
              candidate.windowLevel,
              NSStringFromCGRect(candidate.frame),
              NSStringFromCGRect(sceneFrame),
              candidate.isKeyWindow,
              selectedForComposite,
              snapshotCreated,
              candidate.rootViewController == nil ? @"" :
                  NSStringFromClass(candidate.rootViewController.class),
              exceptionName);
    }

    BOOL available = homeSnapshotCreated && snapshotCount > 0;
    NSDictionary<NSString *, id> *result = @{
        @"available": @(available),
        @"route": @"ordered-same-scene-window-composite-v168",
        @"homeWindowToken": MFUnderlayToken(homeWindow),
        @"homeWindowClass": NSStringFromClass(homeWindow.class) ?: @"",
        @"homeWindowLevel": @(homeWindow.windowLevel),
        @"eligibleWindowCount": @(eligible.count),
        @"composedSnapshotCount": @(snapshotCount),
        @"lowerSnapshotCount": @(lowerSnapshotCount),
        @"homeSnapshotCreated": @(homeSnapshotCreated),
        @"candidateDetails": [candidateDetails copy],
        @"backgroundColor": @"clear",
        @"privateWallpaperClassGuessed": @NO,
        @"privateSelectorInvoked": @NO,
        @"longLivedSnapshot": @NO
    };
    if (diagnostics != NULL) {
        *diagnostics = result;
    }
    NSLog(@"[MeiFlow] small-window evidence stage=startup-underlay-shield-v168 available=%d homeClass=%@ home=%@ homeLevel=%.3f eligible=%lu snapshots=%lu lowerSnapshots=%lu homeSnapshot=%d background=clear privateWallpaperClassGuessed=0 privateSelectorInvoked=0 longLivedSnapshot=0",
          available,
          NSStringFromClass(homeWindow.class) ?: @"",
          MFUnderlayToken(homeWindow),
          homeWindow.windowLevel,
          (unsigned long)eligible.count,
          (unsigned long)snapshotCount,
          (unsigned long)lowerSnapshotCount,
          homeSnapshotCreated);
    return available ? shield : nil;
}
