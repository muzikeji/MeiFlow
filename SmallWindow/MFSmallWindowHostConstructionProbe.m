#import "MFSmallWindowHostConstructionProbe.h"

#import "MFSmallWindowSceneDiscovery.h"

#import <objc/message.h>
#import <objc/runtime.h>

static CFStringRef const MFSmallWindowPreferencesDomain =
    CFSTR("com.xcode.meiflow");
static CFStringRef const MFSmallWindowHostConstructionReportKey =
    CFSTR("SmallWindowHostConstructionReport");

static NSString *MFMethodTypes(Class candidate, SEL selector) {
    Method method = candidate == Nil ? NULL :
        class_getInstanceMethod(candidate, selector);
    const char *types = method == NULL ? NULL : method_getTypeEncoding(method);
    return types == NULL ? @"" : [NSString stringWithUTF8String:types];
}

static BOOL MFMethodMatches(Class candidate,
                            NSString *selectorName,
                            NSString *expectedTypes) {
    return [MFMethodTypes(candidate, NSSelectorFromString(selectorName))
        isEqualToString:expectedTypes];
}

static id MFSendObjectNoArgument(id target, NSString *selectorName) {
    if (target == nil || ![target respondsToSelector:NSSelectorFromString(selectorName)]) {
        return nil;
    }
    id (*sendObject)(id, SEL) = (void *)objc_msgSend;
    return sendObject(target, NSSelectorFromString(selectorName));
}

static unsigned int MFSendUnsignedIntNoArgument(id target, NSString *selectorName) {
    unsigned int (*sendValue)(id, SEL) = (void *)objc_msgSend;
    return sendValue(target, NSSelectorFromString(selectorName));
}

static double MFSendDoubleNoArgument(id target, NSString *selectorName) {
    double (*sendValue)(id, SEL) = (void *)objc_msgSend;
    return sendValue(target, NSSelectorFromString(selectorName));
}

static BOOL MFSendBoolNoArgument(id target, NSString *selectorName) {
    BOOL (*sendValue)(id, SEL) = (void *)objc_msgSend;
    return sendValue(target, NSSelectorFromString(selectorName));
}

static NSMutableDictionary<NSString *, id> *MFLayerReport(id layer) {
    Class layerClass = [layer class];
    NSMutableDictionary<NSString *, id> *report = [@{
        @"class": NSStringFromClass(layerClass)
    } mutableCopy];
    if (MFMethodMatches(layerClass, @"contextID", @"I16@0:8")) {
        report[@"contextID"] = @(MFSendUnsignedIntNoArgument(layer, @"contextID"));
    }
    if (MFMethodMatches(layerClass, @"sceneID", @"I16@0:8")) {
        report[@"sceneID"] = @(MFSendUnsignedIntNoArgument(layer, @"sceneID"));
    }
    if (MFMethodMatches(layerClass, @"level", @"d16@0:8")) {
        report[@"level"] = @(MFSendDoubleNoArgument(layer, @"level"));
    }
    if (MFMethodMatches(layerClass, @"isKeyboardLayer", @"B16@0:8")) {
        report[@"isKeyboardLayer"] = @(MFSendBoolNoArgument(layer,
                                                              @"isKeyboardLayer"));
    }
    if (MFMethodMatches(layerClass, @"isKeyboardProxyLayer", @"B16@0:8")) {
        report[@"isKeyboardProxyLayer"] = @(MFSendBoolNoArgument(
            layer,
            @"isKeyboardProxyLayer"
        ));
    }
    return report;
}

static NSUInteger MFCollectionCount(id collection) {
    if (collection == nil || ![collection respondsToSelector:@selector(count)]) {
        return 0;
    }
    NSUInteger (*sendCount)(id, SEL) = (void *)objc_msgSend;
    return sendCount(collection, @selector(count));
}

static void MFPersistConstructionReport(NSDictionary<NSString *, id> *report) {
    CFPreferencesSetAppValue(
        MFSmallWindowHostConstructionReportKey,
        (__bridge CFPropertyListRef)report,
        MFSmallWindowPreferencesDomain
    );
    CFPreferencesAppSynchronize(MFSmallWindowPreferencesDomain);
}

@implementation MFSmallWindowHostConstructionProbe

+ (void)captureSettingsSceneConstructionResult {
    NSMutableDictionary<NSString *, id> *report = [@{
        @"capturedAt": [NSDate date],
        @"processIdentifier": @(NSProcessInfo.processInfo.processIdentifier),
        @"bundleIdentifier": @"com.apple.Preferences",
        @"attachedToViewHierarchy": @NO,
        @"success": @NO,
        @"status": @"precondition-failed"
    } mutableCopy];

    if (![NSBundle.mainBundle.bundleIdentifier
            isEqualToString:@"com.apple.springboard"]) {
        report[@"status"] = @"not-springboard";
        MFPersistConstructionReport(report);
        return;
    }

    id scene = [MFSmallWindowSceneDiscovery
        sceneForBundleIdentifier:@"com.apple.Preferences"
                 requiringLayers:YES];
    if (scene == nil) {
        report[@"status"] = @"settings-scene-has-no-layers";
        MFPersistConstructionReport(report);
        return;
    }

    id identifier = MFSendObjectNoArgument(scene, @"identifier");
    if ([identifier isKindOfClass:NSString.class]) {
        report[@"sceneIdentifier"] = identifier;
    }
    id layerManager = MFSendObjectNoArgument(scene, @"layerManager");
    id layers = MFSendObjectNoArgument(layerManager, @"layers");
    report[@"sourceLayerCount"] = @(MFCollectionCount(layers));

    Class hostClass = NSClassFromString(@"_UISceneLayerHostContainerView");
    NSString *initializerTypes = MFMethodTypes(
        hostClass,
        NSSelectorFromString(@"initWithScene:debugDescription:")
    );
    report[@"hostClass"] = hostClass == Nil ? @"" : NSStringFromClass(hostClass);
    report[@"initializerTypes"] = initializerTypes;
    report[@"sceneGetterTypes"] = MFMethodTypes(hostClass,
                                                 NSSelectorFromString(@"scene"));
    report[@"hostedLayersTypes"] = MFMethodTypes(
        hostClass,
        NSSelectorFromString(@"hostedLayers")
    );
    report[@"createHostViewTypes"] = MFMethodTypes(
        hostClass,
        NSSelectorFromString(@"_createHostViewForLayer:")
    );

    BOOL ABIIsCompatible =
        MFMethodMatches(hostClass,
                        @"initWithScene:debugDescription:",
                        @"@32@0:8@16@24") &&
        MFMethodMatches(hostClass, @"scene", @"@16@0:8") &&
        MFMethodMatches(hostClass, @"hostedLayers", @"@16@0:8") &&
        MFMethodMatches(hostClass,
                        @"_createHostViewForLayer:",
                        @"@24@0:8@16");
    if (!ABIIsCompatible) {
        report[@"status"] = @"host-abi-mismatch";
        MFPersistConstructionReport(report);
        return;
    }

    @try {
        id (*sendAlloc)(id, SEL) = (void *)objc_msgSend;
        id (*sendInitializer)(id, SEL, id, id) = (void *)objc_msgSend;
        id allocatedHost = sendAlloc(hostClass, @selector(alloc));
        id host = sendInitializer(
            allocatedHost,
            NSSelectorFromString(@"initWithScene:debugDescription:"),
            scene,
            @"MeiFlow settings Scene construction probe"
        );
        if (host == nil) {
            report[@"status"] = @"initializer-returned-nil";
        } else {
            NSMutableArray<NSDictionary<NSString *, id> *> *layerReports =
                [NSMutableArray array];
            NSMutableArray *createdHostViews = [NSMutableArray array];
            id (*sendCreateHostView)(id, SEL, id) = (void *)objc_msgSend;
            NSUInteger inspectedLayerCount = 0;
            for (id layer in layers) {
                if (inspectedLayerCount >= 8) {
                    report[@"layerCreationTruncated"] = @YES;
                    break;
                }
                inspectedLayerCount += 1;
                NSMutableDictionary<NSString *, id> *layerReport =
                    MFLayerReport(layer);
                id hostView = sendCreateHostView(
                    host,
                    NSSelectorFromString(@"_createHostViewForLayer:"),
                    layer
                );
                layerReport[@"hostViewCreated"] = @(hostView != nil);
                if (hostView != nil) {
                    layerReport[@"hostViewClass"] =
                        NSStringFromClass([hostView class]);
                    [createdHostViews addObject:hostView];
                }
                [layerReports addObject:[layerReport copy]];
            }
            id returnedScene = MFSendObjectNoArgument(host, @"scene");
            id hostedLayers = MFSendObjectNoArgument(host, @"hostedLayers");
            report[@"returnedClass"] = NSStringFromClass([host class]);
            report[@"returnedSceneMatches"] = @(returnedScene == scene);
            report[@"hostedLayerCount"] = @(MFCollectionCount(hostedLayers));
            report[@"createdHostViewCount"] = @(createdHostViews.count);
            report[@"layers"] = [layerReports copy];
            BOOL createdEveryInspectedLayer =
                inspectedLayerCount > 0 &&
                createdHostViews.count == inspectedLayerCount;
            report[@"status"] = createdEveryInspectedLayer ?
                @"layer-host-views-created-and-released" :
                @"one-or-more-layer-host-views-failed";
            report[@"success"] = @(createdEveryInspectedLayer);
            createdHostViews = nil;
        }
        host = nil;
        allocatedHost = nil;
    } @catch (NSException *exception) {
        report[@"status"] = @"objective-c-exception";
        report[@"exceptionName"] = exception.name ?: @"";
    }

    MFPersistConstructionReport(report);
    NSLog(@"[MeiFlow] small-window host construction status=%@ success=%@ attached=no sourceLayers=%@ createdViews=%@ hostedLayers=%@",
          report[@"status"],
          report[@"success"],
          report[@"sourceLayerCount"] ?: @0,
          report[@"createdHostViewCount"] ?: @0,
          report[@"hostedLayerCount"] ?: @0);
}

@end
