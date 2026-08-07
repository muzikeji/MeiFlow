#import "MFSmallWindowSceneDiscovery.h"

#import <objc/message.h>
#import <objc/runtime.h>

static BOOL MFSelectorNameMatchesDiscoveryKeyword(NSString *selectorName) {
    NSArray<NSString *> *keywords = @[
        @"scene", @"layer", @"identity", @"identifier", @"handle", @"process", @"bundle", @"pid"
    ];
    NSString *lowercaseName = selectorName.lowercaseString;
    for (NSString *keyword in keywords) {
        if ([lowercaseName containsString:keyword]) {
            return YES;
        }
    }
    return NO;
}

static NSDictionary<NSString *, NSString *> *MFMatchingMethodsForClass(Class candidate) {
    if (candidate == Nil) {
        return @{};
    }
    NSMutableDictionary<NSString *, NSString *> *methods = [NSMutableDictionary dictionary];
    for (Class current = candidate;
         current != Nil && current != NSObject.class;
         current = class_getSuperclass(current)) {
        unsigned int methodCount = 0;
        Method *methodList = class_copyMethodList(current, &methodCount);
        for (unsigned int index = 0; index < methodCount; index++) {
            NSString *selectorName = NSStringFromSelector(method_getName(methodList[index]));
            if (!MFSelectorNameMatchesDiscoveryKeyword(selectorName)) {
                continue;
            }
            const char *types = method_getTypeEncoding(methodList[index]);
            NSString *key = [NSString stringWithFormat:@"%@ -%@",
                                                       NSStringFromClass(current),
                                                       selectorName];
            methods[key] = types == NULL ? @"" : [NSString stringWithUTF8String:types];
        }
        free(methodList);
    }
    return [methods copy];
}

static Method MFMethodForTarget(id target, SEL selector) {
    return target == nil ? NULL : class_getInstanceMethod(object_getClass(target), selector);
}

static id MFInvokeObjectNoArgument(id target, NSString *selectorName) {
    SEL selector = NSSelectorFromString(selectorName);
    Method method = MFMethodForTarget(target, selector);
    if (method == NULL || method_getNumberOfArguments(method) != 2) {
        return nil;
    }
    char *returnType = method_copyReturnType(method);
    BOOL returnsObject = returnType != NULL &&
        (returnType[0] == '@' || returnType[0] == '#');
    free(returnType);
    if (!returnsObject) {
        return nil;
    }
    id (*sendObject)(id, SEL) = (void *)objc_msgSend;
    return sendObject(target, selector);
}

static id MFInvokeObjectWithObject(id target,
                                   NSString *selectorName,
                                   id argument) {
    SEL selector = NSSelectorFromString(selectorName);
    Method method = MFMethodForTarget(target, selector);
    if (method == NULL || method_getNumberOfArguments(method) != 3) {
        return nil;
    }
    char *returnType = method_copyReturnType(method);
    BOOL returnsObject = returnType != NULL &&
        (returnType[0] == '@' || returnType[0] == '#');
    free(returnType);
    if (!returnsObject) {
        return nil;
    }
    id (*sendObject)(id, SEL, id) = (void *)objc_msgSend;
    return sendObject(target, selector, argument);
}

static NSDictionary<NSString *, id> *MFSceneCandidateSummaryWithDepth(id candidate,
                                                                       NSUInteger depth) {
    if (candidate == nil) {
        return @{};
    }
    NSMutableDictionary<NSString *, id> *summary = [NSMutableDictionary dictionary];
    summary[@"class"] = NSStringFromClass([candidate class]);
    summary[@"methods"] = MFMatchingMethodsForClass([candidate class]);

    for (NSString *selectorName in @[@"identifier", @"sceneIdentifier"]) {
        id value = MFInvokeObjectNoArgument(candidate, selectorName);
        if ([value isKindOfClass:NSString.class]) {
            summary[selectorName] = value;
        }
    }

    id layerManager = MFInvokeObjectNoArgument(candidate, @"layerManager");
    summary[@"hasLayerManager"] = @(layerManager != nil);
    if (layerManager != nil) {
        summary[@"layerManagerClass"] = NSStringFromClass([layerManager class]);
        summary[@"layerManagerMethods"] =
            MFMatchingMethodsForClass([layerManager class]);
        id layers = MFInvokeObjectNoArgument(layerManager, @"layers");
        if ([layers conformsToProtocol:@protocol(NSFastEnumeration)]) {
            NSMutableArray<NSDictionary<NSString *, id> *> *layerSummaries =
                [NSMutableArray array];
            NSUInteger layerCount = 0;
            for (id layer in layers) {
                if (layerCount >= 64) {
                    summary[@"layerScanTruncated"] = @YES;
                    break;
                }
                layerCount += 1;
                if (layerSummaries.count >= 16 || layer == nil) {
                    continue;
                }
                [layerSummaries addObject:@{
                    @"class": NSStringFromClass([layer class]),
                    @"methods": MFMatchingMethodsForClass([layer class])
                }];
            }
            summary[@"layersClass"] = NSStringFromClass([layers class]);
            summary[@"layerCount"] = @(layerCount);
            summary[@"layers"] = [layerSummaries copy];
        }
    }

    if (layerManager == nil && depth < 2) {
        id scene = MFInvokeObjectNoArgument(candidate, @"scene");
        if (scene != nil && scene != candidate) {
            summary[@"scene"] = MFSceneCandidateSummaryWithDepth(scene, depth + 1);
        }
    }
    return [summary copy];
}

static BOOL MFStringMatchesBundleIdentifier(NSString *value,
                                            NSArray<NSString *> *bundleIdentifiers) {
    if (![value isKindOfClass:NSString.class]) {
        return NO;
    }
    for (NSString *bundleIdentifier in bundleIdentifiers) {
        if ([value containsString:bundleIdentifier]) {
            return YES;
        }
    }
    return NO;
}

static NSArray<NSDictionary<NSString *, id> *> *MFMatchesInDictionary(
    NSDictionary *dictionary,
    NSString *ownerPath,
    NSArray<NSString *> *bundleIdentifiers
) {
    NSMutableArray<NSDictionary<NSString *, id> *> *matches = [NSMutableArray array];
    NSUInteger inspectedCount = 0;
    for (id key in dictionary) {
        if (inspectedCount >= 2048) {
            break;
        }
        inspectedCount += 1;
        if (![key isKindOfClass:NSString.class] ||
            !MFStringMatchesBundleIdentifier(key, bundleIdentifiers)) {
            continue;
        }
        id candidate = dictionary[key];
        [matches addObject:@{
            @"owner": ownerPath,
            @"key": key,
            @"candidate": MFSceneCandidateSummaryWithDepth(candidate, 0)
        }];
    }
    return [matches copy];
}

static NSDictionary<NSString *, id> *MFIvarSnapshot(
    id object,
    NSString *ownerPath,
    NSArray<NSString *> *bundleIdentifiers
) {
    if (object == nil) {
        return @{};
    }
    NSMutableArray<NSDictionary<NSString *, id> *> *ivars = [NSMutableArray array];
    NSMutableArray<NSDictionary<NSString *, id> *> *matches = [NSMutableArray array];
    for (Class current = [object class];
         current != Nil && current != NSObject.class;
         current = class_getSuperclass(current)) {
        unsigned int ivarCount = 0;
        Ivar *ivarList = class_copyIvarList(current, &ivarCount);
        for (unsigned int index = 0; index < ivarCount; index++) {
            Ivar ivar = ivarList[index];
            const char *type = ivar_getTypeEncoding(ivar);
            if (type == NULL || type[0] != '@') {
                continue;
            }
            NSString *name = [NSString stringWithUTF8String:ivar_getName(ivar)];
            if (!MFSelectorNameMatchesDiscoveryKeyword(name) &&
                ![name.lowercaseString containsString:@"workspace"] &&
                ![name.lowercaseString containsString:@"map"]) {
                continue;
            }
            id value = object_getIvar(object, ivar);
            NSMutableDictionary<NSString *, id> *ivarReport = [@{
                @"ownerClass": NSStringFromClass(current),
                @"name": name,
                @"type": [NSString stringWithUTF8String:type],
                @"valueClass": value == nil ? @"" : NSStringFromClass([value class])
            } mutableCopy];
            if ([value isKindOfClass:NSDictionary.class]) {
                NSArray *dictionaryMatches = MFMatchesInDictionary(
                    value,
                    [ownerPath stringByAppendingFormat:@".%@", name],
                    bundleIdentifiers
                );
                ivarReport[@"dictionaryCount"] = @([(NSDictionary *)value count]);
                [matches addObjectsFromArray:dictionaryMatches];
            }
            [ivars addObject:[ivarReport copy]];
        }
        free(ivarList);
    }
    return @{
        @"class": NSStringFromClass([object class]),
        @"methods": MFMatchingMethodsForClass([object class]),
        @"ivars": [ivars copy],
        @"matches": [matches copy]
    };
}

static id MFIvarObjectNamed(id object, const char *name) {
    if (object == nil || name == NULL) {
        return nil;
    }
    Ivar ivar = class_getInstanceVariable([object class], name);
    const char *type = ivar == NULL ? NULL : ivar_getTypeEncoding(ivar);
    if (ivar == NULL || type == NULL || type[0] != '@') {
        return nil;
    }
    return object_getIvar(object, ivar);
}

@implementation MFSmallWindowSceneDiscovery

+ (id)sceneForBundleIdentifier:(NSString *)bundleIdentifier
                requiringLayers:(BOOL)requiringLayers {
    if (bundleIdentifier.length == 0) {
        return nil;
    }
    id workspace = MFInvokeObjectNoArgument(NSClassFromString(@"SBMainWorkspace"),
                                             @"sharedInstance");
    id sceneManager = MFInvokeObjectNoArgument(workspace, @"sceneManager");
    if (sceneManager == nil) {
        sceneManager = MFInvokeObjectNoArgument(NSClassFromString(@"FBSceneManager"),
                                                @"sharedInstance");
    }
    id sceneWorkspace = MFIvarObjectNamed(sceneManager, "_workspace");
    id allScenesByID = MFIvarObjectNamed(sceneWorkspace, "_allScenesByID");
    if (![allScenesByID isKindOfClass:NSDictionary.class]) {
        return nil;
    }

    NSString *scenePrefix = [NSString stringWithFormat:@"sceneID:%@-",
                                                       bundleIdentifier];
    NSArray<NSString *> *sortedKeys = [[(NSDictionary *)allScenesByID allKeys]
        sortedArrayUsingSelector:@selector(compare:)];
    for (id key in sortedKeys) {
        if (![key isKindOfClass:NSString.class] ||
            ![(NSString *)key hasPrefix:scenePrefix]) {
            continue;
        }
        id scene = allScenesByID[key];
        if (!requiringLayers) {
            return scene;
        }
        id layerManager = MFInvokeObjectNoArgument(scene, @"layerManager");
        id layers = MFInvokeObjectNoArgument(layerManager, @"layers");
        if ([layers respondsToSelector:@selector(count)] &&
            [(id)layers count] > 0) {
            return scene;
        }
    }
    return nil;
}

+ (NSDictionary<NSString *, id> *)captureForBundleIdentifiers:(NSArray<NSString *> *)bundleIdentifiers {
    Class workspaceClass = NSClassFromString(@"SBMainWorkspace");
    id workspace = MFInvokeObjectNoArgument(workspaceClass, @"sharedInstance");
    id sceneManager = MFInvokeObjectNoArgument(workspace, @"sceneManager");
    if (sceneManager == nil) {
        sceneManager = MFInvokeObjectNoArgument(NSClassFromString(@"FBSceneManager"),
                                                @"sharedInstance");
    }

    NSMutableDictionary<NSString *, id> *applications = [NSMutableDictionary dictionary];
    Class applicationControllerClass = NSClassFromString(@"SBApplicationController");
    id applicationController = MFInvokeObjectNoArgument(applicationControllerClass,
                                                         @"sharedInstance");
    for (NSString *bundleIdentifier in bundleIdentifiers) {
        id application = MFInvokeObjectWithObject(applicationController,
                                                  @"applicationWithBundleIdentifier:",
                                                  bundleIdentifier);
        if (application == nil) {
            applications[bundleIdentifier] = @{@"available": @NO};
            continue;
        }
        NSMutableDictionary<NSString *, id> *applicationReport = [@{
            @"available": @YES,
            @"class": NSStringFromClass([application class]),
            @"methods": MFMatchingMethodsForClass([application class])
        } mutableCopy];
        id baseSceneIdentifier = MFInvokeObjectNoArgument(application,
                                                           @"_baseSceneIdentifier");
        if ([baseSceneIdentifier isKindOfClass:NSString.class]) {
            applicationReport[@"baseSceneIdentifier"] = baseSceneIdentifier;
            id directScene = MFInvokeObjectWithObject(sceneManager,
                                                      @"sceneWithIdentifier:",
                                                      baseSceneIdentifier);
            if (directScene != nil) {
                applicationReport[@"directScene"] =
                    MFSceneCandidateSummaryWithDepth(directScene, 0);
            }
        }
        id processState = MFInvokeObjectNoArgument(application, @"processState");
        if (processState != nil) {
            applicationReport[@"processStateClass"] =
                NSStringFromClass([processState class]);
        }
        applications[bundleIdentifier] = [applicationReport copy];
    }

    id sceneWorkspace = MFIvarObjectNamed(sceneManager, "_workspace");
    NSMutableDictionary<NSString *, id> *report = [NSMutableDictionary dictionary];
    report[@"bundleIdentifiers"] = bundleIdentifiers;
    report[@"workspaceClass"] = workspace == nil ? @"" : NSStringFromClass([workspace class]);
    report[@"sceneManager"] = MFIvarSnapshot(sceneManager,
                                              @"sceneManager",
                                              bundleIdentifiers);
    report[@"sceneWorkspace"] = MFIvarSnapshot(sceneWorkspace,
                                                @"sceneWorkspace",
                                                bundleIdentifiers);
    report[@"workspace"] = MFIvarSnapshot(workspace,
                                           @"workspace",
                                           bundleIdentifiers);
    report[@"applications"] = [applications copy];
    return [report copy];
}

@end
