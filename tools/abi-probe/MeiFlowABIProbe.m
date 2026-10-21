// MeiFlow ABI probe: a read-only inventory of the private classes, selectors,
// type encodings and ivars MeiFlow relies on, evaluated in SpringBoard on the
// running system. It hooks nothing, calls no private method and changes no
// state; it writes one plist and logs one line.
#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <dlfcn.h>
#import <sys/sysctl.h>
#import <sys/utsname.h>
#include "contracts.h"

static NSString *MFProbeOutputPath = @"/var/mobile/Library/Preferences/com.xcode.meiflow.abi-probe.plist";

static NSString *MFProbeSysctl(const char *name) {
    char buffer[256] = {0}; size_t size = sizeof(buffer);
    if (sysctlbyname(name, buffer, &size, NULL, 0) != 0) return @"";
    return [NSString stringWithUTF8String:buffer] ?: @"";
}

static NSDictionary *MFProbeMethods(Class cls, NSString *selectorName) {
    SEL sel = NSSelectorFromString(selectorName);
    NSMutableDictionary *entry = [NSMutableDictionary dictionary];
    Method im = class_getInstanceMethod(cls, sel);
    if (im != NULL) {
        const char *types = method_getTypeEncoding(im);
        entry[@"instance"] = types ? @(types) : @"";
        // The implementing class in the chain (first class whose own method list holds it).
        Class walker = cls; Class implementer = Nil;
        while (walker != Nil) {
            unsigned count = 0; Method *list = class_copyMethodList(walker, &count);
            for (unsigned i = 0; i < count; i++) { if (method_getName(list[i]) == sel) { implementer = walker; break; } }
            free(list);
            if (implementer != Nil) break;
            walker = class_getSuperclass(walker);
        }
        if (implementer != Nil && implementer != cls) entry[@"instanceOwner"] = NSStringFromClass(implementer);
    }
    Method cm = class_getClassMethod(cls, sel);
    if (cm != NULL) {
        const char *types = method_getTypeEncoding(cm);
        entry[@"class"] = types ? @(types) : @"";
    }
    return entry.count > 0 ? entry : nil;
}

static void MFProbeRun(void) {
    // Load the capture framework so mediaserverd's class can be inspected here.
    dlopen("/System/Library/PrivateFrameworks/CMCapture.framework/CMCapture", RTLD_NOW);
    dlopen("/System/Library/PrivateFrameworks/BulletinBoard.framework/BulletinBoard", RTLD_NOW);
    dlopen("/System/Library/PrivateFrameworks/UserNotificationsUIKit.framework/UserNotificationsUIKit", RTLD_NOW);
    NSMutableDictionary *classes = [NSMutableDictionary dictionary];
    NSMutableDictionary *selectorIndex = [NSMutableDictionary dictionary];
    NSMutableDictionary *ivarIndex = [NSMutableDictionary dictionary];
    for (unsigned c = 0; c < MFProbeClassesCount; c++) {
        NSString *name = @(MFProbeClasses[c]);
        Class cls = NSClassFromString(name);
        NSMutableDictionary *info = [NSMutableDictionary dictionary];
        info[@"present"] = @(cls != Nil);
        if (cls == Nil) { classes[name] = info; continue; }
        info[@"superclass"] = class_getSuperclass(cls) ? NSStringFromClass(class_getSuperclass(cls)) : @"";
        const char *image = class_getImageName(cls);
        info[@"image"] = image ? [@(image) lastPathComponent] : @"";
        NSMutableDictionary *methods = [NSMutableDictionary dictionary];
        for (unsigned s = 0; s < MFProbeSelectorsCount; s++) {
            NSString *selectorName = @(MFProbeSelectors[s]);
            NSDictionary *entry = MFProbeMethods(cls, selectorName);
            if (entry == nil) continue;
            methods[selectorName] = entry;
            NSMutableArray *owners = selectorIndex[selectorName] ?: [NSMutableArray array];
            [owners addObject:name]; selectorIndex[selectorName] = owners;
        }
        info[@"methods"] = methods;
        NSMutableDictionary *ivars = [NSMutableDictionary dictionary];
        for (unsigned v = 0; v < MFProbeIvarsCount; v++) {
            Ivar ivar = class_getInstanceVariable(cls, MFProbeIvars[v]);
            if (ivar == NULL) continue;
            const char *types = ivar_getTypeEncoding(ivar);
            ivars[@(MFProbeIvars[v])] = @{ @"types": types ? @(types) : @"", @"offset": @(ivar_getOffset(ivar)) };
            NSMutableArray *owners = ivarIndex[@(MFProbeIvars[v])] ?: [NSMutableArray array];
            [owners addObject:name]; ivarIndex[@(MFProbeIvars[v])] = owners;
        }
        info[@"ivars"] = ivars;
        // v0.2: the class's own method lists (names and encodings), so a selector
        // missing on this build can be matched to its counterpart by name.
        NSMutableDictionary *own = [NSMutableDictionary dictionary];
        for (NSNumber *isMeta in @[@NO, @YES]) {
            Class target = isMeta.boolValue ? object_getClass(cls) : cls;
            unsigned count = 0; Method *list = class_copyMethodList(target, &count);
            NSMutableDictionary *table = [NSMutableDictionary dictionaryWithCapacity:count];
            for (unsigned i = 0; i < count; i++) {
                const char *types = method_getTypeEncoding(list[i]);
                table[NSStringFromSelector(method_getName(list[i]))] = types ? @(types) : @"";
            }
            free(list);
            own[isMeta.boolValue ? @"classMethods" : @"instanceMethods"] = table;
        }
        info[@"own"] = own;
        classes[name] = info;
    }
    // Expected encodings from the source, checked against every class that implements the selector.
    NSMutableArray *encodingChecks = [NSMutableArray array];
    for (unsigned e = 0; e < MFProbeEncodingsCount; e++) {
        NSString *selectorName = @(MFProbeEncodings[e].selector);
        NSString *expected = @(MFProbeEncodings[e].types);
        NSArray *owners = selectorIndex[selectorName] ?: @[];
        NSMutableArray *actual = [NSMutableArray array];
        BOOL anyMatch = NO;
        for (NSString *owner in owners) {
            NSDictionary *entry = classes[owner][@"methods"][selectorName];
            for (NSString *kind in @[@"instance", @"class"]) {
                NSString *types = entry[kind];
                if (types == nil) continue;
                [actual addObject:[NSString stringWithFormat:@"%@ %@ %@", owner, kind, types]];
                if ([types isEqualToString:expected]) anyMatch = YES;
            }
        }
        [encodingChecks addObject:@{ @"selector": selectorName, @"expected": expected,
                                     @"implemented": @(owners.count > 0), @"matches": @(anyMatch), @"actual": actual }];
    }
    // v0.3: for selectors MeiFlow needs that this build lacks on the expected
    // class, find every loaded class implementing a selector that contains one
    // of these fragments, so the counterpart can be located wherever it moved.
    static const char *const fragments[] = {
        "shouldTransitionToStage", "notificationRequestPresenter", "requestFromPresentable",
        "mainDisplaySceneManager", "setDisplayConfiguration:", "hasBackgroundCameraAccess",
        "newSceneViewWithReferenceSize", "setContentReferenceSize", "contentInterfaceOrientation",
        "FigCaptureClient", "presentedPresentable", "dismissPresentedBanner"
    };
    NSMutableDictionary *search = [NSMutableDictionary dictionary];
    unsigned classCount = 0; Class *all = objc_copyClassList(&classCount);
    for (unsigned i = 0; i < classCount; i++) {
        Class cls = all[i];
        const char *cname = class_getName(cls);
        if (cname == NULL || cname[0] == '\0') continue;
        for (NSNumber *isMeta in @[@NO, @YES]) {
            Class target = isMeta.boolValue ? object_getClass(cls) : cls;
            unsigned mc = 0; Method *list = class_copyMethodList(target, &mc);
            for (unsigned m = 0; m < mc; m++) {
                const char *sname = sel_getName(method_getName(list[m]));
                for (unsigned f = 0; f < sizeof(fragments) / sizeof(fragments[0]); f++) {
                    if (strstr(sname, fragments[f]) == NULL) continue;
                    NSString *key = @(fragments[f]);
                    NSMutableArray *hits = search[key] ?: [NSMutableArray array];
                    if (hits.count < 60) {
                        const char *types = method_getTypeEncoding(list[m]);
                        [hits addObject:[NSString stringWithFormat:@"%@%s %s %s", isMeta.boolValue ? @"+" : @"-", cname, sname, types ? types : ""]];
                    }
                    search[key] = hits;
                    break;
                }
            }
            free(list);
        }
        if (strstr(cname, "FigCaptureClient") != NULL) {
            NSMutableArray *hits = search[@"FigCaptureClient"] ?: [NSMutableArray array];
            if (hits.count < 60) [hits addObject:[NSString stringWithFormat:@"class %s", cname]];
            search[@"FigCaptureClient"] = hits;
        }
    }
    // v0.4: owner scan. For every selector MeiFlow references, every class in
    // SpringBoard's process that implements it itself (not inherited), with
    // its encoding, restricted to the system images MeiFlow talks to. Walks
    // each class's own method list once and looks the name up in a set, so
    // the cost is the number of methods, not classes x selectors.
    NSMutableSet *wanted = [NSMutableSet setWithCapacity:MFProbeSelectorsCount];
    for (unsigned s = 0; s < MFProbeSelectorsCount; s++) [wanted addObject:@(MFProbeSelectors[s])];
    static const char *const scanImages[] = {
        "/SpringBoard.app/SpringBoard", "FrontBoard.framework", "FrontBoardServices.framework",
        "BoardServices.framework", "BackBoardServices.framework", "SpringBoardServices.framework",
        "SpringBoardFoundation.framework", "SpringBoardUI.framework", "BulletinBoard.framework",
        "UserNotificationsUIKit.framework", "UserNotificationsKit.framework", "CMCapture.framework",
        "RunningBoardServices.framework", "BaseBoard.framework", "BaseBoardUI.framework",
        "TextInput.framework", "TextInputUI.framework", "UIKitCore.framework", "CoreServices.framework"
    };
    NSMutableDictionary *ownerScan = [NSMutableDictionary dictionary];
    unsigned scanned = 0;
    unsigned scanCount = 0; Class *scanAll = objc_copyClassList(&scanCount);
    for (unsigned i = 0; i < scanCount; i++) {
        Class cls = scanAll[i];
        const char *image = class_getImageName(cls);
        if (image == NULL) continue;
        BOOL keep = NO;
        for (unsigned k = 0; k < sizeof(scanImages) / sizeof(scanImages[0]); k++) {
            if (strstr(image, scanImages[k]) != NULL) { keep = YES; break; }
        }
        if (!keep) continue;
        const char *cname = class_getName(cls);
        if (cname == NULL || cname[0] == '\0') continue;
        scanned++;
        for (NSNumber *isMeta in @[@NO, @YES]) {
            Class target = isMeta.boolValue ? object_getClass(cls) : cls;
            unsigned mc = 0; Method *list = class_copyMethodList(target, &mc);
            for (unsigned m = 0; m < mc; m++) {
                NSString *sname = NSStringFromSelector(method_getName(list[m]));
                if (![wanted containsObject:sname]) continue;
                const char *types = method_getTypeEncoding(list[m]);
                NSMutableArray *owners = ownerScan[sname] ?: [NSMutableArray array];
                if (owners.count < 200) {
                    [owners addObject:[NSString stringWithFormat:@"%@%s %s", isMeta.boolValue ? @"+" : @"-", cname, types ? types : ""]];
                }
                ownerScan[sname] = owners;
            }
            free(list);
        }
    }
    free(scanAll);
    free(all);
    NSOperatingSystemVersion v = NSProcessInfo.processInfo.operatingSystemVersion;
    struct utsname u; uname(&u);
    NSDictionary *report = @{
        @"probeVersion": @4,
        @"createdAt": NSDate.date,
        @"process": NSProcessInfo.processInfo.processName ?: @"",
        @"osVersion": [NSString stringWithFormat:@"%ld.%ld.%ld", (long)v.majorVersion, (long)v.minorVersion, (long)v.patchVersion],
        @"osBuild": MFProbeSysctl("kern.osversion"),
        @"machine": @(u.machine),
        @"classCount": @(MFProbeClassesCount), @"selectorCount": @(MFProbeSelectorsCount),
        @"encodingCount": @(MFProbeEncodingsCount), @"ivarCount": @(MFProbeIvarsCount),
        @"classes": classes,
        @"selectorOwners": selectorIndex,
        @"ivarOwners": ivarIndex,
        @"encodingChecks": encodingChecks,
        @"selectorSearch": search,
        @"ownerScan": ownerScan,
        @"ownerScanClassCount": @(scanned)
    };
    BOOL written = [report writeToFile:MFProbeOutputPath atomically:YES];
    NSUInteger present = 0; for (NSString *name in classes) if ([classes[name][@"present"] boolValue]) present++;
    NSUInteger matched = 0; for (NSDictionary *check in encodingChecks) if ([check[@"matches"] boolValue]) matched++;
    NSLog(@"[MeiFlowABIProbe] done os=%@ build=%@ classesPresent=%lu/%u selectorsImplemented=%lu/%u encodingsMatched=%lu/%u written=%d",
          report[@"osVersion"], report[@"osBuild"], (unsigned long)present, MFProbeClassesCount,
          (unsigned long)selectorIndex.count, MFProbeSelectorsCount, (unsigned long)matched, MFProbeEncodingsCount, written);
}

__attribute__((constructor)) static void MFProbeConstructor(void) {
    @autoreleasepool {
        NSString *bundle = NSBundle.mainBundle.bundleIdentifier ?: @"";
        if (![bundle isEqualToString:@"com.apple.springboard"]) return;
        NSLog(@"[MeiFlowABIProbe] scheduled classes=%u selectors=%u encodings=%u ivars=%u",
              MFProbeClassesCount, MFProbeSelectorsCount, MFProbeEncodingsCount, MFProbeIvarsCount);
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(8 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            @autoreleasepool { MFProbeRun(); }
        });
    }
}
