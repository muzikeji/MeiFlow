#import "MFSmallWindowQuickItemProvider.h"

#import "MFSmallWindowAppCatalog.h"

#import <CoreFoundation/CoreFoundation.h>
#import <dlfcn.h>
#import <objc/message.h>
#import <objc/runtime.h>
#include <string.h>


static BOOL MFQuickItemObjectGetterContract(Class candidate,
                                            NSString *selectorName,
                                            BOOL classMethod) {
    if (candidate == Nil || selectorName.length == 0) {
        return NO;
    }
    SEL selector = NSSelectorFromString(selectorName);
    Method method = classMethod ? class_getClassMethod(candidate, selector) :
        class_getInstanceMethod(candidate, selector);
    if (method == NULL || method_getNumberOfArguments(method) != 2) {
        return NO;
    }
    const char *types = method_getTypeEncoding(method);
    NSMethodSignature *signature = types == NULL ? nil :
        [NSMethodSignature signatureWithObjCTypes:types];
    return signature != nil && signature.numberOfArguments == 2 &&
        signature.methodReturnType[0] == '@';
}

static id MFQuickItemSendObjectGetter(id target, NSString *selectorName) {
    if (target == nil || selectorName.length == 0 ||
        !MFQuickItemObjectGetterContract([target class], selectorName, NO)) {
        return nil;
    }
    @try {
        id (*sendObject)(id, SEL) = (void *)objc_msgSend;
        return sendObject(target, NSSelectorFromString(selectorName));
    } @catch (__unused NSException *exception) {
        return nil;
    }
}

static BOOL MFQuickItemOneObjectArgumentGetterContract(
    Class candidate,
    NSString *selectorName
) {
    if (candidate == Nil || selectorName.length == 0) {
        return NO;
    }
    Method method = class_getInstanceMethod(
        candidate, NSSelectorFromString(selectorName));
    if (method == NULL || method_getNumberOfArguments(method) != 3) {
        return NO;
    }
    const char *types = method_getTypeEncoding(method);
    NSMethodSignature *signature = types == NULL ? nil :
        [NSMethodSignature signatureWithObjCTypes:types];
    return signature != nil && signature.numberOfArguments == 3 &&
        signature.methodReturnType[0] == '@' &&
        [signature getArgumentTypeAtIndex:2][0] == '@';
}

static id MFQuickItemSendObjectArgument(id target,
                                        NSString *selectorName,
                                        id argument) {
    if (target == nil || argument == nil ||
        !MFQuickItemOneObjectArgumentGetterContract(
            [target class], selectorName)) {
        return nil;
    }
    @try {
        id (*sendObjectArgument)(id, SEL, id) = (void *)objc_msgSend;
        return sendObjectArgument(
            target, NSSelectorFromString(selectorName), argument);
    } @catch (__unused NSException *exception) {
        return nil;
    }
}

static BOOL MFQuickItemReadOptionalBool(id target,
                                        NSString *selectorName,
                                        BOOL *availableOut) {
    if (availableOut != NULL) {
        *availableOut = NO;
    }
    if (target == nil || selectorName.length == 0) {
        return NO;
    }
    Method method = class_getInstanceMethod(
        [target class], NSSelectorFromString(selectorName));
    if (method == NULL || method_getNumberOfArguments(method) != 2) {
        return NO;
    }
    const char *types = method_getTypeEncoding(method);
    NSMethodSignature *signature = types == NULL ? nil :
        [NSMethodSignature signatureWithObjCTypes:types];
    if (signature == nil || signature.numberOfArguments != 2 ||
        strchr("BcC", signature.methodReturnType[0]) == NULL) {
        return NO;
    }
    @try {
        BOOL (*sendBool)(id, SEL) = (void *)objc_msgSend;
        BOOL result = sendBool(target, NSSelectorFromString(selectorName));
        if (availableOut != NULL) {
            *availableOut = YES;
        }
        return result;
    } @catch (__unused NSException *exception) {
        return NO;
    }
}

static NSString *MFQuickItemSectionIdentifier(NSString *displayName) {
    NSMutableString *latin = [displayName mutableCopy];
    if (latin.length == 0) {
        return @"#";
    }
    CFStringTransform((__bridge CFMutableStringRef)latin, NULL,
                      kCFStringTransformToLatin, false);
    CFStringTransform((__bridge CFMutableStringRef)latin, NULL,
                      kCFStringTransformStripCombiningMarks, false);
    NSString *trimmed = [latin stringByTrimmingCharactersInSet:
        NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (trimmed.length == 0) {
        return @"#";
    }
    unichar first = [[trimmed uppercaseString] characterAtIndex:0];
    return first >= 'A' && first <= 'Z'
        ? [NSString stringWithCharacters:&first length:1] : @"#";
}

static NSString *MFQuickItemLocalizedDisplayName(NSDictionary *info,
                                                 NSBundle *bundle,
                                                 NSString *fallback) {
    NSDictionary *localized = bundle.localizedInfoDictionary;
    for (NSString *key in @[@"CFBundleDisplayName", @"CFBundleName"]) {
        id candidate = localized[key] ?: info[key];
        if ([candidate isKindOfClass:NSString.class] &&
            [candidate length] > 0) {
            return candidate;
        }
    }
    return fallback;
}

static BOOL MFQuickItemInfoIsLaunchable(NSDictionary *info,
                                        NSURL *bundleURL) {
    if (![info isKindOfClass:NSDictionary.class] || bundleURL == nil ||
        ![bundleURL.pathExtension.lowercaseString isEqualToString:@"app"] ||
        ![NSFileManager.defaultManager fileExistsAtPath:bundleURL.path]) {
        return NO;
    }
    NSString *packageType = [info[@"CFBundlePackageType"]
        isKindOfClass:NSString.class] ? info[@"CFBundlePackageType"] : @"";
    if (packageType.length > 0 && ![packageType isEqualToString:@"APPL"]) {
        return NO;
    }
    NSArray *tags = [info[@"SBAppTags"] isKindOfClass:NSArray.class]
        ? info[@"SBAppTags"] : @[];
    for (id tag in tags) {
        if ([tag isKindOfClass:NSString.class] &&
            [[tag lowercaseString] isEqualToString:@"hidden"]) {
            return NO;
        }
    }
    if ([info[@"LSUIElement"] boolValue] ||
        [info[@"LSBackgroundOnly"] boolValue] ||
        [info[@"UIApplicationIsExtension"] boolValue]) {
        return NO;
    }
    NSString *executable = [info[@"CFBundleExecutable"]
        isKindOfClass:NSString.class] ? info[@"CFBundleExecutable"] : @"";
    if (executable.length == 0) {
        return NO;
    }
    NSString *executablePath = [bundleURL.path
        stringByAppendingPathComponent:executable];
    return [NSFileManager.defaultManager isExecutableFileAtPath:executablePath];
}

@interface MFSmallWindowQuickItemProvider ()

@property (nonatomic, copy, readwrite)
    NSArray<MFSmallWindowQuickItem *> *applicationItems;
@property (nonatomic, copy, readwrite)
    NSArray<MFSmallWindowQuickItem *> *functionItems;
@property (nonatomic, copy, readwrite)
    NSDictionary<NSString *, id> *lastDiscoveryDetails;
@property (nonatomic, strong) dispatch_queue_t discoveryQueue;
// Main-thread requests invalidate work already queued on discoveryQueue.
@property (atomic, assign) NSUInteger discoveryGeneration;

@end

@implementation MFSmallWindowQuickItemProvider

+ (instancetype)sharedProvider {
    static MFSmallWindowQuickItemProvider *provider;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        provider = [self new];
    });
    return provider;
}

- (instancetype)init {
    self = [super init];
    if (self != nil) {
        _applicationItems = @[];
        NSMutableArray<MFSmallWindowQuickItem *> *functions = [NSMutableArray array];
        for (MFSmallWindowFunctionSpec *spec in MFSmallWindowFunctionSpecs()) {
            [functions addObject:[MFSmallWindowQuickItem
                functionWithIdentifier:MFSmallWindowFunctionQuickItemIdentifier(spec.functionIdentifier)
                    functionIdentifier:spec.functionIdentifier
                           displayName:spec.displayName
                     sectionIdentifier:spec.sectionIdentifier
                       systemImageName:spec.systemImageName]];
        }
        _functionItems = [functions copy];
        _lastDiscoveryDetails = @{
            @"state": @"not-loaded",
            @"readOnlyEnumeration": @YES
        };
        _discoveryQueue = dispatch_queue_create(
            "com.xcode.meiflow.quick-item-discovery",
            DISPATCH_QUEUE_SERIAL);
    }
    return self;
}

// Only functions whose target App is installed, once Apps were discovered.
- (NSArray<MFSmallWindowQuickItem *> *)functionItems {
    NSArray<MFSmallWindowQuickItem *> *applications = self.applicationItems;
    if (applications.count == 0) return _functionItems;
    NSMutableSet<NSString *> *installed = [NSMutableSet set];
    for (MFSmallWindowQuickItem *item in applications) {
        if (item.bundleIdentifier.length > 0) [installed addObject:item.bundleIdentifier];
    }
    NSMutableArray<MFSmallWindowQuickItem *> *visible = [NSMutableArray array];
    for (MFSmallWindowQuickItem *item in _functionItems) {
        MFSmallWindowFunctionSpec *spec = MFSmallWindowFunctionSpecForIdentifier(item.functionIdentifier);
        if (spec == nil || [installed containsObject:spec.targetBundleIdentifier]) {
            [visible addObject:item];
        }
    }
    return [visible copy];
}

- (void)reloadApplicationsWithCompletion:
        (MFSmallWindowQuickItemProviderCompletion)completion {
    NSAssert([NSThread isMainThread],
             @"Quick-item discovery must be requested on the main thread.");
    self.discoveryGeneration += 1;
    NSUInteger generation = self.discoveryGeneration;
    dispatch_async(self.discoveryQueue, ^{
        if (generation != self.discoveryGeneration) return;
        CFAbsoluteTime startedAt = CFAbsoluteTimeGetCurrent();
        Class workspaceClass = NSClassFromString(@"LSApplicationWorkspace");
        if (workspaceClass == Nil) {
            dlopen("/System/Library/Frameworks/MobileCoreServices.framework/MobileCoreServices",
                   RTLD_LAZY | RTLD_LOCAL);
            workspaceClass = NSClassFromString(@"LSApplicationWorkspace");
        }
        BOOL defaultContract = MFQuickItemObjectGetterContract(
            workspaceClass, @"defaultWorkspace", YES);
        id workspace = nil;
        if (defaultContract) {
            @try {
                id (*sendObject)(id, SEL) = (void *)objc_msgSend;
                workspace = sendObject(
                    workspaceClass, NSSelectorFromString(@"defaultWorkspace"));
            } @catch (__unused NSException *exception) {
                workspace = nil;
            }
        }
        BOOL allApplicationsContract = workspace != nil &&
            MFQuickItemObjectGetterContract(
                [workspace class], @"allApplications", NO);
        id rawApplications = allApplicationsContract ?
            MFQuickItemSendObjectGetter(workspace, @"allApplications") : nil;
        NSArray *applications = [rawApplications isKindOfClass:NSArray.class]
            ? rawApplications : ([rawApplications isKindOfClass:NSSet.class]
                ? [rawApplications allObjects] : @[]);

        NSMutableArray<MFSmallWindowQuickItem *> *items =
            [NSMutableArray array];
        NSMutableSet<NSString *> *seen = [NSMutableSet set];
        NSUInteger rejectedContract = 0;
        NSUInteger rejectedHiddenOrNonlaunchable = 0;
        NSUInteger rejectedProxyState = 0;
        for (id proxy in applications) {
            // An issued runtime call finishes normally; obsolete work stops
            // before reading the next App's bundle metadata.
            if (generation != self.discoveryGeneration) return;
            NSString *bundleIdentifier =
                MFQuickItemSendObjectGetter(proxy, @"bundleIdentifier");
            NSURL *bundleURL = MFQuickItemSendObjectGetter(proxy, @"bundleURL");
            if (![bundleIdentifier isKindOfClass:NSString.class] ||
                ![bundleURL isKindOfClass:NSURL.class] ||
                bundleIdentifier.length == 0) {
                rejectedContract += 1;
                continue;
            }
            if ([seen containsObject:bundleIdentifier]) {
                continue;
            }
            BOOL installedAvailable = NO;
            BOOL installed = MFQuickItemReadOptionalBool(
                proxy, @"isInstalled", &installedAvailable);
            BOOL placeholderAvailable = NO;
            BOOL placeholder = MFQuickItemReadOptionalBool(
                proxy, @"isPlaceholder", &placeholderAvailable);
            BOOL restrictedAvailable = NO;
            BOOL restricted = MFQuickItemReadOptionalBool(
                proxy, @"isRestricted", &restrictedAvailable);
            BOOL prohibitedAvailable = NO;
            BOOL prohibited = MFQuickItemReadOptionalBool(
                proxy, @"isLaunchProhibited", &prohibitedAvailable);
            if ((installedAvailable && !installed) ||
                (placeholderAvailable && placeholder) ||
                (restrictedAvailable && restricted) ||
                (prohibitedAvailable && prohibited)) {
                rejectedProxyState += 1;
                continue;
            }
            NSBundle *bundle = [NSBundle bundleWithURL:bundleURL];
            NSDictionary *info = bundle.infoDictionary;
            if (!MFQuickItemInfoIsLaunchable(info, bundleURL)) {
                rejectedHiddenOrNonlaunchable += 1;
                continue;
            }
            NSString *displayName = MFQuickItemLocalizedDisplayName(
                info, bundle, bundleIdentifier);
            if (displayName.length == 0) {
                rejectedHiddenOrNonlaunchable += 1;
                continue;
            }
            [seen addObject:bundleIdentifier];
            [items addObject:[MFSmallWindowQuickItem
                applicationWithIdentifier:
                    MFSmallWindowAppQuickItemIdentifier(bundleIdentifier)
                bundleIdentifier:bundleIdentifier
                displayName:displayName
                sectionIdentifier:MFQuickItemSectionIdentifier(displayName)]];
        }
        [items sortUsingComparator:^NSComparisonResult(
            MFSmallWindowQuickItem *first,
            MFSmallWindowQuickItem *second
        ) {
            NSComparisonResult group = [first.sectionIdentifier
                compare:second.sectionIdentifier];
            if (group != NSOrderedSame) {
                return group;
            }
            NSComparisonResult name = [first.displayName
                localizedStandardCompare:second.displayName];
            return name != NSOrderedSame ? name :
                [first.identifier compare:second.identifier];
        }];
        NSDictionary *details = @{
            @"state": allApplicationsContract
                ? @"completed" : @"runtime-contract-unavailable",
            @"defaultWorkspaceContract": @(defaultContract),
            @"allApplicationsContract": @(allApplicationsContract),
            @"rawApplicationCount": @(applications.count),
            @"acceptedApplicationCount": @(items.count),
            @"rejectedContractCount": @(rejectedContract),
            @"rejectedHiddenOrNonlaunchableCount": @(
                rejectedHiddenOrNonlaunchable),
            @"rejectedProxyStateCount": @(rejectedProxyState),
            @"durationMilliseconds": @(
                (CFAbsoluteTimeGetCurrent() - startedAt) * 1000.0),
            @"filterContract":
                @"app-bundle+executable+APPL+not-hidden+not-background",
            @"readOnlyEnumeration": @YES
        };
        dispatch_async(dispatch_get_main_queue(), ^{
            if (generation != self.discoveryGeneration) {
                return;
            }
            Class iconControllerClass = NSClassFromString(@"SBIconController");
            BOOL sharedIconControllerContract =
                MFQuickItemObjectGetterContract(
                    iconControllerClass, @"sharedInstance", YES);
            id iconController = nil;
            if (sharedIconControllerContract) {
                @try {
                    id (*sendObject)(id, SEL) = (void *)objc_msgSend;
                    iconController = sendObject(iconControllerClass,
                        NSSelectorFromString(@"sharedInstance"));
                } @catch (__unused NSException *exception) {
                    iconController = nil;
                }
            }
            id iconModel = MFQuickItemSendObjectGetter(
                iconController, @"model");
            BOOL iconLookupContract = iconModel != nil &&
                MFQuickItemOneObjectArgumentGetterContract(
                    [iconModel class],
                    @"applicationIconForBundleIdentifier:");
            NSMutableArray<MFSmallWindowQuickItem *> *visibleItems =
                [NSMutableArray array];
            if (iconLookupContract) {
                for (MFSmallWindowQuickItem *item in items) {
                    id icon = MFQuickItemSendObjectArgument(
                        iconModel,
                        @"applicationIconForBundleIdentifier:",
                        item.bundleIdentifier);
                    if (icon != nil) {
                        [visibleItems addObject:item];
                    }
                }
            }
            NSMutableDictionary<NSString *, id> *finalDetails =
                [details mutableCopy];
            finalDetails[@"metadataCandidateCount"] = @(items.count);
            finalDetails[@"iconControllerContract"] = @(
                sharedIconControllerContract);
            finalDetails[@"iconModelAvailable"] = @(iconModel != nil);
            finalDetails[@"applicationIconLookupContract"] = @(
                iconLookupContract);
            finalDetails[@"acceptedApplicationCount"] = @(
                visibleItems.count);
            finalDetails[@"rejectedWithoutVisibleIconCount"] = @(
                items.count - visibleItems.count);
            finalDetails[@"visibilityContract"] =
                @"SBIconController.model.applicationIconForBundleIdentifier";
            if (!iconLookupContract) {
                finalDetails[@"state"] =
                    @"springboard-icon-model-contract-unavailable";
            }
            BOOL discoverySucceeded = defaultContract &&
                allApplicationsContract && applications.count > 0 &&
                iconLookupContract && visibleItems.count > 0;
            if (discoverySucceeded) {
                self.applicationItems = [visibleItems copy];
            } else {
                finalDetails[@"usedPreviousSnapshot"] = @YES;
                finalDetails[@"previousSnapshotCount"] = @(
                    self.applicationItems.count);
                if ([finalDetails[@"state"] isEqualToString:@"completed"]) {
                    finalDetails[@"state"] = @"empty-result-preserved-previous";
                }
            }
            self.lastDiscoveryDetails = [finalDetails copy];
            if (completion != nil) {
                completion(self.applicationItems, self.lastDiscoveryDetails);
            }
        });
    });
}

- (MFSmallWindowQuickItem *)itemForIdentifier:(NSString *)identifier {
    if (identifier.length == 0) {
        return nil;
    }
    for (MFSmallWindowQuickItem *item in self.applicationItems) {
        if ([item.identifier isEqualToString:identifier]) {
            return item;
        }
    }
    // Added items resolve even when their App is not installed right now.
    for (MFSmallWindowQuickItem *item in _functionItems) {
        if ([item.identifier isEqualToString:identifier]) {
            return item;
        }
    }
    NSString *bundleIdentifier =
        MFSmallWindowBundleIdentifierFromQuickItemIdentifier(identifier);
    if (bundleIdentifier.length > 0) {
        return [MFSmallWindowQuickItem
            applicationWithIdentifier:identifier
                      bundleIdentifier:bundleIdentifier
                           displayName:bundleIdentifier
                     sectionIdentifier:@"#"];
    }
    NSString *functionIdentifier =
        MFSmallWindowFunctionIdentifierFromQuickItemIdentifier(identifier);
    if (functionIdentifier.length > 0) {
        return [MFSmallWindowQuickItem
            functionWithIdentifier:identifier
                 functionIdentifier:functionIdentifier
                        displayName:functionIdentifier
                  sectionIdentifier:@"功能"
                    systemImageName:@"sparkles"];
    }
    return nil;
}

@end
