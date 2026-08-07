#import "MFSmallWindowRuntimeCapabilities.h"

#import <objc/runtime.h>

NSString *MFSceneHostPrototypeStrategyName(MFSceneHostPrototypeStrategy strategy) {
    switch (strategy) {
        case MFSceneHostPrototypeStrategyUnavailable:
            return @"unavailable";
        case MFSceneHostPrototypeStrategyLegacyInitializer:
            return @"legacy-initWithScene";
        case MFSceneHostPrototypeStrategyDebugInitializer:
            return @"initWithScene-debugDescription";
    }
    return @"unknown";
}

static NSDictionary<NSString *, id> *MFSymbolSnapshot(NSString *className,
                                                       NSArray<NSString *> *classSelectors,
                                                       NSArray<NSString *> *instanceSelectors) {
    Class candidate = NSClassFromString(className);
    NSMutableDictionary<NSString *, id> *selectors = [NSMutableDictionary dictionary];
    for (NSString *selectorName in classSelectors) {
        SEL selector = NSSelectorFromString(selectorName);
        Method method = candidate == Nil ? NULL : class_getClassMethod(candidate, selector);
        const char *types = method == NULL ? NULL : method_getTypeEncoding(method);
        selectors[[NSString stringWithFormat:@"+%@", selectorName]] = @{
            @"available": @(method != NULL),
            @"types": types == NULL ? @"" : [NSString stringWithUTF8String:types]
        };
    }
    for (NSString *selectorName in instanceSelectors) {
        SEL selector = NSSelectorFromString(selectorName);
        Method method = candidate == Nil ? NULL : class_getInstanceMethod(candidate, selector);
        const char *types = method == NULL ? NULL : method_getTypeEncoding(method);
        selectors[[NSString stringWithFormat:@"-%@", selectorName]] = @{
            @"available": @(method != NULL),
            @"types": types == NULL ? @"" : [NSString stringWithUTF8String:types]
        };
    }
    return @{
        @"available": @(candidate != Nil),
        @"selectors": [selectors copy]
    };
}

static BOOL MFHasSelector(NSDictionary<NSString *, NSDictionary<NSString *, id> *> *symbols,
                          NSString *className,
                          NSString *selectorKey) {
    return [symbols[className][@"selectors"][selectorKey][@"available"] boolValue];
}

@interface MFSmallWindowRuntimeCapabilities ()

@property (nonatomic, assign, readwrite) MFSceneHostPrototypeStrategy prototypeStrategy;
@property (nonatomic, assign, readwrite) BOOL hasSceneManagerPath;
@property (nonatomic, assign, readwrite) BOOL hasApplicationLookupPath;
@property (nonatomic, assign, readwrite) BOOL hasSceneLayerHostPath;
@property (nonatomic, assign, readwrite) BOOL hasRunningBoardAssertionSymbols;
@property (nonatomic, copy, readwrite) NSDictionary<NSString *, NSDictionary<NSString *, id> *> *symbols;

@end

@implementation MFSmallWindowRuntimeCapabilities

+ (instancetype)captureCurrentRuntime {
    NSDictionary<NSString *, NSDictionary<NSString *, id> *> *symbols = @{
        @"SBMainWorkspace": MFSymbolSnapshot(
            @"SBMainWorkspace",
            @[@"sharedInstance"],
            @[@"sceneManager"]
        ),
        @"FBSceneManager": MFSymbolSnapshot(
            @"FBSceneManager",
            @[@"sharedInstance"],
            @[@"allScenes", @"sceneWithIdentifier:"]
        ),
        @"SBSceneManager": MFSymbolSnapshot(
            @"SBSceneManager",
            @[@"sharedInstance"],
            @[@"existingSceneHandleForSceneIdentity:"]
        ),
        @"SBApplicationController": MFSymbolSnapshot(
            @"SBApplicationController",
            @[@"sharedInstance"],
            @[@"applicationWithBundleIdentifier:"]
        ),
        @"FBScene": MFSymbolSnapshot(
            @"FBScene",
            @[],
            @[
                @"layerManager",
                @"settings",
                @"updateSettings:withTransitionContext:",
                @"updateSettings:withTransitionContext:completion:"
            ]
        ),
        @"FBSceneLayerManager": MFSymbolSnapshot(
            @"FBSceneLayerManager",
            @[],
            @[@"layers", @"identifier", @"scene"]
        ),
        @"FBSceneLayer": MFSymbolSnapshot(
            @"FBSceneLayer",
            @[],
            @[@"identifier", @"context", @"contextID", @"level", @"scene"]
        ),
        @"_UISceneLayerHostContainerView": MFSymbolSnapshot(
            @"_UISceneLayerHostContainerView",
            @[],
            @[
                @"initWithScene:",
                @"initWithScene:debugDescription:",
                @"scene",
                @"hostedLayers",
                @"_createHostViewForLayer:"
            ]
        ),
        @"_UIContextLayerHostView": MFSymbolSnapshot(
            @"_UIContextLayerHostView",
            @[],
            @[@"initWithFrame:", @"initWithSceneLayer:"]
        ),
        @"_UIKeyboardLayerHostView": MFSymbolSnapshot(
            @"_UIKeyboardLayerHostView",
            @[],
            @[@"initWithFrame:"]
        ),
        @"RBSAssertion": MFSymbolSnapshot(
            @"RBSAssertion",
            @[],
            @[@"initWithExplanation:target:attributes:", @"acquireWithError:", @"invalidate"]
        ),
        @"RBSTarget": MFSymbolSnapshot(
            @"RBSTarget",
            @[@"targetWithPid:"],
            @[]
        ),
        @"_UISceneHostingActivationStateHostComponent": MFSymbolSnapshot(
            @"_UISceneHostingActivationStateHostComponent",
            @[],
            @[]
        )
    };

    BOOL hasWorkspaceSceneManager =
        MFHasSelector(symbols, @"SBMainWorkspace", @"+sharedInstance") &&
        MFHasSelector(symbols, @"SBMainWorkspace", @"-sceneManager");
    BOOL hasDirectSceneManager =
        MFHasSelector(symbols, @"FBSceneManager", @"+sharedInstance");
    BOOL hasApplicationLookup =
        MFHasSelector(symbols, @"SBApplicationController", @"+sharedInstance") &&
        MFHasSelector(symbols,
                      @"SBApplicationController",
                      @"-applicationWithBundleIdentifier:");
    BOOL hasLegacyHostInitializer = MFHasSelector(
        symbols,
        @"_UISceneLayerHostContainerView",
        @"-initWithScene:"
    );
    BOOL hasDebugHostInitializer = MFHasSelector(
        symbols,
        @"_UISceneLayerHostContainerView",
        @"-initWithScene:debugDescription:"
    );

    MFSceneHostPrototypeStrategy strategy = MFSceneHostPrototypeStrategyUnavailable;
    if (hasDebugHostInitializer) {
        strategy = MFSceneHostPrototypeStrategyDebugInitializer;
    } else if (hasLegacyHostInitializer) {
        strategy = MFSceneHostPrototypeStrategyLegacyInitializer;
    }

    MFSmallWindowRuntimeCapabilities *capabilities = [self new];
    capabilities.symbols = symbols;
    capabilities.prototypeStrategy = strategy;
    capabilities.hasSceneManagerPath = hasWorkspaceSceneManager || hasDirectSceneManager;
    capabilities.hasApplicationLookupPath = hasApplicationLookup;
    capabilities.hasSceneLayerHostPath = strategy != MFSceneHostPrototypeStrategyUnavailable;
    capabilities.hasRunningBoardAssertionSymbols =
        [symbols[@"RBSAssertion"][@"available"] boolValue] &&
        [symbols[@"RBSTarget"][@"available"] boolValue];
    return capabilities;
}

- (NSDictionary<NSString *, id> *)propertyListRepresentation {
    return @{
        @"strategy": MFSceneHostPrototypeStrategyName(self.prototypeStrategy),
        @"hasSceneManagerPath": @(self.hasSceneManagerPath),
        @"hasApplicationLookupPath": @(self.hasApplicationLookupPath),
        @"hasSceneLayerHostPath": @(self.hasSceneLayerHostPath),
        @"hasRunningBoardAssertionSymbols": @(self.hasRunningBoardAssertionSymbols),
        @"symbols": self.symbols
    };
}

@end
