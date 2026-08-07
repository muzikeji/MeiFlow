#import "MFTrollOpenEntityInitializerObserver.h"

#import "MFSmallWindowSceneDiscovery.h"

#import <dlfcn.h>
#import <mach/mach.h>
#import <mach/vm_map.h>
#import <objc/runtime.h>
#import <ptrauth.h>
#import <stdint.h>
#import <substrate.h>
#import <UIKit/UIKit.h>

static CFStringRef const MFPreferencesDomain = CFSTR("com.xcode.meiflow");
static CFStringRef const MFReportKey =
    CFSTR("SmallWindowTrollOpenEntityInitializerReport");
static CFStringRef const MFCaptureRequestNotification =
    CFSTR("com.xcode.meiflow.small-window.trollopen-reuse-branch-request");
static NSString *const MFFinalReportMirrorPath =
    @"/var/mobile/MeiFlow-0.7.41-schema37-report.plist";

static NSString *const MFExpectedTrollOpenReuseMethodTypes =
    @"B36@0:8@16@24B32";
static NSString *const MFExpectedObjectGetterTypes = @"@16@0:8";
static NSString *const MFExpectedEntityInitializerTypes =
    @"@44@0:8@16B24@28@36";
static NSString *const MFExpectedRequestFactoryTypes = @"@32@0:8Q16@24";
static NSString *const MFExpectedTwoObjectFactoryTypes = @"@32@0:8@16@24";
static NSString *const MFExpectedOneObjectFactoryTypes = @"@24@0:8@16";
static NSString *const MFExpectedLaunchTransactionInitializerTypes =
    @"@32@0:8@16@?24";
static NSString *const MFExpectedLaunchProcessTypes = @"Vv24@0:8@16";
static NSString *const MFExpectedBoolGetterTypes = @"B16@0:8";
static NSString *const MFExpectedObjectSetterTypes = @"v24@0:8@16";
static NSString *const MFExpectedObjectBlockSetterTypes = @"v24@0:8@?16";
static NSString *const MFExpectedDisplayConfigurationGetterTypes =
    @"@\"FBSDisplayConfiguration\"16@0:8";
static NSString *const MFExpectedDisplayConfigurationSetterTypes =
    @"v24@0:8@\"FBSDisplayConfiguration\"16";
static NSString *const MFExpectedUpdateSceneTransactionInitializerTypes =
    @"@40@0:8@16@24@32";
static NSString *const MFSharedInstanceIfExistsSelector =
    @"sharedInstanceIfExists";
static NSString *const MFMainScreenSelector = @"mainScreen";
static NSString *const MFDisplayConfigurationSelector = @"displayConfiguration";
static NSString *const MFCreateWorkspaceRequestSelector =
    @"createRequestWithOptions:displayConfiguration:";
static NSString *const MFEntityInitializerSelector =
    @"initWithApplication:generatingNewPrimarySceneIfRequired:sceneHandleProvider:displayIdentity:";
static NSString *const MFMainDisplaySceneManagerSelector =
    @"mainDisplaySceneManager";
static NSString *const MFExternalApplicationSceneHandlesSelector =
    @"externalApplicationSceneHandles";
static NSString *const MFDisplayIdentitySelector = @"displayIdentity";
static NSString *const MFSceneIfExistsSelector = @"sceneIfExists";
static NSString *const MFProcessIdentitySelector =
    @"identityForEmbeddedApplicationIdentifier:";
static NSString *const MFProcessLaunchTransactionInitializerSelector =
    @"initWithProcessIdentity:executionContextProvider:";
static NSString *const MFProcessForIdentitySelector = @"processForIdentity:";
static NSString *const MFTransactionBeginSelector = @"begin";
static NSString *const MFLaunchProcessSelector = @"launchProcessWithContext:";
static NSString *const MFCreateProcessExecutionContextSelector =
    @"_createProcessExecutionContextFromContext:entity:";
static NSString *const MFCreateApplicationSceneTransitionContextSelector =
    @"_createApplicationSceneTransitionContextFromContext:entity:";
static NSString *const MFCreateParametersFromTransitionContextSelector =
    @"_createParametersFromTransitionContext:entity:";
static NSString *const MFWorkspaceHasOverrideSelector =
    @"hasOverrideAppSceneEntityForLaunchingApplication:";
static NSString *const MFWorkspaceOverrideSelector =
    @"overrideAppSceneEntityForLaunchingApplication:";
static NSString *const MFUIApplicationLaunchSelector =
    @"launchApplicationWithIdentifier:suspended:";
static NSString *const MFCreateSceneSelector = @"createSceneWithDefinition:";
static NSString *const MFCreateSceneWithParametersSelector =
    @"createSceneWithDefinition:initialParameters:";
static NSString *const MFUpdateSceneTransactionInitializerSelector =
    @"initWithSceneDefinition:parameters:transitionContext:";
static NSString *const MFSceneIdentifierSelector = @"sceneIdentifier";
static NSString *const MFSceneDefinitionFactorySelector = @"definition";
static NSString *const MFSceneIdentityFactorySelector =
    @"identityForIdentifier:";
static NSString *const MFSceneClientIdentityFactorySelector =
    @"identityForProcessIdentity:";
static NSString *const MFSceneSpecificationFactorySelector =
    @"specification";
static NSString *const MFWeChatBundleIdentifier = @"com.tencent.xin";
static NSString *const MFTrollOpenReuseSelector242 =
    @"TOJBMETHOD242:sceneHandle:reuseExistingScene:";
static NSString *const MFTrollOpenReuseSelector243 =
    @"TOJBMETHOD243:sceneHandle:reuseExistingScene:";
static NSTimeInterval const MFCaptureDurationSeconds = 60.0;
static NSUInteger const MFMaximumReuseBranchEventCount = 32;
static NSUInteger const MFMaximumAcquisitionEventCount = 96;
static NSUInteger const MFMaximumInitializerEventCount = 16;
static NSUInteger const MFMaximumProcessLaunchEventCount = 48;
static NSUInteger const MFMaximumReuseHookInstallAttempts = 40;

typedef BOOL (*MFTrollOpenReuseSceneIMP)(id, SEL, id, id, BOOL);
typedef id (*MFObjectGetterIMP)(id, SEL);
typedef id (*MFEntityInitializerIMP)(id, SEL, id, BOOL, id, id);
typedef id (*MFObjectArgumentIMP)(id, SEL, id);
typedef id (*MFObjectTwoArgumentsIMP)(id, SEL, id, id);
typedef id (*MFObjectThreeArgumentsIMP)(id, SEL, id, id, id);
typedef id (*MFObjectUnsignedLongLongObjectIMP)(id, SEL, unsigned long long, id);
typedef BOOL (*MFBoolObjectArgumentIMP)(id, SEL, id);
typedef BOOL (*MFBoolObjectBoolArgumentIMP)(id, SEL, id, BOOL);
typedef BOOL (*MFBoolNoArgumentsIMP)(id, SEL);
typedef void (*MFVoidNoArgumentsIMP)(id, SEL);
typedef void (*MFVoidObjectArgumentIMP)(id, SEL, id);
typedef uintptr_t (*MFRawRegisterObjectArgumentIMP)(id, SEL, id);
typedef CGRect (*MFRectGetterIMP)(id, SEL);
typedef void (*MFVoidRectArgumentIMP)(id, SEL, CGRect);

static NSString *MFTypesForMethod(Method method);

static uintptr_t MFReadOnlyCodeAddress(IMP implementation) {
#if __has_feature(ptrauth_calls)
    return (uintptr_t)ptrauth_strip(
        implementation,
        ptrauth_key_function_pointer
    );
#else
    return (uintptr_t)implementation;
#endif
}

static NSDictionary<NSString *, id> *MFReadOnlyMethodCodeSnapshot(
    Class candidate,
    SEL selector,
    NSUInteger requestedLength
) {
    Method method = candidate == Nil ? NULL :
        class_getInstanceMethod(candidate, selector);
    NSMutableDictionary<NSString *, id> *snapshot = [@{
        @"available": @(method != NULL),
        @"capturedBytes": @0,
        @"requestedBytes": @(requestedLength),
        @"selector": selector == NULL ? @"unavailable" :
            NSStringFromSelector(selector),
        @"types": MFTypesForMethod(method)
    } mutableCopy];
    if (method == NULL) {
        snapshot[@"error"] = @"method-unavailable";
        return [snapshot copy];
    }

    uintptr_t codeAddress = MFReadOnlyCodeAddress(
        method_getImplementation(method)
    );
    vm_address_t regionStart = (vm_address_t)codeAddress;
    vm_size_t regionSize = 0;
    vm_region_basic_info_data_64_t regionInfo = {0};
    mach_msg_type_number_t regionInfoCount = VM_REGION_BASIC_INFO_COUNT_64;
    mach_port_t objectName = MACH_PORT_NULL;
    kern_return_t regionResult = vm_region_64(
        mach_task_self(),
        &regionStart,
        &regionSize,
        VM_REGION_BASIC_INFO_64,
        (vm_region_info_t)&regionInfo,
        &regionInfoCount,
        &objectName
    );
    if (objectName != MACH_PORT_NULL) {
        mach_port_deallocate(mach_task_self(), objectName);
    }
    BOOL regionReadable = regionResult == KERN_SUCCESS &&
        codeAddress >= (uintptr_t)regionStart &&
        (regionInfo.protection & VM_PROT_READ) != 0;
    snapshot[@"regionReadable"] = @(regionReadable);
    snapshot[@"regionProtection"] = @(regionInfo.protection);
    if (!regionReadable) {
        snapshot[@"error"] = @"implementation-region-not-readable";
        return [snapshot copy];
    }

    uintptr_t regionEnd = (uintptr_t)regionStart + (uintptr_t)regionSize;
    NSUInteger availableLength = regionEnd > codeAddress ?
        (NSUInteger)(regionEnd - codeAddress) : 0;
    NSUInteger captureLength = MIN(
        MIN(requestedLength, availableLength),
        (NSUInteger)1024
    );
    if (captureLength == 0) {
        snapshot[@"error"] = @"implementation-region-empty";
        return [snapshot copy];
    }
    NSData *code = [NSData dataWithBytes:(const void *)codeAddress
                                  length:captureLength];
    if (code.length == 0) {
        snapshot[@"error"] = @"implementation-bytes-empty";
        return [snapshot copy];
    }

    Dl_info symbolInfo = {0};
    if (dladdr((const void *)codeAddress, &symbolInfo) != 0) {
        uintptr_t imageBase = (uintptr_t)symbolInfo.dli_fbase;
        snapshot[@"implementationImage"] = symbolInfo.dli_fname == NULL ?
            @"unavailable" :
            [[NSString stringWithUTF8String:symbolInfo.dli_fname]
                lastPathComponent];
        snapshot[@"implementationImageOffset"] = [NSString stringWithFormat:
            @"0x%llx",
            (unsigned long long)(codeAddress - imageBase)
        ];
    }
    snapshot[@"capturedBytes"] = @(code.length);
    snapshot[@"codeBase64"] = [code base64EncodedStringWithOptions:0];
    snapshot[@"success"] = @YES;
    return [snapshot copy];
}

static NSArray<NSDictionary<NSString *, id> *> *MFClassIvarLayoutSnapshot(
    Class candidate
) {
    NSMutableArray<NSDictionary<NSString *, id> *> *layout =
        [NSMutableArray array];
    for (Class current = candidate;
         current != Nil;
         current = class_getSuperclass(current)) {
        unsigned int count = 0;
        Ivar *ivars = class_copyIvarList(current, &count);
        for (unsigned int index = 0; index < count; index += 1) {
            Ivar ivar = ivars[index];
            const char *name = ivar_getName(ivar);
            const char *types = ivar_getTypeEncoding(ivar);
            [layout addObject:@{
                @"name": name == NULL ? @"unavailable" :
                    [NSString stringWithUTF8String:name],
                @"offset": @(ivar_getOffset(ivar)),
                @"ownerClass": NSStringFromClass(current) ?: @"unavailable",
                @"types": types == NULL ? @"unavailable" :
                    [NSString stringWithUTF8String:types]
            }];
        }
        free(ivars);
    }
    return [layout copy];
}

static NSDictionary<NSString *, id> *MFResolveTransactionBeginIvarContract(
    Class transactionClass
) {
    SEL beginSelector = NSSelectorFromString(@"_begin");
    Method beginMethod = transactionClass == Nil ? NULL :
        class_getInstanceMethod(transactionClass, beginSelector);
    NSMutableDictionary<NSString *, id> *result = [@{
        @"beginMethodAvailable": @(beginMethod != NULL),
        @"beginMethodTypes": MFTypesForMethod(beginMethod),
        @"callsTransactionBegin": @NO,
        @"globalClassEnumerationUsed": @NO,
        @"policy": @"read one class hierarchy ivar table and resolve five ADRP+LDRSW ivar-offset globals; do not invoke provider or transaction begin"
    } mutableCopy];
    NSArray<NSDictionary<NSString *, id> *> *ivarLayout =
        MFClassIvarLayoutSnapshot(transactionClass);
    result[@"ivarLayout"] = ivarLayout ?: @[];
    result[@"instanceSize"] = transactionClass == Nil ? @0 :
        @(class_getInstanceSize(transactionClass));
    if (beginMethod == NULL) {
        result[@"failureReason"] = @"transaction-begin-method-unavailable";
        result[@"success"] = @NO;
        return [result copy];
    }

    uintptr_t codeAddress = MFReadOnlyCodeAddress(
        method_getImplementation(beginMethod)
    );
    static NSUInteger const MFRequiredBeginBytes = 0xd4;
    vm_address_t regionStart = (vm_address_t)codeAddress;
    vm_size_t regionSize = 0;
    vm_region_basic_info_data_64_t regionInfo = {0};
    mach_msg_type_number_t regionInfoCount = VM_REGION_BASIC_INFO_COUNT_64;
    mach_port_t objectName = MACH_PORT_NULL;
    kern_return_t regionResult = vm_region_64(
        mach_task_self(),
        &regionStart,
        &regionSize,
        VM_REGION_BASIC_INFO_64,
        (vm_region_info_t)&regionInfo,
        &regionInfoCount,
        &objectName
    );
    if (objectName != MACH_PORT_NULL) {
        mach_port_deallocate(mach_task_self(), objectName);
    }
    BOOL codeReadable = regionResult == KERN_SUCCESS &&
        codeAddress >= (uintptr_t)regionStart &&
        ((uintptr_t)regionStart + (uintptr_t)regionSize - codeAddress) >=
            MFRequiredBeginBytes &&
        (regionInfo.protection & VM_PROT_READ) != 0;
    result[@"codeReadable"] = @(codeReadable);
    if (!codeReadable) {
        result[@"failureReason"] = @"transaction-begin-code-not-readable";
        result[@"success"] = @NO;
        return [result copy];
    }

    NSData *code = [NSData dataWithBytes:(const void *)codeAddress
                                  length:MFRequiredBeginBytes];
    if (code.length != MFRequiredBeginBytes) {
        result[@"failureReason"] = @"transaction-begin-code-partial";
        result[@"success"] = @NO;
        return [result copy];
    }

    NSArray<NSDictionary<NSString *, id> *> *accessSpecifications = @[
        @{@"role": @"entryReceiverObject",
          @"adrpOffset": @0x1c, @"ldrswOffset": @0x20},
        @{@"role": @"entryArgumentObject",
          @"adrpOffset": @0x28, @"ldrswOffset": @0x2c},
        @{@"role": @"executionContextProvider",
          @"adrpOffset": @0x78, @"ldrswOffset": @0x7c},
        @{@"role": @"providerReturnStorage",
          @"adrpOffset": @0x98, @"ldrswOffset": @0x9c},
        @{@"role": @"postProviderStorage",
          @"adrpOffset": @0xcc, @"ldrswOffset": @0xd0}
    ];
    NSMutableArray<NSDictionary<NSString *, id> *> *resolvedAccesses =
        [NSMutableArray array];
    NSUInteger resolvedCount = 0;
    NSString *providerIvarName = nil;
    NSString *providerReturnIvarName = nil;
    for (NSDictionary<NSString *, id> *specification in
            accessSpecifications) {
        NSUInteger adrpOffset = [specification[@"adrpOffset"]
            unsignedIntegerValue];
        NSUInteger ldrswOffset = [specification[@"ldrswOffset"]
            unsignedIntegerValue];
        uint32_t adrpInstruction = 0;
        uint32_t ldrswInstruction = 0;
        [code getBytes:&adrpInstruction
                 range:NSMakeRange(adrpOffset, sizeof(adrpInstruction))];
        [code getBytes:&ldrswInstruction
                 range:NSMakeRange(ldrswOffset, sizeof(ldrswInstruction))];
        BOOL adrpMatched =
            (adrpInstruction & UINT32_C(0x9f000000)) ==
                UINT32_C(0x90000000);
        BOOL ldrswMatched =
            (ldrswInstruction & UINT32_C(0xffc00000)) ==
                UINT32_C(0xb9800000);
        NSMutableDictionary<NSString *, id> *access =
            [specification mutableCopy];
        access[@"adrpMatched"] = @(adrpMatched);
        access[@"ldrswMatched"] = @(ldrswMatched);
        if (!adrpMatched || !ldrswMatched) {
            access[@"resolved"] = @NO;
            access[@"failureReason"] =
                @"expected-adrp-ldrsw-pattern-mismatch";
            [resolvedAccesses addObject:[access copy]];
            continue;
        }

        uint64_t immediateLow = (adrpInstruction >> 29) & 0x3;
        uint64_t immediateHigh = (adrpInstruction >> 5) & 0x7ffff;
        uint64_t immediate21 = (immediateHigh << 2) | immediateLow;
        int64_t signedImmediate = (immediate21 & (UINT64_C(1) << 20)) != 0 ?
            (int64_t)(immediate21 | ~((UINT64_C(1) << 21) - 1)) :
            (int64_t)immediate21;
        uintptr_t instructionAddress = codeAddress + adrpOffset;
        uintptr_t pageAddress = (instructionAddress &
            ~(uintptr_t)0xfff) + (uintptr_t)(signedImmediate * 4096);
        uintptr_t globalAddress = pageAddress +
            (((ldrswInstruction >> 10) & 0xfff) * sizeof(int32_t));
        int32_t resolvedOffset = 0;
        vm_size_t bytesRead = 0;
        kern_return_t readResult = vm_read_overwrite(
            mach_task_self(),
            (vm_address_t)globalAddress,
            sizeof(resolvedOffset),
            (vm_address_t)&resolvedOffset,
            &bytesRead
        );
        BOOL offsetRead = readResult == KERN_SUCCESS &&
            bytesRead == sizeof(resolvedOffset) && resolvedOffset >= 0;
        access[@"ivarOffsetGlobalRead"] = @(offsetRead);
        if (!offsetRead) {
            access[@"resolved"] = @NO;
            access[@"failureReason"] = @"ivar-offset-global-read-failed";
            [resolvedAccesses addObject:[access copy]];
            continue;
        }

        NSDictionary<NSString *, id> *matchedIvar = nil;
        for (NSDictionary<NSString *, id> *ivar in ivarLayout) {
            if ([ivar[@"offset"] integerValue] == resolvedOffset) {
                matchedIvar = ivar;
                break;
            }
        }
        access[@"ivarOffset"] = @(resolvedOffset);
        access[@"matchedIvar"] = matchedIvar ?: @{};
        access[@"resolved"] = @(matchedIvar != nil);
        if (matchedIvar != nil) {
            resolvedCount += 1;
            NSString *role = specification[@"role"];
            if ([role isEqualToString:@"executionContextProvider"]) {
                providerIvarName = matchedIvar[@"name"];
            } else if ([role isEqualToString:@"providerReturnStorage"]) {
                providerReturnIvarName = matchedIvar[@"name"];
            }
        } else {
            access[@"failureReason"] = @"resolved-offset-not-in-ivar-layout";
        }
        [resolvedAccesses addObject:[access copy]];
    }

    result[@"accesses"] = [resolvedAccesses copy];
    result[@"providerBlockInvokeInstructionOffset"] = @0x90;
    result[@"providerIvarName"] = providerIvarName ?: @"unresolved";
    result[@"providerReturnIvarName"] =
        providerReturnIvarName ?: @"unresolved";
    result[@"resolvedAccessCount"] = @(resolvedCount);
    BOOL success = resolvedCount == accessSpecifications.count &&
        providerIvarName.length > 0 && providerReturnIvarName.length > 0;
    result[@"success"] = @(success);
    if (!success) {
        result[@"failureReason"] = @"transaction-begin-ivar-contract-partial";
    }
    return [result copy];
}

static uintptr_t MFReadOnlyDataAddress(uintptr_t address) {
#if __has_feature(ptrauth_calls)
    return (uintptr_t)ptrauth_strip(
        (void *)address,
        ptrauth_key_process_independent_data
    );
#else
    return address;
#endif
}

static BOOL MFReadWordFromCurrentTask(
    uintptr_t address,
    uintptr_t *value
) {
    if (address == 0 || value == NULL) {
        return NO;
    }
    uintptr_t localValue = 0;
    vm_size_t bytesRead = 0;
    kern_return_t readResult = vm_read_overwrite(
        mach_task_self(),
        (vm_address_t)address,
        sizeof(localValue),
        (vm_address_t)&localValue,
        &bytesRead
    );
    if (readResult != KERN_SUCCESS || bytesRead != sizeof(localValue)) {
        return NO;
    }
    *value = localValue;
    return YES;
}

static BOOL MFReadObjCDebugWord(const char *symbolName, uintptr_t *value) {
    if (symbolName == NULL || value == NULL) {
        return NO;
    }
    void *symbol = dlsym(RTLD_DEFAULT, symbolName);
    return MFReadWordFromCurrentTask(
        MFReadOnlyDataAddress((uintptr_t)symbol),
        value
    );
}

static NSDictionary<NSString *, id> *MFSafeRawLaunchReturnClassification(
    uintptr_t rawRegister
) {
    NSMutableDictionary<NSString *, id> *classification = [@{
        @"callsObjectGetClass": @NO,
        @"callsRetainOrRelease": @NO,
        @"callsSelector": @NO,
        @"matchesProcessExecutionContextClass": @NO,
        @"policy": @"strip object-pointer PAC, read one ISA word with vm_read_overwrite, decode only with exported objc debug masks, compare with finite known Class pointers"
    } mutableCopy];
    classification[@"registerWasNull"] = @(rawRegister == 0);
    if (rawRegister == 0) {
        classification[@"failureReason"] = @"launch-return-register-null";
        classification[@"success"] = @NO;
        return [classification copy];
    }

    uintptr_t objectAddress = MFReadOnlyDataAddress(rawRegister);
    classification[@"pointerAuthenticationStripped"] = @YES;
    vm_address_t regionStart = (vm_address_t)objectAddress;
    vm_size_t regionSize = 0;
    vm_region_basic_info_data_64_t regionInfo = {0};
    mach_msg_type_number_t regionInfoCount = VM_REGION_BASIC_INFO_COUNT_64;
    mach_port_t objectName = MACH_PORT_NULL;
    kern_return_t regionResult = vm_region_64(
        mach_task_self(),
        &regionStart,
        &regionSize,
        VM_REGION_BASIC_INFO_64,
        (vm_region_info_t)&regionInfo,
        &regionInfoCount,
        &objectName
    );
    if (objectName != MACH_PORT_NULL) {
        mach_port_deallocate(mach_task_self(), objectName);
    }
    BOOL regionReadable = regionResult == KERN_SUCCESS &&
        objectAddress >= (uintptr_t)regionStart &&
        ((uintptr_t)regionStart + (uintptr_t)regionSize - objectAddress) >=
            sizeof(uintptr_t) &&
        (regionInfo.protection & VM_PROT_READ) != 0;
    classification[@"objectRegionReadable"] = @(regionReadable);
    classification[@"objectRegionProtection"] = @(regionInfo.protection);
    if (!regionReadable) {
        classification[@"failureReason"] =
            @"launch-return-object-region-not-readable";
        classification[@"success"] = @NO;
        return [classification copy];
    }

    uintptr_t isaWord = 0;
    BOOL isaRead = MFReadWordFromCurrentTask(objectAddress, &isaWord);
    classification[@"isaWordRead"] = @(isaRead);
    if (!isaRead) {
        classification[@"failureReason"] = @"launch-return-isa-read-failed";
        classification[@"success"] = @NO;
        return [classification copy];
    }

    uintptr_t isaClassMask = 0;
    uintptr_t isaMagicMask = 0;
    uintptr_t isaMagicValue = 0;
    BOOL classMaskRead = MFReadObjCDebugWord(
        "objc_debug_isa_class_mask",
        &isaClassMask
    );
    BOOL magicMaskRead = MFReadObjCDebugWord(
        "objc_debug_isa_magic_mask",
        &isaMagicMask
    );
    BOOL magicValueRead = MFReadObjCDebugWord(
        "objc_debug_isa_magic_value",
        &isaMagicValue
    );
    classification[@"isaClassMaskRead"] = @(classMaskRead);
    classification[@"isaMagicMaskRead"] = @(magicMaskRead);
    classification[@"isaMagicValueRead"] = @(magicValueRead);
    if (!classMaskRead || isaClassMask == 0) {
        classification[@"failureReason"] =
            @"objc-debug-isa-class-mask-unavailable";
        classification[@"success"] = @NO;
        return [classification copy];
    }

    BOOL nonpointerIsaMagicMatched = magicMaskRead && magicValueRead &&
        (isaWord & isaMagicMask) == isaMagicValue;
    classification[@"nonpointerIsaMagicMatched"] = @(
        nonpointerIsaMagicMatched
    );
    uintptr_t decodedClassAddress = nonpointerIsaMagicMatched ?
        (isaWord & isaClassMask) : MFReadOnlyDataAddress(isaWord);
    decodedClassAddress = MFReadOnlyDataAddress(decodedClassAddress);
    classification[@"decodedClassAddressNonzero"] = @(
        decodedClassAddress != 0
    );

    NSArray<NSString *> *candidateClassNames = @[
        @"FBProcessExecutionContext",
        @"FBMutableProcessExecutionContext",
        @"FBProcess",
        @"FBApplicationProcess"
    ];
    NSMutableArray<NSDictionary<NSString *, id> *> *candidateMatches =
        [NSMutableArray array];
    NSString *matchedClassName = nil;
    for (NSString *className in candidateClassNames) {
        Class candidateClass = objc_lookUpClass(className.UTF8String);
        uintptr_t candidateAddress = MFReadOnlyDataAddress(
            (uintptr_t)candidateClass
        );
        BOOL matched = candidateClass != Nil &&
            (decodedClassAddress == candidateAddress ||
             decodedClassAddress == (candidateAddress & isaClassMask));
        [candidateMatches addObject:@{
            @"available": @(candidateClass != Nil),
            @"class": className,
            @"matched": @(matched)
        }];
        if (matched && matchedClassName == nil) {
            matchedClassName = className;
        }
    }
    classification[@"candidateMatches"] = [candidateMatches copy];
    classification[@"matchedClassName"] =
        matchedClassName ?: @"unmatched-finite-class-set";
    BOOL matchesExecutionContext =
        [matchedClassName isEqualToString:@"FBProcessExecutionContext"] ||
        [matchedClassName
            isEqualToString:@"FBMutableProcessExecutionContext"];
    classification[@"matchesProcessExecutionContextClass"] = @(
        matchesExecutionContext
    );
    classification[@"success"] = @(decodedClassAddress != 0);
    return [classification copy];
}

static MFTrollOpenReuseSceneIMP MFOriginalTrollOpenReuse242 = NULL;
static MFTrollOpenReuseSceneIMP MFOriginalTrollOpenReuse243 = NULL;
static MFObjectGetterIMP MFOriginalMainDisplaySceneManager = NULL;
static MFObjectGetterIMP MFOriginalExternalApplicationSceneHandles = NULL;
static MFObjectGetterIMP MFOriginalDisplayIdentity = NULL;
static MFObjectGetterIMP MFOriginalSceneIfExists = NULL;
static MFEntityInitializerIMP MFOriginalEntityInitializer = NULL;
static MFObjectArgumentIMP MFOriginalProcessIdentity = NULL;
static MFObjectTwoArgumentsIMP MFOriginalProcessLaunchTransactionInitializer = NULL;
static MFVoidNoArgumentsIMP MFOriginalProcessLaunchTransactionBegin = NULL;
static MFVoidObjectArgumentIMP MFOriginalLaunchProcess = NULL;
static MFBoolObjectArgumentIMP MFOriginalWorkspaceHasOverride = NULL;
static MFObjectArgumentIMP MFOriginalWorkspaceOverride = NULL;
static MFBoolObjectBoolArgumentIMP MFOriginalUIApplicationLaunch = NULL;
static MFObjectArgumentIMP MFOriginalCreateScene = NULL;
static MFObjectTwoArgumentsIMP MFOriginalCreateSceneWithParameters = NULL;
static BOOL MFTrollOpenReuse242HookInstalled = NO;
static BOOL MFTrollOpenReuse243HookInstalled = NO;
static BOOL MFMainDisplaySceneManagerHookInstalled = NO;
static BOOL MFExternalApplicationSceneHandlesHookInstalled = NO;
static BOOL MFDisplayIdentityHookInstalled = NO;
static BOOL MFSceneIfExistsHookInstalled = NO;
static BOOL MFEntityInitializerHookInstalled = NO;
static BOOL MFProcessIdentityHookInstalled = NO;
static BOOL MFProcessLaunchTransactionInitializerHookInstalled = NO;
static BOOL MFProcessLaunchTransactionBeginHookInstalled = NO;
static BOOL MFLaunchProcessHookInstalled = NO;
static BOOL MFWorkspaceHasOverrideHookInstalled = NO;
static BOOL MFWorkspaceOverrideHookInstalled = NO;
static BOOL MFUIApplicationLaunchHookInstalled = NO;
static BOOL MFCreateSceneHookInstalled = NO;
static BOOL MFCreateSceneWithParametersHookInstalled = NO;
static BOOL MFProcessIdentityClassAvailable = NO;
static BOOL MFProcessLaunchTransactionClassAvailable = NO;
static BOOL MFProcessManagerClassAvailable = NO;
static BOOL MFWorkspaceHookClassAvailable = NO;
static BOOL MFUIApplicationClassAvailable = NO;
static BOOL MFSceneManagerClassAvailable = NO;
static BOOL MFCaptureActive = NO;
static NSString *MFTrollOpenReuseHookFailureReason = nil;
static NSString *MFSystemHookFailureReason = nil;
static NSString *MFProcessLaunchHookFailureReason = nil;
static NSString *MFObservedTrollOpenReuse242Types = nil;
static NSString *MFObservedTrollOpenReuse243Types = nil;
static NSString *MFObservedMainDisplaySceneManagerTypes = nil;
static NSString *MFObservedExternalApplicationSceneHandlesTypes = nil;
static NSString *MFObservedDisplayIdentityTypes = nil;
static NSString *MFObservedSceneIfExistsTypes = nil;
static NSString *MFObservedEntityInitializerTypes = nil;
static NSString *MFObservedProcessIdentityTypes = nil;
static NSString *MFObservedProcessLaunchTransactionInitializerTypes = nil;
static NSString *MFObservedProcessLaunchTransactionBeginTypes = nil;
static NSString *MFObservedLaunchProcessTypes = nil;
static NSString *MFObservedWorkspaceHasOverrideTypes = nil;
static NSString *MFObservedWorkspaceOverrideTypes = nil;
static NSString *MFObservedWorkspaceHookClass = nil;
static NSString *MFObservedUIApplicationLaunchTypes = nil;
static NSString *MFObservedCreateSceneTypes = nil;
static NSString *MFObservedCreateSceneWithParametersTypes = nil;
static NSString *MFCaptureGeneration = nil;
static NSDate *MFCaptureStartedAt = nil;
static NSDate *MFCaptureDeadline = nil;
static NSMutableArray<NSDictionary<NSString *, id> *> *MFCaptureEvents = nil;
static NSDictionary<NSString *, id> *MFRequestFactoryProbe = nil;
static NSMutableDictionary<NSValue *, NSString *> *MFObjectTokens = nil;
static NSUInteger MFNextObjectToken = 1;
static NSUInteger MFNextSequence = 1;
static NSUInteger MFTrollOpenReuseBranchEventCount = 0;
static NSUInteger MFAcquisitionEventCount = 0;
static NSUInteger MFInitializerEventCount = 0;
static NSUInteger MFProcessLaunchEventCount = 0;
static NSUInteger MFTrollOpenReuseHookInstallAttemptCount = 0;
static BOOL MFProcessLaunchIssued = NO;
static BOOL MFTransactionBeginIssued = NO;
static BOOL MFUpdateSceneTransactionBeginIssued = NO;
static BOOL MFSceneFactoryIssued = NO;
static id MFActiveUpdateSceneTransaction = nil;
static dispatch_queue_t MFReportPersistenceQueue = nil;
static __thread NSUInteger MFReuseCallDepth = 0;
static const void *MFLastObservedMainDisplayManagerPointer = NULL;
static const void *MFLastObservedDisplayIdentityPointer = NULL;
static const void *MFLastObservedSceneEntityPointer = NULL;
static const void *MFLastObservedProcessIdentityPointer = NULL;
static const void *MFLastObservedLaunchTransactionPointer = NULL;
static NSString *MFLastObservedMainDisplayManagerClass = nil;
static NSString *MFLastObservedDisplayIdentityClass = nil;

static NSDictionary<NSString *, id> *MFReportSnapshotLocked(NSString *status);
static id MFCallObjectGetterIfExact(id receiver, SEL selector);
static NSDictionary<NSString *, id> *MFArgumentSnapshotLocked(id object);
static void MFPersistReport(NSDictionary<NSString *, id> *report);
static void MFPersistReportSynchronously(
    NSDictionary<NSString *, id> *report
);

static void MFScheduleProcessLaunchObservation(
    NSString *generation,
    id processManager,
    id processIdentity,
    id sceneHandle,
    id launchTransaction,
    id updateSceneTransaction,
    MFObjectArgumentIMP processForIdentityIMP,
    SEL processForIdentitySelector,
    uintptr_t launchReturnRegister
) {
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
                                 (int64_t)(5.0 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        // The delayed block intentionally keeps the owner transaction alive
        // until process/Scene readiness has been sampled.
        id retainedLaunchTransaction = launchTransaction;
        id retainedUpdateSceneTransaction = updateSceneTransaction ?:
            MFActiveUpdateSceneTransaction;
        id observedProcess = nil;
        id observedScene = nil;
        NSException *observationException = nil;
        @try {
            if (processManager != nil && processIdentity != nil &&
                processForIdentityIMP != NULL) {
                observedProcess = processForIdentityIMP(
                    processManager,
                    processForIdentitySelector,
                    processIdentity
                );
            }
            observedScene = MFCallObjectGetterIfExact(
                sceneHandle,
                NSSelectorFromString(MFSceneIfExistsSelector)
            );
        } @catch (NSException *exception) {
            observationException = exception;
        }

        NSDictionary<NSString *, id> *finalReport = nil;
        @synchronized(MFTrollOpenEntityInitializerObserver.class) {
            if (![generation isEqualToString:MFCaptureGeneration]) {
                return;
            }
            NSMutableDictionary<NSString *, id> *completedProbe =
                [MFRequestFactoryProbe mutableCopy] ?:
                [NSMutableDictionary dictionary];
            NSMutableDictionary<NSString *, id> *objects =
                [completedProbe[@"objects"] mutableCopy] ?:
                [NSMutableDictionary dictionary];
            objects[@"targetProcessAfterLaunchDelay"] =
                MFArgumentSnapshotLocked(observedProcess);
            objects[@"sceneAfterLaunchDelay"] =
                MFArgumentSnapshotLocked(observedScene);
            objects[@"launchTransactionAfterDelay"] =
                MFArgumentSnapshotLocked(retainedLaunchTransaction);
            objects[@"updateSceneTransactionAfterDelay"] =
                MFArgumentSnapshotLocked(retainedUpdateSceneTransaction);
            completedProbe[@"objects"] = [objects copy];
            completedProbe[@"processLaunchObservationCompleted"] = @YES;
            completedProbe[@"processRegisteredAfterLaunchDelay"] = @(
                observedProcess != nil
            );
            completedProbe[@"sceneObservedAfterLaunchDelay"] = @(
                observedScene != nil
            );
            completedProbe[@"processLaunchObservationDelaySeconds"] = @5;
            BOOL returnMatchesDelayedProcess =
                launchReturnRegister != 0 && observedProcess != nil &&
                launchReturnRegister ==
                    (uintptr_t)(__bridge const void *)observedProcess;
            BOOL returnMatchesDelayedScene =
                launchReturnRegister != 0 && observedScene != nil &&
                launchReturnRegister ==
                    (uintptr_t)(__bridge const void *)observedScene;
            completedProbe[@"launchReturnMatchesDelayedProcess"] = @(
                returnMatchesDelayedProcess
            );
            completedProbe[@"launchReturnMatchesDelayedScene"] = @(
                returnMatchesDelayedScene
            );
            if (returnMatchesDelayedProcess) {
                completedProbe[@"launchReturnRegisterKnownRole"] =
                    @"targetProcessAfterLaunchDelay";
                completedProbe[@"launchReturnRegisterMatchesKnownObject"] =
                    @YES;
            } else if (returnMatchesDelayedScene) {
                completedProbe[@"launchReturnRegisterKnownRole"] =
                    @"sceneAfterLaunchDelay";
                completedProbe[@"launchReturnRegisterMatchesKnownObject"] =
                    @YES;
            }

            NSString *completionStatus = nil;
            if (observationException != nil) {
                completedProbe[@"exceptionName"] =
                    observationException.name ?: @"unknown";
                completedProbe[@"failureReason"] =
                    @"process-launch-delayed-observation-exception";
                completedProbe[@"status"] =
                    @"process-launch-delayed-observation-exception";
                completionStatus =
                    @"completed-transaction-owner-observation-exception";
            } else if (observedProcess != nil && observedScene == nil) {
                completedProbe[@"status"] =
                    @"transaction-begin-process-registered-no-scene";
                completionStatus =
                    @"completed-transaction-begin-process-registered-no-scene";
            } else if (observedProcess != nil && observedScene != nil) {
                completedProbe[@"status"] =
                    @"transaction-begin-process-registered-scene-observed";
                completionStatus =
                    @"completed-transaction-begin-process-registered-scene-observed";
            } else if (observedScene != nil) {
                completedProbe[@"status"] =
                    @"transaction-begin-scene-observed-without-process";
                completionStatus =
                    @"completed-transaction-begin-scene-observed-without-process";
            } else {
                completedProbe[@"failureReason"] =
                    @"target-process-and-scene-not-ready-after-transaction-begin";
                completedProbe[@"status"] =
                    @"transaction-begin-no-process-no-scene";
                completionStatus =
                    @"completed-transaction-begin-no-process-no-scene";
            }
            MFRequestFactoryProbe = [completedProbe copy];
            finalReport = MFReportSnapshotLocked(completionStatus);
        }
        MFPersistReport(finalReport);
    });
}

static NSString *MFClassNameForObject(id object) {
    if (object == nil) {
        return @"nil";
    }
    Class objectClass = object_getClass(object);
    const char *name = objectClass == Nil ? NULL : class_getName(objectClass);
    return name == NULL ? @"unknown" : [NSString stringWithUTF8String:name];
}

static NSString *MFCallerImageForReturnAddress(void *returnAddress) {
#if __has_feature(ptrauth_calls)
    returnAddress = ptrauth_strip(returnAddress, ptrauth_key_return_address);
#endif
    Dl_info info = {0};
    if (returnAddress == NULL || dladdr(returnAddress, &info) == 0 ||
        info.dli_fname == NULL) {
        return @"unknown";
    }
    NSString *path = [NSString stringWithUTF8String:info.dli_fname];
    return path.lastPathComponent.length > 0 ? path.lastPathComponent : path;
}

static NSDictionary<NSString *, NSString *> *MFCallerSnapshot(
    void *returnAddress
) {
#if __has_feature(ptrauth_calls)
    returnAddress = ptrauth_strip(returnAddress, ptrauth_key_return_address);
#endif
    Dl_info info = {0};
    if (returnAddress == NULL || dladdr(returnAddress, &info) == 0 ||
        info.dli_fname == NULL || info.dli_fbase == NULL) {
        return @{
            @"image": @"unknown",
            @"imageOffset": @"unavailable"
        };
    }
    NSString *path = [NSString stringWithUTF8String:info.dli_fname];
    NSString *image = path.lastPathComponent.length > 0 ?
        path.lastPathComponent : path;
    uintptr_t address = (uintptr_t)returnAddress;
    uintptr_t base = (uintptr_t)info.dli_fbase;
    NSString *offset = address >= base ?
        [NSString stringWithFormat:@"0x%llx",
                                   (unsigned long long)(address - base)] :
        @"unavailable";
    return @{
        @"image": image ?: @"unknown",
        @"imageOffset": offset
    };
}

static BOOL MFCallerIsTrollOpen(
    NSDictionary<NSString *, NSString *> *caller
) {
    return [caller[@"image"] isEqualToString:@"TrollOpenJB.dylib"];
}

static BOOL MFMethodHasTypes(Method method, NSString *expectedTypes) {
    if (method == NULL || expectedTypes.length == 0) {
        return NO;
    }
    const char *types = method_getTypeEncoding(method);
    return types != NULL && [expectedTypes isEqualToString:
        [NSString stringWithUTF8String:types]];
}

static BOOL MFMethodHasAnyTypes(
    Method method,
    NSArray<NSString *> *expectedTypes
) {
    for (NSString *candidate in expectedTypes) {
        if (MFMethodHasTypes(method, candidate)) {
            return YES;
        }
    }
    return NO;
}

static NSString *MFTypesForMethod(Method method) {
    const char *types = method == NULL ? NULL : method_getTypeEncoding(method);
    return types == NULL ? @"unavailable" : [NSString stringWithUTF8String:types];
}

static NSDictionary<NSString *, id> *
MFReadOnlyUpdateSceneTransactionContract(void) {
    Class transactionClass = objc_lookUpClass("FBUpdateSceneTransaction");
    SEL initializerSEL = NSSelectorFromString(
        MFUpdateSceneTransactionInitializerSelector
    );
    Method initializerMethod = transactionClass == Nil ? NULL :
        class_getInstanceMethod(transactionClass, initializerSEL);
    Method beginMethod = transactionClass == Nil ? NULL :
        class_getInstanceMethod(
            transactionClass,
            NSSelectorFromString(MFTransactionBeginSelector)
        );
    Method completionMethod = transactionClass == Nil ? NULL :
        class_getInstanceMethod(
            transactionClass,
            NSSelectorFromString(@"setCompletionBlock:")
        );
    BOOL contractComplete = transactionClass != Nil &&
        MFMethodHasTypes(
            initializerMethod,
            MFExpectedUpdateSceneTransactionInitializerTypes
        );
    return @{
        @"available": @(transactionClass != Nil),
        @"class": transactionClass == Nil ? @"unavailable" :
            NSStringFromClass(transactionClass),
        @"contractComplete": @(contractComplete),
        @"initializerInvoked": @NO,
        @"initializerSelector":
            MFUpdateSceneTransactionInitializerSelector,
        @"initializerTypes": MFTypesForMethod(initializerMethod),
        @"expectedInitializerTypes":
            MFExpectedUpdateSceneTransactionInitializerTypes,
        @"beginInvoked": @NO,
        @"beginTypes": MFTypesForMethod(beginMethod),
        @"completionBlockInstalled": @NO,
        @"setCompletionBlockTypes": MFTypesForMethod(completionMethod),
        @"ivarLayout": transactionClass == Nil ? @[] :
            MFClassIvarLayoutSnapshot(transactionClass),
        @"policy": @"targeted runtime surface and ivar layout only; no allocation, initializer, completion block, or begin"
    };
}

static id MFCallObjectGetterIfExact(id receiver, SEL selector) {
    if (receiver == nil || selector == NULL) {
        return nil;
    }
    Method method = class_getInstanceMethod(object_getClass(receiver), selector);
    if (!MFMethodHasTypes(method, MFExpectedObjectGetterTypes)) {
        return nil;
    }
    MFObjectGetterIMP getter = (MFObjectGetterIMP)method_getImplementation(method);
    return getter == NULL ? nil : getter(receiver, selector);
}

static BOOL MFCallBoolGetterIfExact(
    id receiver,
    SEL selector,
    BOOL *value
) {
    if (receiver == nil || selector == NULL || value == NULL) {
        return NO;
    }
    Method method = class_getInstanceMethod(object_getClass(receiver), selector);
    if (!MFMethodHasTypes(method, MFExpectedBoolGetterTypes)) {
        return NO;
    }
    MFBoolNoArgumentsIMP getter =
        (MFBoolNoArgumentsIMP)method_getImplementation(method);
    if (getter == NULL) {
        return NO;
    }
    *value = getter(receiver, selector);
    return YES;
}

static NSString *MFStringGetterValueIfExact(id receiver, SEL selector) {
    id value = MFCallObjectGetterIfExact(receiver, selector);
    return [value isKindOfClass:NSString.class] ? value : @"unavailable";
}

static NSString *MFTokenForPointerLocked(const void *pointer) {
    if (pointer == NULL) {
        return @"nil";
    }
    NSValue *key = [NSValue valueWithPointer:pointer];
    NSString *token = MFObjectTokens[key];
    if (token == nil) {
        token = [NSString stringWithFormat:@"object-%03lu",
                                                   (unsigned long)MFNextObjectToken++];
        MFObjectTokens[key] = token;
    }
    return token;
}

static NSDictionary<NSString *, id> *MFArgumentSnapshotLocked(id object) {
    return @{
        @"class": MFClassNameForObject(object),
        @"token": MFTokenForPointerLocked((__bridge const void *)object)
    };
}

static NSDictionary<NSString *, NSString *> *MFMethodImplementationLocation(
    Method method
) {
    if (method == NULL) {
        return @{
            @"image": @"unavailable",
            @"imageOffset": @"unavailable"
        };
    }
    void *address = (void *)method_getImplementation(method);
#if __has_feature(ptrauth_calls)
    address = ptrauth_strip(address, ptrauth_key_function_pointer);
#endif
    Dl_info info = {0};
    if (address == NULL || dladdr(address, &info) == 0 ||
        info.dli_fname == NULL || info.dli_fbase == NULL) {
        return @{
            @"image": @"unknown",
            @"imageOffset": @"unavailable"
        };
    }
    NSString *path = [NSString stringWithUTF8String:info.dli_fname];
    uintptr_t offset = (uintptr_t)address - (uintptr_t)info.dli_fbase;
    return @{
        @"image": path.lastPathComponent ?: path ?: @"unknown",
        @"imageOffset": [NSString stringWithFormat:@"0x%lx",
                                                    (unsigned long)offset]
    };
}

static BOOL MFExecutionContextSelectorIsRelevant(NSString *selectorName) {
    NSString *lowercaseName = selectorName.lowercaseString;
    NSArray<NSString *> *fragments = @[
        @"application", @"context", @"copy", @"display", @"execution",
        @"begin", @"identity", @"init", @"launch", @"manager", @"option",
        @"parameter", @"process", @"request", @"scene", @"setting",
        @"shared", @"transition", @"workspace"
    ];
    for (NSString *fragment in fragments) {
        if ([lowercaseName containsString:fragment]) {
            return YES;
        }
    }
    return NO;
}

static NSDictionary<NSString *, id> *MFDirectMethodSurface(Class methodClass) {
    if (methodClass == Nil) {
        return @{
            @"directMethodCount": @0,
            @"omittedUnrelatedMethodCount": @0,
            @"relevantMethods": @[]
        };
    }
    unsigned int methodCount = 0;
    Method *methods = class_copyMethodList(methodClass, &methodCount);
    NSMutableArray<NSDictionary<NSString *, id> *> *relevantMethods =
        [NSMutableArray array];
    NSUInteger omittedMethodCount = 0;
    for (unsigned int index = 0; index < methodCount; index++) {
        Method method = methods[index];
        NSString *selectorName = NSStringFromSelector(method_getName(method));
        if (!MFExecutionContextSelectorIsRelevant(selectorName)) {
            omittedMethodCount++;
            continue;
        }
        NSDictionary<NSString *, NSString *> *location =
            MFMethodImplementationLocation(method);
        [relevantMethods addObject:@{
            @"implementationImage": location[@"image"] ?: @"unknown",
            @"implementationImageOffset":
                location[@"imageOffset"] ?: @"unavailable",
            @"selector": selectorName ?: @"unknown",
            @"types": MFTypesForMethod(method)
        }];
    }
    free(methods);
    [relevantMethods sortUsingComparator:^NSComparisonResult(
        NSDictionary<NSString *, id> *left,
        NSDictionary<NSString *, id> *right
    ) {
        return [left[@"selector"] compare:right[@"selector"]];
    }];
    return @{
        @"directMethodCount": @(methodCount),
        @"omittedUnrelatedMethodCount": @(omittedMethodCount),
        @"relevantMethods": [relevantMethods copy]
    };
}

static NSDictionary<NSString *, id> *MFScanExactSelectorOwners(
    NSString *selectorName
) {
    SEL targetSelector = sel_registerName(selectorName.UTF8String);
    int capacity = objc_getClassList(NULL, 0);
    if (capacity <= 0) {
        return @{
            @"loadedClassCount": @0,
            @"matches": @[],
            @"selector": selectorName
        };
    }
    __unsafe_unretained Class *classes =
        (__unsafe_unretained Class *)calloc((size_t)capacity, sizeof(Class));
    if (classes == NULL) {
        return @{
            @"failureReason": @"class-buffer-allocation-failed",
            @"loadedClassCount": @(capacity),
            @"matches": @[],
            @"selector": selectorName
        };
    }
    int reportedCount = objc_getClassList(classes, capacity);
    int scanCount = MIN(capacity, reportedCount);
    NSMutableArray<NSDictionary<NSString *, id> *> *matches =
        [NSMutableArray array];
    for (int classIndex = 0; classIndex < scanCount; classIndex++) {
        Class candidate = classes[classIndex];
        for (NSUInteger scope = 0; scope < 2; scope++) {
            BOOL classMethod = scope == 1;
            Class methodClass = classMethod ? object_getClass(candidate) : candidate;
            unsigned int methodCount = 0;
            Method *methods = methodClass == Nil ? NULL :
                class_copyMethodList(methodClass, &methodCount);
            for (unsigned int methodIndex = 0;
                 methodIndex < methodCount;
                 methodIndex++) {
                Method method = methods[methodIndex];
                if (method_getName(method) != targetSelector) {
                    continue;
                }
                NSDictionary<NSString *, NSString *> *location =
                    MFMethodImplementationLocation(method);
                [matches addObject:@{
                    @"class": NSStringFromClass(candidate) ?: @"unknown",
                    @"implementationImage": location[@"image"] ?: @"unknown",
                    @"implementationImageOffset":
                        location[@"imageOffset"] ?: @"unavailable",
                    @"methodScope": classMethod ? @"class" : @"instance",
                    @"types": MFTypesForMethod(method)
                }];
            }
            free(methods);
        }
    }
    free(classes);
    return @{
        @"loadedClassCount": @(scanCount),
        @"matches": [matches copy],
        @"selector": selectorName
    };
}

static __attribute__((unused)) NSDictionary<NSString *, id> *
MFScanTargetedClassSurfaces(void) {
    NSArray<NSString *> *classNames = @[
        @"SBMainWorkspace",
        @"SBWorkspaceTransitionRequest",
        @"SBWorkspaceTransitionContext",
        @"SBWorkspaceApplicationSceneTransitionContext",
        @"FBSDisplayConfiguration",
        @"RBSProcessIdentity",
        @"FBApplicationProcessLaunchTransaction",
        @"FBProcessManager"
    ];
    NSDate *scanStartedAt = [NSDate date];
    CFAbsoluteTime scanStartTime = CFAbsoluteTimeGetCurrent();
    NSMutableDictionary<NSString *, NSDictionary<NSString *, id> *> *surfaces =
        [NSMutableDictionary dictionary];
    for (NSString *className in classNames) {
        Class candidate = objc_lookUpClass(className.UTF8String);
        if (candidate == Nil) {
            surfaces[className] = @{@"available": @NO};
            continue;
        }
        NSMutableArray<NSString *> *superclassChain = [NSMutableArray array];
        Class superclass = class_getSuperclass(candidate);
        while (superclass != Nil && superclassChain.count < 16) {
            [superclassChain addObject:NSStringFromClass(superclass) ?: @"unknown"];
            superclass = class_getSuperclass(superclass);
        }
        surfaces[className] = @{
            @"available": @YES,
            @"classMethods": MFDirectMethodSurface(object_getClass(candidate)),
            @"instanceMethods": MFDirectMethodSurface(candidate),
            @"superclassChain": [superclassChain copy]
        };
    }
    CFAbsoluteTime scanDuration = CFAbsoluteTimeGetCurrent() - scanStartTime;
    NSDictionary<NSString *, id> *requestFactoryOwnerScan =
        MFScanExactSelectorOwners(
            @"createRequestWithOptions:displayConfiguration:"
        );
    scanDuration = CFAbsoluteTimeGetCurrent() - scanStartTime;
    return @{
        @"classes": [surfaces copy],
        @"exactSelectorOwnerScan": requestFactoryOwnerScan,
        @"policy": @"post-capture background request-and-launch targeted-class enumeration plus one exact global selector owner scan",
        @"runtimeLookupUsed": @YES,
        @"safetyContract": @{
            @"classCopyMethodListUsed": @YES,
            @"classGetInstanceMethodUsed": @NO,
            @"globalClassEnumerationUsed": @YES,
            @"methodReplacementUsed": @NO,
            @"selectorInvocationUsed": @NO
        },
        @"runsOnMainThread": @([NSThread isMainThread]),
        @"scanDurationMilliseconds": @(scanDuration * 1000.0),
        @"scanFinishedAt": [NSDate date],
        @"scanStartedAt": scanStartedAt,
        @"targetClassCount": @(classNames.count)
    };
}

static void MFScheduleSceneFactoryObservation(
    NSString *generation,
    id sceneHandle,
    id sceneTransaction
) {
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
                                 (int64_t)(5.0 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        // Retain the returned transaction for observation only. Schema 28
        // never invokes begin on it.
        id retainedSceneTransaction = sceneTransaction;
        id observedScene = nil;
        NSException *observationException = nil;
        @try {
            observedScene = MFCallObjectGetterIfExact(
                sceneHandle,
                NSSelectorFromString(MFSceneIfExistsSelector)
            );
        } @catch (NSException *exception) {
            observationException = exception;
        }

        NSDictionary<NSString *, id> *finalReport = nil;
        @synchronized(MFTrollOpenEntityInitializerObserver.class) {
            if (![generation isEqualToString:MFCaptureGeneration]) {
                return;
            }
            NSMutableDictionary<NSString *, id> *completedProbe =
                [MFRequestFactoryProbe mutableCopy] ?:
                [NSMutableDictionary dictionary];
            NSMutableDictionary<NSString *, id> *objects =
                [completedProbe[@"objects"] mutableCopy] ?:
                [NSMutableDictionary dictionary];
            objects[@"sceneAfterFactoryDelay"] =
                MFArgumentSnapshotLocked(observedScene);
            objects[@"sceneFactoryTransactionAfterDelay"] =
                MFArgumentSnapshotLocked(retainedSceneTransaction);
            completedProbe[@"objects"] = [objects copy];
            completedProbe[@"sceneFactoryObservationCompleted"] = @YES;
            completedProbe[@"sceneFactoryObservationDelaySeconds"] = @5;
            completedProbe[@"sceneObservedAfterFactoryDelay"] = @(
                observedScene != nil
            );
            if (observationException != nil) {
                completedProbe[@"exceptionName"] =
                    observationException.name ?: @"unknown";
                completedProbe[@"failureReason"] =
                    @"scene-factory-delayed-observation-exception";
                completedProbe[@"status"] =
                    @"scene-factory-delayed-observation-exception";
                MFRequestFactoryProbe = [completedProbe copy];
                finalReport = MFReportSnapshotLocked(
                    @"completed-scene-factory-observation-exception"
                );
            } else if (observedScene != nil) {
                completedProbe[@"failureReason"] =
                    @"scene-created-before-returned-transaction-begin";
                completedProbe[@"status"] =
                    @"scene-factory-returned-transaction-unexpectedly-created-scene";
                MFRequestFactoryProbe = [completedProbe copy];
                finalReport = MFReportSnapshotLocked(
                    @"completed-scene-factory-returned-unexpected-scene"
                );
            } else {
                completedProbe[@"status"] =
                    @"scene-factory-returned-transaction-not-begun-no-scene";
                MFRequestFactoryProbe = [completedProbe copy];
                finalReport = MFReportSnapshotLocked(
                    @"completed-scene-factory-transaction-not-begun-no-scene"
                );
            }
        }
        MFPersistReport(finalReport);
    });
}

static BOOL MFRunSceneFactoryTransactionProbe(
    NSMutableDictionary<NSString *, id> *probe,
    id sceneHandle,
    id transitionParameters,
    id processIdentity,
    id __autoreleasing *sceneDefinitionOut,
    id __autoreleasing *sceneParametersOut
) {
    if (sceneDefinitionOut != NULL) {
        *sceneDefinitionOut = nil;
    }
    if (sceneParametersOut != NULL) {
        *sceneParametersOut = nil;
    }
    if (probe == nil || sceneHandle == nil || transitionParameters == nil ||
        processIdentity == nil) {
        probe[@"failureReason"] = @"scene-factory-inputs-unavailable";
        probe[@"status"] = @"failed-before-scene-definition-construction";
        return NO;
    }

    Class definitionClass = objc_lookUpClass("FBSMutableSceneDefinition");
    Class identityClass = objc_lookUpClass("FBSSceneIdentity");
    Class clientIdentityClass = objc_lookUpClass("FBSSceneClientIdentity");
    Class specificationClass = objc_lookUpClass(
        "UIApplicationSceneSpecification"
    );
    Class managerClass = objc_lookUpClass("FBSceneManager");
    Class screenClass = objc_lookUpClass("UIScreen");
    SEL sceneIdentifierSEL = NSSelectorFromString(MFSceneIdentifierSelector);
    SEL definitionSEL = NSSelectorFromString(MFSceneDefinitionFactorySelector);
    SEL identitySEL = NSSelectorFromString(MFSceneIdentityFactorySelector);
    SEL clientIdentitySEL = NSSelectorFromString(
        MFSceneClientIdentityFactorySelector
    );
    SEL specificationSEL = NSSelectorFromString(
        MFSceneSpecificationFactorySelector
    );
    SEL setIdentitySEL = NSSelectorFromString(@"setIdentity:");
    SEL setClientIdentitySEL = NSSelectorFromString(@"setClientIdentity:");
    SEL setSpecificationSEL = NSSelectorFromString(@"setSpecification:");
    SEL sharedInstanceSEL = NSSelectorFromString(@"sharedInstance");
    SEL createSceneSEL = NSSelectorFromString(
        MFCreateSceneWithParametersSelector
    );
    SEL mutableCopySEL = NSSelectorFromString(@"mutableCopy");
    SEL settingsSEL = NSSelectorFromString(@"settings");
    SEL updateSettingsSEL = NSSelectorFromString(@"updateSettingsWithBlock:");
    SEL mainScreenSEL = NSSelectorFromString(@"mainScreen");
    SEL boundsSEL = NSSelectorFromString(@"bounds");
    SEL displayConfigurationSEL = NSSelectorFromString(
        @"displayConfiguration"
    );
    SEL setDisplayConfigurationSEL = NSSelectorFromString(
        @"setDisplayConfiguration:"
    );
    SEL frameSEL = NSSelectorFromString(@"frame");
    SEL setFrameSEL = NSSelectorFromString(@"setFrame:");

    Method sceneIdentifierMethod = class_getInstanceMethod(
        object_getClass(sceneHandle), sceneIdentifierSEL
    );
    Method definitionMethod = class_getClassMethod(
        definitionClass, definitionSEL
    );
    Method identityMethod = class_getClassMethod(identityClass, identitySEL);
    Method clientIdentityMethod = class_getClassMethod(
        clientIdentityClass, clientIdentitySEL
    );
    Method specificationMethod = class_getClassMethod(
        specificationClass, specificationSEL
    );
    Method setIdentityMethod = class_getInstanceMethod(
        definitionClass, setIdentitySEL
    );
    Method setClientIdentityMethod = class_getInstanceMethod(
        definitionClass, setClientIdentitySEL
    );
    Method setSpecificationMethod = class_getInstanceMethod(
        definitionClass, setSpecificationSEL
    );
    Method sharedInstanceMethod = class_getClassMethod(
        managerClass, sharedInstanceSEL
    );
    Method createSceneMethod = class_getInstanceMethod(
        managerClass, createSceneSEL
    );
    Method parametersMutableCopyMethod = class_getInstanceMethod(
        object_getClass(transitionParameters), mutableCopySEL
    );
    Method parametersSettingsMethod = class_getInstanceMethod(
        object_getClass(transitionParameters), settingsSEL
    );
    Method parametersUpdateSettingsMethod = class_getInstanceMethod(
        object_getClass(transitionParameters), updateSettingsSEL
    );
    Method mainScreenMethod = class_getClassMethod(screenClass, mainScreenSEL);
    Method screenBoundsMethod = class_getInstanceMethod(
        screenClass, boundsSEL
    );
    Method screenDisplayConfigurationMethod = class_getInstanceMethod(
        screenClass, displayConfigurationSEL
    );
    NSString *expectedRectGetterTypes = [NSString stringWithFormat:
        @"%s16@0:8", @encode(CGRect)
    ];
    NSString *expectedRectSetterTypes = [NSString stringWithFormat:
        @"v48@0:8%s16", @encode(CGRect)
    ];
    probe[@"sceneFactoryEntryMethodTypes"] = @{
        MFSceneIdentifierSelector: MFTypesForMethod(sceneIdentifierMethod),
        MFSceneDefinitionFactorySelector: MFTypesForMethod(definitionMethod),
        MFSceneIdentityFactorySelector: MFTypesForMethod(identityMethod),
        MFSceneClientIdentityFactorySelector:
            MFTypesForMethod(clientIdentityMethod),
        MFSceneSpecificationFactorySelector:
            MFTypesForMethod(specificationMethod),
        @"setIdentity:": MFTypesForMethod(setIdentityMethod),
        @"setClientIdentity:": MFTypesForMethod(setClientIdentityMethod),
        @"setSpecification:": MFTypesForMethod(setSpecificationMethod),
        @"FBSceneManager.sharedInstance":
            MFTypesForMethod(sharedInstanceMethod),
        MFCreateSceneWithParametersSelector:
            MFTypesForMethod(createSceneMethod),
        @"FBSMutableSceneParameters.mutableCopy":
            MFTypesForMethod(parametersMutableCopyMethod),
        @"FBSMutableSceneParameters.settings":
            MFTypesForMethod(parametersSettingsMethod),
        @"FBSMutableSceneParameters.updateSettingsWithBlock:":
            MFTypesForMethod(parametersUpdateSettingsMethod),
        @"UIScreen.mainScreen": MFTypesForMethod(mainScreenMethod),
        @"UIScreen.bounds": MFTypesForMethod(screenBoundsMethod),
        @"UIScreen.displayConfiguration":
            MFTypesForMethod(screenDisplayConfigurationMethod)
    };
    BOOL contractsMatch = definitionClass != Nil && identityClass != Nil &&
        clientIdentityClass != Nil && specificationClass != Nil &&
        managerClass != Nil && screenClass != Nil &&
        MFMethodHasTypes(sceneIdentifierMethod,
                         MFExpectedObjectGetterTypes) &&
        MFMethodHasTypes(definitionMethod, MFExpectedObjectGetterTypes) &&
        MFMethodHasTypes(identityMethod, MFExpectedOneObjectFactoryTypes) &&
        MFMethodHasTypes(clientIdentityMethod,
                         MFExpectedOneObjectFactoryTypes) &&
        MFMethodHasTypes(specificationMethod,
                         MFExpectedObjectGetterTypes) &&
        MFMethodHasTypes(setIdentityMethod, MFExpectedObjectSetterTypes) &&
        MFMethodHasTypes(setClientIdentityMethod,
                         MFExpectedObjectSetterTypes) &&
        MFMethodHasTypes(setSpecificationMethod,
                         MFExpectedObjectSetterTypes) &&
        MFMethodHasTypes(sharedInstanceMethod,
                         MFExpectedObjectGetterTypes) &&
        MFMethodHasTypes(createSceneMethod,
                         MFExpectedTwoObjectFactoryTypes) &&
        MFMethodHasTypes(parametersMutableCopyMethod,
                         MFExpectedObjectGetterTypes) &&
        MFMethodHasTypes(parametersSettingsMethod,
                         MFExpectedObjectGetterTypes) &&
        MFMethodHasTypes(parametersUpdateSettingsMethod,
                         MFExpectedObjectBlockSetterTypes) &&
        MFMethodHasTypes(mainScreenMethod,
                         MFExpectedObjectGetterTypes) &&
        MFMethodHasTypes(screenBoundsMethod,
                         expectedRectGetterTypes) &&
        MFMethodHasTypes(screenDisplayConfigurationMethod,
                         MFExpectedObjectGetterTypes);
    probe[@"sceneFactoryEntryTypeContractsMatched"] = @(contractsMatch);
    if (!contractsMatch) {
        probe[@"failureReason"] =
            @"scene-factory-base-entry-abi-mismatch";
        probe[@"status"] = @"failed-before-scene-definition-construction";
        return NO;
    }

    MFObjectGetterIMP sceneIdentifierIMP =
        (MFObjectGetterIMP)method_getImplementation(sceneIdentifierMethod);
    MFObjectGetterIMP definitionIMP =
        (MFObjectGetterIMP)method_getImplementation(definitionMethod);
    MFObjectArgumentIMP identityIMP =
        (MFObjectArgumentIMP)method_getImplementation(identityMethod);
    MFObjectArgumentIMP clientIdentityIMP =
        (MFObjectArgumentIMP)method_getImplementation(clientIdentityMethod);
    MFObjectGetterIMP specificationIMP =
        (MFObjectGetterIMP)method_getImplementation(specificationMethod);
    MFVoidObjectArgumentIMP setIdentityIMP =
        (MFVoidObjectArgumentIMP)method_getImplementation(setIdentityMethod);
    MFVoidObjectArgumentIMP setClientIdentityIMP =
        (MFVoidObjectArgumentIMP)method_getImplementation(
            setClientIdentityMethod
        );
    MFVoidObjectArgumentIMP setSpecificationIMP =
        (MFVoidObjectArgumentIMP)method_getImplementation(
            setSpecificationMethod
        );
    MFObjectGetterIMP sharedInstanceIMP =
        (MFObjectGetterIMP)method_getImplementation(sharedInstanceMethod);
    MFObjectTwoArgumentsIMP createSceneIMP =
        (MFObjectTwoArgumentsIMP)method_getImplementation(createSceneMethod);
    MFObjectGetterIMP parametersMutableCopyIMP =
        (MFObjectGetterIMP)method_getImplementation(
            parametersMutableCopyMethod
        );
    MFObjectGetterIMP parametersSettingsIMP =
        (MFObjectGetterIMP)method_getImplementation(parametersSettingsMethod);
    MFVoidObjectArgumentIMP parametersUpdateSettingsIMP =
        (MFVoidObjectArgumentIMP)method_getImplementation(
            parametersUpdateSettingsMethod
        );
    MFObjectGetterIMP mainScreenIMP =
        (MFObjectGetterIMP)method_getImplementation(mainScreenMethod);
    MFRectGetterIMP screenBoundsIMP =
        (MFRectGetterIMP)method_getImplementation(screenBoundsMethod);
    MFObjectGetterIMP screenDisplayConfigurationIMP =
        (MFObjectGetterIMP)method_getImplementation(
            screenDisplayConfigurationMethod
        );
    if (sceneIdentifierIMP == NULL || definitionIMP == NULL ||
        identityIMP == NULL || clientIdentityIMP == NULL ||
        specificationIMP == NULL || setIdentityIMP == NULL ||
        setClientIdentityIMP == NULL || setSpecificationIMP == NULL ||
        sharedInstanceIMP == NULL || createSceneIMP == NULL ||
        parametersMutableCopyIMP == NULL || parametersSettingsIMP == NULL ||
        parametersUpdateSettingsIMP == NULL || mainScreenIMP == NULL ||
        screenBoundsIMP == NULL || screenDisplayConfigurationIMP == NULL) {
        probe[@"failureReason"] = @"scene-factory-entry-imp-unavailable";
        probe[@"status"] = @"failed-before-scene-definition-construction";
        return NO;
    }

    id sceneIdentifier = nil;
    id definition = nil;
    id identity = nil;
    id clientIdentity = nil;
    id specification = nil;
    id manager = nil;
    id readIdentity = nil;
    id readClientIdentity = nil;
    id readSpecification = nil;
    id mutableTransitionParameters = nil;
    id assignedSettings = nil;
    id mainScreen = nil;
    id targetDisplayConfiguration = nil;
    id assignedDisplayConfiguration = nil;
    __block id blockMutableSettings = nil;
    __block id blockDisplayConfiguration = nil;
    __block NSUInteger settingsUpdateBlockInvocationCount = 0;
    __block BOOL settingsUpdateBlockRanOnMainThread = NO;
    __block BOOL settingsUpdateBlockTypeContractsMatched = NO;
    __block NSString *settingsUpdateBlockFailureReason = nil;
    __block NSDictionary<NSString *, id> *settingsUpdateBlockMethodTypes = nil;
    CGRect targetFrame = CGRectZero;
    __block CGRect blockMutableSettingsFrame = CGRectZero;
    CGRect assignedSettingsFrame = CGRectZero;
    @try {
        mutableTransitionParameters = parametersMutableCopyIMP(
            transitionParameters, mutableCopySEL
        );
        mainScreen = mainScreenIMP(screenClass, mainScreenSEL);
        if (mutableTransitionParameters == nil || mainScreen == nil ||
            ![mutableTransitionParameters
                isKindOfClass:object_getClass(transitionParameters)]) {
            probe[@"failureReason"] =
                @"mutable-scene-parameters-or-screen-contract-mismatch";
            probe[@"status"] = @"failed-before-scene-settings-frame";
            return NO;
        }
        targetFrame = screenBoundsIMP(mainScreen, boundsSEL);
        targetDisplayConfiguration = screenDisplayConfigurationIMP(
            mainScreen, displayConfigurationSEL
        );
        if (CGRectIsEmpty(targetFrame) || targetDisplayConfiguration == nil) {
            probe[@"failureReason"] =
                @"main-screen-settings-inputs-unavailable";
            probe[@"status"] = @"failed-before-scene-settings-frame";
            return NO;
        }

        void (^settingsUpdateBlock)(id) = ^(id mutableSettings) {
            settingsUpdateBlockInvocationCount += 1;
            settingsUpdateBlockRanOnMainThread = [NSThread isMainThread];
            blockMutableSettings = mutableSettings;
            if (settingsUpdateBlockInvocationCount != 1 ||
                mutableSettings == nil) {
                settingsUpdateBlockFailureReason =
                    @"settings-update-block-invocation-contract-mismatch";
                return;
            }
            Method frameMethod = class_getInstanceMethod(
                object_getClass(mutableSettings), frameSEL
            );
            Method setFrameMethod = class_getInstanceMethod(
                object_getClass(mutableSettings), setFrameSEL
            );
            Method displayConfigurationMethod = class_getInstanceMethod(
                object_getClass(mutableSettings), displayConfigurationSEL
            );
            Method setDisplayConfigurationMethod = class_getInstanceMethod(
                object_getClass(mutableSettings), setDisplayConfigurationSEL
            );
            settingsUpdateBlockMethodTypes = @{
                @"class": MFClassNameForObject(mutableSettings),
                @"frame": MFTypesForMethod(frameMethod),
                @"setFrame:": MFTypesForMethod(setFrameMethod),
                @"displayConfiguration":
                    MFTypesForMethod(displayConfigurationMethod),
                @"setDisplayConfiguration:":
                    MFTypesForMethod(setDisplayConfigurationMethod)
            };
            settingsUpdateBlockTypeContractsMatched =
                MFMethodHasTypes(frameMethod, expectedRectGetterTypes) &&
                MFMethodHasTypes(setFrameMethod, expectedRectSetterTypes) &&
                MFMethodHasAnyTypes(displayConfigurationMethod, @[
                    MFExpectedObjectGetterTypes,
                    MFExpectedDisplayConfigurationGetterTypes
                ]) &&
                MFMethodHasAnyTypes(setDisplayConfigurationMethod, @[
                    MFExpectedObjectSetterTypes,
                    MFExpectedDisplayConfigurationSetterTypes
                ]);
            if (!settingsUpdateBlockTypeContractsMatched) {
                settingsUpdateBlockFailureReason =
                    @"settings-update-block-entry-abi-mismatch";
                return;
            }
            MFRectGetterIMP frameIMP =
                (MFRectGetterIMP)method_getImplementation(frameMethod);
            MFVoidRectArgumentIMP setFrameIMP =
                (MFVoidRectArgumentIMP)method_getImplementation(
                    setFrameMethod
                );
            MFObjectGetterIMP displayConfigurationIMP =
                (MFObjectGetterIMP)method_getImplementation(
                    displayConfigurationMethod
                );
            MFVoidObjectArgumentIMP setDisplayConfigurationIMP =
                (MFVoidObjectArgumentIMP)method_getImplementation(
                    setDisplayConfigurationMethod
                );
            if (frameIMP == NULL || setFrameIMP == NULL ||
                displayConfigurationIMP == NULL ||
                setDisplayConfigurationIMP == NULL) {
                settingsUpdateBlockFailureReason =
                    @"settings-update-block-entry-imp-unavailable";
                return;
            }
            setDisplayConfigurationIMP(
                mutableSettings,
                setDisplayConfigurationSEL,
                targetDisplayConfiguration
            );
            setFrameIMP(mutableSettings, setFrameSEL, targetFrame);
            blockDisplayConfiguration = displayConfigurationIMP(
                mutableSettings, displayConfigurationSEL
            );
            blockMutableSettingsFrame = frameIMP(mutableSettings, frameSEL);
        };
        parametersUpdateSettingsIMP(
            mutableTransitionParameters,
            updateSettingsSEL,
            settingsUpdateBlock
        );
        probe[@"sceneSettingsUpdateBlockInvocationCount"] = @(
            settingsUpdateBlockInvocationCount
        );
        probe[@"sceneSettingsUpdateBlockRanOnMainThread"] = @(
            settingsUpdateBlockRanOnMainThread
        );
        probe[@"sceneSettingsUpdateBlockMethodTypes"] =
            settingsUpdateBlockMethodTypes ?: @{};
        probe[@"sceneSettingsUpdateBlockTypeContractsMatched"] = @(
            settingsUpdateBlockTypeContractsMatched
        );
        if (settingsUpdateBlockFailureReason != nil ||
            settingsUpdateBlockInvocationCount != 1 ||
            !settingsUpdateBlockTypeContractsMatched) {
            probe[@"sceneFactoryEntryTypeContractsMatched"] = @NO;
            probe[@"failureReason"] = settingsUpdateBlockFailureReason ?:
                @"settings-update-block-did-not-complete";
            probe[@"status"] = @"failed-before-scene-definition-construction";
            return NO;
        }
        assignedSettings = parametersSettingsIMP(
            mutableTransitionParameters, settingsSEL
        );
        Method assignedSettingsFrameMethod = assignedSettings == nil ? NULL :
            class_getInstanceMethod(object_getClass(assignedSettings), frameSEL);
        Method assignedDisplayConfigurationMethod =
            assignedSettings == nil ? NULL : class_getInstanceMethod(
                object_getClass(assignedSettings), displayConfigurationSEL
            );
        if (!MFMethodHasTypes(assignedSettingsFrameMethod,
                              expectedRectGetterTypes) ||
            !MFMethodHasAnyTypes(assignedDisplayConfigurationMethod, @[
                MFExpectedObjectGetterTypes,
                MFExpectedDisplayConfigurationGetterTypes
            ])) {
            probe[@"sceneFactoryEntryTypeContractsMatched"] = @NO;
            probe[@"failureReason"] =
                @"assigned-scene-settings-readback-abi-mismatch";
            probe[@"status"] = @"failed-before-scene-definition-construction";
            return NO;
        }
        MFRectGetterIMP assignedSettingsFrameIMP =
            (MFRectGetterIMP)method_getImplementation(
                assignedSettingsFrameMethod
            );
        assignedSettingsFrame = assignedSettingsFrameIMP(
            assignedSettings, frameSEL
        );
        MFObjectGetterIMP assignedDisplayConfigurationIMP =
            (MFObjectGetterIMP)method_getImplementation(
                assignedDisplayConfigurationMethod
            );
        assignedDisplayConfiguration = assignedDisplayConfigurationIMP(
            assignedSettings, displayConfigurationSEL
        );
        sceneIdentifier = sceneIdentifierIMP(sceneHandle, sceneIdentifierSEL);
        definition = definitionIMP(definitionClass, definitionSEL);
        identity = identityIMP(identityClass, identitySEL, sceneIdentifier);
        clientIdentity = clientIdentityIMP(
            clientIdentityClass, clientIdentitySEL, processIdentity
        );
        specification = specificationIMP(
            specificationClass, specificationSEL
        );
        manager = sharedInstanceIMP(managerClass, sharedInstanceSEL);
        if (![sceneIdentifier isKindOfClass:NSString.class] ||
            [sceneIdentifier length] == 0 || definition == nil ||
            ![definition isKindOfClass:definitionClass] || identity == nil ||
            clientIdentity == nil || specification == nil || manager == nil ||
            ![manager isKindOfClass:managerClass]) {
            probe[@"failureReason"] =
                @"scene-definition-input-or-owner-contract-mismatch";
            probe[@"status"] = @"failed-before-scene-definition-setters";
            return NO;
        }
        setIdentityIMP(definition, setIdentitySEL, identity);
        setClientIdentityIMP(definition, setClientIdentitySEL, clientIdentity);
        setSpecificationIMP(definition, setSpecificationSEL, specification);
        readIdentity = MFCallObjectGetterIfExact(
            definition, NSSelectorFromString(@"identity")
        );
        readClientIdentity = MFCallObjectGetterIfExact(
            definition, NSSelectorFromString(@"clientIdentity")
        );
        readSpecification = MFCallObjectGetterIfExact(
            definition, NSSelectorFromString(@"specification")
        );
    } @catch (NSException *exception) {
        probe[@"exceptionName"] = exception.name ?: @"unknown";
        probe[@"failureReason"] =
            @"scene-definition-construction-objective-c-exception";
        probe[@"status"] = @"scene-definition-construction-exception";
        return NO;
    }

    BOOL parameterFrameComplete = CGRectEqualToRect(
        blockMutableSettingsFrame, targetFrame
    ) && CGRectEqualToRect(assignedSettingsFrame, targetFrame);
    BOOL parameterDisplayConfigurationComplete =
        blockDisplayConfiguration == targetDisplayConfiguration &&
        assignedDisplayConfiguration == targetDisplayConfiguration;
    BOOL parameterSettingsUpdateComplete = parameterFrameComplete &&
        parameterDisplayConfigurationComplete &&
        settingsUpdateBlockInvocationCount == 1 &&
        settingsUpdateBlockRanOnMainThread &&
        settingsUpdateBlockTypeContractsMatched;
    BOOL definitionComplete = readIdentity == identity &&
        readClientIdentity == clientIdentity &&
        readSpecification == specification;
    probe[@"sceneParametersFrameContractComplete"] = @(
        parameterFrameComplete
    );
    probe[@"sceneParametersSettingsFrameContractComplete"] = @(
        parameterFrameComplete
    );
    probe[@"sceneParametersDisplayConfigurationContractComplete"] = @(
        parameterDisplayConfigurationComplete
    );
    probe[@"sceneParametersSettingsUpdateContractComplete"] = @(
        parameterSettingsUpdateComplete
    );
    probe[@"mutableSceneSettingsFrame"] =
        NSStringFromCGRect(blockMutableSettingsFrame);
    probe[@"assignedSceneSettingsFrame"] =
        NSStringFromCGRect(assignedSettingsFrame);
    probe[@"targetScreenBounds"] = NSStringFromCGRect(targetFrame);
    probe[@"sceneDefinitionContractComplete"] = @(definitionComplete);
    probe[@"sceneIdentifier"] = sceneIdentifier ?: @"unavailable";
    @synchronized(MFTrollOpenEntityInitializerObserver.class) {
        NSMutableDictionary<NSString *, id> *objects =
            [probe[@"objects"] mutableCopy] ?:
            [NSMutableDictionary dictionary];
        objects[@"sceneDefinition"] = MFArgumentSnapshotLocked(definition);
        objects[@"sceneIdentity"] = MFArgumentSnapshotLocked(identity);
        objects[@"sceneClientIdentity"] =
            MFArgumentSnapshotLocked(clientIdentity);
        objects[@"sceneSpecification"] =
            MFArgumentSnapshotLocked(specification);
        objects[@"sceneManager"] = MFArgumentSnapshotLocked(manager);
        objects[@"definitionIdentity"] =
            MFArgumentSnapshotLocked(readIdentity);
        objects[@"definitionClientIdentity"] =
            MFArgumentSnapshotLocked(readClientIdentity);
        objects[@"definitionSpecification"] =
            MFArgumentSnapshotLocked(readSpecification);
        objects[@"originalTransitionParameters"] =
            MFArgumentSnapshotLocked(transitionParameters);
        objects[@"mutableTransitionParameters"] =
            MFArgumentSnapshotLocked(mutableTransitionParameters);
        objects[@"mutableSceneSettings"] =
            MFArgumentSnapshotLocked(blockMutableSettings);
        objects[@"assignedSceneSettings"] =
            MFArgumentSnapshotLocked(assignedSettings);
        objects[@"targetDisplayConfiguration"] =
            MFArgumentSnapshotLocked(targetDisplayConfiguration);
        objects[@"blockDisplayConfiguration"] =
            MFArgumentSnapshotLocked(blockDisplayConfiguration);
        objects[@"assignedDisplayConfiguration"] =
            MFArgumentSnapshotLocked(assignedDisplayConfiguration);
        objects[@"mainScreen"] = MFArgumentSnapshotLocked(mainScreen);
        probe[@"objects"] = [objects copy];
    }
    if (!definitionComplete || !parameterSettingsUpdateComplete) {
        probe[@"failureReason"] = definitionComplete ?
            @"scene-parameters-settings-update-readback-mismatch" :
            @"scene-definition-getter-mismatch";
        probe[@"status"] = @"failed-before-frontboard-scene-factory";
        return NO;
    }

    NSDictionary<NSString *, id> *factoryCheckpoint = nil;
    NSString *generation = nil;
    @synchronized(MFTrollOpenEntityInitializerObserver.class) {
        if (MFSceneFactoryIssued) {
            probe[@"failureReason"] = @"scene-factory-already-issued";
            probe[@"status"] = @"blocked-duplicate-scene-factory-call";
        } else {
            MFSceneFactoryIssued = YES;
            generation = [MFCaptureGeneration copy];
            probe[@"sceneFactoryCallArmed"] = @YES;
            probe[@"sceneFactoryCallCount"] = @0;
            probe[@"status"] =
                @"about-to-call-frontboard-scene-factory-once";
            MFRequestFactoryProbe = [probe copy];
            factoryCheckpoint = MFReportSnapshotLocked(
                @"about-to-call-frontboard-scene-factory-once"
            );
        }
    }
    if (factoryCheckpoint == nil || generation.length == 0) {
        return NO;
    }
    MFPersistReportSynchronously(factoryCheckpoint);

    id transaction = nil;
    id sceneAfterFactory = nil;
    @try {
        probe[@"callsFrontBoardSceneFactory"] = @YES;
        probe[@"sceneFactoryCallCount"] = @1;
        probe[@"modifiesScene"] = @YES;
        transaction = createSceneIMP(
            manager, createSceneSEL, definition, mutableTransitionParameters
        );
        probe[@"sceneFactoryReturnedNormally"] = @YES;
        sceneAfterFactory = MFCallObjectGetterIfExact(
            sceneHandle, NSSelectorFromString(MFSceneIfExistsSelector)
        );
    } @catch (NSException *exception) {
        probe[@"exceptionName"] = exception.name ?: @"unknown";
        probe[@"failureReason"] =
            @"frontboard-scene-factory-objective-c-exception";
        probe[@"sceneFactoryReturnedNormally"] = @NO;
        probe[@"status"] = @"frontboard-scene-factory-exception";
        return NO;
    }

    NSMutableArray<NSDictionary<NSString *, id> *> *candidateMatches =
        [NSMutableArray array];
    for (NSString *className in @[
        @"FBCreateSceneTransaction", @"FBSceneTransaction",
        @"FBUpdateSceneTransaction", @"BSTransaction"
    ]) {
        Class candidate = objc_lookUpClass(className.UTF8String);
        [candidateMatches addObject:@{
            @"available": @(candidate != Nil),
            @"class": className,
            @"matched": @(candidate != Nil && transaction != nil &&
                [transaction isKindOfClass:candidate])
        }];
    }
    Method beginMethod = transaction == nil ? NULL : class_getInstanceMethod(
        object_getClass(transaction), NSSelectorFromString(@"begin")
    );
    Method completionMethod = transaction == nil ? NULL :
        class_getInstanceMethod(
            object_getClass(transaction),
            NSSelectorFromString(@"setCompletionBlock:")
        );
    probe[@"sceneFactoryTransactionContract"] = @{
        @"beginInvoked": @NO,
        @"beginTypes": MFTypesForMethod(beginMethod),
        @"candidateClassMatches": [candidateMatches copy],
        @"class": MFClassNameForObject(transaction),
        @"completionBlockInstalled": @NO,
        @"setCompletionBlockTypes": MFTypesForMethod(completionMethod),
        @"transactionReturned": @(transaction != nil)
    };
    probe[@"sceneFactoryTransactionReturned"] = @(transaction != nil);
    probe[@"sceneObservedImmediatelyAfterFactory"] = @(
        sceneAfterFactory != nil
    );
    @synchronized(MFTrollOpenEntityInitializerObserver.class) {
        NSMutableDictionary<NSString *, id> *objects =
            [probe[@"objects"] mutableCopy] ?:
            [NSMutableDictionary dictionary];
        objects[@"sceneFactoryTransaction"] =
            MFArgumentSnapshotLocked(transaction);
        objects[@"sceneImmediatelyAfterFactory"] =
            MFArgumentSnapshotLocked(sceneAfterFactory);
        probe[@"objects"] = [objects copy];
    }
    if (transaction == nil) {
        NSDictionary<NSString *, id> *updateTransactionContract =
            MFReadOnlyUpdateSceneTransactionContract();
        BOOL updateTransactionContractComplete = [
            updateTransactionContract[@"contractComplete"] boolValue
        ];
        probe[@"sceneFactoryReturnedNilAsObserved"] = @YES;
        probe[@"updateSceneTransactionRuntimeContract"] =
            updateTransactionContract;
        probe[@"updateSceneTransactionRuntimeContractComplete"] = @(
            updateTransactionContractComplete
        );
        if (updateTransactionContractComplete) {
            probe[@"status"] =
                @"scene-factory-returned-nil-update-transaction-contract-captured";
            if (sceneDefinitionOut != NULL) {
                *sceneDefinitionOut = definition;
            }
            if (sceneParametersOut != NULL) {
                *sceneParametersOut = mutableTransitionParameters;
            }
        } else {
            probe[@"failureReason"] =
                @"update-scene-transaction-runtime-contract-mismatch";
            probe[@"status"] =
                @"scene-factory-returned-nil-update-transaction-contract-mismatch";
        }
        return updateTransactionContractComplete;
    }
    if (sceneAfterFactory != nil) {
        probe[@"failureReason"] =
            @"scene-created-before-returned-transaction-begin";
        probe[@"status"] =
            @"scene-factory-returned-transaction-unexpectedly-created-scene";
        return NO;
    }

    probe[@"sceneFactoryObservationCompleted"] = @NO;
    probe[@"status"] =
        @"scene-factory-returned-transaction-observation-pending";
    NSDictionary<NSString *, id> *returnedCheckpoint = nil;
    @synchronized(MFTrollOpenEntityInitializerObserver.class) {
        MFRequestFactoryProbe = [probe copy];
        returnedCheckpoint = MFReportSnapshotLocked(
            @"scene-factory-returned-transaction-observation-pending"
        );
    }
    MFPersistReportSynchronously(returnedCheckpoint);
    MFScheduleSceneFactoryObservation(generation, sceneHandle, transaction);
    return NO;
}

static void MFRunPrelaunchApplicationContextHelperProbe(
    NSMutableDictionary<NSString *, id> *probe,
    id applicationContext,
    id requestDisplayIdentity
) {
    if (probe == nil || applicationContext == nil ||
        requestDisplayIdentity == nil) {
        probe[@"failureReason"] = @"prelaunch-request-inputs-unavailable";
        probe[@"status"] = @"failed-before-prelaunch-owner-chain";
        return;
    }

    Class expectedApplicationContextClass = objc_lookUpClass(
        "SBWorkspaceApplicationSceneTransitionContext"
    );
    if (expectedApplicationContextClass == Nil ||
        ![applicationContext isKindOfClass:expectedApplicationContextClass]) {
        probe[@"failureReason"] =
            @"unexpected-workspace-application-context-class";
        probe[@"status"] = @"failed-before-prelaunch-owner-chain";
        return;
    }

    id sourceScene = nil;
    id sourceSettings = nil;
    BOOL sourceLegacy = NO;
    BOOL sourceForeground = YES;
    BOOL sourceLegacyReadable = NO;
    BOOL sourceForegroundReadable = NO;
    @try {
        sourceScene = [MFSmallWindowSceneDiscovery
            sceneForBundleIdentifier:@"com.apple.Preferences"
                     requiringLayers:NO];
        sourceSettings = MFCallObjectGetterIfExact(
            sourceScene,
            NSSelectorFromString(@"settings")
        );
        sourceLegacyReadable = MFCallBoolGetterIfExact(
            sourceScene,
            NSSelectorFromString(@"_isLegacy"),
            &sourceLegacy
        );
        sourceForegroundReadable = MFCallBoolGetterIfExact(
            sourceSettings,
            NSSelectorFromString(@"isForeground"),
            &sourceForeground
        );
    } @catch (NSException *exception) {
        probe[@"exceptionName"] = exception.name ?: @"unknown";
        probe[@"failureReason"] =
            @"settings-background-gate-objective-c-exception";
        probe[@"status"] = @"failed-settings-background-gate";
        return;
    }
    BOOL sourceBackgroundGatePassed = sourceScene != nil &&
        sourceSettings != nil && sourceLegacyReadable && sourceLegacy &&
        sourceForegroundReadable && !sourceForeground;
    probe[@"sourceBackgroundGate"] = @{
        @"foreground": @(sourceForeground),
        @"foregroundReadable": @(sourceForegroundReadable),
        @"legacy": @(sourceLegacy),
        @"legacyReadable": @(sourceLegacyReadable),
        @"passed": @(sourceBackgroundGatePassed),
        @"sceneClass": MFClassNameForObject(sourceScene),
        @"settingsClass": MFClassNameForObject(sourceSettings)
    };
    if (!sourceBackgroundGatePassed) {
        probe[@"failureReason"] = @"settings-background-gate-not-passed";
        probe[@"status"] = @"failed-settings-background-gate";
        return;
    }

    Class applicationControllerClass = objc_lookUpClass(
        "SBApplicationController"
    );
    Class coordinatorClass = objc_lookUpClass("SBSceneManagerCoordinator");
    Class entityClass = objc_lookUpClass("SBDeviceApplicationSceneEntity");
    SEL sharedInstanceSelector = NSSelectorFromString(@"sharedInstance");
    SEL applicationLookupSelector = NSSelectorFromString(
        @"applicationWithBundleIdentifier:"
    );
    SEL mainDisplaySelector = NSSelectorFromString(
        MFMainDisplaySceneManagerSelector
    );
    SEL entityInitializerSelector = NSSelectorFromString(
        MFEntityInitializerSelector
    );
    SEL sceneHandleSelector = NSSelectorFromString(@"sceneHandle");
    Method applicationControllerSharedMethod = class_getClassMethod(
        applicationControllerClass,
        sharedInstanceSelector
    );
    Method applicationLookupMethod = class_getInstanceMethod(
        applicationControllerClass,
        applicationLookupSelector
    );
    Method mainDisplayMethod = class_getClassMethod(
        coordinatorClass,
        mainDisplaySelector
    );
    Method entityInitializerMethod = class_getInstanceMethod(
        entityClass,
        entityInitializerSelector
    );
    Method sceneHandleMethod = class_getInstanceMethod(
        entityClass,
        sceneHandleSelector
    );
    probe[@"prelaunchEntryMethodTypes"] = @{
        @"SBApplicationController.sharedInstance":
            MFTypesForMethod(applicationControllerSharedMethod),
        @"applicationWithBundleIdentifier:":
            MFTypesForMethod(applicationLookupMethod),
        MFMainDisplaySceneManagerSelector:
            MFTypesForMethod(mainDisplayMethod),
        MFEntityInitializerSelector:
            MFTypesForMethod(entityInitializerMethod),
        @"sceneHandle": MFTypesForMethod(sceneHandleMethod)
    };
    BOOL prelaunchEntryContractsMatch =
        applicationControllerClass != Nil && coordinatorClass != Nil &&
        entityClass != Nil &&
        MFMethodHasTypes(applicationControllerSharedMethod,
                         MFExpectedObjectGetterTypes) &&
        MFMethodHasTypes(applicationLookupMethod, @"@24@0:8@16") &&
        MFMethodHasTypes(mainDisplayMethod, MFExpectedObjectGetterTypes) &&
        MFMethodHasTypes(entityInitializerMethod,
                         MFExpectedEntityInitializerTypes) &&
        MFMethodHasTypes(sceneHandleMethod, MFExpectedObjectGetterTypes);
    probe[@"prelaunchEntryTypeContractsMatched"] = @(
        prelaunchEntryContractsMatch
    );
    if (!prelaunchEntryContractsMatch) {
        probe[@"failureReason"] = @"prelaunch-owner-entry-contract-mismatch";
        probe[@"status"] = @"failed-before-prelaunch-owner-chain";
        return;
    }

    MFObjectGetterIMP applicationControllerSharedIMP =
        (MFObjectGetterIMP)method_getImplementation(
            applicationControllerSharedMethod
        );
    MFObjectArgumentIMP applicationLookupIMP =
        (MFObjectArgumentIMP)method_getImplementation(applicationLookupMethod);
    MFObjectGetterIMP mainDisplayIMP =
        (MFObjectGetterIMP)method_getImplementation(mainDisplayMethod);
    MFEntityInitializerIMP entityInitializerIMP =
        (MFEntityInitializerIMP)method_getImplementation(
            entityInitializerMethod
        );
    if (applicationControllerSharedIMP == NULL ||
        applicationLookupIMP == NULL || mainDisplayIMP == NULL ||
        entityInitializerIMP == NULL) {
        probe[@"failureReason"] = @"prelaunch-owner-entry-imp-unavailable";
        probe[@"status"] = @"failed-before-prelaunch-owner-chain";
        return;
    }

    id applicationController = nil;
    id application = nil;
    id mainDisplaySceneManager = nil;
    id managerDisplayIdentity = nil;
    id externalHandles = nil;
    id sceneEntity = nil;
    id sceneHandle = nil;
    id sceneBeforeHelper = nil;
    id applicationSceneTransitionContext = nil;
    id transitionActions = nil;
    id sceneAfterHelper = nil;
    id transitionParameters = nil;
    id sceneAfterParametersHelper = nil;
    id processExecutionContext = nil;
    id sceneAfterProcessExecutionContextHelper = nil;
    id processIdentity = nil;
    id sceneAfterProcessIdentityFactory = nil;
    id launchTransaction = nil;
    id sceneAfterLaunchTransactionInitializer = nil;
    id processManagerIfExists = nil;
    id processManagerSharedInstance = nil;
    id existingTargetProcess = nil;
    id sceneAfterProcessManagerReadOnlyProbe = nil;
    NSUInteger externalHandleCount = 0;
    BOOL existingTargetSceneDetected = NO;

    @try {
        applicationController = applicationControllerSharedIMP(
            applicationControllerClass,
            sharedInstanceSelector
        );
        application = applicationLookupIMP(
            applicationController,
            applicationLookupSelector,
            MFWeChatBundleIdentifier
        );
        id applicationBundleIdentifier = MFCallObjectGetterIfExact(
            application,
            NSSelectorFromString(@"bundleIdentifier")
        );
        if (![applicationBundleIdentifier isEqual:MFWeChatBundleIdentifier]) {
            probe[@"failureReason"] = @"wechat-application-lookup-mismatch";
            probe[@"status"] = @"failed-before-prelaunch-owner-chain";
            return;
        }

        probe[@"callsMainDisplaySceneManager"] = @YES;
        mainDisplaySceneManager = mainDisplayIMP(
            coordinatorClass,
            mainDisplaySelector
        );
        managerDisplayIdentity = MFCallObjectGetterIfExact(
            mainDisplaySceneManager,
            NSSelectorFromString(MFDisplayIdentitySelector)
        );
        externalHandles = MFCallObjectGetterIfExact(
            mainDisplaySceneManager,
            NSSelectorFromString(MFExternalApplicationSceneHandlesSelector)
        );
        if (mainDisplaySceneManager == nil ||
            managerDisplayIdentity == nil ||
            managerDisplayIdentity != requestDisplayIdentity ||
            ![externalHandles conformsToProtocol:
                @protocol(NSFastEnumeration)]) {
            probe[@"failureReason"] =
                @"main-display-owner-or-identity-mismatch";
            probe[@"status"] = @"failed-before-scene-entity-initializer";
            return;
        }

        NSString *targetPrefix = [NSString stringWithFormat:
            @"sceneID:%@-",
            MFWeChatBundleIdentifier
        ];
        for (id handle in externalHandles) {
            if (externalHandleCount >= 128) {
                break;
            }
            externalHandleCount += 1;
            id scene = MFCallObjectGetterIfExact(
                handle,
                NSSelectorFromString(MFSceneIfExistsSelector)
            );
            id identifier = MFCallObjectGetterIfExact(
                scene,
                NSSelectorFromString(@"identifier")
            );
            if ([identifier isKindOfClass:NSString.class] &&
                [identifier hasPrefix:targetPrefix]) {
                existingTargetSceneDetected = YES;
                break;
            }
        }
        probe[@"coldTargetGate"] = @{
            @"existingTargetSceneDetected": @(existingTargetSceneDetected),
            @"externalHandleCount": @(externalHandleCount),
            @"externalHandlesClass": MFClassNameForObject(externalHandles),
            @"passed": @(!existingTargetSceneDetected)
        };
        if (existingTargetSceneDetected) {
            probe[@"failureReason"] = @"existing-wechat-scene-detected";
            probe[@"status"] = @"failed-cold-target-gate";
            return;
        }

        probe[@"callsSceneEntityInitializer"] = @YES;
        id allocatedEntity = [entityClass alloc];
        sceneEntity = entityInitializerIMP(
            allocatedEntity,
            entityInitializerSelector,
            application,
            NO,
            mainDisplaySceneManager,
            requestDisplayIdentity
        );
        sceneHandle = MFCallObjectGetterIfExact(
            sceneEntity,
            sceneHandleSelector
        );
        sceneBeforeHelper = MFCallObjectGetterIfExact(
            sceneHandle,
            NSSelectorFromString(MFSceneIfExistsSelector)
        );
        if (sceneEntity == nil || sceneHandle == nil ||
            sceneBeforeHelper != nil) {
            probe[@"failureReason"] =
                @"scene-entity-or-empty-handle-contract-mismatch";
            probe[@"status"] = @"failed-before-transition-context-helper";
            return;
        }

        SEL helperSelector = NSSelectorFromString(
            MFCreateApplicationSceneTransitionContextSelector
        );
        Method helperMethod = class_getInstanceMethod(
            object_getClass(sceneHandle),
            helperSelector
        );
        probe[@"applicationSceneTransitionContextHelperTypes"] =
            MFTypesForMethod(helperMethod);
        if (!MFMethodHasTypes(helperMethod,
                              MFExpectedTwoObjectFactoryTypes)) {
            probe[@"failureReason"] =
                @"application-scene-transition-context-helper-abi-mismatch";
            probe[@"status"] = @"failed-before-transition-context-helper";
            return;
        }
        MFObjectTwoArgumentsIMP helperIMP =
            (MFObjectTwoArgumentsIMP)method_getImplementation(helperMethod);
        if (helperIMP == NULL) {
            probe[@"failureReason"] =
                @"application-scene-transition-context-helper-imp-unavailable";
            probe[@"status"] = @"failed-before-transition-context-helper";
            return;
        }

        NSDictionary<NSString *, id> *checkpointReport = nil;
        @synchronized(MFTrollOpenEntityInitializerObserver.class) {
            NSMutableDictionary<NSString *, id> *objects =
                [probe[@"objects"] mutableCopy] ?:
                [NSMutableDictionary dictionary];
            objects[@"application"] = MFArgumentSnapshotLocked(application);
            objects[@"mainDisplaySceneManager"] =
                MFArgumentSnapshotLocked(mainDisplaySceneManager);
            objects[@"managerDisplayIdentity"] =
                MFArgumentSnapshotLocked(managerDisplayIdentity);
            objects[@"sceneEntity"] = MFArgumentSnapshotLocked(sceneEntity);
            objects[@"sceneHandle"] = MFArgumentSnapshotLocked(sceneHandle);
            objects[@"sceneBeforeHelper"] =
                MFArgumentSnapshotLocked(sceneBeforeHelper);
            probe[@"objects"] = [objects copy];
            probe[@"status"] =
                @"about-to-call-application-scene-transition-context-helper";
            MFRequestFactoryProbe = [probe copy];
            checkpointReport = MFReportSnapshotLocked(
                @"running-application-scene-transition-context-helper-only"
            );
        }
        MFPersistReportSynchronously(checkpointReport);

        probe[@"callsApplicationSceneTransitionContextHelper"] = @YES;
        applicationSceneTransitionContext = helperIMP(
            sceneHandle,
            helperSelector,
            applicationContext,
            sceneEntity
        );
        transitionActions = MFCallObjectGetterIfExact(
            applicationSceneTransitionContext,
            NSSelectorFromString(@"actions")
        );
        sceneAfterHelper = MFCallObjectGetterIfExact(
            sceneHandle,
            NSSelectorFromString(MFSceneIfExistsSelector)
        );
    } @catch (NSException *exception) {
        probe[@"exceptionName"] = exception.name ?: @"unknown";
        probe[@"failureReason"] =
            @"prelaunch-transition-context-objective-c-exception";
        probe[@"status"] = @"transition-context-helper-exception";
        return;
    }

    @synchronized(MFTrollOpenEntityInitializerObserver.class) {
        NSMutableDictionary<NSString *, id> *objects =
            [probe[@"objects"] mutableCopy] ?:
            [NSMutableDictionary dictionary];
        objects[@"applicationSceneTransitionContext"] =
            MFArgumentSnapshotLocked(applicationSceneTransitionContext);
        objects[@"sceneAfterHelper"] =
            MFArgumentSnapshotLocked(sceneAfterHelper);
        objects[@"transitionActions"] =
            MFArgumentSnapshotLocked(transitionActions);
        probe[@"objects"] = [objects copy];
    }
    BOOL helperCreatedContext = applicationSceneTransitionContext != nil;
    probe[@"applicationSceneTransitionContextCreated"] = @(
        helperCreatedContext
    );
    probe[@"displayIdentityMatchesRequest"] = @(
        managerDisplayIdentity == requestDisplayIdentity
    );
    probe[@"sceneCreatedByHelper"] = @(sceneAfterHelper != nil);
    probe[@"transitionActionsAvailable"] = @(transitionActions != nil);
    if (!helperCreatedContext) {
        probe[@"failureReason"] =
            @"application-scene-transition-context-helper-returned-nil";
        probe[@"status"] = @"transition-context-helper-returned-nil";
    } else if (sceneAfterHelper != nil) {
        probe[@"failureReason"] = @"helper-unexpectedly-created-scene";
        probe[@"status"] = @"unexpected-scene-created-by-helper";
    } else {
        probe[@"status"] =
            @"application-scene-transition-context-created-not-applied";
    }
    if (!helperCreatedContext || sceneAfterHelper != nil) {
        return;
    }
    if (transitionActions != nil) {
        probe[@"entityAddActionsDecision"] =
            @"blocked-nonempty-actions-require-separate-validation";
        probe[@"failureReason"] =
            @"nonempty-transition-actions-require-separate-transfer-validation";
        probe[@"status"] = @"stopped-before-transition-parameters-helper";
        return;
    }
    probe[@"entityAddActionsDecision"] =
        @"skipped-because-transition-actions-nil";

    SEL parametersHelperSelector = NSSelectorFromString(
        MFCreateParametersFromTransitionContextSelector
    );
    Method parametersHelperMethod = class_getInstanceMethod(
        object_getClass(sceneHandle),
        parametersHelperSelector
    );
    probe[@"transitionParametersHelperTypes"] =
        MFTypesForMethod(parametersHelperMethod);
    if (!MFMethodHasTypes(parametersHelperMethod,
                          MFExpectedTwoObjectFactoryTypes)) {
        probe[@"failureReason"] = @"transition-parameters-helper-abi-mismatch";
        probe[@"status"] = @"failed-before-transition-parameters-helper";
        return;
    }
    MFObjectTwoArgumentsIMP parametersHelperIMP =
        (MFObjectTwoArgumentsIMP)method_getImplementation(
            parametersHelperMethod
        );
    if (parametersHelperIMP == NULL) {
        probe[@"failureReason"] =
            @"transition-parameters-helper-imp-unavailable";
        probe[@"status"] = @"failed-before-transition-parameters-helper";
        return;
    }

    NSDictionary<NSString *, id> *parametersCheckpointReport = nil;
    @synchronized(MFTrollOpenEntityInitializerObserver.class) {
        probe[@"status"] = @"about-to-call-transition-parameters-helper";
        MFRequestFactoryProbe = [probe copy];
        parametersCheckpointReport = MFReportSnapshotLocked(
            @"running-transition-parameters-helper-only"
        );
    }
    MFPersistReportSynchronously(parametersCheckpointReport);

    @try {
        probe[@"callsTransitionParametersHelper"] = @YES;
        transitionParameters = parametersHelperIMP(
            sceneHandle,
            parametersHelperSelector,
            applicationContext,
            sceneEntity
        );
        sceneAfterParametersHelper = MFCallObjectGetterIfExact(
            sceneHandle,
            NSSelectorFromString(MFSceneIfExistsSelector)
        );
    } @catch (NSException *exception) {
        probe[@"exceptionName"] = exception.name ?: @"unknown";
        probe[@"failureReason"] =
            @"transition-parameters-helper-objective-c-exception";
        probe[@"status"] = @"transition-parameters-helper-exception";
        return;
    }

    @synchronized(MFTrollOpenEntityInitializerObserver.class) {
        NSMutableDictionary<NSString *, id> *objects =
            [probe[@"objects"] mutableCopy] ?:
            [NSMutableDictionary dictionary];
        objects[@"sceneAfterParametersHelper"] =
            MFArgumentSnapshotLocked(sceneAfterParametersHelper);
        objects[@"transitionParameters"] =
            MFArgumentSnapshotLocked(transitionParameters);
        probe[@"objects"] = [objects copy];
    }
    BOOL transitionParametersCreated = transitionParameters != nil;
    probe[@"transitionParametersCreated"] = @(transitionParametersCreated);
    probe[@"sceneCreatedByParametersHelper"] = @(
        sceneAfterParametersHelper != nil
    );
    if (!transitionParametersCreated) {
        probe[@"failureReason"] =
            @"transition-parameters-helper-returned-nil";
        probe[@"status"] = @"transition-parameters-helper-returned-nil";
    } else if (sceneAfterParametersHelper != nil) {
        probe[@"failureReason"] =
            @"parameters-helper-unexpectedly-created-scene";
        probe[@"status"] =
            @"unexpected-scene-created-by-transition-parameters-helper";
    } else {
        probe[@"status"] = @"transition-parameters-created-not-applied";
    }
    if (!transitionParametersCreated ||
        sceneAfterParametersHelper != nil) {
        return;
    }

    SEL processContextHelperSelector = NSSelectorFromString(
        MFCreateProcessExecutionContextSelector
    );
    Method processContextHelperMethod = class_getInstanceMethod(
        object_getClass(sceneHandle),
        processContextHelperSelector
    );
    probe[@"processExecutionContextHelperTypes"] =
        MFTypesForMethod(processContextHelperMethod);
    if (!MFMethodHasTypes(processContextHelperMethod,
                          MFExpectedTwoObjectFactoryTypes)) {
        probe[@"failureReason"] =
            @"process-execution-context-helper-abi-mismatch";
        probe[@"status"] =
            @"failed-before-process-execution-context-helper";
        return;
    }
    MFObjectTwoArgumentsIMP processContextHelperIMP =
        (MFObjectTwoArgumentsIMP)method_getImplementation(
            processContextHelperMethod
        );
    if (processContextHelperIMP == NULL) {
        probe[@"failureReason"] =
            @"process-execution-context-helper-imp-unavailable";
        probe[@"status"] =
            @"failed-before-process-execution-context-helper";
        return;
    }

    NSDictionary<NSString *, id> *processContextCheckpointReport = nil;
    @synchronized(MFTrollOpenEntityInitializerObserver.class) {
        probe[@"status"] =
            @"about-to-call-process-execution-context-helper";
        MFRequestFactoryProbe = [probe copy];
        processContextCheckpointReport = MFReportSnapshotLocked(
            @"running-process-execution-context-helper-only"
        );
    }
    MFPersistReportSynchronously(processContextCheckpointReport);

    @try {
        probe[@"callsProcessExecutionContextHelper"] = @YES;
        processExecutionContext = processContextHelperIMP(
            sceneHandle,
            processContextHelperSelector,
            applicationContext,
            sceneEntity
        );
        sceneAfterProcessExecutionContextHelper =
            MFCallObjectGetterIfExact(
                sceneHandle,
                NSSelectorFromString(MFSceneIfExistsSelector)
            );
    } @catch (NSException *exception) {
        probe[@"exceptionName"] = exception.name ?: @"unknown";
        probe[@"failureReason"] =
            @"process-execution-context-helper-objective-c-exception";
        probe[@"status"] =
            @"process-execution-context-helper-exception";
        return;
    }

    @synchronized(MFTrollOpenEntityInitializerObserver.class) {
        NSMutableDictionary<NSString *, id> *objects =
            [probe[@"objects"] mutableCopy] ?:
            [NSMutableDictionary dictionary];
        objects[@"processExecutionContext"] =
            MFArgumentSnapshotLocked(processExecutionContext);
        objects[@"sceneAfterProcessExecutionContextHelper"] =
            MFArgumentSnapshotLocked(
                sceneAfterProcessExecutionContextHelper
            );
        probe[@"objects"] = [objects copy];
    }
    BOOL processExecutionContextCreated = processExecutionContext != nil;
    probe[@"processExecutionContextCreated"] = @(
        processExecutionContextCreated
    );
    probe[@"sceneCreatedByProcessExecutionContextHelper"] = @(
        sceneAfterProcessExecutionContextHelper != nil
    );
    if (!processExecutionContextCreated) {
        probe[@"failureReason"] =
            @"process-execution-context-helper-returned-nil";
        probe[@"status"] =
            @"process-execution-context-helper-returned-nil";
    } else if (sceneAfterProcessExecutionContextHelper != nil) {
        probe[@"failureReason"] =
            @"process-execution-context-helper-unexpectedly-created-scene";
        probe[@"status"] =
            @"unexpected-scene-created-by-process-execution-context-helper";
    } else {
        probe[@"status"] =
            @"process-execution-context-created-not-launched";
    }
    if (!processExecutionContextCreated ||
        sceneAfterProcessExecutionContextHelper != nil) {
        return;
    }

    Class processIdentityClass = objc_lookUpClass("RBSProcessIdentity");
    SEL processIdentitySelector = NSSelectorFromString(
        MFProcessIdentitySelector
    );
    Method processIdentityMethod = class_getClassMethod(
        processIdentityClass,
        processIdentitySelector
    );
    probe[@"processIdentityFactoryTypes"] =
        MFTypesForMethod(processIdentityMethod);
    if (processIdentityClass == Nil ||
        !MFMethodHasTypes(processIdentityMethod,
                          MFExpectedOneObjectFactoryTypes)) {
        probe[@"failureReason"] = @"process-identity-factory-abi-mismatch";
        probe[@"status"] = @"failed-before-process-identity-factory";
        return;
    }
    MFObjectArgumentIMP processIdentityIMP =
        (MFObjectArgumentIMP)method_getImplementation(processIdentityMethod);
    if (processIdentityIMP == NULL) {
        probe[@"failureReason"] = @"process-identity-factory-imp-unavailable";
        probe[@"status"] = @"failed-before-process-identity-factory";
        return;
    }

    NSDictionary<NSString *, id> *processIdentityCheckpointReport = nil;
    @synchronized(MFTrollOpenEntityInitializerObserver.class) {
        probe[@"status"] = @"about-to-call-process-identity-factory";
        MFRequestFactoryProbe = [probe copy];
        processIdentityCheckpointReport = MFReportSnapshotLocked(
            @"running-process-identity-factory-only"
        );
    }
    MFPersistReportSynchronously(processIdentityCheckpointReport);

    @try {
        probe[@"callsProcessIdentityFactory"] = @YES;
        processIdentity = processIdentityIMP(
            processIdentityClass,
            processIdentitySelector,
            MFWeChatBundleIdentifier
        );
        sceneAfterProcessIdentityFactory = MFCallObjectGetterIfExact(
            sceneHandle,
            NSSelectorFromString(MFSceneIfExistsSelector)
        );
    } @catch (NSException *exception) {
        probe[@"exceptionName"] = exception.name ?: @"unknown";
        probe[@"failureReason"] =
            @"process-identity-factory-objective-c-exception";
        probe[@"status"] = @"process-identity-factory-exception";
        return;
    }

    @synchronized(MFTrollOpenEntityInitializerObserver.class) {
        NSMutableDictionary<NSString *, id> *objects =
            [probe[@"objects"] mutableCopy] ?:
            [NSMutableDictionary dictionary];
        objects[@"processIdentity"] =
            MFArgumentSnapshotLocked(processIdentity);
        objects[@"sceneAfterProcessIdentityFactory"] =
            MFArgumentSnapshotLocked(sceneAfterProcessIdentityFactory);
        probe[@"objects"] = [objects copy];
    }
    BOOL processIdentityCreated = processIdentity != nil &&
        [processIdentity isKindOfClass:processIdentityClass];
    probe[@"processIdentityCreated"] = @(processIdentityCreated);
    probe[@"processIdentityMatchesExpectedClass"] = @(
        processIdentity != nil &&
        [processIdentity isKindOfClass:processIdentityClass]
    );
    probe[@"sceneCreatedByProcessIdentityFactory"] = @(
        sceneAfterProcessIdentityFactory != nil
    );
    if (!processIdentityCreated) {
        probe[@"failureReason"] = @"process-identity-factory-return-mismatch";
        probe[@"status"] = @"process-identity-factory-return-mismatch";
    } else if (sceneAfterProcessIdentityFactory != nil) {
        probe[@"failureReason"] =
            @"process-identity-factory-unexpectedly-created-scene";
        probe[@"status"] =
            @"unexpected-scene-created-by-process-identity-factory";
    } else {
        probe[@"status"] = @"process-identity-created-not-used";
    }
    if (!processIdentityCreated || sceneAfterProcessIdentityFactory != nil) {
        return;
    }

    // Schema 36 repeats the validated factory/process handoff and immutable
    // snapshot contract. Only after all those gates pass does the launch
    // completion install an observation-only completion on the resulting
    // FBUpdateSceneTransaction and invoke its inherited public begin once.
    id updateSceneDefinition = nil;
    id updateSceneParameters = nil;
    BOOL sceneFactoryHandoffReady = MFRunSceneFactoryTransactionProbe(
        probe,
        sceneHandle,
        transitionParameters,
        processIdentity,
        &updateSceneDefinition,
        &updateSceneParameters
    );
    probe[@"sceneFactoryHandoffReady"] = @(sceneFactoryHandoffReady);
    if (!sceneFactoryHandoffReady || updateSceneDefinition == nil ||
        updateSceneParameters == nil) {
        return;
    }

    __block NSUInteger providerInvocationCount = 0;
    __block NSUInteger providerLaunchCallCount = 0;
    __block BOOL providerRanOnMainThread = NO;
    __block id providerProcessManager = nil;
    __block MFRawRegisterObjectArgumentIMP providerLaunchIMP = NULL;
    __block id providerProducedExecutionContext = nil;
    __block id providerReturnedExecutionContext = nil;
    __block uintptr_t providerLaunchReturnRegister = 0;
    __block NSDictionary<NSString *, id> *providerLaunchClassification = nil;
    __block NSString *providerFailureReason = nil;
    id (^executionContextProvider)(void) = [^id{
        providerInvocationCount += 1;
        providerRanOnMainThread = [NSThread isMainThread];
        if (providerInvocationCount != 1) {
            providerFailureReason = @"provider-invoked-more-than-once";
            return nil;
        }
        if (providerProcessManager == nil || providerLaunchIMP == NULL) {
            providerFailureReason =
                @"provider-launch-owner-not-armed-before-begin";
            return nil;
        }

        @try {
            providerProducedExecutionContext = processContextHelperIMP(
                sceneHandle,
                processContextHelperSelector,
                applicationContext,
                sceneEntity
            );
            if (providerProducedExecutionContext == nil) {
                providerFailureReason =
                    @"provider-process-context-helper-returned-nil";
                return nil;
            }

            @synchronized(MFTrollOpenEntityInitializerObserver.class) {
                if (MFProcessLaunchIssued) {
                    providerFailureReason =
                        @"provider-process-launch-already-issued";
                    return nil;
                }
                MFProcessLaunchIssued = YES;
            }
            providerLaunchCallCount = 1;
            providerLaunchReturnRegister = providerLaunchIMP(
                providerProcessManager,
                NSSelectorFromString(MFLaunchProcessSelector),
                providerProducedExecutionContext
            );
            providerLaunchClassification =
                MFSafeRawLaunchReturnClassification(
                    providerLaunchReturnRegister
                );
            if (![providerLaunchClassification[
                    @"matchesProcessExecutionContextClass"] boolValue]) {
                providerFailureReason =
                    @"provider-launch-return-not-execution-context";
                return nil;
            }

            providerReturnedExecutionContext = (__bridge id)(void *)
                MFReadOnlyDataAddress(providerLaunchReturnRegister);
            return providerReturnedExecutionContext;
        } @catch (NSException *exception) {
            providerFailureReason = [NSString stringWithFormat:
                @"provider-objective-c-exception:%@",
                exception.name ?: @"unknown"
            ];
            @throw;
        }
    } copy];
    probe[@"providerBlockCreated"] = @(executionContextProvider != nil);
    probe[@"providerBlockDeclaredSignature"] = @"@8@?0";
    probe[@"providerBlockPolicy"] =
        @"TrollOpen-equivalent helper then manager launch; return only schema26-validated FBProcessExecutionContext x0";
    if (executionContextProvider == nil) {
        probe[@"failureReason"] = @"provider-block-allocation-failed";
        probe[@"status"] = @"failed-before-launch-transaction-initializer";
        return;
    }

    Class launchTransactionClass = objc_lookUpClass(
        "FBApplicationProcessLaunchTransaction"
    );
    SEL launchTransactionInitializerSelector = NSSelectorFromString(
        MFProcessLaunchTransactionInitializerSelector
    );
    Method launchTransactionInitializerMethod = class_getInstanceMethod(
        launchTransactionClass,
        launchTransactionInitializerSelector
    );
    probe[@"launchTransactionInitializerTypes"] =
        MFTypesForMethod(launchTransactionInitializerMethod);
    if (launchTransactionClass == Nil ||
        !MFMethodHasTypes(launchTransactionInitializerMethod,
                          MFExpectedLaunchTransactionInitializerTypes)) {
        probe[@"failureReason"] =
            @"launch-transaction-initializer-abi-mismatch";
        probe[@"status"] = @"failed-before-launch-transaction-initializer";
        return;
    }
    MFObjectTwoArgumentsIMP launchTransactionInitializerIMP =
        (MFObjectTwoArgumentsIMP)method_getImplementation(
            launchTransactionInitializerMethod
        );
    if (launchTransactionInitializerIMP == NULL) {
        probe[@"failureReason"] =
            @"launch-transaction-initializer-imp-unavailable";
        probe[@"status"] = @"failed-before-launch-transaction-initializer";
        return;
    }

    NSDictionary<NSString *, id> *transactionCheckpointReport = nil;
    @synchronized(MFTrollOpenEntityInitializerObserver.class) {
        NSMutableDictionary<NSString *, id> *objects =
            [probe[@"objects"] mutableCopy] ?:
            [NSMutableDictionary dictionary];
        objects[@"providerBlock"] =
            MFArgumentSnapshotLocked(executionContextProvider);
        probe[@"objects"] = [objects copy];
        probe[@"status"] =
            @"about-to-call-launch-transaction-initializer";
        MFRequestFactoryProbe = [probe copy];
        transactionCheckpointReport = MFReportSnapshotLocked(
            @"running-launch-transaction-initializer-only"
        );
    }
    MFPersistReportSynchronously(transactionCheckpointReport);

    @try {
        probe[@"callsLaunchTransactionInitializer"] = @YES;
        id allocatedTransaction = [launchTransactionClass alloc];
        launchTransaction = launchTransactionInitializerIMP(
            allocatedTransaction,
            launchTransactionInitializerSelector,
            processIdentity,
            executionContextProvider
        );
        sceneAfterLaunchTransactionInitializer = MFCallObjectGetterIfExact(
            sceneHandle,
            NSSelectorFromString(MFSceneIfExistsSelector)
        );
    } @catch (NSException *exception) {
        probe[@"exceptionName"] = exception.name ?: @"unknown";
        probe[@"failureReason"] =
            @"launch-transaction-initializer-objective-c-exception";
        probe[@"providerInvocationCount"] = @(providerInvocationCount);
        probe[@"status"] = @"launch-transaction-initializer-exception";
        return;
    }

    @synchronized(MFTrollOpenEntityInitializerObserver.class) {
        NSMutableDictionary<NSString *, id> *objects =
            [probe[@"objects"] mutableCopy] ?:
            [NSMutableDictionary dictionary];
        objects[@"launchTransaction"] =
            MFArgumentSnapshotLocked(launchTransaction);
        objects[@"sceneAfterLaunchTransactionInitializer"] =
            MFArgumentSnapshotLocked(
                sceneAfterLaunchTransactionInitializer
            );
        probe[@"objects"] = [objects copy];
    }
    BOOL launchTransactionCreated = launchTransaction != nil &&
        [launchTransaction isKindOfClass:launchTransactionClass];
    probe[@"launchTransactionCreated"] = @(launchTransactionCreated);
    probe[@"providerInvocationCount"] = @(providerInvocationCount);
    probe[@"providerInvokedDuringInitializer"] = @(
        providerInvocationCount > 0
    );
    probe[@"sceneCreatedByLaunchTransactionInitializer"] = @(
        sceneAfterLaunchTransactionInitializer != nil
    );
    if (!launchTransactionCreated) {
        probe[@"failureReason"] =
            @"launch-transaction-initializer-return-mismatch";
        probe[@"status"] =
            @"launch-transaction-initializer-return-mismatch";
    } else if (providerInvocationCount > 0) {
        probe[@"failureReason"] =
            @"provider-unexpectedly-invoked-during-initializer";
        probe[@"status"] =
            @"provider-unexpectedly-invoked-during-initializer";
    } else if (sceneAfterLaunchTransactionInitializer != nil) {
        probe[@"failureReason"] =
            @"launch-transaction-initializer-unexpectedly-created-scene";
        probe[@"status"] =
            @"unexpected-scene-created-by-launch-transaction-initializer";
    } else {
        probe[@"status"] = @"launch-transaction-created-not-begun";
    }
    if (!launchTransactionCreated || providerInvocationCount > 0 ||
        sceneAfterLaunchTransactionInitializer != nil) {
        return;
    }

    Class processManagerClass = objc_lookUpClass("FBProcessManager");
    SEL processManagerIfExistsSelector = NSSelectorFromString(
        MFSharedInstanceIfExistsSelector
    );
    SEL processManagerSharedSelector = NSSelectorFromString(@"sharedInstance");
    SEL processForIdentitySelector = NSSelectorFromString(
        MFProcessForIdentitySelector
    );
    Method processManagerIfExistsMethod = class_getClassMethod(
        processManagerClass,
        processManagerIfExistsSelector
    );
    Method processManagerSharedMethod = class_getClassMethod(
        processManagerClass,
        processManagerSharedSelector
    );
    Method processForIdentityMethod = class_getInstanceMethod(
        processManagerClass,
        processForIdentitySelector
    );
    Method processManagerLaunchMethod = class_getInstanceMethod(
        processManagerClass,
        NSSelectorFromString(MFLaunchProcessSelector)
    );
    probe[@"processManagerReadOnlyMethodTypes"] = @{
        @"sharedInstanceIfExists":
            MFTypesForMethod(processManagerIfExistsMethod),
        @"sharedInstance": MFTypesForMethod(processManagerSharedMethod),
        MFProcessForIdentitySelector:
            MFTypesForMethod(processForIdentityMethod),
        MFLaunchProcessSelector: MFTypesForMethod(processManagerLaunchMethod)
    };
    BOOL processManagerReadOnlyTypesMatch = processManagerClass != Nil &&
        MFMethodHasTypes(processManagerIfExistsMethod,
                         MFExpectedObjectGetterTypes) &&
        MFMethodHasTypes(processManagerSharedMethod,
                         MFExpectedObjectGetterTypes) &&
        MFMethodHasTypes(processForIdentityMethod,
                         MFExpectedOneObjectFactoryTypes);
    probe[@"processManagerReadOnlyTypeContractsMatched"] = @(
        processManagerReadOnlyTypesMatch
    );
    if (!processManagerReadOnlyTypesMatch) {
        probe[@"failureReason"] = @"process-manager-read-only-abi-mismatch";
        probe[@"status"] = @"failed-before-process-manager-read-only-probe";
        return;
    }
    MFObjectGetterIMP processManagerIfExistsIMP =
        (MFObjectGetterIMP)method_getImplementation(
            processManagerIfExistsMethod
        );
    MFObjectGetterIMP processManagerSharedIMP =
        (MFObjectGetterIMP)method_getImplementation(processManagerSharedMethod);
    MFObjectArgumentIMP processForIdentityIMP =
        (MFObjectArgumentIMP)method_getImplementation(processForIdentityMethod);
    if (processManagerIfExistsIMP == NULL ||
        processManagerSharedIMP == NULL || processForIdentityIMP == NULL) {
        probe[@"failureReason"] =
            @"process-manager-read-only-imp-unavailable";
        probe[@"status"] = @"failed-before-process-manager-read-only-probe";
        return;
    }

    NSDictionary<NSString *, id> *processManagerCheckpointReport = nil;
    @synchronized(MFTrollOpenEntityInitializerObserver.class) {
        probe[@"status"] = @"about-to-read-existing-process-manager-owner";
        MFRequestFactoryProbe = [probe copy];
        processManagerCheckpointReport = MFReportSnapshotLocked(
            @"running-process-manager-owner-state-read-only"
        );
    }
    MFPersistReportSynchronously(processManagerCheckpointReport);

    @try {
        probe[@"callsProcessManagerSharedInstanceIfExists"] = @YES;
        processManagerIfExists = processManagerIfExistsIMP(
            processManagerClass,
            processManagerIfExistsSelector
        );
        if (processManagerIfExists == nil) {
            probe[@"failureReason"] =
                @"process-manager-shared-instance-does-not-exist";
            probe[@"status"] =
                @"process-manager-not-existing-no-creation-attempted";
            return;
        }
        probe[@"callsProcessManagerSharedInstance"] = @YES;
        processManagerSharedInstance = processManagerSharedIMP(
            processManagerClass,
            processManagerSharedSelector
        );
        if (processManagerSharedInstance != processManagerIfExists ||
            ![processManagerSharedInstance
                isKindOfClass:processManagerClass]) {
            probe[@"failureReason"] =
                @"process-manager-singleton-identity-mismatch";
            probe[@"status"] = @"process-manager-singleton-mismatch";
            return;
        }
        probe[@"callsProcessForIdentity"] = @YES;
        existingTargetProcess = processForIdentityIMP(
            processManagerSharedInstance,
            processForIdentitySelector,
            processIdentity
        );
        sceneAfterProcessManagerReadOnlyProbe = MFCallObjectGetterIfExact(
            sceneHandle,
            NSSelectorFromString(MFSceneIfExistsSelector)
        );
    } @catch (NSException *exception) {
        probe[@"exceptionName"] = exception.name ?: @"unknown";
        probe[@"failureReason"] =
            @"process-manager-read-only-objective-c-exception";
        probe[@"status"] = @"process-manager-read-only-exception";
        return;
    }

    @synchronized(MFTrollOpenEntityInitializerObserver.class) {
        NSMutableDictionary<NSString *, id> *objects =
            [probe[@"objects"] mutableCopy] ?:
            [NSMutableDictionary dictionary];
        objects[@"processManagerIfExists"] =
            MFArgumentSnapshotLocked(processManagerIfExists);
        objects[@"processManagerSharedInstance"] =
            MFArgumentSnapshotLocked(processManagerSharedInstance);
        objects[@"existingTargetProcess"] =
            MFArgumentSnapshotLocked(existingTargetProcess);
        objects[@"sceneAfterProcessManagerReadOnlyProbe"] =
            MFArgumentSnapshotLocked(sceneAfterProcessManagerReadOnlyProbe);
        probe[@"objects"] = [objects copy];
    }
    probe[@"processManagerResolved"] = @YES;
    probe[@"processManagerSingletonIdentityMatched"] = @YES;
    probe[@"targetProcessAlreadyRegistered"] = @(
        existingTargetProcess != nil
    );
    probe[@"sceneCreatedByProcessManagerReadOnlyProbe"] = @(
        sceneAfterProcessManagerReadOnlyProbe != nil
    );
    if (existingTargetProcess != nil) {
        probe[@"failureReason"] = @"target-process-already-registered";
        probe[@"status"] =
            @"process-manager-owner-confirmed-target-process-existing";
    } else if (sceneAfterProcessManagerReadOnlyProbe != nil) {
        probe[@"failureReason"] =
            @"process-manager-read-only-probe-unexpectedly-created-scene";
        probe[@"status"] =
            @"unexpected-scene-created-by-process-manager-read-only-probe";
    } else {
        probe[@"status"] =
            @"process-manager-owner-confirmed-target-process-cold";
    }
    if (existingTargetProcess != nil ||
        sceneAfterProcessManagerReadOnlyProbe != nil) {
        return;
    }

    NSDictionary<NSString *, id> *codeSurfaceCheckpointReport = nil;
    @synchronized(MFTrollOpenEntityInitializerObserver.class) {
        probe[@"status"] = @"about-to-read-launch-owner-code-surface";
        MFRequestFactoryProbe = [probe copy];
        codeSurfaceCheckpointReport = MFReportSnapshotLocked(
            @"running-launch-owner-code-surface-read-only"
        );
    }
    MFPersistReportSynchronously(codeSurfaceCheckpointReport);

    Class launchTransactionCodeClass = objc_lookUpClass(
        "FBApplicationProcessLaunchTransaction"
    );
    NSDictionary<NSString *, id> *launchProcessCode =
        MFReadOnlyMethodCodeSnapshot(
            processManagerClass,
            NSSelectorFromString(MFLaunchProcessSelector),
            1024
        );
    NSDictionary<NSString *, id> *transactionBeginCode =
        MFReadOnlyMethodCodeSnapshot(
            launchTransactionCodeClass,
            NSSelectorFromString(@"_begin"),
            768
        );
    NSDictionary<NSString *, id> *transactionQueueLaunchCode =
        MFReadOnlyMethodCodeSnapshot(
            launchTransactionCodeClass,
            NSSelectorFromString(@"_queue_launchProcess:"),
            1024
        );
    BOOL launchOwnerCodeSurfaceCaptured =
        [launchProcessCode[@"success"] boolValue] &&
        [transactionBeginCode[@"success"] boolValue] &&
        [transactionQueueLaunchCode[@"success"] boolValue];
    probe[@"launchOwnerCodeSurface"] = @{
        @"launchProcessWithContext": launchProcessCode,
        @"transactionBegin": transactionBeginCode,
        @"transactionQueueLaunchProcess": transactionQueueLaunchCode
    };
    probe[@"launchOwnerCodeSurfaceCaptured"] = @(
        launchOwnerCodeSurfaceCaptured
    );
    probe[@"launchOwnerCodeSurfacePolicy"] =
        @"read implementation bytes only; no selector invocation";
    if (!launchOwnerCodeSurfaceCaptured) {
        probe[@"failureReason"] = @"launch-owner-code-surface-partial";
        probe[@"status"] = @"launch-owner-code-surface-partial";
        return;
    }

    NSDictionary<NSString *, id> *transactionBeginIvarContract =
        MFResolveTransactionBeginIvarContract(launchTransactionCodeClass);
    BOOL transactionBeginIvarContractResolved =
        [transactionBeginIvarContract[@"success"] boolValue];
    probe[@"transactionBeginIvarContract"] =
        transactionBeginIvarContract ?: @{};
    probe[@"transactionBeginIvarContractResolved"] = @(
        transactionBeginIvarContractResolved
    );
    probe[@"callsProcessLaunch"] = @NO;
    probe[@"callsTransactionBegin"] = @NO;
    probe[@"launchCallCount"] = @0;
    if (!transactionBeginIvarContractResolved) {
        probe[@"failureReason"] =
            @"transaction-begin-ivar-contract-partial";
        probe[@"status"] =
            @"transaction-begin-ivar-contract-partial-no-launch";
        return;
    }
    probe[@"status"] =
        @"transaction-begin-provider-return-storage-resolved-before-launch-return-classification";

    BOOL launchProcessTypesMatch = MFMethodHasTypes(
        processManagerLaunchMethod,
        MFExpectedLaunchProcessTypes
    );
    MFRawRegisterObjectArgumentIMP launchProcessIMP =
        launchProcessTypesMatch ?
        (MFRawRegisterObjectArgumentIMP)method_getImplementation(
            processManagerLaunchMethod
        ) : NULL;
    probe[@"processLaunchMethodContract"] = @{
        @"abiMatched": @(launchProcessTypesMatch),
        @"argumentContract": @"one FBProcessExecutionContext object",
        @"expectedTypes": MFExpectedLaunchProcessTypes,
        @"observedTypes": MFTypesForMethod(processManagerLaunchMethod),
        @"runtimeReturnContract": @"oneway-qualified void",
        @"trollOpenCallsiteContract":
            @"x0 is immediately retained as an Objective-C object",
        @"schema21CodeSurfaceConfirmed": @YES
    };
    if (!launchProcessTypesMatch || launchProcessIMP == NULL) {
        probe[@"failureReason"] = @"process-launch-abi-or-imp-mismatch";
        probe[@"status"] = @"failed-before-process-manager-launch";
        return;
    }

    SEL publicBeginSelector = NSSelectorFromString(MFTransactionBeginSelector);
    Method publicBeginMethod = class_getInstanceMethod(
        launchTransactionCodeClass,
        publicBeginSelector
    );
    BOOL publicBeginTypesMatch = MFMethodHasTypes(
        publicBeginMethod,
        @"v16@0:8"
    );
    MFVoidNoArgumentsIMP publicBeginIMP = publicBeginTypesMatch ?
        (MFVoidNoArgumentsIMP)method_getImplementation(publicBeginMethod) :
        NULL;
    probe[@"publicTransactionBeginContract"] = @{
        @"abiMatched": @(publicBeginTypesMatch),
        @"dispatchPolicy": @"invoke inherited public begin exactly once; never call private _begin or _queue_launchProcess:",
        @"implementation": MFReadOnlyMethodCodeSnapshot(
            launchTransactionCodeClass,
            publicBeginSelector,
            256
        ),
        @"observedTypes": MFTypesForMethod(publicBeginMethod),
        @"selector": MFTransactionBeginSelector,
        @"staticTrollOpenEvidence": @"initializer calls at +0xfc954/+0xfcae0 and public begin callsite at +0xfd2e0 in the same obfuscated launch function"
    };
    if (!publicBeginTypesMatch || publicBeginIMP == NULL) {
        probe[@"failureReason"] = @"public-transaction-begin-abi-mismatch";
        probe[@"status"] = @"failed-before-public-transaction-begin";
        return;
    }

    SEL launchCompletionSelector = NSSelectorFromString(
        @"setCompletionBlock:"
    );
    Method launchCompletionMethod = class_getInstanceMethod(
        launchTransactionCodeClass,
        launchCompletionSelector
    );
    BOOL launchCompletionTypesMatch = MFMethodHasTypes(
        launchCompletionMethod,
        MFExpectedObjectBlockSetterTypes
    );
    MFVoidObjectArgumentIMP launchCompletionIMP =
        launchCompletionTypesMatch ?
        (MFVoidObjectArgumentIMP)method_getImplementation(
            launchCompletionMethod
        ) : NULL;
    Class updateTransactionClass = objc_lookUpClass(
        "FBUpdateSceneTransaction"
    );
    Class transitionContextClass = objc_lookUpClass(
        "FBSSceneTransitionContext"
    );
    SEL updateInitializerSelector = NSSelectorFromString(
        MFUpdateSceneTransactionInitializerSelector
    );
    Method updateInitializerMethod = class_getInstanceMethod(
        updateTransactionClass,
        updateInitializerSelector
    );
    BOOL updateInitializerTypesMatch = MFMethodHasTypes(
        updateInitializerMethod,
        MFExpectedUpdateSceneTransactionInitializerTypes
    );
    MFObjectThreeArgumentsIMP updateInitializerIMP =
        updateInitializerTypesMatch ?
        (MFObjectThreeArgumentsIMP)method_getImplementation(
            updateInitializerMethod
        ) : NULL;
    Method updateCompletionMethod = class_getInstanceMethod(
        updateTransactionClass,
        launchCompletionSelector
    );
    BOOL updateCompletionTypesMatch = MFMethodHasTypes(
        updateCompletionMethod,
        MFExpectedObjectBlockSetterTypes
    );
    MFVoidObjectArgumentIMP updateCompletionIMP =
        updateCompletionTypesMatch ?
        (MFVoidObjectArgumentIMP)method_getImplementation(
            updateCompletionMethod
        ) : NULL;
    Method updateBeginMethod = class_getInstanceMethod(
        updateTransactionClass,
        publicBeginSelector
    );
    BOOL updateBeginTypesMatch = MFMethodHasTypes(
        updateBeginMethod,
        @"v16@0:8"
    );
    MFVoidNoArgumentsIMP updateBeginIMP = updateBeginTypesMatch ?
        (MFVoidNoArgumentsIMP)method_getImplementation(updateBeginMethod) :
        NULL;
    Ivar updateDefinitionIvar = updateTransactionClass == Nil ? NULL :
        class_getInstanceVariable(updateTransactionClass, "_definition");
    Ivar updateParametersIvar = updateTransactionClass == Nil ? NULL :
        class_getInstanceVariable(updateTransactionClass, "_parameters");
    Ivar updateTransitionContextIvar = updateTransactionClass == Nil ? NULL :
        class_getInstanceVariable(
            updateTransactionClass,
            "_transitionContext"
        );
    BOOL updateInputContractsMatch = updateSceneDefinition != nil &&
        updateSceneParameters != nil && applicationSceneTransitionContext != nil &&
        transitionContextClass != Nil &&
        [applicationSceneTransitionContext
            isKindOfClass:transitionContextClass];
    BOOL updateInitializerContractComplete =
        launchCompletionTypesMatch && launchCompletionIMP != NULL &&
        updateTransactionClass != Nil && updateInitializerTypesMatch &&
        updateInitializerIMP != NULL && updateDefinitionIvar != NULL &&
        updateParametersIvar != NULL && updateTransitionContextIvar != NULL &&
        updateCompletionTypesMatch && updateCompletionIMP != NULL &&
        updateBeginTypesMatch && updateBeginIMP != NULL &&
        updateInputContractsMatch;
    probe[@"updateSceneTransactionInitializerContract"] = @{
        @"contractComplete": @(updateInitializerContractComplete),
        @"definitionCaptureSource":
            @"TrollOpen launch completion block+0x20",
        @"expectedInitializerTypes":
            MFExpectedUpdateSceneTransactionInitializerTypes,
        @"initializerSelector":
            MFUpdateSceneTransactionInitializerSelector,
        @"initializerTypes": MFTypesForMethod(updateInitializerMethod),
        @"launchCompletionSetterTypes":
            MFTypesForMethod(launchCompletionMethod),
        @"updateCompletionSetterTypes":
            MFTypesForMethod(updateCompletionMethod),
        @"updateBeginTypes": MFTypesForMethod(updateBeginMethod),
        @"staticTrollOpenOrderingEvidence":
            @"same x22 receiver: setCompletionBlock at +0x10655c, public begin at +0x1061f4",
        @"parametersCaptureSource":
            @"TrollOpen launch completion block+0x28",
        @"transitionContextCaptureSource":
            @"TrollOpen launch completion block+0x30"
    };
    if (!updateInitializerContractComplete) {
        probe[@"failureReason"] =
            @"update-scene-transaction-initializer-contract-mismatch";
        probe[@"status"] =
            @"failed-before-launch-transaction-completion-install";
        return;
    }

    NSString *completionGeneration = [MFCaptureGeneration copy];
    __block NSUInteger launchCompletionInvocationCount = 0;
    __block id retainedUpdateSceneTransaction = nil;
    void (^launchCompletionBlock)(void) = [^{
        launchCompletionInvocationCount += 1;
        BOOL completionRanOnMainThread = [NSThread isMainThread];
        NSDictionary<NSString *, id> *beforeInitializerReport = nil;
        @synchronized(MFTrollOpenEntityInitializerObserver.class) {
            if (![completionGeneration isEqualToString:MFCaptureGeneration]) {
                return;
            }
            NSMutableDictionary<NSString *, id> *completionProbe =
                [MFRequestFactoryProbe mutableCopy] ?:
                [NSMutableDictionary dictionary];
            completionProbe[@"launchTransactionCompletionInvocationCount"] =
                @(launchCompletionInvocationCount);
            completionProbe[@"launchTransactionCompletionRanOnMainThread"] =
                @(completionRanOnMainThread);
            if (launchCompletionInvocationCount != 1) {
                completionProbe[@"failureReason"] =
                    @"launch-transaction-completion-invoked-more-than-once";
                completionProbe[@"status"] =
                    @"blocked-duplicate-launch-transaction-completion";
                MFRequestFactoryProbe = [completionProbe copy];
                beforeInitializerReport = MFReportSnapshotLocked(
                    @"blocked-duplicate-launch-transaction-completion"
                );
            } else {
                completionProbe[@"callsUpdateSceneTransactionInitializer"] =
                    @YES;
                completionProbe[@"status"] =
                    @"about-to-initialize-update-scene-transaction-once";
                MFRequestFactoryProbe = [completionProbe copy];
                beforeInitializerReport = MFReportSnapshotLocked(
                    @"about-to-initialize-update-scene-transaction-once"
                );
            }
        }
        MFPersistReportSynchronously(beforeInitializerReport);
        if (launchCompletionInvocationCount != 1) {
            return;
        }

        id storedDefinition = nil;
        id storedParameters = nil;
        id storedTransitionContext = nil;
        id sceneAfterUpdateInitializer = nil;
        NSException *initializerException = nil;
        @try {
            id allocatedUpdateTransaction = [updateTransactionClass alloc];
            retainedUpdateSceneTransaction = updateInitializerIMP(
                allocatedUpdateTransaction,
                updateInitializerSelector,
                updateSceneDefinition,
                updateSceneParameters,
                applicationSceneTransitionContext
            );
            if (retainedUpdateSceneTransaction != nil &&
                [retainedUpdateSceneTransaction
                    isKindOfClass:updateTransactionClass]) {
                storedDefinition = object_getIvar(
                    retainedUpdateSceneTransaction,
                    updateDefinitionIvar
                );
                storedParameters = object_getIvar(
                    retainedUpdateSceneTransaction,
                    updateParametersIvar
                );
                storedTransitionContext = object_getIvar(
                    retainedUpdateSceneTransaction,
                    updateTransitionContextIvar
                );
            }
            sceneAfterUpdateInitializer = MFCallObjectGetterIfExact(
                sceneHandle,
                NSSelectorFromString(MFSceneIfExistsSelector)
            );
        } @catch (NSException *exception) {
            initializerException = exception;
        }

        id inputDefinitionIdentity = nil;
        id inputDefinitionClientIdentity = nil;
        id inputDefinitionSpecification = nil;
        id storedDefinitionIdentity = nil;
        id storedDefinitionClientIdentity = nil;
        id storedDefinitionSpecification = nil;
        id inputSettings = nil;
        id storedSettings = nil;
        id inputDisplayConfiguration = nil;
        id storedDisplayConfiguration = nil;
        id inputTransitionActions = nil;
        id storedTransitionActions = nil;
        CGRect inputSettingsFrame = CGRectZero;
        CGRect storedSettingsFrame = CGRectZero;
        BOOL settingsValueContractsReadable = NO;
        NSException *copyValidationException = nil;
        @try {
            inputDefinitionIdentity = MFCallObjectGetterIfExact(
                updateSceneDefinition,
                NSSelectorFromString(@"identity")
            );
            inputDefinitionClientIdentity = MFCallObjectGetterIfExact(
                updateSceneDefinition,
                NSSelectorFromString(@"clientIdentity")
            );
            inputDefinitionSpecification = MFCallObjectGetterIfExact(
                updateSceneDefinition,
                NSSelectorFromString(@"specification")
            );
            storedDefinitionIdentity = MFCallObjectGetterIfExact(
                storedDefinition,
                NSSelectorFromString(@"identity")
            );
            storedDefinitionClientIdentity = MFCallObjectGetterIfExact(
                storedDefinition,
                NSSelectorFromString(@"clientIdentity")
            );
            storedDefinitionSpecification = MFCallObjectGetterIfExact(
                storedDefinition,
                NSSelectorFromString(@"specification")
            );
            inputSettings = MFCallObjectGetterIfExact(
                updateSceneParameters,
                NSSelectorFromString(@"settings")
            );
            storedSettings = MFCallObjectGetterIfExact(
                storedParameters,
                NSSelectorFromString(@"settings")
            );
            SEL frameSelector = NSSelectorFromString(@"frame");
            SEL displaySelector = NSSelectorFromString(
                MFDisplayConfigurationSelector
            );
            Method inputFrameMethod = inputSettings == nil ? NULL :
                class_getInstanceMethod(
                    object_getClass(inputSettings),
                    frameSelector
                );
            Method storedFrameMethod = storedSettings == nil ? NULL :
                class_getInstanceMethod(
                    object_getClass(storedSettings),
                    frameSelector
                );
            Method inputDisplayMethod = inputSettings == nil ? NULL :
                class_getInstanceMethod(
                    object_getClass(inputSettings),
                    displaySelector
                );
            Method storedDisplayMethod = storedSettings == nil ? NULL :
                class_getInstanceMethod(
                    object_getClass(storedSettings),
                    displaySelector
                );
            NSString *rectGetterTypes = [NSString stringWithFormat:
                @"%s16@0:8", @encode(CGRect)
            ];
            settingsValueContractsReadable =
                MFMethodHasTypes(inputFrameMethod, rectGetterTypes) &&
                MFMethodHasTypes(storedFrameMethod, rectGetterTypes) &&
                MFMethodHasAnyTypes(inputDisplayMethod, @[
                    MFExpectedObjectGetterTypes,
                    MFExpectedDisplayConfigurationGetterTypes
                ]) &&
                MFMethodHasAnyTypes(storedDisplayMethod, @[
                    MFExpectedObjectGetterTypes,
                    MFExpectedDisplayConfigurationGetterTypes
                ]);
            if (settingsValueContractsReadable) {
                MFRectGetterIMP inputFrameIMP =
                    (MFRectGetterIMP)method_getImplementation(
                        inputFrameMethod
                    );
                MFRectGetterIMP storedFrameIMP =
                    (MFRectGetterIMP)method_getImplementation(
                        storedFrameMethod
                    );
                MFObjectGetterIMP inputDisplayIMP =
                    (MFObjectGetterIMP)method_getImplementation(
                        inputDisplayMethod
                    );
                MFObjectGetterIMP storedDisplayIMP =
                    (MFObjectGetterIMP)method_getImplementation(
                        storedDisplayMethod
                    );
                inputSettingsFrame = inputFrameIMP(
                    inputSettings, frameSelector
                );
                storedSettingsFrame = storedFrameIMP(
                    storedSettings, frameSelector
                );
                inputDisplayConfiguration = inputDisplayIMP(
                    inputSettings, displaySelector
                );
                storedDisplayConfiguration = storedDisplayIMP(
                    storedSettings, displaySelector
                );
            }
            inputTransitionActions = MFCallObjectGetterIfExact(
                applicationSceneTransitionContext,
                NSSelectorFromString(@"actions")
            );
            storedTransitionActions = MFCallObjectGetterIfExact(
                storedTransitionContext,
                NSSelectorFromString(@"actions")
            );
        } @catch (NSException *exception) {
            copyValidationException = exception;
        }

        BOOL initialized = retainedUpdateSceneTransaction != nil &&
            [retainedUpdateSceneTransaction
                isKindOfClass:updateTransactionClass];
        BOOL storedInputsPointerIdentityMatched =
            storedDefinition == updateSceneDefinition &&
            storedParameters == updateSceneParameters &&
            storedTransitionContext == applicationSceneTransitionContext;
        Class definitionClass = objc_lookUpClass("FBSSceneDefinition");
        Class parametersClass = objc_lookUpClass("FBSSceneParameters");
        BOOL storedSnapshotClassesMatch =
            definitionClass != Nil && parametersClass != Nil &&
            storedDefinition != nil &&
            [storedDefinition isKindOfClass:definitionClass] &&
            storedParameters != nil &&
            [storedParameters isKindOfClass:parametersClass] &&
            storedTransitionContext != nil &&
            [storedTransitionContext isKindOfClass:transitionContextClass];
        BOOL storedSnapshotsAreDistinct =
            storedDefinition != updateSceneDefinition &&
            storedParameters != updateSceneParameters &&
            storedTransitionContext != applicationSceneTransitionContext;
        BOOL definitionSnapshotValuesMatch =
            inputDefinitionIdentity != nil &&
            inputDefinitionIdentity == storedDefinitionIdentity &&
            inputDefinitionClientIdentity != nil &&
            inputDefinitionClientIdentity == storedDefinitionClientIdentity &&
            inputDefinitionSpecification != nil &&
            inputDefinitionSpecification == storedDefinitionSpecification;
        BOOL parametersSnapshotValuesMatch =
            settingsValueContractsReadable &&
            inputDisplayConfiguration != nil &&
            inputDisplayConfiguration == storedDisplayConfiguration &&
            CGRectEqualToRect(inputSettingsFrame, storedSettingsFrame);
        BOOL transitionContextSnapshotValuesMatch =
            object_getClass(storedTransitionContext) ==
                object_getClass(applicationSceneTransitionContext) &&
            inputTransitionActions == storedTransitionActions;
        BOOL storedCopyContractComplete =
            copyValidationException == nil &&
            storedSnapshotClassesMatch && storedSnapshotsAreDistinct &&
            definitionSnapshotValuesMatch &&
            parametersSnapshotValuesMatch &&
            transitionContextSnapshotValuesMatch;
        BOOL updateBeginEligible = completionRanOnMainThread &&
            initializerException == nil &&
            initialized && storedCopyContractComplete &&
            sceneAfterUpdateInitializer == nil;

        __block NSUInteger updateCompletionInvocationCount = 0;
        void (^updateCompletionBlock)(void) = [^{
            updateCompletionInvocationCount += 1;
            id sceneAtCompletion = nil;
            NSString *sceneIdentifierAtCompletion = @"unavailable";
            id sceneLookupManager = nil;
            id resolvedSceneAtCompletion = nil;
            id sceneSettingsAtCompletion = nil;
            id sceneClientSettingsAtCompletion = nil;
            id sceneParametersAtCompletion = nil;
            id sceneClientProcessAtCompletion = nil;
            id sceneLayerManagerAtCompletion = nil;
            id sceneLayersAtCompletion = nil;
            id presentationManagerAtCompletion = nil;
            BOOL sceneLegacy = NO;
            BOOL sceneLegacyReadable = NO;
            BOOL sceneForeground = NO;
            BOOL sceneForegroundReadable = NO;
            NSUInteger sceneLayerCount = 0;
            NSString *createPresenterTypes = @"unavailable";
            BOOL createPresenterContractComplete = NO;
            NSException *completionObservationException = nil;
            @try {
                sceneAtCompletion = MFCallObjectGetterIfExact(
                    sceneHandle,
                    NSSelectorFromString(MFSceneIfExistsSelector)
                );
                sceneIdentifierAtCompletion = MFStringGetterValueIfExact(
                    sceneAtCompletion,
                    NSSelectorFromString(@"identifier")
                );
                sceneLookupManager = MFCallObjectGetterIfExact(
                    (id)objc_lookUpClass("FBSceneManager"),
                    NSSelectorFromString(@"sharedInstance")
                );
                SEL sceneLookupSelector = NSSelectorFromString(
                    @"sceneWithIdentifier:"
                );
                Method sceneLookupMethod = sceneLookupManager == nil ? NULL :
                    class_getInstanceMethod(
                        object_getClass(sceneLookupManager),
                        sceneLookupSelector
                    );
                if (MFMethodHasTypes(
                        sceneLookupMethod,
                        MFExpectedOneObjectFactoryTypes)) {
                    MFObjectArgumentIMP sceneLookupIMP =
                        (MFObjectArgumentIMP)method_getImplementation(
                            sceneLookupMethod
                        );
                    if (sceneLookupIMP != NULL) {
                        resolvedSceneAtCompletion = sceneLookupIMP(
                            sceneLookupManager,
                            sceneLookupSelector,
                            sceneIdentifierAtCompletion
                        );
                    }
                }
                sceneLegacyReadable = MFCallBoolGetterIfExact(
                    sceneAtCompletion,
                    NSSelectorFromString(@"_isLegacy"),
                    &sceneLegacy
                );
                sceneSettingsAtCompletion = MFCallObjectGetterIfExact(
                    sceneAtCompletion,
                    NSSelectorFromString(@"settings")
                );
                sceneClientSettingsAtCompletion = MFCallObjectGetterIfExact(
                    sceneAtCompletion,
                    NSSelectorFromString(@"clientSettings")
                );
                sceneParametersAtCompletion = MFCallObjectGetterIfExact(
                    sceneAtCompletion,
                    NSSelectorFromString(@"parameters")
                );
                sceneClientProcessAtCompletion = MFCallObjectGetterIfExact(
                    sceneAtCompletion,
                    NSSelectorFromString(@"clientProcess")
                );
                sceneLayerManagerAtCompletion = MFCallObjectGetterIfExact(
                    sceneAtCompletion,
                    NSSelectorFromString(@"layerManager")
                );
                sceneLayersAtCompletion = MFCallObjectGetterIfExact(
                    sceneLayerManagerAtCompletion,
                    NSSelectorFromString(@"layers")
                );
                if ([sceneLayersAtCompletion
                        isKindOfClass:NSArray.class] ||
                    [sceneLayersAtCompletion isKindOfClass:NSSet.class]) {
                    sceneLayerCount = [sceneLayersAtCompletion count];
                }
                sceneForegroundReadable = MFCallBoolGetterIfExact(
                    sceneSettingsAtCompletion,
                    NSSelectorFromString(@"isForeground"),
                    &sceneForeground
                );
                presentationManagerAtCompletion = MFCallObjectGetterIfExact(
                    sceneAtCompletion,
                    NSSelectorFromString(@"uiPresentationManager")
                );
                Method createPresenterMethod =
                    presentationManagerAtCompletion == nil ? NULL :
                    class_getInstanceMethod(
                        object_getClass(presentationManagerAtCompletion),
                        NSSelectorFromString(
                            @"createPresenterWithIdentifier:"
                        )
                    );
                createPresenterTypes = MFTypesForMethod(
                    createPresenterMethod
                );
                createPresenterContractComplete = MFMethodHasTypes(
                    createPresenterMethod,
                    MFExpectedOneObjectFactoryTypes
                );
            } @catch (NSException *exception) {
                completionObservationException = exception;
            }

            NSString *targetScenePrefix = [NSString stringWithFormat:
                @"sceneID:%@-", MFWeChatBundleIdentifier
            ];
            BOOL sceneIdentifierMatchesTarget =
                [sceneIdentifierAtCompletion hasPrefix:targetScenePrefix];
            Class presentationManagerClass = objc_lookUpClass(
                "UIScenePresentationManager"
            );
            BOOL scenePresentationReadOnlyContractComplete =
                completionObservationException == nil &&
                sceneAtCompletion != nil &&
                sceneIdentifierMatchesTarget &&
                resolvedSceneAtCompletion == sceneAtCompletion &&
                sceneLegacyReadable && sceneLegacy &&
                presentationManagerClass != Nil &&
                [presentationManagerAtCompletion
                    isKindOfClass:presentationManagerClass] &&
                createPresenterContractComplete;

            NSDictionary<NSString *, id> *updateCompletionReport = nil;
            @synchronized(MFTrollOpenEntityInitializerObserver.class) {
                if (![completionGeneration
                        isEqualToString:MFCaptureGeneration]) {
                    return;
                }
                NSMutableDictionary<NSString *, id> *completionProbe =
                    [MFRequestFactoryProbe mutableCopy] ?:
                    [NSMutableDictionary dictionary];
                NSMutableDictionary<NSString *, id> *objects =
                    [completionProbe[@"objects"] mutableCopy] ?:
                    [NSMutableDictionary dictionary];
                objects[@"sceneAtUpdateTransactionCompletion"] =
                    MFArgumentSnapshotLocked(sceneAtCompletion);
                objects[@"sceneResolvedByIdentifierAtCompletion"] =
                    MFArgumentSnapshotLocked(resolvedSceneAtCompletion);
                objects[@"sceneLookupManagerAtCompletion"] =
                    MFArgumentSnapshotLocked(sceneLookupManager);
                objects[@"sceneSettingsAtCompletion"] =
                    MFArgumentSnapshotLocked(sceneSettingsAtCompletion);
                objects[@"sceneClientSettingsAtCompletion"] =
                    MFArgumentSnapshotLocked(sceneClientSettingsAtCompletion);
                objects[@"sceneParametersAtCompletion"] =
                    MFArgumentSnapshotLocked(sceneParametersAtCompletion);
                objects[@"sceneClientProcessAtCompletion"] =
                    MFArgumentSnapshotLocked(sceneClientProcessAtCompletion);
                objects[@"sceneLayerManagerAtCompletion"] =
                    MFArgumentSnapshotLocked(sceneLayerManagerAtCompletion);
                objects[@"sceneLayersAtCompletion"] =
                    MFArgumentSnapshotLocked(sceneLayersAtCompletion);
                objects[@"scenePresentationManagerAtCompletion"] =
                    MFArgumentSnapshotLocked(
                        presentationManagerAtCompletion
                    );
                completionProbe[@"objects"] = [objects copy];
                completionProbe[
                    @"updateSceneTransactionCompletionInvocationCount"] =
                    @(updateCompletionInvocationCount);
                completionProbe[
                    @"updateSceneTransactionCompletionRanOnMainThread"] =
                    @([NSThread isMainThread]);
                completionProbe[
                    @"sceneObservedAtUpdateTransactionCompletion"] =
                    @(sceneAtCompletion != nil);
                completionProbe[@"sceneIdentifierAtCompletion"] =
                    sceneIdentifierAtCompletion;
                completionProbe[@"sceneIdentifierMatchesTarget"] =
                    @(sceneIdentifierMatchesTarget);
                completionProbe[@"sceneResolvesByIdentifierToSameObject"] =
                    @(resolvedSceneAtCompletion == sceneAtCompletion);
                completionProbe[@"sceneLegacyReadableAtCompletion"] =
                    @(sceneLegacyReadable);
                completionProbe[@"sceneLegacyAtCompletion"] =
                    @(sceneLegacy);
                completionProbe[@"sceneForegroundReadableAtCompletion"] =
                    @(sceneForegroundReadable);
                completionProbe[@"sceneForegroundAtCompletion"] =
                    @(sceneForeground);
                completionProbe[@"sceneLayerCountAtCompletion"] =
                    @(sceneLayerCount);
                completionProbe[@"presentationManagerCreatePresenterTypes"] =
                    createPresenterTypes;
                completionProbe[
                    @"scenePresentationReadOnlyContractComplete"] =
                    @(scenePresentationReadOnlyContractComplete);
                completionProbe[@"callsCreatePresenter"] = @NO;
                if (completionObservationException != nil) {
                    completionProbe[@"exceptionName"] =
                        completionObservationException.name ?: @"unknown";
                    completionProbe[@"failureReason"] =
                        @"update-transaction-completion-observation-exception";
                    completionProbe[@"status"] =
                        @"update-transaction-completion-observation-exception";
                } else if (updateCompletionInvocationCount != 1) {
                    completionProbe[@"failureReason"] =
                        @"update-transaction-completion-invoked-more-than-once";
                    completionProbe[@"status"] =
                        @"blocked-duplicate-update-transaction-completion";
                } else if (scenePresentationReadOnlyContractComplete) {
                    completionProbe[@"status"] =
                        @"update-transaction-completed-scene-presentation-contract-validated";
                } else if (sceneAtCompletion != nil) {
                    completionProbe[@"failureReason"] =
                        @"scene-presentation-read-only-contract-incomplete";
                    completionProbe[@"status"] =
                        @"update-transaction-completed-scene-presentation-contract-incomplete";
                } else {
                    completionProbe[@"status"] =
                        @"update-transaction-completed-scene-not-yet-observed";
                }
                MFRequestFactoryProbe = [completionProbe copy];
                updateCompletionReport = MFReportSnapshotLocked(
                    completionProbe[@"status"]
                );
            }
            MFPersistReportSynchronously(updateCompletionReport);
        } copy];

        NSDictionary<NSString *, id> *completionReport = nil;
        @synchronized(MFTrollOpenEntityInitializerObserver.class) {
            if (![completionGeneration isEqualToString:MFCaptureGeneration]) {
                return;
            }
            NSMutableDictionary<NSString *, id> *completionProbe =
                [MFRequestFactoryProbe mutableCopy] ?:
                [NSMutableDictionary dictionary];
            NSMutableDictionary<NSString *, id> *objects =
                [completionProbe[@"objects"] mutableCopy] ?:
                [NSMutableDictionary dictionary];
            objects[@"updateSceneTransaction"] =
                MFArgumentSnapshotLocked(retainedUpdateSceneTransaction);
            objects[@"updateTransactionStoredDefinition"] =
                MFArgumentSnapshotLocked(storedDefinition);
            objects[@"updateTransactionStoredParameters"] =
                MFArgumentSnapshotLocked(storedParameters);
            objects[@"updateTransactionStoredTransitionContext"] =
                MFArgumentSnapshotLocked(storedTransitionContext);
            objects[@"updateTransactionInputDefinitionIdentity"] =
                MFArgumentSnapshotLocked(inputDefinitionIdentity);
            objects[@"updateTransactionStoredDefinitionIdentity"] =
                MFArgumentSnapshotLocked(storedDefinitionIdentity);
            objects[@"updateTransactionInputDefinitionClientIdentity"] =
                MFArgumentSnapshotLocked(inputDefinitionClientIdentity);
            objects[@"updateTransactionStoredDefinitionClientIdentity"] =
                MFArgumentSnapshotLocked(storedDefinitionClientIdentity);
            objects[@"updateTransactionInputDefinitionSpecification"] =
                MFArgumentSnapshotLocked(inputDefinitionSpecification);
            objects[@"updateTransactionStoredDefinitionSpecification"] =
                MFArgumentSnapshotLocked(storedDefinitionSpecification);
            objects[@"updateTransactionInputSettings"] =
                MFArgumentSnapshotLocked(inputSettings);
            objects[@"updateTransactionStoredSettings"] =
                MFArgumentSnapshotLocked(storedSettings);
            objects[@"updateTransactionInputDisplayConfiguration"] =
                MFArgumentSnapshotLocked(inputDisplayConfiguration);
            objects[@"updateTransactionStoredDisplayConfiguration"] =
                MFArgumentSnapshotLocked(storedDisplayConfiguration);
            objects[@"updateTransactionInputActions"] =
                MFArgumentSnapshotLocked(inputTransitionActions);
            objects[@"updateTransactionStoredActions"] =
                MFArgumentSnapshotLocked(storedTransitionActions);
            objects[@"sceneAfterUpdateTransactionInitializer"] =
                MFArgumentSnapshotLocked(sceneAfterUpdateInitializer);
            completionProbe[@"objects"] = [objects copy];
            completionProbe[@"updateSceneTransactionInitialized"] =
                @(initialized);
            completionProbe[@"updateSceneTransactionInitializerReturnedNormally"] =
                @(initializerException == nil);
            completionProbe[
                @"updateSceneTransactionStoredInputsPointerIdentityMatched"] =
                @(storedInputsPointerIdentityMatched);
            completionProbe[
                @"updateSceneTransactionStoredCopyContractComplete"] =
                @(storedCopyContractComplete);
            completionProbe[
                @"updateSceneTransactionDefinitionSnapshotValuesMatch"] =
                @(definitionSnapshotValuesMatch);
            completionProbe[
                @"updateSceneTransactionParametersSnapshotValuesMatch"] =
                @(parametersSnapshotValuesMatch);
            completionProbe[
                @"updateSceneTransactionTransitionContextSnapshotValuesMatch"] =
                @(transitionContextSnapshotValuesMatch);
            completionProbe[@"updateSceneTransactionStoredSnapshotClassesMatch"] =
                @(storedSnapshotClassesMatch);
            completionProbe[@"updateSceneTransactionStoredSnapshotsAreDistinct"] =
                @(storedSnapshotsAreDistinct);
            completionProbe[@"updateSceneTransactionInputSettingsFrame"] =
                NSStringFromCGRect(inputSettingsFrame);
            completionProbe[@"updateSceneTransactionStoredSettingsFrame"] =
                NSStringFromCGRect(storedSettingsFrame);
            completionProbe[@"updateSceneTransactionCompletionBlockInstalled"] =
                @NO;
            completionProbe[
                @"updateSceneTransactionCompletionInvocationCount"] = @0;
            completionProbe[
                @"updateSceneTransactionCompletionRanOnMainThread"] = @NO;
            completionProbe[
                @"updateSceneTransactionBeginReturnedNormally"] = @NO;
            completionProbe[
                @"sceneObservedAtUpdateTransactionCompletion"] = @NO;
            completionProbe[
                @"sceneObservedImmediatelyAfterUpdateTransactionBegin"] = @NO;
            completionProbe[@"callsUpdateSceneTransactionBegin"] = @NO;
            completionProbe[@"sceneCreatedByUpdateTransactionInitializer"] =
                @(sceneAfterUpdateInitializer != nil);
            if (initializerException != nil) {
                completionProbe[@"exceptionName"] =
                    initializerException.name ?: @"unknown";
                completionProbe[@"failureReason"] =
                    @"update-scene-transaction-initializer-objective-c-exception";
                completionProbe[@"status"] =
                    @"update-scene-transaction-initializer-exception";
            } else if (copyValidationException != nil) {
                completionProbe[@"exceptionName"] =
                    copyValidationException.name ?: @"unknown";
                completionProbe[@"failureReason"] =
                    @"update-scene-transaction-copy-validation-exception";
                completionProbe[@"status"] =
                    @"update-scene-transaction-copy-validation-exception";
            } else if (!initialized || !storedCopyContractComplete) {
                completionProbe[@"failureReason"] = initialized ?
                    @"update-scene-transaction-stored-copy-contract-mismatch" :
                    @"update-scene-transaction-initializer-return-mismatch";
                completionProbe[@"status"] =
                    @"update-scene-transaction-initializer-contract-failed";
            } else if (sceneAfterUpdateInitializer != nil) {
                completionProbe[@"failureReason"] =
                    @"update-scene-transaction-initializer-created-scene";
                completionProbe[@"status"] =
                    @"unexpected-scene-after-update-transaction-initializer";
            } else if (!completionRanOnMainThread) {
                completionProbe[@"failureReason"] =
                    @"launch-transaction-completion-not-on-main-thread";
                completionProbe[@"status"] =
                    @"blocked-update-transaction-begin-off-main-thread";
            } else {
                completionProbe[@"status"] =
                    @"about-to-install-update-transaction-completion";
                MFActiveUpdateSceneTransaction =
                    retainedUpdateSceneTransaction;
            }
            MFRequestFactoryProbe = [completionProbe copy];
            completionReport = MFReportSnapshotLocked(
                completionProbe[@"status"]
            );
        }
        MFPersistReportSynchronously(completionReport);

        if (!updateBeginEligible || updateCompletionBlock == nil) {
            return;
        }

        NSException *completionInstallException = nil;
        @try {
            updateCompletionIMP(
                retainedUpdateSceneTransaction,
                launchCompletionSelector,
                updateCompletionBlock
            );
        } @catch (NSException *exception) {
            completionInstallException = exception;
        }

        NSDictionary<NSString *, id> *beforeUpdateBeginReport = nil;
        BOOL shouldBeginUpdateTransaction = NO;
        @synchronized(MFTrollOpenEntityInitializerObserver.class) {
            if (![completionGeneration isEqualToString:MFCaptureGeneration]) {
                return;
            }
            NSMutableDictionary<NSString *, id> *completionProbe =
                [MFRequestFactoryProbe mutableCopy] ?:
                [NSMutableDictionary dictionary];
            if (completionInstallException != nil) {
                completionProbe[@"exceptionName"] =
                    completionInstallException.name ?: @"unknown";
                completionProbe[@"failureReason"] =
                    @"update-transaction-completion-install-exception";
                completionProbe[@"status"] =
                    @"update-transaction-completion-install-exception";
            } else if (MFUpdateSceneTransactionBeginIssued) {
                completionProbe[@"failureReason"] =
                    @"update-transaction-begin-already-issued";
                completionProbe[@"status"] =
                    @"blocked-duplicate-update-transaction-begin";
            } else {
                completionProbe[
                    @"updateSceneTransactionCompletionBlockInstalled"] =
                    @YES;
                completionProbe[@"callsUpdateSceneTransactionBegin"] = @YES;
                completionProbe[@"status"] =
                    @"about-to-begin-update-scene-transaction-once";
                MFUpdateSceneTransactionBeginIssued = YES;
                shouldBeginUpdateTransaction = YES;
            }
            MFRequestFactoryProbe = [completionProbe copy];
            beforeUpdateBeginReport = MFReportSnapshotLocked(
                completionProbe[@"status"]
            );
        }
        MFPersistReportSynchronously(beforeUpdateBeginReport);
        if (!shouldBeginUpdateTransaction) {
            return;
        }

        NSException *updateBeginException = nil;
        id sceneImmediatelyAfterUpdateBegin = nil;
        @try {
            updateBeginIMP(
                retainedUpdateSceneTransaction,
                publicBeginSelector
            );
            sceneImmediatelyAfterUpdateBegin = MFCallObjectGetterIfExact(
                sceneHandle,
                NSSelectorFromString(MFSceneIfExistsSelector)
            );
        } @catch (NSException *exception) {
            updateBeginException = exception;
        }

        NSDictionary<NSString *, id> *afterUpdateBeginReport = nil;
        @synchronized(MFTrollOpenEntityInitializerObserver.class) {
            if (![completionGeneration isEqualToString:MFCaptureGeneration]) {
                return;
            }
            NSMutableDictionary<NSString *, id> *completionProbe =
                [MFRequestFactoryProbe mutableCopy] ?:
                [NSMutableDictionary dictionary];
            NSMutableDictionary<NSString *, id> *objects =
                [completionProbe[@"objects"] mutableCopy] ?:
                [NSMutableDictionary dictionary];
            objects[@"sceneImmediatelyAfterUpdateTransactionBegin"] =
                MFArgumentSnapshotLocked(sceneImmediatelyAfterUpdateBegin);
            completionProbe[@"objects"] = [objects copy];
            completionProbe[
                @"sceneObservedImmediatelyAfterUpdateTransactionBegin"] =
                @(sceneImmediatelyAfterUpdateBegin != nil);
            completionProbe[
                @"updateSceneTransactionBeginReturnedNormally"] =
                @(updateBeginException == nil);
            if (updateBeginException != nil) {
                completionProbe[@"exceptionName"] =
                    updateBeginException.name ?: @"unknown";
                completionProbe[@"failureReason"] =
                    @"update-transaction-begin-objective-c-exception";
                completionProbe[@"status"] =
                    @"update-transaction-begin-exception";
            } else if ([completionProbe[
                    @"updateSceneTransactionCompletionInvocationCount"]
                        unsignedIntegerValue] == 1) {
                completionProbe[@"status"] =
                    @"update-transaction-begin-returned-completion-observed";
            } else {
                completionProbe[@"status"] =
                    @"update-transaction-begin-returned-completion-pending";
            }
            MFRequestFactoryProbe = [completionProbe copy];
            afterUpdateBeginReport = MFReportSnapshotLocked(
                completionProbe[@"status"]
            );
        }
        MFPersistReportSynchronously(afterUpdateBeginReport);
    } copy];
    if (launchCompletionBlock == nil) {
        probe[@"failureReason"] =
            @"launch-transaction-completion-block-allocation-failed";
        probe[@"status"] =
            @"failed-before-launch-transaction-completion-install";
        return;
    }

    providerProcessManager = processManagerSharedInstance;
    providerLaunchIMP = launchProcessIMP;

    NSDictionary<NSString *, id> *completionInstallCheckpoint = nil;
    @synchronized(MFTrollOpenEntityInitializerObserver.class) {
        probe[@"status"] =
            @"about-to-install-launch-transaction-completion-once";
        MFRequestFactoryProbe = [probe copy];
        completionInstallCheckpoint = MFReportSnapshotLocked(
            @"about-to-install-launch-transaction-completion-once"
        );
    }
    MFPersistReportSynchronously(completionInstallCheckpoint);
    @try {
        launchCompletionIMP(
            launchTransaction,
            launchCompletionSelector,
            launchCompletionBlock
        );
        probe[@"callsLaunchTransactionSetCompletionBlock"] = @YES;
        probe[@"launchTransactionCompletionBlockInstalled"] = @YES;
    } @catch (NSException *exception) {
        probe[@"exceptionName"] = exception.name ?: @"unknown";
        probe[@"failureReason"] =
            @"launch-transaction-completion-install-objective-c-exception";
        probe[@"status"] =
            @"launch-transaction-completion-install-exception";
        return;
    }

    NSDictionary<NSString *, id> *launchCheckpointReport = nil;
    NSString *launchGeneration = nil;
    @synchronized(MFTrollOpenEntityInitializerObserver.class) {
        if (MFTransactionBeginIssued) {
            probe[@"failureReason"] = @"transaction-begin-already-issued";
            probe[@"status"] = @"blocked-duplicate-transaction-begin";
        } else {
            MFTransactionBeginIssued = YES;
            launchGeneration = [MFCaptureGeneration copy];
            probe[@"transactionBeginCallArmed"] = @YES;
            probe[@"transactionBeginCallCount"] = @0;
            probe[@"launchCallCount"] = @0;
            probe[@"status"] =
                @"about-to-call-public-transaction-begin-once";
            MFRequestFactoryProbe = [probe copy];
            launchCheckpointReport = MFReportSnapshotLocked(
                @"about-to-call-public-transaction-begin-once"
            );
        }
    }
    if (launchCheckpointReport == nil || launchGeneration.length == 0) {
        return;
    }
    MFPersistReportSynchronously(launchCheckpointReport);

    id immediateProcess = nil;
    id immediateScene = nil;
    uintptr_t launchReturnRegister = 0;
    NSDictionary<NSString *, id> *launchReturnMemoryClassification = nil;
    @try {
        probe[@"callsTransactionBegin"] = @YES;
        probe[@"transactionBeginCallCount"] = @1;
        probe[@"modifiesScene"] = @YES;
        probe[@"safetyContract"] = @{
            @"classGetInstanceMethodUsed": @YES,
            @"globalClassEnumerationUsed": @NO,
            @"methodReplacementUsed": @NO,
            @"privateTransactionMethodUsed": @NO,
            @"publicTransactionBeginUsed": @YES,
            @"transitionExecutionUsed": @YES
        };
        publicBeginIMP(launchTransaction, publicBeginSelector);
        probe[@"transactionBeginReturnedNormally"] = @YES;

        launchReturnRegister = providerLaunchReturnRegister;
        launchReturnMemoryClassification = providerLaunchClassification;
        probe[@"providerInvocationCount"] = @(providerInvocationCount);
        probe[@"providerRanOnMainThread"] = @(providerRanOnMainThread);
        probe[@"providerLaunchCallCount"] = @(providerLaunchCallCount);
        probe[@"providerFailureReason"] = providerFailureReason ?: @"none";
        probe[@"callsProcessLaunch"] = @(providerLaunchCallCount == 1);
        probe[@"launchCallCount"] = @(providerLaunchCallCount);
        probe[@"launchCallReturnedNormally"] = @(
            providerLaunchCallCount == 1 &&
            providerLaunchReturnRegister != 0
        );
        probe[@"launchReturnMemoryClassification"] =
            launchReturnMemoryClassification ?: @{};
        probe[@"launchReturnClassContractResolved"] = @(
            [launchReturnMemoryClassification[
                @"matchesProcessExecutionContextClass"] boolValue]
        );
        probe[@"providerContractResolved"] = @(
            providerInvocationCount == 1 &&
            providerLaunchCallCount == 1 &&
            providerProducedExecutionContext != nil &&
            providerReturnedExecutionContext != nil &&
            [launchReturnMemoryClassification[
                @"matchesProcessExecutionContextClass"] boolValue]
        );
        immediateProcess = processForIdentityIMP(
            processManagerSharedInstance,
            processForIdentitySelector,
            processIdentity
        );
        immediateScene = MFCallObjectGetterIfExact(
            sceneHandle,
            NSSelectorFromString(MFSceneIfExistsSelector)
        );
    } @catch (NSException *exception) {
        probe[@"exceptionName"] = exception.name ?: @"unknown";
        probe[@"providerInvocationCount"] = @(providerInvocationCount);
        probe[@"providerLaunchCallCount"] = @(providerLaunchCallCount);
        probe[@"providerFailureReason"] = providerFailureReason ?: @"none";
        probe[@"failureReason"] =
            @"public-transaction-begin-objective-c-exception";
        probe[@"transactionBeginReturnedNormally"] = @NO;
        probe[@"status"] = @"public-transaction-begin-exception";
        NSDictionary<NSString *, id> *exceptionReport = nil;
        @synchronized(MFTrollOpenEntityInitializerObserver.class) {
            MFRequestFactoryProbe = [probe copy];
            exceptionReport = MFReportSnapshotLocked(
                @"completed-public-transaction-begin-exception"
            );
        }
        MFPersistReportSynchronously(exceptionReport);
        return;
    }

    NSMutableDictionary<NSString *, id> *knownLaunchObjects =
        [NSMutableDictionary dictionary];
    if (application != nil) {
        knownLaunchObjects[@"application"] = application;
    }
    if (applicationContext != nil) {
        knownLaunchObjects[@"applicationContext"] = applicationContext;
    }
    if (applicationSceneTransitionContext != nil) {
        knownLaunchObjects[@"applicationSceneTransitionContext"] =
            applicationSceneTransitionContext;
    }
    if (launchTransaction != nil) {
        knownLaunchObjects[@"launchTransaction"] = launchTransaction;
    }
    if (mainDisplaySceneManager != nil) {
        knownLaunchObjects[@"mainDisplaySceneManager"] =
            mainDisplaySceneManager;
    }
    if (processExecutionContext != nil) {
        knownLaunchObjects[@"processExecutionContext"] =
            processExecutionContext;
    }
    if (providerProducedExecutionContext != nil) {
        knownLaunchObjects[@"providerProducedExecutionContext"] =
            providerProducedExecutionContext;
    }
    if (providerReturnedExecutionContext != nil) {
        knownLaunchObjects[@"providerReturnedExecutionContext"] =
            providerReturnedExecutionContext;
    }
    if (processIdentity != nil) {
        knownLaunchObjects[@"processIdentity"] = processIdentity;
    }
    if (processManagerSharedInstance != nil) {
        knownLaunchObjects[@"processManager"] =
            processManagerSharedInstance;
    }
    if (sceneEntity != nil) {
        knownLaunchObjects[@"sceneEntity"] = sceneEntity;
    }
    if (sceneHandle != nil) {
        knownLaunchObjects[@"sceneHandle"] = sceneHandle;
    }
    if (transitionParameters != nil) {
        knownLaunchObjects[@"transitionParameters"] = transitionParameters;
    }
    __block NSString *launchReturnKnownRole = nil;
    [knownLaunchObjects enumerateKeysAndObjectsUsingBlock:^(
        NSString *role,
        id object,
        BOOL *stop
    ) {
        if (launchReturnRegister ==
            (uintptr_t)(__bridge const void *)object) {
            launchReturnKnownRole = role;
            *stop = YES;
        }
    }];
    BOOL launchReturnCaptured = providerLaunchCallCount == 1;
    BOOL launchReturnWasNull = launchReturnCaptured &&
        launchReturnRegister == 0;
    BOOL launchReturnMatchesKnownObject = launchReturnKnownRole != nil;
    probe[@"launchReturnRegisterCaptured"] = @(launchReturnCaptured);
    probe[@"launchReturnRegisterWasNull"] = @(launchReturnWasNull);
    probe[@"launchReturnRegisterMatchesKnownObject"] = @(
        launchReturnMatchesKnownObject
    );
    probe[@"launchReturnRegisterKnownRole"] = launchReturnKnownRole ?:
        (launchReturnWasNull ? @"nil" : @"unmatched-nonnull");
    probe[@"launchReturnRegisterPolicy"] =
        @"schema26 validated class before bridging x0 to the provider return object; no selector sent to raw x0";

    @synchronized(MFTrollOpenEntityInitializerObserver.class) {
        NSDictionary<NSString *, id> *concurrentProbe =
            MFRequestFactoryProbe ?: @{};
        NSArray<NSString *> *completionOwnedKeys = @[
            @"callsUpdateSceneTransactionBegin",
            @"callsUpdateSceneTransactionInitializer",
            @"launchTransactionCompletionInvocationCount",
            @"launchTransactionCompletionRanOnMainThread",
            @"sceneCreatedByUpdateTransactionInitializer",
            @"updateSceneTransactionCompletionBlockInstalled",
            @"updateSceneTransactionCompletionInvocationCount",
            @"updateSceneTransactionCompletionRanOnMainThread",
            @"updateSceneTransactionBeginReturnedNormally",
            @"updateSceneTransactionDefinitionSnapshotValuesMatch",
            @"updateSceneTransactionInitialized",
            @"updateSceneTransactionInputSettingsFrame",
            @"updateSceneTransactionInitializerReturnedNormally",
            @"updateSceneTransactionParametersSnapshotValuesMatch",
            @"updateSceneTransactionStoredCopyContractComplete",
            @"updateSceneTransactionStoredInputsPointerIdentityMatched",
            @"updateSceneTransactionStoredSettingsFrame",
            @"updateSceneTransactionStoredSnapshotClassesMatch",
            @"updateSceneTransactionStoredSnapshotsAreDistinct",
            @"updateSceneTransactionTransitionContextSnapshotValuesMatch",
            @"sceneObservedAtUpdateTransactionCompletion",
            @"sceneObservedImmediatelyAfterUpdateTransactionBegin",
            @"sceneIdentifierAtCompletion",
            @"sceneIdentifierMatchesTarget",
            @"sceneResolvesByIdentifierToSameObject",
            @"sceneLegacyReadableAtCompletion",
            @"sceneLegacyAtCompletion",
            @"sceneForegroundReadableAtCompletion",
            @"sceneForegroundAtCompletion",
            @"sceneLayerCountAtCompletion",
            @"presentationManagerCreatePresenterTypes",
            @"scenePresentationReadOnlyContractComplete",
            @"callsCreatePresenter"
        ];
        for (NSString *key in completionOwnedKeys) {
            if (concurrentProbe[key] != nil) {
                probe[key] = concurrentProbe[key];
            }
        }
        if ([concurrentProbe[
                @"launchTransactionCompletionInvocationCount"]
                    unsignedIntegerValue] > 0) {
            if (concurrentProbe[@"exceptionName"] != nil) {
                probe[@"exceptionName"] = concurrentProbe[@"exceptionName"];
            }
            if (concurrentProbe[@"failureReason"] != nil) {
                probe[@"failureReason"] = concurrentProbe[@"failureReason"];
            }
        }
        NSMutableDictionary<NSString *, id> *objects =
            [concurrentProbe[@"objects"] mutableCopy] ?:
            [NSMutableDictionary dictionary];
        [objects addEntriesFromDictionary:probe[@"objects"] ?: @{}];
        objects[@"targetProcessImmediatelyAfterLaunch"] =
            MFArgumentSnapshotLocked(immediateProcess);
        objects[@"sceneImmediatelyAfterLaunch"] =
            MFArgumentSnapshotLocked(immediateScene);
        objects[@"providerProducedExecutionContext"] =
            MFArgumentSnapshotLocked(providerProducedExecutionContext);
        objects[@"providerReturnedExecutionContext"] =
            MFArgumentSnapshotLocked(providerReturnedExecutionContext);
        probe[@"objects"] = [objects copy];
        probe[@"processRegisteredImmediatelyAfterLaunch"] = @(
            immediateProcess != nil
        );
        probe[@"sceneObservedImmediatelyAfterLaunch"] = @(
            immediateScene != nil
        );
        probe[@"processLaunchObservationCompleted"] = @NO;
        probe[@"status"] =
            @"public-transaction-begin-returned-observation-pending";
        MFRequestFactoryProbe = [probe copy];
        launchCheckpointReport = MFReportSnapshotLocked(
            @"public-transaction-begin-returned-observation-pending"
        );
    }
    MFPersistReportSynchronously(launchCheckpointReport);
    MFScheduleProcessLaunchObservation(
        launchGeneration,
        processManagerSharedInstance,
        processIdentity,
        sceneHandle,
        launchTransaction,
        retainedUpdateSceneTransaction,
        processForIdentityIMP,
        processForIdentitySelector,
        launchReturnRegister
    );
}

static NSDictionary<NSString *, id> *MFRunRequestFactoryProbe(void) {
    NSDate *probeStartedAt = [NSDate date];
    CFAbsoluteTime probeStartTime = CFAbsoluteTimeGetCurrent();
    NSMutableDictionary<NSString *, id> *probe = [@{
        @"applicationSceneTransitionContextCreated": @NO,
        @"callsApplicationSceneTransitionContextHelper": @NO,
        @"callsDisplayConfiguration": @NO,
        @"callsEntityAddActions": @NO,
        @"callsExecuteTransitionRequest": @NO,
        @"callsFrontBoardSceneFactory": @NO,
        @"callsCreatePresenter": @NO,
        @"frontBoardSceneFactoryPolicy": @"one exact TrollOpen-equivalent factory call; a nil return is retained for the process-launch completion owner handoff",
        @"callsLaunchTransactionSetCompletionBlock": @NO,
        @"callsMainScreen": @NO,
        @"callsMainDisplaySceneManager": @NO,
        @"callsProcessLaunch": @NO,
        @"callsProcessExecutionContextHelper": @NO,
        @"callsProcessIdentityFactory": @NO,
        @"callsLaunchTransactionInitializer": @NO,
        @"callsProcessManagerSharedInstanceIfExists": @NO,
        @"callsProcessManagerSharedInstance": @NO,
        @"callsProcessForIdentity": @NO,
        @"callsRequestFactory": @NO,
        @"callsRequestTransition": @NO,
        @"callsSceneEntityInitializer": @NO,
        @"callsSharedInstanceIfExists": @NO,
        @"callsTransactionBegin": @NO,
        @"callsUpdateSceneTransactionBegin": @NO,
        @"callsUpdateSceneTransactionInitializer": @NO,
        @"callsTransitionParametersHelper": @NO,
        @"factoryOptions": @0,
        @"modifiesScene": @NO,
        @"requestCreated": @NO,
        @"runsOnMainThread": @([NSThread isMainThread]),
        @"safetyContract": @{
            @"classGetInstanceMethodUsed": @YES,
            @"globalClassEnumerationUsed": @NO,
            @"methodReplacementUsed": @NO,
            @"privateTransactionMethodUsed": @NO,
            @"publicTransactionBeginUsed": @YES,
            @"transitionExecutionUsed": @NO
        },
        @"selectorInvocationUsed": @YES,
        @"startedAt": probeStartedAt,
        @"status": @"resolving-runtime-contracts",
        @"processExecutionContextCreated": @NO,
        @"processIdentityCreated": @NO,
        @"launchTransactionCreated": @NO,
        @"launchOwnerCodeSurfaceCaptured": @NO,
        @"processManagerResolved": @NO,
        @"processManagerSingletonIdentityMatched": @NO,
        @"sceneDefinitionContractComplete": @NO,
        @"sceneFactoryObservationCompleted": @NO,
        @"sceneFactoryReturnedNormally": @NO,
        @"sceneFactoryReturnedNilAsObserved": @NO,
        @"sceneFactoryTransactionReturned": @NO,
        @"scenePresentationReadOnlyContractComplete": @NO,
        @"launchTransactionCompletionBlockInstalled": @NO,
        @"launchTransactionCompletionInvocationCount": @0,
        @"updateSceneTransactionCompletionBlockInstalled": @NO,
        @"updateSceneTransactionCompletionInvocationCount": @0,
        @"updateSceneTransactionCompletionRanOnMainThread": @NO,
        @"updateSceneTransactionBeginReturnedNormally": @NO,
        @"updateSceneTransactionInitialized": @NO,
        @"updateSceneTransactionStoredCopyContractComplete": @NO,
        @"updateSceneTransactionRuntimeContractComplete": @NO,
        @"targetProcessAlreadyRegistered": @NO,
        @"transitionParametersCreated": @NO
    } mutableCopy];

    Class workspaceClass = objc_lookUpClass("SBMainWorkspace");
    Class screenClass = objc_lookUpClass("UIScreen");
    SEL sharedInstanceSelector = NSSelectorFromString(
        MFSharedInstanceIfExistsSelector
    );
    SEL mainScreenSelector = NSSelectorFromString(MFMainScreenSelector);
    SEL displayConfigurationSelector = NSSelectorFromString(
        MFDisplayConfigurationSelector
    );
    SEL requestFactorySelector = NSSelectorFromString(
        MFCreateWorkspaceRequestSelector
    );
    Method sharedInstanceMethod = class_getClassMethod(
        workspaceClass,
        sharedInstanceSelector
    );
    Method mainScreenMethod = class_getClassMethod(
        screenClass,
        mainScreenSelector
    );
    Method displayConfigurationMethod = class_getInstanceMethod(
        screenClass,
        displayConfigurationSelector
    );
    Method requestFactoryMethod = class_getInstanceMethod(
        workspaceClass,
        requestFactorySelector
    );
    probe[@"classes"] = @{
        @"SBMainWorkspace": @(workspaceClass != Nil),
        @"UIScreen": @(screenClass != Nil)
    };
    probe[@"entryMethodTypes"] = @{
        MFSharedInstanceIfExistsSelector:
            MFTypesForMethod(sharedInstanceMethod),
        MFMainScreenSelector: MFTypesForMethod(mainScreenMethod),
        MFDisplayConfigurationSelector:
            MFTypesForMethod(displayConfigurationMethod),
        MFCreateWorkspaceRequestSelector:
            MFTypesForMethod(requestFactoryMethod)
    };

    BOOL entryContractsMatch = workspaceClass != Nil && screenClass != Nil &&
        MFMethodHasTypes(sharedInstanceMethod, MFExpectedObjectGetterTypes) &&
        MFMethodHasTypes(mainScreenMethod, MFExpectedObjectGetterTypes) &&
        MFMethodHasTypes(displayConfigurationMethod,
                         MFExpectedObjectGetterTypes) &&
        MFMethodHasTypes(requestFactoryMethod,
                         MFExpectedRequestFactoryTypes);
    probe[@"entryTypeContractsMatched"] = @(entryContractsMatch);
    if (!entryContractsMatch) {
        probe[@"failureReason"] = @"request-factory-entry-contract-mismatch";
        probe[@"finishedAt"] = [NSDate date];
        probe[@"probeDurationMilliseconds"] = @(
            (CFAbsoluteTimeGetCurrent() - probeStartTime) * 1000.0
        );
        probe[@"status"] = @"failed-before-selector-invocation";
        return [probe copy];
    }

    MFObjectGetterIMP sharedInstanceIMP =
        (MFObjectGetterIMP)method_getImplementation(sharedInstanceMethod);
    MFObjectGetterIMP mainScreenIMP =
        (MFObjectGetterIMP)method_getImplementation(mainScreenMethod);
    MFObjectGetterIMP displayConfigurationIMP =
        (MFObjectGetterIMP)method_getImplementation(displayConfigurationMethod);
    MFObjectUnsignedLongLongObjectIMP requestFactoryIMP =
        (MFObjectUnsignedLongLongObjectIMP)method_getImplementation(
            requestFactoryMethod
        );
    if (sharedInstanceIMP == NULL || mainScreenIMP == NULL ||
        displayConfigurationIMP == NULL || requestFactoryIMP == NULL) {
        probe[@"failureReason"] = @"request-factory-entry-imp-unavailable";
        probe[@"finishedAt"] = [NSDate date];
        probe[@"probeDurationMilliseconds"] = @(
            (CFAbsoluteTimeGetCurrent() - probeStartTime) * 1000.0
        );
        probe[@"status"] = @"failed-before-selector-invocation";
        return [probe copy];
    }

    id workspace = nil;
    id screen = nil;
    id displayConfiguration = nil;
    id request = nil;
    @try {
        probe[@"callsSharedInstanceIfExists"] = @YES;
        workspace = sharedInstanceIMP(
            workspaceClass,
            sharedInstanceSelector
        );
        if (workspace == nil) {
            probe[@"failureReason"] = @"main-workspace-does-not-exist";
            probe[@"status"] = @"failed-before-request-factory";
        } else {
            probe[@"callsMainScreen"] = @YES;
            screen = mainScreenIMP(screenClass, mainScreenSelector);
            if (screen == nil) {
                probe[@"failureReason"] = @"main-screen-unavailable";
                probe[@"status"] = @"failed-before-request-factory";
            } else {
                probe[@"callsDisplayConfiguration"] = @YES;
                displayConfiguration = displayConfigurationIMP(
                    screen,
                    displayConfigurationSelector
                );
                if (displayConfiguration == nil) {
                    probe[@"failureReason"] =
                        @"main-screen-display-configuration-unavailable";
                    probe[@"status"] = @"failed-before-request-factory";
                } else {
                    probe[@"callsRequestFactory"] = @YES;
                    request = requestFactoryIMP(
                        workspace,
                        requestFactorySelector,
                        0,
                        displayConfiguration
                    );
                    probe[@"requestCreated"] = @(request != nil);
                    probe[@"status"] = request == nil ?
                        @"request-factory-returned-nil" :
                        @"request-created-not-executed";
                }
            }
        }
    } @catch (NSException *exception) {
        probe[@"exceptionName"] = exception.name ?: @"unknown";
        probe[@"failureReason"] = @"objective-c-exception";
        probe[@"status"] = @"request-factory-exception";
    }

    SEL workspaceSelector = NSSelectorFromString(@"workspace");
    SEL requestDisplayConfigurationSelector = NSSelectorFromString(
        @"displayConfiguration"
    );
    SEL displayIdentitySelector = NSSelectorFromString(@"displayIdentity");
    SEL applicationContextSelector = NSSelectorFromString(@"applicationContext");
    SEL mainRequestSelector = NSSelectorFromString(
        @"isMainWorkspaceTransitionRequest"
    );
    Method requestWorkspaceMethod = request == nil ? NULL :
        class_getInstanceMethod(object_getClass(request), workspaceSelector);
    Method requestDisplayConfigurationMethod = request == nil ? NULL :
        class_getInstanceMethod(object_getClass(request),
                                requestDisplayConfigurationSelector);
    Method displayIdentityMethod = request == nil ? NULL :
        class_getInstanceMethod(object_getClass(request),
                                displayIdentitySelector);
    Method applicationContextMethod = request == nil ? NULL :
        class_getInstanceMethod(object_getClass(request),
                                applicationContextSelector);
    Method mainRequestMethod = request == nil ? NULL :
        class_getInstanceMethod(object_getClass(request), mainRequestSelector);
    probe[@"requestGetterTypes"] = @{
        @"applicationContext": MFTypesForMethod(applicationContextMethod),
        @"displayConfiguration":
            MFTypesForMethod(requestDisplayConfigurationMethod),
        @"displayIdentity": MFTypesForMethod(displayIdentityMethod),
        @"isMainWorkspaceTransitionRequest":
            MFTypesForMethod(mainRequestMethod),
        @"workspace": MFTypesForMethod(requestWorkspaceMethod)
    };

    id requestWorkspace = nil;
    id requestDisplayConfiguration = nil;
    id displayIdentity = nil;
    id applicationContext = nil;
    BOOL mainRequestGetterCalled = NO;
    BOOL isMainWorkspaceTransitionRequest = NO;
    if (request != nil) {
        @try {
            requestWorkspace = MFCallObjectGetterIfExact(
                request,
                workspaceSelector
            );
            requestDisplayConfiguration = MFCallObjectGetterIfExact(
                request,
                requestDisplayConfigurationSelector
            );
            displayIdentity = MFCallObjectGetterIfExact(
                request,
                displayIdentitySelector
            );
            applicationContext = MFCallObjectGetterIfExact(
                request,
                applicationContextSelector
            );
            if (MFMethodHasTypes(mainRequestMethod, MFExpectedBoolGetterTypes)) {
                MFBoolNoArgumentsIMP mainRequestIMP =
                    (MFBoolNoArgumentsIMP)method_getImplementation(
                        mainRequestMethod
                    );
                if (mainRequestIMP != NULL) {
                    mainRequestGetterCalled = YES;
                    isMainWorkspaceTransitionRequest = mainRequestIMP(
                        request,
                        mainRequestSelector
                    );
                }
            }
        } @catch (NSException *exception) {
            probe[@"exceptionName"] = exception.name ?: @"unknown";
            probe[@"failureReason"] = @"request-getter-objective-c-exception";
            probe[@"status"] = @"request-created-getter-exception";
        }
    }

    @synchronized(MFTrollOpenEntityInitializerObserver.class) {
        probe[@"objects"] = @{
            @"applicationContext":
                MFArgumentSnapshotLocked(applicationContext),
            @"displayConfiguration":
                MFArgumentSnapshotLocked(displayConfiguration),
            @"displayIdentity": MFArgumentSnapshotLocked(displayIdentity),
            @"request": MFArgumentSnapshotLocked(request),
            @"requestDisplayConfiguration":
                MFArgumentSnapshotLocked(requestDisplayConfiguration),
            @"requestWorkspace": MFArgumentSnapshotLocked(requestWorkspace),
            @"screen": MFArgumentSnapshotLocked(screen),
            @"workspace": MFArgumentSnapshotLocked(workspace)
        };
    }
    probe[@"applicationContextPopulated"] = @(applicationContext != nil);
    probe[@"isMainWorkspaceTransitionRequest"] =
        mainRequestGetterCalled ? @(isMainWorkspaceTransitionRequest) :
                                  @"not-called-abi-mismatch";
    probe[@"requestGetterContractsMatched"] = @{
        @"applicationContext": @(
            MFMethodHasTypes(applicationContextMethod,
                             MFExpectedObjectGetterTypes)),
        @"displayConfiguration": @(
            MFMethodHasTypes(requestDisplayConfigurationMethod,
                             MFExpectedObjectGetterTypes)),
        @"displayIdentity": @(
            MFMethodHasTypes(displayIdentityMethod,
                             MFExpectedObjectGetterTypes)),
        @"isMainWorkspaceTransitionRequest": @(
            MFMethodHasTypes(mainRequestMethod, MFExpectedBoolGetterTypes)),
        @"workspace": @(
            MFMethodHasTypes(requestWorkspaceMethod,
                             MFExpectedObjectGetterTypes))
    };
    probe[@"requestMatchesDisplayConfiguration"] = @(
        requestDisplayConfiguration != nil &&
        requestDisplayConfiguration == displayConfiguration
    );
    probe[@"requestMatchesWorkspace"] = @(
        requestWorkspace != nil && requestWorkspace == workspace
    );
    if ([probe[@"requestCreated"] boolValue] &&
        applicationContext != nil && displayIdentity != nil &&
        [probe[@"status"] isEqualToString:@"request-created-not-executed"]) {
        MFRunPrelaunchApplicationContextHelperProbe(
            probe,
            applicationContext,
            displayIdentity
        );
    }
    probe[@"finishedAt"] = [NSDate date];
    probe[@"probeDurationMilliseconds"] = @(
        (CFAbsoluteTimeGetCurrent() - probeStartTime) * 1000.0
    );
    return [probe copy];
}

static NSDictionary<NSString *, id> *MFReportSnapshotLocked(NSString *status) {
    NSTimeInterval remainingSeconds = 0.0;
    if (MFCaptureActive && MFCaptureDeadline != nil) {
        remainingSeconds = MAX(0.0, [MFCaptureDeadline timeIntervalSinceNow]);
    }
    BOOL reuseHooksInstalled = MFTrollOpenReuse242HookInstalled &&
                               MFTrollOpenReuse243HookInstalled;
    BOOL systemHooksInstalled = MFMainDisplaySceneManagerHookInstalled &&
                                MFExternalApplicationSceneHandlesHookInstalled &&
                                MFDisplayIdentityHookInstalled &&
                                MFSceneIfExistsHookInstalled &&
                                MFEntityInitializerHookInstalled;
    BOOL allProcessLaunchHooksInstalled = MFProcessIdentityHookInstalled &&
        MFProcessLaunchTransactionInitializerHookInstalled &&
        MFProcessLaunchTransactionBeginHookInstalled &&
        MFLaunchProcessHookInstalled &&
        MFWorkspaceHasOverrideHookInstalled &&
        MFWorkspaceOverrideHookInstalled;
    BOOL anyTriggerHookInstalled = MFProcessIdentityHookInstalled ||
        MFProcessLaunchTransactionInitializerHookInstalled ||
        MFProcessLaunchTransactionBeginHookInstalled ||
        MFLaunchProcessHookInstalled ||
        MFWorkspaceHasOverrideHookInstalled ||
        MFWorkspaceOverrideHookInstalled ||
        MFUIApplicationLaunchHookInstalled ||
        MFCreateSceneHookInstalled ||
        MFCreateSceneWithParametersHookInstalled;
    BOOL requestFactorySuccess = [MFRequestFactoryProbe[@"requestCreated"]
        boolValue];
    BOOL prelaunchContextSuccess = [MFRequestFactoryProbe[
        @"applicationSceneTransitionContextCreated"] boolValue];
    BOOL transitionParametersSuccess = [MFRequestFactoryProbe[
        @"transitionParametersCreated"] boolValue];
    BOOL processExecutionContextSuccess = [MFRequestFactoryProbe[
        @"processExecutionContextCreated"] boolValue];
    BOOL processIdentitySuccess = [MFRequestFactoryProbe[
        @"processIdentityCreated"] boolValue];
    BOOL launchTransactionSuccess = [MFRequestFactoryProbe[
            @"launchTransactionCreated"] boolValue] &&
        ![MFRequestFactoryProbe[
            @"providerInvokedDuringInitializer"] boolValue] &&
        ![MFRequestFactoryProbe[
            @"sceneCreatedByLaunchTransactionInitializer"] boolValue];
    BOOL processManagerReadOnlySuccess = [MFRequestFactoryProbe[
            @"processManagerResolved"] boolValue] &&
        [MFRequestFactoryProbe[
            @"processManagerSingletonIdentityMatched"] boolValue] &&
        ![MFRequestFactoryProbe[
            @"targetProcessAlreadyRegistered"] boolValue] &&
        ![MFRequestFactoryProbe[
            @"sceneCreatedByProcessManagerReadOnlyProbe"] boolValue];
    BOOL launchOwnerCodeSurfaceSuccess = [MFRequestFactoryProbe[
        @"launchOwnerCodeSurfaceCaptured"] boolValue];
    BOOL processLaunchObservationSuccess = [MFRequestFactoryProbe[
            @"callsProcessLaunch"] boolValue] &&
        [MFRequestFactoryProbe[@"launchCallReturnedNormally"] boolValue] &&
        [MFRequestFactoryProbe[
            @"processLaunchObservationCompleted"] boolValue] &&
        [MFRequestFactoryProbe[
            @"processRegisteredAfterLaunchDelay"] boolValue];
    BOOL transactionBeginIvarContractSuccess = [MFRequestFactoryProbe[
        @"transactionBeginIvarContractResolved"] boolValue];
    BOOL launchReturnClassContractResolved = [MFRequestFactoryProbe[
        @"launchReturnClassContractResolved"] boolValue];
    BOOL launchReturnRegisterCaptured = [MFRequestFactoryProbe[
        @"launchReturnRegisterCaptured"] boolValue];
    BOOL launchReturnRegisterClassified = launchReturnRegisterCaptured && (
        [MFRequestFactoryProbe[@"launchReturnRegisterWasNull"] boolValue] ||
        [MFRequestFactoryProbe[
            @"launchReturnRegisterMatchesKnownObject"] boolValue] ||
        launchReturnClassContractResolved
    );
    BOOL transactionBeginSuccess = [MFRequestFactoryProbe[
            @"callsTransactionBegin"] boolValue] &&
        [MFRequestFactoryProbe[
            @"transactionBeginReturnedNormally"] boolValue] &&
        [MFRequestFactoryProbe[@"providerContractResolved"] boolValue];
    BOOL sceneReadySuccess = [MFRequestFactoryProbe[
        @"sceneObservedAfterLaunchDelay"] boolValue];
    BOOL sceneDefinitionSuccess = [MFRequestFactoryProbe[
        @"sceneDefinitionContractComplete"] boolValue];
    BOOL sceneParametersFrameSuccess = [MFRequestFactoryProbe[
        @"sceneParametersFrameContractComplete"] boolValue];
    BOOL sceneParametersSettingsUpdateSuccess = [MFRequestFactoryProbe[
        @"sceneParametersSettingsUpdateContractComplete"] boolValue];
    BOOL sceneFactoryTransactionSuccess = [MFRequestFactoryProbe[
            @"callsFrontBoardSceneFactory"] boolValue] &&
        [MFRequestFactoryProbe[@"sceneFactoryReturnedNormally"] boolValue] &&
        [MFRequestFactoryProbe[@"sceneFactoryTransactionReturned"] boolValue];
    BOOL sceneFactoryObservationSuccess = [MFRequestFactoryProbe[
            @"sceneFactoryObservationCompleted"] boolValue] &&
        ![MFRequestFactoryProbe[@"sceneObservedAfterFactoryDelay"] boolValue];
    BOOL updateSceneTransactionRuntimeContractSuccess = [
        MFRequestFactoryProbe[
            @"updateSceneTransactionRuntimeContractComplete"] boolValue
    ];
    BOOL sceneFactoryNilObserved = [MFRequestFactoryProbe[
            @"callsFrontBoardSceneFactory"] boolValue] &&
        [MFRequestFactoryProbe[@"sceneFactoryReturnedNormally"] boolValue] &&
        [MFRequestFactoryProbe[@"sceneFactoryReturnedNilAsObserved"] boolValue];
    BOOL launchCompletionSuccess = [MFRequestFactoryProbe[
            @"callsLaunchTransactionSetCompletionBlock"] boolValue] &&
        [MFRequestFactoryProbe[
            @"launchTransactionCompletionBlockInstalled"] boolValue] &&
        [MFRequestFactoryProbe[
            @"launchTransactionCompletionInvocationCount"]
                unsignedIntegerValue] == 1;
    BOOL updateSceneTransactionInitializerSuccess = [MFRequestFactoryProbe[
            @"callsUpdateSceneTransactionInitializer"] boolValue] &&
        [MFRequestFactoryProbe[
            @"updateSceneTransactionInitialized"] boolValue] &&
        [MFRequestFactoryProbe[
            @"updateSceneTransactionInitializerReturnedNormally"] boolValue] &&
        [MFRequestFactoryProbe[
            @"updateSceneTransactionStoredCopyContractComplete"] boolValue] &&
        ![MFRequestFactoryProbe[
            @"sceneCreatedByUpdateTransactionInitializer"] boolValue];
    BOOL updateSceneTransactionCompletionSuccess = [MFRequestFactoryProbe[
            @"updateSceneTransactionCompletionBlockInstalled"] boolValue] &&
        [MFRequestFactoryProbe[
            @"updateSceneTransactionCompletionInvocationCount"]
                unsignedIntegerValue] == 1;
    BOOL updateSceneTransactionBeginSuccess = [MFRequestFactoryProbe[
            @"callsUpdateSceneTransactionBegin"] boolValue] &&
        [MFRequestFactoryProbe[
            @"updateSceneTransactionBeginReturnedNormally"] boolValue] &&
        updateSceneTransactionCompletionSuccess && sceneReadySuccess;
    BOOL scenePresentationReadOnlySuccess = [MFRequestFactoryProbe[
            @"scenePresentationReadOnlyContractComplete"] boolValue] &&
        ![MFRequestFactoryProbe[@"callsCreatePresenter"] boolValue];
    BOOL captureSuccess = sceneDefinitionSuccess &&
        sceneParametersFrameSuccess && sceneParametersSettingsUpdateSuccess &&
        sceneFactoryNilObserved &&
        updateSceneTransactionRuntimeContractSuccess &&
        transactionBeginSuccess && processLaunchObservationSuccess &&
        launchCompletionSuccess && updateSceneTransactionInitializerSuccess &&
        updateSceneTransactionBeginSuccess &&
        scenePresentationReadOnlySuccess;
    return @{
        @"callsFrontBoardSceneFactory": @(
            [MFRequestFactoryProbe[@"callsFrontBoardSceneFactory"] boolValue]),
        @"frontBoardSceneFactoryPolicy": @"one exact TrollOpen-equivalent factory call with validated inputs; nil is retained as the pre-completion intermediate result",
        @"callsLaunchTransactionSetCompletionBlock": @(
            [MFRequestFactoryProbe[
                @"callsLaunchTransactionSetCompletionBlock"] boolValue]),
        @"callsProcessLaunch": @(
            [MFRequestFactoryProbe[@"callsProcessLaunch"] boolValue]),
        @"callsProcessExecutionContextHelper": @(
            [MFRequestFactoryProbe[
                @"callsProcessExecutionContextHelper"] boolValue]),
        @"callsProcessIdentityFactory": @(
            [MFRequestFactoryProbe[
                @"callsProcessIdentityFactory"] boolValue]),
        @"callsLaunchTransactionInitializer": @(
            [MFRequestFactoryProbe[
                @"callsLaunchTransactionInitializer"] boolValue]),
        @"callsProcessManagerSharedInstanceIfExists": @(
            [MFRequestFactoryProbe[
                @"callsProcessManagerSharedInstanceIfExists"] boolValue]),
        @"callsProcessManagerSharedInstance": @(
            [MFRequestFactoryProbe[
                @"callsProcessManagerSharedInstance"] boolValue]),
        @"callsProcessForIdentity": @(
            [MFRequestFactoryProbe[@"callsProcessForIdentity"] boolValue]),
        @"callsTransactionBegin": @(
            [MFRequestFactoryProbe[@"callsTransactionBegin"] boolValue]),
        @"callsUpdateSceneTransactionBegin": @(
            [MFRequestFactoryProbe[
                @"callsUpdateSceneTransactionBegin"] boolValue]),
        @"callsUpdateSceneTransactionInitializer": @(
            [MFRequestFactoryProbe[
                @"callsUpdateSceneTransactionInitializer"] boolValue]),
        @"callsCreatePresenter": @(
            [MFRequestFactoryProbe[@"callsCreatePresenter"] boolValue]),
        @"callsApplicationSceneTransitionContextHelper": @(
            [MFRequestFactoryProbe[
                @"callsApplicationSceneTransitionContextHelper"] boolValue]),
        @"callsEntityAddActions": @NO,
        @"callsSceneEntityInitializer": @(
            [MFRequestFactoryProbe[@"callsSceneEntityInitializer"] boolValue]),
        @"callsTransitionParametersHelper": @(
            [MFRequestFactoryProbe[
                @"callsTransitionParametersHelper"] boolValue]),
        @"callsTransitionRequestFactory": @(
            [MFRequestFactoryProbe[@"callsRequestFactory"] boolValue]),
        @"capturedAt": [NSDate date],
        @"captureDurationSeconds": @(MFCaptureDurationSeconds),
        @"captureMode": @"cold-one-shot-trollopen-owner-handoff-through-begun-update-scene-transaction-to-read-only-presentation-manager-contract",
        @"captureSuccess": @(captureSuccess),
        @"events": [MFCaptureEvents copy] ?: @[],
        @"generation": MFCaptureGeneration ?: @"unavailable",
        @"finalReportMirrorPath": MFFinalReportMirrorPath,
        @"hookLifetime": @"schema37-active-probe-installs-no-observation-hooks",
        @"hooksInstalled": @(reuseHooksInstalled && systemHooksInstalled),
        @"initializerCaptureSuccess": @(MFInitializerEventCount > 0),
        @"initializerEventCount": @(MFInitializerEventCount),
        @"initializerHookInstalled": @(MFEntityInitializerHookInstalled),
        @"initializerOwnerContractComplete": @YES,
        @"initializerObservationPolicy": @"disabled-for-schema37-active-probe",
        @"mainDisplayOwner": @{
            @"status": @"observation-hooks-disabled-see-launch-owner-code-surface-probe",
            @"lastObservedDisplayIdentity": @{
                @"class": MFLastObservedDisplayIdentityClass ?: @"nil",
                @"token": MFTokenForPointerLocked(
                    MFLastObservedDisplayIdentityPointer
                )
            },
            @"lastObservedManager": @{
                @"class": MFLastObservedMainDisplayManagerClass ?: @"nil",
                @"token": MFTokenForPointerLocked(
                    MFLastObservedMainDisplayManagerPointer
                )
            }
        },
        @"maximumAcquisitionEventCount": @(MFMaximumAcquisitionEventCount),
        @"maximumInitializerEventCount": @(MFMaximumInitializerEventCount),
        @"maximumTriggerEventCount": @(MFMaximumProcessLaunchEventCount),
        @"maximumReuseBranchEventCount": @(MFMaximumReuseBranchEventCount),
        @"modifiesScene": @(
            [MFRequestFactoryProbe[@"modifiesScene"] boolValue]),
        @"executesTransitionRequest": @NO,
        @"observerEnabled": @NO,
        @"observerForwardsOriginalCalls": @NO,
        @"ownerContractComplete": @(sceneDefinitionSuccess &&
                                      sceneFactoryNilObserved &&
                                      transactionBeginSuccess &&
                                      launchCompletionSuccess &&
                                      updateSceneTransactionInitializerSuccess &&
                                      updateSceneTransactionBeginSuccess &&
                                      scenePresentationReadOnlySuccess),
        @"packageVersion": @"0.7.41",
        @"performsMainDisplayOwnerLookup": @(
            [MFRequestFactoryProbe[@"callsMainDisplaySceneManager"] boolValue]),
        @"processIdentifier": @(NSProcessInfo.processInfo.processIdentifier),
        @"remainingSeconds": @(remainingSeconds),
        @"reportSchemaVersion": @37,
        @"prelaunchApplicationContextHelperContractComplete": @(
            prelaunchContextSuccess),
        @"transitionParametersHelperContractComplete": @(
            transitionParametersSuccess),
        @"processExecutionContextHelperContractComplete": @(
            processExecutionContextSuccess),
        @"processIdentityFactoryContractComplete": @(
            processIdentitySuccess),
        @"launchTransactionInitializerContractComplete": @(
            launchTransactionSuccess),
        @"processManagerOwnerStateReadOnlyContractComplete": @(
            processManagerReadOnlySuccess),
        @"launchOwnerCodeSurfaceReadOnlyContractComplete": @(
            launchOwnerCodeSurfaceSuccess),
        @"transactionBeginIvarContractComplete": @(
            transactionBeginIvarContractSuccess),
        @"launchReturnClassContractComplete": @(
            launchReturnClassContractResolved),
        @"processManagerLaunchOneShotContractComplete": @(
            processLaunchObservationSuccess),
        @"launchReturnRegisterCaptureComplete": @(
            launchReturnRegisterCaptured),
        @"launchReturnRegisterClassificationComplete": @(
            launchReturnRegisterClassified),
        @"transactionOwnerBeginContractComplete": @(
            transactionBeginSuccess),
        @"sceneReadyOwnerContractComplete": @(sceneReadySuccess),
        @"sceneDefinitionContractComplete": @(sceneDefinitionSuccess),
        @"sceneParametersFrameContractComplete": @(
            sceneParametersFrameSuccess),
        @"sceneParametersSettingsFrameContractComplete": @(
            [MFRequestFactoryProbe[
                @"sceneParametersSettingsFrameContractComplete"] boolValue]),
        @"sceneParametersDisplayConfigurationContractComplete": @(
            [MFRequestFactoryProbe[
                @"sceneParametersDisplayConfigurationContractComplete"]
                    boolValue]),
        @"sceneParametersSettingsUpdateContractComplete": @(
            sceneParametersSettingsUpdateSuccess),
        @"sceneFactoryTransactionContractComplete": @(
            sceneFactoryTransactionSuccess),
        @"sceneFactoryNoBeginObservationContractComplete": @(
            sceneFactoryObservationSuccess),
        @"updateSceneTransactionRuntimeContractComplete": @(
            updateSceneTransactionRuntimeContractSuccess),
        @"updateSceneTransactionInitializerContractComplete": @(
            updateSceneTransactionInitializerSuccess),
        @"updateSceneTransactionCompletionContractComplete": @(
            updateSceneTransactionCompletionSuccess),
        @"updateSceneTransactionBeginContractComplete": @(
            updateSceneTransactionBeginSuccess),
        @"scenePresentationReadOnlyContractComplete": @(
            scenePresentationReadOnlySuccess),
        @"workspaceRequestFactoryContractComplete": @(requestFactorySuccess),
        @"reuseBranchCaptureSuccess": @(MFTrollOpenReuseBranchEventCount > 0),
        @"startedAt": MFCaptureStartedAt ?: [NSDate date],
        @"status": status ?: @"unknown",
        @"trigger": @"settings-button-after-springboard-ready",
        @"executionContextProviderContract": @{
            @"contractComplete": @(
                [MFRequestFactoryProbe[@"providerContractResolved"]
                    boolValue]),
            @"blockSignature": @"@8@?0",
            @"blockTakesArguments": @NO,
            @"blockReturnsObject": @YES,
            @"captureSource": @"TrollOpenJB-1.3.7-arm64e-static-block-descriptor-0x1521e0",
            @"invokeAddress": @"TrollOpenJB+0x105200",
            @"callSequence": @[
                MFCreateProcessExecutionContextSelector,
                MFLaunchProcessSelector
            ],
            @"capturedObjectRoles": @[
                @"pre-launch-scene-handle-helper-receiver",
                @"transient-transition-context-applicationContext",
                @"scene-entity",
                @"FBProcessManager-shared-instance"
            ],
            @"schema11ConfirmedMethodOwners": @{
                MFCreateApplicationSceneTransitionContextSelector:
                    @"SBApplicationSceneHandle",
                MFCreateParametersFromTransitionContextSelector:
                    @"SBApplicationSceneHandle",
                MFCreateProcessExecutionContextSelector:
                    @"SBApplicationSceneHandle",
                @"applicationContext": @"SBWorkspaceTransitionRequest"
            },
            @"schema12ConfirmedTypeGraph": @{
                @"SBApplicationSceneHandle": @"SBSceneHandle -> NSObject",
                @"SBDeviceApplicationSceneHandle":
                    @"SBApplicationSceneHandle -> SBSceneHandle -> NSObject",
                @"SBWorkspaceApplicationSceneTransitionContext":
                    @"SBWorkspaceTransitionContext -> NSObject",
                @"SBWorkspaceTransitionRequest": @"NSObject"
            },
            @"schema13ConfirmedRequestFactory": @{
                @"directOwners": @[@"SBWorkspace", @"SBMainWorkspace"],
                @"factorySelector": MFCreateWorkspaceRequestSelector,
                @"factoryTypes": MFExpectedRequestFactoryTypes,
                @"processLaunchTransactionInitializerTypes":
                    @"@32@0:8@16@?24",
                @"workspaceSingletonSelector":
                    MFSharedInstanceIfExistsSelector
            },
            @"schema14ConfirmedRequestFactoryResult": @{
                @"applicationContextClass":
                    @"SBWorkspaceApplicationSceneTransitionContext",
                @"displayIdentityMatchesMainDisplayOwner": @YES,
                @"requestClass": @"SBMainWorkspaceTransitionRequest",
                @"requestFactoryDurationMilliseconds": @0.193,
                @"requestMatchesDisplayConfiguration": @YES,
                @"requestMatchesWorkspace": @YES
            },
            @"schema15ConfirmedApplicationSceneContextResult": @{
                @"applicationSceneTransitionContextClass":
                    @"UIApplicationSceneTransitionContext",
                @"helperTypes": MFExpectedTwoObjectFactoryTypes,
                @"sceneCreatedByHelper": @NO,
                @"transitionActionsAvailable": @NO
            },
            @"schema16ConfirmedTransitionParametersResult": @{
                @"helperTypes": MFExpectedTwoObjectFactoryTypes,
                @"sceneCreatedByHelper": @NO,
                @"transitionParametersClass":
                    @"FBSMutableSceneParameters"
            },
            @"schema17ConfirmedProcessExecutionContextResult": @{
                @"helperTypes": MFExpectedTwoObjectFactoryTypes,
                @"processExecutionContextClass":
                    @"FBMutableProcessExecutionContext",
                @"sceneCreatedByHelper": @NO
            },
            @"schema18ConfirmedProcessIdentityResult": @{
                @"factoryTypes": MFExpectedOneObjectFactoryTypes,
                @"processIdentityClass":
                    @"RBSEmbeddedAppProcessIdentity",
                @"sceneCreatedByFactory": @NO
            },
            @"schema19ConfirmedLaunchTransactionInitializerResult": @{
                @"initializerTypes":
                    MFExpectedLaunchTransactionInitializerTypes,
                @"launchTransactionClass":
                    @"FBApplicationProcessLaunchTransaction",
                @"providerInvokedDuringInitializer": @NO,
                @"sceneCreatedByInitializer": @NO
            },
            @"schema20ConfirmedProcessManagerOwnerStateResult": @{
                @"processManagerClass": @"FBProcessManager",
                @"processManagerSingletonIdentityMatched": @YES,
                @"targetProcessAlreadyRegistered": @NO,
                @"sceneCreatedByReadOnlyProbe": @NO
            },
            @"prelaunchTransitionContextProbe":
                MFRequestFactoryProbe ?: @{},
            @"staticConstructionEvidence": @{
                @"helperReceiver": @{
                    @"confirmedDirectMethodOwner": @"SBApplicationSceneHandle",
                    @"observedEntityHandleSubclass":
                        @"SBDeviceApplicationSceneHandle",
                    @"providerCaptureOffset": @"block+0x20"
                },
                @"applicationContext": @{
                    @"confirmedDirectMethodOwner":
                        @"SBWorkspaceTransitionRequest",
                    @"getterCall": @"TrollOpenJB+0xfbd7c",
                    @"providerCaptureOffset": @"block+0x28"
                },
                @"requestUsage": @{
                    @"applicationActivationFactoryReferenced": @NO,
                    @"executeTransitionRequestReferenced": @NO,
                    @"genericRequestFactoriesReferenced": @YES,
                    @"requestTransitionBuilderReferenced": @NO,
                    @"role": @"application-context-construction"
                },
                @"screenSequence": @{
                    @"evidenceLevel": @"selectors-and-class-reference-only",
                    @"selectors": @[@"mainScreen", @"settings",
                                     @"sceneIdentifier", @"mutableCopy"],
                    @"warning": @"register lifetime does not yet prove that any screen-derived object is the block helper receiver"
                },
                @"preProviderCalls": @[
                    @"TrollOpenJB+0xfbd9c _createApplicationSceneTransitionContextFromContext:entity:",
                    @"TrollOpenJB+0xfbde0 _createParametersFromTransitionContext:entity:"
                ],
                @"providerCalls": @[
                    @"TrollOpenJB+0x105590 _createProcessExecutionContextFromContext:entity:",
                    @"TrollOpenJB+0x1055a8 launchProcessWithContext:"
                ],
                @"transactionOwnerCalls": @[
                    @"TrollOpenJB+0xfc954 initWithProcessIdentity:executionContextProvider:",
                    @"TrollOpenJB+0xfcae0 initWithProcessIdentity:executionContextProvider:",
                    @"TrollOpenJB+0xfd2e0 begin"
                ]
            },
            @"remainingUnknowns": @[
                @"nonempty application scene transition actions transfer contract",
                @"Scene-ready completion and host attachment contract",
                @"system-owner close responsibility"
            ],
            @"systemMethodReplacementUsed": @NO
        },
        @"trollOpenTriggerChain": @{
            @"eventCount": @(MFProcessLaunchEventCount),
            @"hookFailureReason": MFProcessLaunchHookFailureReason ?: @"none",
            @"hookPolicy": @"surface-inspection-only; no-system-method-replacement",
            @"allLegacyCandidateHooksInstalled": @(
                allProcessLaunchHooksInstalled),
            @"anyHookInstalled": @(anyTriggerHookInstalled),
            @"contractComplete": @NO,
            @"processIdentity": @{
                @"classAvailable": @(MFProcessIdentityClassAvailable),
                @"hookInstalled": @(MFProcessIdentityHookInstalled),
                @"selector": MFProcessIdentitySelector,
                @"types": MFObservedProcessIdentityTypes ?: @"unavailable"
            },
            @"transactionInitializer": @{
                @"classAvailable": @(
                    MFProcessLaunchTransactionClassAvailable),
                @"hookInstalled": @(
                    MFProcessLaunchTransactionInitializerHookInstalled),
                @"selector": MFProcessLaunchTransactionInitializerSelector,
                @"types": MFObservedProcessLaunchTransactionInitializerTypes ?:
                    @"unavailable"
            },
            @"transactionBegin": @{
                @"classAvailable": @(
                    MFProcessLaunchTransactionClassAvailable),
                @"hookInstalled": @(MFProcessLaunchTransactionBeginHookInstalled),
                @"selector": MFTransactionBeginSelector,
                @"types": MFObservedProcessLaunchTransactionBeginTypes ?:
                    @"unavailable"
            },
            @"processManagerLaunch": @{
                @"classAvailable": @(MFProcessManagerClassAvailable),
                @"hookInstalled": @(MFLaunchProcessHookInstalled),
                @"selector": MFLaunchProcessSelector,
                @"types": MFObservedLaunchProcessTypes ?: @"unavailable"
            },
            @"workspaceHasOverride": @{
                @"classAvailable": @(MFWorkspaceHookClassAvailable),
                @"hookClass": MFObservedWorkspaceHookClass ?: @"unavailable",
                @"hookInstalled": @(MFWorkspaceHasOverrideHookInstalled),
                @"selector": MFWorkspaceHasOverrideSelector,
                @"types": MFObservedWorkspaceHasOverrideTypes ?: @"unavailable"
            },
            @"workspaceOverrideEntity": @{
                @"classAvailable": @(MFWorkspaceHookClassAvailable),
                @"hookClass": MFObservedWorkspaceHookClass ?: @"unavailable",
                @"hookInstalled": @(MFWorkspaceOverrideHookInstalled),
                @"selector": MFWorkspaceOverrideSelector,
                @"types": MFObservedWorkspaceOverrideTypes ?: @"unavailable"
            },
            @"uiApplicationLaunch": @{
                @"classAvailable": @(MFUIApplicationClassAvailable),
                @"hookInstalled": @(MFUIApplicationLaunchHookInstalled),
                @"selector": MFUIApplicationLaunchSelector,
                @"types": MFObservedUIApplicationLaunchTypes ?: @"unavailable"
            },
            @"sceneFactory": @{
                @"classAvailable": @(MFSceneManagerClassAvailable),
                @"createScene": @{
                    @"hookInstalled": @(MFCreateSceneHookInstalled),
                    @"selector": MFCreateSceneSelector,
                    @"types": MFObservedCreateSceneTypes ?: @"unavailable"
                },
                @"createSceneWithParameters": @{
                    @"hookInstalled": @(
                        MFCreateSceneWithParametersHookInstalled),
                    @"selector": MFCreateSceneWithParametersSelector,
                    @"types": MFObservedCreateSceneWithParametersTypes ?:
                        @"unavailable"
                }
            }
        },
        @"trollOpenOwnerAcquisition": @{
            @"eventCount": @(MFAcquisitionEventCount),
            @"expectedGetterTypes": MFExpectedObjectGetterTypes,
            @"hookFailureReason": MFSystemHookFailureReason ?: @"none",
            @"hooksInstalled": @(systemHooksInstalled),
            @"displayIdentity": @{
                @"hookInstalled": @(MFDisplayIdentityHookInstalled),
                @"selector": MFDisplayIdentitySelector,
                @"types": MFObservedDisplayIdentityTypes ?: @"unavailable"
            },
            @"entityInitializer": @{
                @"expectedTypes": MFExpectedEntityInitializerTypes,
                @"hookInstalled": @(MFEntityInitializerHookInstalled),
                @"selector": MFEntityInitializerSelector,
                @"types": MFObservedEntityInitializerTypes ?: @"unavailable"
            },
            @"externalApplicationSceneHandles": @{
                @"hookInstalled": @(MFExternalApplicationSceneHandlesHookInstalled),
                @"selector": MFExternalApplicationSceneHandlesSelector,
                @"types": MFObservedExternalApplicationSceneHandlesTypes ?: @"unavailable"
            },
            @"mainDisplaySceneManager": @{
                @"hookInstalled": @(MFMainDisplaySceneManagerHookInstalled),
                @"selector": MFMainDisplaySceneManagerSelector,
                @"types": MFObservedMainDisplaySceneManagerTypes ?: @"unavailable"
            },
            @"sceneIfExists": @{
                @"hookInstalled": @(MFSceneIfExistsHookInstalled),
                @"selector": MFSceneIfExistsSelector,
                @"types": MFObservedSceneIfExistsTypes ?: @"unavailable"
            }
        },
        @"trollOpenReuseBranch": @{
            @"class": @"TOJBClass012",
            @"expectedTypes": MFExpectedTrollOpenReuseMethodTypes,
            @"hookFailureReason": MFTrollOpenReuseHookFailureReason ?: @"none",
            @"hookInstallAttemptCount": @(MFTrollOpenReuseHookInstallAttemptCount),
            @"hookInstalled": @(reuseHooksInstalled),
            @"method242": @{
                @"hookInstalled": @(MFTrollOpenReuse242HookInstalled),
                @"selector": MFTrollOpenReuseSelector242,
                @"types": MFObservedTrollOpenReuse242Types ?: @"unavailable"
            },
            @"method243": @{
                @"hookInstalled": @(MFTrollOpenReuse243HookInstalled),
                @"selector": MFTrollOpenReuseSelector243,
                @"types": MFObservedTrollOpenReuse243Types ?: @"unavailable"
            }
        },
        @"trollOpenReuseBranchEventCount": @(MFTrollOpenReuseBranchEventCount)
    };
}

static void MFPersistReport(NSDictionary<NSString *, id> *report) {
    if (report == nil) {
        return;
    }
    dispatch_async(MFReportPersistenceQueue, ^{
        CFPreferencesSetAppValue(
            MFReportKey,
            (__bridge CFPropertyListRef)report,
            MFPreferencesDomain
        );
        Boolean synchronized = CFPreferencesAppSynchronize(MFPreferencesDomain);
        NSString *status = report[@"status"];
        BOOL finalReportMirrored = NO;
        if ([status hasPrefix:@"completed-"]) {
            finalReportMirrored = [report writeToFile:MFFinalReportMirrorPath
                                            atomically:YES];
        }
        NSLog(@"[MeiFlow] trollopen-reuse-observer status=%@ events=%lu persisted=%@",
              status,
              (unsigned long)[report[@"events"] count],
              synchronized ? @"yes" : @"no");
        if ([status hasPrefix:@"completed-"]) {
            NSLog(@"[MeiFlow] trollopen-reuse-observer final-report-mirrored=%@ path=%@",
                  finalReportMirrored ? @"yes" : @"no",
                  MFFinalReportMirrorPath);
        }
    });
}

static void MFPersistReportSynchronously(NSDictionary<NSString *, id> *report) {
    if (report == nil) {
        return;
    }
    CFPreferencesSetAppValue(
        MFReportKey,
        (__bridge CFPropertyListRef)report,
        MFPreferencesDomain
    );
    Boolean synchronized = CFPreferencesAppSynchronize(MFPreferencesDomain);
    NSLog(@"[MeiFlow] trollopen-reuse-observer status=%@ persisted=%@",
          report[@"status"],
          synchronized ? @"yes" : @"no");
}

static void MFRecordTrollOpenObjectGetterEvent(
    NSString *eventName,
    id receiver,
    SEL selector,
    id result,
    NSDictionary<NSString *, NSString *> *caller,
    BOOL updatesMainDisplayManager,
    BOOL updatesDisplayIdentity
) {
    NSDictionary<NSString *, id> *report = nil;
    @synchronized(MFTrollOpenEntityInitializerObserver.class) {
        if (!MFCaptureActive || [MFCaptureDeadline timeIntervalSinceNow] <= 0.0 ||
            MFAcquisitionEventCount >= MFMaximumAcquisitionEventCount) {
            return;
        }
        if (updatesMainDisplayManager) {
            MFLastObservedMainDisplayManagerPointer =
                (__bridge const void *)result;
            MFLastObservedMainDisplayManagerClass = MFClassNameForObject(result);
        }
        if (updatesDisplayIdentity) {
            MFLastObservedDisplayIdentityPointer =
                (__bridge const void *)result;
            MFLastObservedDisplayIdentityClass = MFClassNameForObject(result);
        }
        SEL identifierSelector = NSSelectorFromString(@"identifier");
        BOOL resultIsScene = [NSStringFromSelector(selector)
            isEqualToString:MFSceneIfExistsSelector];
        NSString *resultIdentifier = resultIsScene ?
            MFStringGetterValueIfExact(result, identifierSelector) :
            @"not-read";
        NSDictionary<NSString *, id> *event = @{
            @"callerImage": caller[@"image"] ?: @"unknown",
            @"callerImageOffset": caller[@"imageOffset"] ?: @"unavailable",
            @"capturedAt": [NSDate date],
            @"event": eventName ?: @"trollopen-owner-getter-return",
            @"isMainThread": @(NSThread.isMainThread),
            @"offsetSeconds": @([[NSDate date]
                timeIntervalSinceDate:MFCaptureStartedAt]),
            @"receiver": MFArgumentSnapshotLocked(receiver),
            @"resultObject": @{
                @"class": MFClassNameForObject(result),
                @"identifier": resultIdentifier,
                @"token": MFTokenForPointerLocked(
                    (__bridge const void *)result
                )
            },
            @"selector": NSStringFromSelector(selector) ?: @"unknown",
            @"sequence": @(MFNextSequence++)
        };
        [MFCaptureEvents addObject:event];
        MFAcquisitionEventCount += 1;
        report = MFReportSnapshotLocked(@"capturing");
        MFPersistReport(report);
    }
}

static void MFRecordTrollOpenEntityInitializerEvent(
    id receiver,
    SEL selector,
    id application,
    BOOL generatingNewPrimarySceneIfRequired,
    id sceneHandleProvider,
    id displayIdentity,
    id entity,
    NSDictionary<NSString *, NSString *> *caller
) {
    NSDictionary<NSString *, id> *report = nil;
    @synchronized(MFTrollOpenEntityInitializerObserver.class) {
        if (!MFCaptureActive || [MFCaptureDeadline timeIntervalSinceNow] <= 0.0 ||
            MFInitializerEventCount >= MFMaximumInitializerEventCount) {
            return;
        }
        SEL bundleIdentifierSelector = NSSelectorFromString(@"bundleIdentifier");
        SEL sceneHandleSelector = NSSelectorFromString(@"sceneHandle");
        SEL sceneIfExistsSelector = NSSelectorFromString(MFSceneIfExistsSelector);
        SEL identifierSelector = NSSelectorFromString(@"identifier");
        id sceneHandle = MFCallObjectGetterIfExact(entity, sceneHandleSelector);
        id scene = MFCallObjectGetterIfExact(sceneHandle, sceneIfExistsSelector);
        BOOL managerReferenceAvailable =
            MFLastObservedMainDisplayManagerPointer != NULL;
        BOOL displayReferenceAvailable =
            MFLastObservedDisplayIdentityPointer != NULL;
        NSDictionary<NSString *, id> *event = @{
            @"application": @{
                @"bundleIdentifier": MFStringGetterValueIfExact(
                    application,
                    bundleIdentifierSelector
                ),
                @"class": MFClassNameForObject(application),
                @"token": MFTokenForPointerLocked(
                    (__bridge const void *)application
                )
            },
            @"callerImage": caller[@"image"] ?: @"unknown",
            @"callerImageOffset": caller[@"imageOffset"] ?: @"unavailable",
            @"capturedAt": [NSDate date],
            @"displayIdentity": @{
                @"class": MFClassNameForObject(displayIdentity),
                @"matchesLastObservedDisplayIdentity": @(
                    displayReferenceAvailable &&
                    (__bridge const void *)displayIdentity ==
                        MFLastObservedDisplayIdentityPointer
                ),
                @"referenceAvailable": @(displayReferenceAvailable),
                @"token": MFTokenForPointerLocked(
                    (__bridge const void *)displayIdentity
                )
            },
            @"entity": @{
                @"class": MFClassNameForObject(entity),
                @"sceneHandle": @{
                    @"class": MFClassNameForObject(sceneHandle),
                    @"sceneIfExists": @{
                        @"class": MFClassNameForObject(scene),
                        @"identifier": MFStringGetterValueIfExact(
                            scene,
                            identifierSelector
                        ),
                        @"token": MFTokenForPointerLocked(
                            (__bridge const void *)scene
                        )
                    },
                    @"token": MFTokenForPointerLocked(
                        (__bridge const void *)sceneHandle
                    )
                },
                @"token": MFTokenForPointerLocked(
                    (__bridge const void *)entity
                )
            },
            @"event": @"trollopen-scene-entity-initializer-return",
            @"generatingNewPrimarySceneIfRequired": @(
                generatingNewPrimarySceneIfRequired
            ),
            @"isMainThread": @(NSThread.isMainThread),
            @"offsetSeconds": @([[NSDate date]
                timeIntervalSinceDate:MFCaptureStartedAt]),
            @"receiverBeforeInit": MFArgumentSnapshotLocked(receiver),
            @"sceneHandleProvider": @{
                @"class": MFClassNameForObject(sceneHandleProvider),
                @"matchesLastObservedMainDisplayManager": @(
                    managerReferenceAvailable &&
                    (__bridge const void *)sceneHandleProvider ==
                        MFLastObservedMainDisplayManagerPointer
                ),
                @"referenceAvailable": @(managerReferenceAvailable),
                @"token": MFTokenForPointerLocked(
                    (__bridge const void *)sceneHandleProvider
                )
            },
            @"selector": NSStringFromSelector(selector) ?: @"unknown",
            @"sequence": @(MFNextSequence++)
        };
        MFLastObservedSceneEntityPointer = (__bridge const void *)entity;
        [MFCaptureEvents addObject:event];
        MFInitializerEventCount += 1;
        report = MFReportSnapshotLocked(@"capturing");
        MFPersistReport(report);
    }
}

static BOOL __attribute__((unused)) MFObjectBelongsToWeChat(id object) {
    if (object == nil) {
        return NO;
    }
    NSArray<NSString *> *selectors = @[
        @"embeddedApplicationIdentifier",
        @"bundleIdentifier"
    ];
    for (NSString *selectorName in selectors) {
        NSString *value = MFStringGetterValueIfExact(
            object,
            NSSelectorFromString(selectorName)
        );
        if ([value isEqualToString:MFWeChatBundleIdentifier]) {
            return YES;
        }
    }
    return NO;
}

static void __attribute__((unused)) MFRecordProcessLaunchEvent(
    NSString *eventName,
    id receiver,
    SEL selector,
    id firstArgument,
    id secondArgument,
    id result,
    NSDictionary<NSString *, NSString *> *caller,
    NSDictionary<NSString *, id> *details
) {
    NSDictionary<NSString *, id> *report = nil;
    @synchronized(MFTrollOpenEntityInitializerObserver.class) {
        if (!MFCaptureActive || [MFCaptureDeadline timeIntervalSinceNow] <= 0.0 ||
            MFProcessLaunchEventCount >= MFMaximumProcessLaunchEventCount) {
            return;
        }
        NSMutableDictionary<NSString *, id> *event = [@{
            @"callerImage": caller[@"image"] ?: @"unknown",
            @"callerImageOffset": caller[@"imageOffset"] ?: @"unavailable",
            @"capturedAt": [NSDate date],
            @"event": eventName ?: @"process-launch-return",
            @"firstArgument": MFArgumentSnapshotLocked(firstArgument),
            @"isMainThread": @(NSThread.isMainThread),
            @"offsetSeconds": @([[NSDate date]
                timeIntervalSinceDate:MFCaptureStartedAt]),
            @"receiver": MFArgumentSnapshotLocked(receiver),
            @"resultObject": MFArgumentSnapshotLocked(result),
            @"secondArgument": MFArgumentSnapshotLocked(secondArgument),
            @"selector": NSStringFromSelector(selector) ?: @"unknown",
            @"sequence": @(MFNextSequence++)
        } mutableCopy];
        [event addEntriesFromDictionary:details ?: @{}];
        [MFCaptureEvents addObject:[event copy]];
        MFProcessLaunchEventCount += 1;
        report = MFReportSnapshotLocked(@"capturing");
        MFPersistReport(report);
    }
}

static id __attribute__((unused)) MFObservedProcessIdentity(
    id receiver,
    SEL selector,
    id bundleIdentifier
) {
    void *returnAddress = __builtin_return_address(0);
    id result = MFOriginalProcessIdentity(receiver, selector, bundleIdentifier);
    if (MFCaptureActive &&
        [bundleIdentifier isKindOfClass:NSString.class] &&
        [bundleIdentifier isEqualToString:MFWeChatBundleIdentifier]) {
        @synchronized(MFTrollOpenEntityInitializerObserver.class) {
            MFLastObservedProcessIdentityPointer = (__bridge const void *)result;
        }
        MFRecordProcessLaunchEvent(
            @"wechat-process-identity-return",
            receiver,
            selector,
            bundleIdentifier,
            nil,
            result,
            MFCallerSnapshot(returnAddress),
            @{@"bundleIdentifier": bundleIdentifier}
        );
    }
    return result;
}

static id __attribute__((unused)) MFObservedProcessLaunchTransactionInitializer(
    id receiver,
    SEL selector,
    id processIdentity,
    id executionContextProvider
) {
    void *returnAddress = __builtin_return_address(0);
    id result = MFOriginalProcessLaunchTransactionInitializer(
        receiver,
        selector,
        processIdentity,
        executionContextProvider
    );
    BOOL matchesWeChat = MFObjectBelongsToWeChat(processIdentity);
    @synchronized(MFTrollOpenEntityInitializerObserver.class) {
        if (!matchesWeChat && MFLastObservedProcessIdentityPointer != NULL) {
            matchesWeChat = (__bridge const void *)processIdentity ==
                MFLastObservedProcessIdentityPointer;
        }
        if (matchesWeChat) {
            MFLastObservedLaunchTransactionPointer = (__bridge const void *)result;
        }
    }
    if (MFCaptureActive && matchesWeChat) {
        MFRecordProcessLaunchEvent(
            @"wechat-process-launch-transaction-initializer-return",
            receiver,
            selector,
            processIdentity,
            executionContextProvider,
            result,
            MFCallerSnapshot(returnAddress),
            @{}
        );
    }
    return result;
}

static void __attribute__((unused)) MFObservedProcessLaunchTransactionBegin(
    id receiver,
    SEL selector
) {
    void *returnAddress = __builtin_return_address(0);
    MFOriginalProcessLaunchTransactionBegin(receiver, selector);
    BOOL matchesTransaction = NO;
    @synchronized(MFTrollOpenEntityInitializerObserver.class) {
        matchesTransaction = MFLastObservedLaunchTransactionPointer != NULL &&
            (__bridge const void *)receiver ==
                MFLastObservedLaunchTransactionPointer;
    }
    if (MFCaptureActive && matchesTransaction) {
        MFRecordProcessLaunchEvent(
            @"wechat-process-launch-transaction-begin-return",
            receiver,
            selector,
            nil,
            nil,
            nil,
            MFCallerSnapshot(returnAddress),
            @{}
        );
    }
}

static void __attribute__((unused)) MFObservedLaunchProcess(
    id receiver,
    SEL selector,
    id context
) {
    void *returnAddress = __builtin_return_address(0);
    MFOriginalLaunchProcess(receiver, selector, context);
    BOOL hasWeChatTransaction = NO;
    @synchronized(MFTrollOpenEntityInitializerObserver.class) {
        hasWeChatTransaction = MFLastObservedLaunchTransactionPointer != NULL;
    }
    if (MFCaptureActive && hasWeChatTransaction) {
        MFRecordProcessLaunchEvent(
            @"process-manager-launch-return-after-wechat-transaction",
            receiver,
            selector,
            context,
            nil,
            nil,
            MFCallerSnapshot(returnAddress),
            @{}
        );
    }
}

static BOOL __attribute__((unused)) MFObservedWorkspaceHasOverride(
    id receiver,
    SEL selector,
    id application
) {
    void *returnAddress = __builtin_return_address(0);
    BOOL result = MFOriginalWorkspaceHasOverride(receiver, selector, application);
    if (MFCaptureActive && MFObjectBelongsToWeChat(application)) {
        MFRecordProcessLaunchEvent(
            @"workspace-has-wechat-scene-entity-override-return",
            receiver,
            selector,
            application,
            nil,
            nil,
            MFCallerSnapshot(returnAddress),
            @{@"result": @(result)}
        );
    }
    return result;
}

static id __attribute__((unused)) MFObservedWorkspaceOverride(
    id receiver,
    SEL selector,
    id application
) {
    void *returnAddress = __builtin_return_address(0);
    id result = MFOriginalWorkspaceOverride(receiver, selector, application);
    if (MFCaptureActive && MFObjectBelongsToWeChat(application)) {
        BOOL matchesInitializerEntity = NO;
        @synchronized(MFTrollOpenEntityInitializerObserver.class) {
            matchesInitializerEntity = MFLastObservedSceneEntityPointer != NULL &&
                (__bridge const void *)result == MFLastObservedSceneEntityPointer;
        }
        MFRecordProcessLaunchEvent(
            @"workspace-wechat-scene-entity-override-return",
            receiver,
            selector,
            application,
            nil,
            result,
            MFCallerSnapshot(returnAddress),
            @{@"matchesObservedInitializerEntity": @(matchesInitializerEntity)}
        );
    }
    return result;
}

static BOOL __attribute__((unused)) MFObservedUIApplicationLaunch(
    id receiver,
    SEL selector,
    id bundleIdentifier,
    BOOL suspended
) {
    void *returnAddress = __builtin_return_address(0);
    BOOL result = MFOriginalUIApplicationLaunch(
        receiver,
        selector,
        bundleIdentifier,
        suspended
    );
    NSDictionary<NSString *, NSString *> *caller =
        MFCallerSnapshot(returnAddress);
    if (MFCaptureActive && MFCallerIsTrollOpen(caller) &&
        [bundleIdentifier isKindOfClass:NSString.class] &&
        [bundleIdentifier isEqualToString:MFWeChatBundleIdentifier]) {
        MFRecordProcessLaunchEvent(
            @"trollopen-uiapplication-wechat-launch-return",
            receiver,
            selector,
            bundleIdentifier,
            nil,
            nil,
            caller,
            @{
                @"bundleIdentifier": bundleIdentifier,
                @"result": @(result),
                @"suspended": @(suspended)
            }
        );
    }
    return result;
}

static id __attribute__((unused)) MFObservedCreateScene(
    id receiver,
    SEL selector,
    id definition
) {
    void *returnAddress = __builtin_return_address(0);
    id result = MFOriginalCreateScene(receiver, selector, definition);
    NSDictionary<NSString *, NSString *> *caller =
        MFCallerSnapshot(returnAddress);
    if (MFCaptureActive && MFCallerIsTrollOpen(caller)) {
        MFRecordProcessLaunchEvent(
            @"trollopen-frontboard-create-scene-return",
            receiver,
            selector,
            definition,
            nil,
            result,
            caller,
            @{
                @"resultIdentifier": MFStringGetterValueIfExact(
                    result,
                    NSSelectorFromString(@"identifier")
                )
            }
        );
    }
    return result;
}

static id __attribute__((unused)) MFObservedCreateSceneWithParameters(
    id receiver,
    SEL selector,
    id definition,
    id initialParameters
) {
    void *returnAddress = __builtin_return_address(0);
    id result = MFOriginalCreateSceneWithParameters(
        receiver,
        selector,
        definition,
        initialParameters
    );
    NSDictionary<NSString *, NSString *> *caller =
        MFCallerSnapshot(returnAddress);
    if (MFCaptureActive && MFCallerIsTrollOpen(caller)) {
        MFRecordProcessLaunchEvent(
            @"trollopen-frontboard-create-scene-with-parameters-return",
            receiver,
            selector,
            definition,
            initialParameters,
            result,
            caller,
            @{
                @"resultIdentifier": MFStringGetterValueIfExact(
                    result,
                    NSSelectorFromString(@"identifier")
                )
            }
        );
    }
    return result;
}

static id MFObservedMainDisplaySceneManager(id receiver, SEL selector) {
    void *returnAddress = __builtin_return_address(0);
    id result = MFOriginalMainDisplaySceneManager(receiver, selector);
    if (MFCaptureActive) {
        NSDictionary<NSString *, NSString *> *caller =
            MFCallerSnapshot(returnAddress);
        if (MFCallerIsTrollOpen(caller)) {
            MFRecordTrollOpenObjectGetterEvent(
                @"trollopen-main-display-scene-manager-return",
                receiver,
                selector,
                result,
                caller,
                YES,
                NO
            );
        }
    }
    return result;
}

static id MFObservedExternalApplicationSceneHandles(id receiver, SEL selector) {
    void *returnAddress = __builtin_return_address(0);
    id result = MFOriginalExternalApplicationSceneHandles(receiver, selector);
    if (MFCaptureActive) {
        NSDictionary<NSString *, NSString *> *caller =
            MFCallerSnapshot(returnAddress);
        if (MFCallerIsTrollOpen(caller)) {
            MFRecordTrollOpenObjectGetterEvent(
                @"trollopen-external-application-scene-handles-return",
                receiver,
                selector,
                result,
                caller,
                NO,
                NO
            );
        }
    }
    return result;
}

static id MFObservedDisplayIdentity(id receiver, SEL selector) {
    void *returnAddress = __builtin_return_address(0);
    id result = MFOriginalDisplayIdentity(receiver, selector);
    if (MFCaptureActive) {
        NSDictionary<NSString *, NSString *> *caller =
            MFCallerSnapshot(returnAddress);
        if (MFCallerIsTrollOpen(caller)) {
            MFRecordTrollOpenObjectGetterEvent(
                @"trollopen-display-identity-return",
                receiver,
                selector,
                result,
                caller,
                NO,
                YES
            );
        }
    }
    return result;
}

static id MFObservedSceneIfExists(id receiver, SEL selector) {
    void *returnAddress = __builtin_return_address(0);
    id result = MFOriginalSceneIfExists(receiver, selector);
    if (MFCaptureActive) {
        NSDictionary<NSString *, NSString *> *caller =
            MFCallerSnapshot(returnAddress);
        if (MFCallerIsTrollOpen(caller)) {
            MFRecordTrollOpenObjectGetterEvent(
                @"trollopen-scene-if-exists-return",
                receiver,
                selector,
                result,
                caller,
                NO,
                NO
            );
        }
    }
    return result;
}

static id MFObservedEntityInitializer(
    id receiver,
    SEL selector,
    id application,
    BOOL generatingNewPrimarySceneIfRequired,
    id sceneHandleProvider,
    id displayIdentity
) {
    void *returnAddress = __builtin_return_address(0);
    id entity = MFOriginalEntityInitializer(
        receiver,
        selector,
        application,
        generatingNewPrimarySceneIfRequired,
        sceneHandleProvider,
        displayIdentity
    );
    if (MFCaptureActive) {
        NSDictionary<NSString *, NSString *> *caller =
            MFCallerSnapshot(returnAddress);
        if (MFCallerIsTrollOpen(caller)) {
            MFRecordTrollOpenEntityInitializerEvent(
                receiver,
                selector,
                application,
                generatingNewPrimarySceneIfRequired,
                sceneHandleProvider,
                displayIdentity,
                entity,
                caller
            );
        }
    }
    return entity;
}

static void MFRecordTrollOpenReuseBranchEvent(
    id receiver,
    SEL selector,
    id request,
    id sceneHandle,
    BOOL reuseExistingScene,
    BOOL result,
    NSUInteger callDepth,
    NSString *callerImage
) {
    NSDictionary<NSString *, id> *report = nil;
    @synchronized(MFTrollOpenEntityInitializerObserver.class) {
        if (!MFCaptureActive || [MFCaptureDeadline timeIntervalSinceNow] <= 0.0 ||
            MFTrollOpenReuseBranchEventCount >= MFMaximumReuseBranchEventCount) {
            return;
        }
        SEL identifierSelector = NSSelectorFromString(@"identifier");
        SEL sceneIfExistsSelector = NSSelectorFromString(@"sceneIfExists");
        Method identifierMethod = class_getInstanceMethod(
            object_getClass(request),
            identifierSelector
        );
        Method sceneIfExistsMethod = class_getInstanceMethod(
            object_getClass(sceneHandle),
            sceneIfExistsSelector
        );
        id handleScene = MFCallObjectGetterIfExact(sceneHandle,
                                                   sceneIfExistsSelector);
        NSDictionary<NSString *, id> *event = @{
            @"callDepth": @(callDepth),
            @"callerImage": callerImage ?: @"unknown",
            @"capturedAt": [NSDate date],
            @"event": @"trollopen-reuse-existing-scene-return",
            @"isMainThread": @(NSThread.isMainThread),
            @"offsetSeconds": @([[NSDate date] timeIntervalSinceDate:MFCaptureStartedAt]),
            @"sceneArgument": @{
                @"class": MFClassNameForObject(request),
                @"identifier": MFStringGetterValueIfExact(request,
                                                            identifierSelector),
                @"identifierGetterTypes": MFTypesForMethod(identifierMethod),
                @"token": MFTokenForPointerLocked((__bridge const void *)request)
            },
            @"receiver": MFArgumentSnapshotLocked(receiver),
            @"result": @(result),
            @"reuseExistingScene": @(reuseExistingScene),
            @"sceneHandle": @{
                @"class": MFClassNameForObject(sceneHandle),
                @"sceneIfExists": @{
                    @"class": MFClassNameForObject(handleScene),
                    @"identifier": MFStringGetterValueIfExact(handleScene,
                                                                identifierSelector),
                    @"matchesSceneArgument": @(handleScene == request),
                    @"token": MFTokenForPointerLocked(
                        (__bridge const void *)handleScene
                    )
                },
                @"sceneIfExistsGetterTypes": MFTypesForMethod(sceneIfExistsMethod),
                @"token": MFTokenForPointerLocked((__bridge const void *)sceneHandle)
            },
            @"selector": NSStringFromSelector(selector) ?: @"unknown",
            @"sequence": @(MFNextSequence++)
        };
        [MFCaptureEvents addObject:event];
        MFTrollOpenReuseBranchEventCount += 1;
        report = MFReportSnapshotLocked(@"capturing");
        MFPersistReport(report);
    }
}

static BOOL MFObservedTrollOpenReuse242(
    id receiver,
    SEL selector,
    id request,
    id sceneHandle,
    BOOL reuseExistingScene
) {
    void *returnAddress = __builtin_return_address(0);
    MFReuseCallDepth += 1;
    NSUInteger callDepth = MFReuseCallDepth;
    BOOL result = MFOriginalTrollOpenReuse242(
        receiver,
        selector,
        request,
        sceneHandle,
        reuseExistingScene
    );
    NSString *callerImage = MFCallerImageForReturnAddress(returnAddress);
    MFRecordTrollOpenReuseBranchEvent(receiver,
                                     selector,
                                     request,
                                     sceneHandle,
                                     reuseExistingScene,
                                     result,
                                     callDepth,
                                     callerImage);
    MFReuseCallDepth -= 1;
    return result;
}

static BOOL MFObservedTrollOpenReuse243(
    id receiver,
    SEL selector,
    id request,
    id sceneHandle,
    BOOL reuseExistingScene
) {
    void *returnAddress = __builtin_return_address(0);
    MFReuseCallDepth += 1;
    NSUInteger callDepth = MFReuseCallDepth;
    BOOL result = MFOriginalTrollOpenReuse243(
        receiver,
        selector,
        request,
        sceneHandle,
        reuseExistingScene
    );
    NSString *callerImage = MFCallerImageForReturnAddress(returnAddress);
    MFRecordTrollOpenReuseBranchEvent(receiver,
                                     selector,
                                     request,
                                     sceneHandle,
                                     reuseExistingScene,
                                     result,
                                     callDepth,
                                     callerImage);
    MFReuseCallDepth -= 1;
    return result;
}

static void MFInstallSystemOwnerHooksLocked(void) {
    BOOL allInstalled = MFMainDisplaySceneManagerHookInstalled &&
                        MFExternalApplicationSceneHandlesHookInstalled &&
                        MFDisplayIdentityHookInstalled &&
                        MFSceneIfExistsHookInstalled &&
                        MFEntityInitializerHookInstalled;
    if (allInstalled || MFSystemHookFailureReason.length > 0) {
        return;
    }

    Class coordinatorClass = NSClassFromString(@"SBSceneManagerCoordinator");
    Class mainDisplayManagerClass =
        NSClassFromString(@"SBMainDisplaySceneManager");
    Class sceneHandleClass =
        NSClassFromString(@"SBDeviceApplicationSceneHandle");
    Class entityClass = NSClassFromString(@"SBDeviceApplicationSceneEntity");
    if (coordinatorClass == Nil || mainDisplayManagerClass == Nil ||
        sceneHandleClass == Nil || entityClass == Nil) {
        return;
    }

    SEL mainDisplaySelector =
        NSSelectorFromString(MFMainDisplaySceneManagerSelector);
    SEL externalHandlesSelector =
        NSSelectorFromString(MFExternalApplicationSceneHandlesSelector);
    SEL displayIdentitySelector =
        NSSelectorFromString(MFDisplayIdentitySelector);
    SEL sceneIfExistsSelector = NSSelectorFromString(MFSceneIfExistsSelector);
    SEL entityInitializerSelector =
        NSSelectorFromString(MFEntityInitializerSelector);

    Method mainDisplayMethod = class_getClassMethod(
        coordinatorClass,
        mainDisplaySelector
    );
    Method externalHandlesMethod = class_getInstanceMethod(
        mainDisplayManagerClass,
        externalHandlesSelector
    );
    Method displayIdentityMethod = class_getInstanceMethod(
        mainDisplayManagerClass,
        displayIdentitySelector
    );
    Method sceneIfExistsMethod = class_getInstanceMethod(
        sceneHandleClass,
        sceneIfExistsSelector
    );
    Method entityInitializerMethod = class_getInstanceMethod(
        entityClass,
        entityInitializerSelector
    );

    MFObservedMainDisplaySceneManagerTypes = MFTypesForMethod(mainDisplayMethod);
    MFObservedExternalApplicationSceneHandlesTypes =
        MFTypesForMethod(externalHandlesMethod);
    MFObservedDisplayIdentityTypes = MFTypesForMethod(displayIdentityMethod);
    MFObservedSceneIfExistsTypes = MFTypesForMethod(sceneIfExistsMethod);
    MFObservedEntityInitializerTypes =
        MFTypesForMethod(entityInitializerMethod);

    BOOL getterTypesMatch =
        MFMethodHasTypes(mainDisplayMethod, MFExpectedObjectGetterTypes) &&
        MFMethodHasTypes(externalHandlesMethod, MFExpectedObjectGetterTypes) &&
        MFMethodHasTypes(displayIdentityMethod, MFExpectedObjectGetterTypes) &&
        MFMethodHasTypes(sceneIfExistsMethod, MFExpectedObjectGetterTypes);
    BOOL initializerTypesMatch = MFMethodHasTypes(
        entityInitializerMethod,
        MFExpectedEntityInitializerTypes
    );
    if (!getterTypesMatch || !initializerTypesMatch) {
        MFSystemHookFailureReason = [NSString stringWithFormat:
            @"system-owner-abi-mismatch:main=%@;external=%@;display=%@;scene=%@;initializer=%@",
            MFObservedMainDisplaySceneManagerTypes,
            MFObservedExternalApplicationSceneHandlesTypes,
            MFObservedDisplayIdentityTypes,
            MFObservedSceneIfExistsTypes,
            MFObservedEntityInitializerTypes];
        return;
    }

    MSHookMessageEx(object_getClass(coordinatorClass),
                    mainDisplaySelector,
                    (IMP)MFObservedMainDisplaySceneManager,
                    (IMP *)&MFOriginalMainDisplaySceneManager);
    MSHookMessageEx(mainDisplayManagerClass,
                    externalHandlesSelector,
                    (IMP)MFObservedExternalApplicationSceneHandles,
                    (IMP *)&MFOriginalExternalApplicationSceneHandles);
    MSHookMessageEx(mainDisplayManagerClass,
                    displayIdentitySelector,
                    (IMP)MFObservedDisplayIdentity,
                    (IMP *)&MFOriginalDisplayIdentity);
    MSHookMessageEx(sceneHandleClass,
                    sceneIfExistsSelector,
                    (IMP)MFObservedSceneIfExists,
                    (IMP *)&MFOriginalSceneIfExists);
    MSHookMessageEx(entityClass,
                    entityInitializerSelector,
                    (IMP)MFObservedEntityInitializer,
                    (IMP *)&MFOriginalEntityInitializer);

    MFMainDisplaySceneManagerHookInstalled =
        MFOriginalMainDisplaySceneManager != NULL;
    MFExternalApplicationSceneHandlesHookInstalled =
        MFOriginalExternalApplicationSceneHandles != NULL;
    MFDisplayIdentityHookInstalled = MFOriginalDisplayIdentity != NULL;
    MFSceneIfExistsHookInstalled = MFOriginalSceneIfExists != NULL;
    MFEntityInitializerHookInstalled = MFOriginalEntityInitializer != NULL;
    allInstalled = MFMainDisplaySceneManagerHookInstalled &&
                   MFExternalApplicationSceneHandlesHookInstalled &&
                   MFDisplayIdentityHookInstalled &&
                   MFSceneIfExistsHookInstalled &&
                   MFEntityInitializerHookInstalled;
    if (!allInstalled) {
        MFSystemHookFailureReason =
            @"substrate-did-not-return-all-system-owner-original-implementations";
    }
}

static Class MFWorkspaceHookClassForSelectors(SEL hasOverrideSelector,
                                               SEL overrideSelector) {
    NSArray<NSString *> *classNames = @[@"SBWorkspace", @"SBMainWorkspace"];
    for (NSString *className in classNames) {
        Class candidate = NSClassFromString(className);
        if (candidate != Nil &&
            class_getInstanceMethod(candidate, hasOverrideSelector) != NULL &&
            class_getInstanceMethod(candidate, overrideSelector) != NULL) {
            return candidate;
        }
    }
    return Nil;
}

static void MFInspectProcessLaunchSurfacesLocked(void) {
    Class processIdentityClass = NSClassFromString(@"RBSProcessIdentity");
    Class transactionClass =
        NSClassFromString(@"FBApplicationProcessLaunchTransaction");
    Class processManagerClass = NSClassFromString(@"FBProcessManager");
    Class applicationClass = NSClassFromString(@"UIApplication");
    Class sceneManagerClass = NSClassFromString(@"FBSceneManager");
    SEL processIdentitySelector = NSSelectorFromString(MFProcessIdentitySelector);
    SEL transactionInitializerSelector = NSSelectorFromString(
        MFProcessLaunchTransactionInitializerSelector
    );
    SEL beginSelector = NSSelectorFromString(MFTransactionBeginSelector);
    SEL launchSelector = NSSelectorFromString(MFLaunchProcessSelector);
    SEL hasOverrideSelector = NSSelectorFromString(
        MFWorkspaceHasOverrideSelector
    );
    SEL overrideSelector = NSSelectorFromString(MFWorkspaceOverrideSelector);
    SEL applicationLaunchSelector = NSSelectorFromString(
        MFUIApplicationLaunchSelector
    );
    SEL createSceneSelector = NSSelectorFromString(MFCreateSceneSelector);
    SEL createSceneWithParametersSelector = NSSelectorFromString(
        MFCreateSceneWithParametersSelector
    );
    Class workspaceClass = MFWorkspaceHookClassForSelectors(
        hasOverrideSelector,
        overrideSelector
    );

    MFProcessIdentityClassAvailable = processIdentityClass != Nil;
    MFProcessLaunchTransactionClassAvailable = transactionClass != Nil;
    MFProcessManagerClassAvailable = processManagerClass != Nil;
    MFWorkspaceHookClassAvailable = workspaceClass != Nil;
    MFUIApplicationClassAvailable = applicationClass != Nil;
    MFSceneManagerClassAvailable = sceneManagerClass != Nil;

    Method processIdentityMethod = class_getClassMethod(
        processIdentityClass,
        processIdentitySelector
    );
    Method transactionInitializerMethod = class_getInstanceMethod(
        transactionClass,
        transactionInitializerSelector
    );
    Method beginMethod = class_getInstanceMethod(transactionClass, beginSelector);
    Method launchMethod = class_getInstanceMethod(processManagerClass,
                                                  launchSelector);
    Method hasOverrideMethod = class_getInstanceMethod(workspaceClass,
                                                       hasOverrideSelector);
    Method overrideMethod = class_getInstanceMethod(workspaceClass,
                                                    overrideSelector);
    Method applicationLaunchMethod = class_getInstanceMethod(
        applicationClass,
        applicationLaunchSelector
    );
    Method createSceneMethod = class_getInstanceMethod(
        sceneManagerClass,
        createSceneSelector
    );
    Method createSceneWithParametersMethod = class_getInstanceMethod(
        sceneManagerClass,
        createSceneWithParametersSelector
    );

    MFObservedProcessIdentityTypes = MFTypesForMethod(processIdentityMethod);
    MFObservedProcessLaunchTransactionInitializerTypes =
        MFTypesForMethod(transactionInitializerMethod);
    MFObservedProcessLaunchTransactionBeginTypes = MFTypesForMethod(beginMethod);
    MFObservedLaunchProcessTypes = MFTypesForMethod(launchMethod);
    MFObservedWorkspaceHasOverrideTypes = MFTypesForMethod(hasOverrideMethod);
    MFObservedWorkspaceOverrideTypes = MFTypesForMethod(overrideMethod);
    MFObservedWorkspaceHookClass = workspaceClass == Nil ? nil :
        NSStringFromClass(workspaceClass);
    MFObservedUIApplicationLaunchTypes =
        MFTypesForMethod(applicationLaunchMethod);
    MFObservedCreateSceneTypes = MFTypesForMethod(createSceneMethod);
    MFObservedCreateSceneWithParametersTypes =
        MFTypesForMethod(createSceneWithParametersMethod);
    MFProcessLaunchHookFailureReason =
        @"system-trigger-method-replacement-disabled-after-0.7.11-hook-conflict";
}

static void MFInstallTrollOpenReuseHooksLocked(void) {
    if ((MFTrollOpenReuse242HookInstalled &&
         MFTrollOpenReuse243HookInstalled) ||
        MFTrollOpenReuseHookFailureReason.length > 0) {
        return;
    }
    Class trollOpenWindowClass = NSClassFromString(@"TOJBClass012");
    if (trollOpenWindowClass == Nil) {
        return;
    }

    SEL selector242 = NSSelectorFromString(MFTrollOpenReuseSelector242);
    SEL selector243 = NSSelectorFromString(MFTrollOpenReuseSelector243);
    Method method242 = class_getInstanceMethod(trollOpenWindowClass, selector242);
    Method method243 = class_getInstanceMethod(trollOpenWindowClass, selector243);
    MFObservedTrollOpenReuse242Types = MFTypesForMethod(method242);
    MFObservedTrollOpenReuse243Types = MFTypesForMethod(method243);
    if (!MFMethodHasTypes(method242, MFExpectedTrollOpenReuseMethodTypes) ||
        !MFMethodHasTypes(method243, MFExpectedTrollOpenReuseMethodTypes)) {
        MFTrollOpenReuseHookFailureReason = [NSString stringWithFormat:
            @"reuse-branch-abi-mismatch:242=%@;243=%@",
            MFObservedTrollOpenReuse242Types,
            MFObservedTrollOpenReuse243Types];
        return;
    }

    MSHookMessageEx(trollOpenWindowClass,
                    selector242,
                    (IMP)MFObservedTrollOpenReuse242,
                    (IMP *)&MFOriginalTrollOpenReuse242);
    MSHookMessageEx(trollOpenWindowClass,
                    selector243,
                    (IMP)MFObservedTrollOpenReuse243,
                    (IMP *)&MFOriginalTrollOpenReuse243);
    MFTrollOpenReuse242HookInstalled = MFOriginalTrollOpenReuse242 != NULL;
    MFTrollOpenReuse243HookInstalled = MFOriginalTrollOpenReuse243 != NULL;
    if (!MFTrollOpenReuse242HookInstalled ||
        !MFTrollOpenReuse243HookInstalled) {
        MFTrollOpenReuseHookFailureReason =
            @"substrate-did-not-return-both-original-reuse-implementations";
    }
}

static void MFTryInstallTrollOpenReuseHooks(NSString *generation) {
    __block BOOL shouldRetry = NO;
    NSDictionary<NSString *, id> *report = nil;
    @synchronized(MFTrollOpenEntityInitializerObserver.class) {
        if (![generation isEqualToString:MFCaptureGeneration] ||
            !MFCaptureActive ||
            [MFCaptureDeadline timeIntervalSinceNow] <= 0.0) {
            return;
        }
        MFTrollOpenReuseHookInstallAttemptCount += 1;
        MFInstallSystemOwnerHooksLocked();
        MFInspectProcessLaunchSurfacesLocked();
        MFInstallTrollOpenReuseHooksLocked();
        BOOL reuseInstalled = MFTrollOpenReuse242HookInstalled &&
                              MFTrollOpenReuse243HookInstalled;
        BOOL systemInstalled = MFMainDisplaySceneManagerHookInstalled &&
                               MFExternalApplicationSceneHandlesHookInstalled &&
                               MFDisplayIdentityHookInstalled &&
                               MFSceneIfExistsHookInstalled &&
                               MFEntityInitializerHookInstalled;
        BOOL installed = reuseInstalled && systemInstalled;
        shouldRetry = !installed &&
                      MFTrollOpenReuseHookFailureReason.length == 0 &&
                      MFSystemHookFailureReason.length == 0 &&
                      MFTrollOpenReuseHookInstallAttemptCount <
                          MFMaximumReuseHookInstallAttempts;
        report = MFReportSnapshotLocked(installed ? @"capturing" :
                                                    @"waiting-for-observer-classes");
        MFPersistReport(report);
    }

    if (shouldRetry) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
                                     (int64_t)(0.25 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            MFTryInstallTrollOpenReuseHooks(generation);
        });
    }
}

static void MFCaptureRequestCallback(
    __unused CFNotificationCenterRef center,
    __unused void *observer,
    __unused CFStringRef name,
    __unused const void *object,
    __unused CFDictionaryRef userInfo
) {
    dispatch_async(dispatch_get_main_queue(), ^{
        [MFTrollOpenEntityInitializerObserver startCapture];
    });
}

@implementation MFTrollOpenEntityInitializerObserver

+ (void)startListening {
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        MFReportPersistenceQueue = dispatch_queue_create(
            "com.xcode.meiflow.trollopen-reuse-report",
            DISPATCH_QUEUE_SERIAL
        );
        CFNotificationCenterAddObserver(
            CFNotificationCenterGetDarwinNotifyCenter(),
            NULL,
            MFCaptureRequestCallback,
            MFCaptureRequestNotification,
            NULL,
            CFNotificationSuspensionBehaviorDeliverImmediately
        );
    });
}

+ (void)startCapture {
    __block NSString *generation = nil;
    NSDictionary<NSString *, id> *report = nil;
    @synchronized(self) {
        MFCaptureGeneration = NSUUID.UUID.UUIDString;
        generation = MFCaptureGeneration;
        MFCaptureStartedAt = [NSDate date];
        MFCaptureDeadline = [MFCaptureStartedAt
            dateByAddingTimeInterval:MFCaptureDurationSeconds];
        MFCaptureEvents = [NSMutableArray array];
        MFRequestFactoryProbe = @{
            @"applicationSceneTransitionContextCreated": @NO,
            @"callsApplicationSceneTransitionContextHelper": @NO,
            @"callsEntityAddActions": @NO,
            @"callsExecuteTransitionRequest": @NO,
            @"callsFrontBoardSceneFactory": @NO,
            @"callsCreatePresenter": @NO,
            @"callsLaunchTransactionSetCompletionBlock": @NO,
            @"callsProcessLaunch": @NO,
            @"callsProcessExecutionContextHelper": @NO,
            @"callsProcessIdentityFactory": @NO,
            @"callsLaunchTransactionInitializer": @NO,
            @"callsProcessManagerSharedInstanceIfExists": @NO,
            @"callsProcessManagerSharedInstance": @NO,
            @"callsProcessForIdentity": @NO,
            @"callsRequestFactory": @NO,
            @"callsSceneEntityInitializer": @NO,
            @"callsTransactionBegin": @NO,
            @"callsUpdateSceneTransactionBegin": @NO,
            @"callsUpdateSceneTransactionInitializer": @NO,
            @"callsTransitionParametersHelper": @NO,
            @"modifiesScene": @NO,
            @"launchTransactionCreated": @NO,
            @"launchOwnerCodeSurfaceCaptured": @NO,
            @"processManagerResolved": @NO,
            @"processManagerSingletonIdentityMatched": @NO,
            @"targetProcessAlreadyRegistered": @NO,
            @"observationStatus": @"disabled-for-schema37",
            @"policy": @"cold one-shot TrollOpen-equivalent owner handoff through update transaction begin, followed only by bounded read-only FBScene presentation-manager contract capture; never create a presenter or window",
            @"launchReturnRegisterCaptured": @NO,
            @"launchReturnRegisterMatchesKnownObject": @NO,
            @"launchReturnRegisterWasNull": @NO,
            @"launchReturnMatchesDelayedProcess": @NO,
            @"launchReturnMatchesDelayedScene": @NO,
            @"launchReturnClassContractResolved": @NO,
            @"processLaunchObservationCompleted": @NO,
            @"processExecutionContextCreated": @NO,
            @"processIdentityCreated": @NO,
            @"providerContractResolved": @NO,
            @"sceneDefinitionContractComplete": @NO,
            @"sceneParametersFrameContractComplete": @NO,
            @"sceneParametersSettingsFrameContractComplete": @NO,
            @"sceneParametersDisplayConfigurationContractComplete": @NO,
            @"sceneParametersSettingsUpdateContractComplete": @NO,
            @"sceneFactoryObservationCompleted": @NO,
            @"sceneFactoryReturnedNormally": @NO,
            @"sceneFactoryTransactionReturned": @NO,
            @"scenePresentationReadOnlyContractComplete": @NO,
            @"sceneFactoryReturnedNilAsObserved": @NO,
            @"launchTransactionCompletionBlockInstalled": @NO,
            @"launchTransactionCompletionInvocationCount": @0,
            @"updateSceneTransactionCompletionBlockInstalled": @NO,
            @"updateSceneTransactionCompletionInvocationCount": @0,
            @"updateSceneTransactionCompletionRanOnMainThread": @NO,
            @"updateSceneTransactionBeginReturnedNormally": @NO,
            @"updateSceneTransactionInitialized": @NO,
            @"updateSceneTransactionStoredCopyContractComplete": @NO,
            @"updateSceneTransactionRuntimeContractComplete": @NO,
            @"transactionBeginReturnedNormally": @NO,
            @"transactionBeginIvarContractResolved": @NO,
            @"status": @"waiting-for-cold-prelaunch-probe",
            @"transitionParametersCreated": @NO
        };
        MFObjectTokens = [NSMutableDictionary dictionary];
        MFNextObjectToken = 1;
        MFNextSequence = 1;
        MFTrollOpenReuseBranchEventCount = 0;
        MFAcquisitionEventCount = 0;
        MFInitializerEventCount = 0;
        MFProcessLaunchEventCount = 0;
        MFTrollOpenReuseHookInstallAttemptCount = 0;
        MFProcessLaunchIssued = NO;
        MFTransactionBeginIssued = NO;
        MFUpdateSceneTransactionBeginIssued = NO;
        MFSceneFactoryIssued = NO;
        MFActiveUpdateSceneTransaction = nil;
        MFLastObservedMainDisplayManagerPointer = NULL;
        MFLastObservedDisplayIdentityPointer = NULL;
        MFLastObservedSceneEntityPointer = NULL;
        MFLastObservedProcessIdentityPointer = NULL;
        MFLastObservedLaunchTransactionPointer = NULL;
        MFLastObservedMainDisplayManagerClass = nil;
        MFLastObservedDisplayIdentityClass = nil;
        MFCaptureActive = YES;
        report = MFReportSnapshotLocked(@"waiting-for-cold-prelaunch-probe");
        MFPersistReportSynchronously(report);
    }

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
                                 (int64_t)(MFCaptureDurationSeconds * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        __block NSString *observationStatus =
            @"passive-observer-disabled-for-schema37";
        NSDictionary<NSString *, id> *finishingReport = nil;
        @synchronized(self) {
            if (![generation isEqualToString:MFCaptureGeneration]) {
                return;
            }
            MFCaptureActive = NO;
            MFRequestFactoryProbe = @{
                @"applicationSceneTransitionContextCreated": @NO,
                @"callsApplicationSceneTransitionContextHelper": @NO,
                @"callsEntityAddActions": @NO,
                @"callsExecuteTransitionRequest": @NO,
                @"callsFrontBoardSceneFactory": @NO,
                @"callsCreatePresenter": @NO,
                @"callsLaunchTransactionSetCompletionBlock": @NO,
                @"callsProcessLaunch": @NO,
                @"callsProcessExecutionContextHelper": @NO,
                @"callsProcessIdentityFactory": @NO,
                @"callsLaunchTransactionInitializer": @NO,
                @"callsProcessManagerSharedInstanceIfExists": @NO,
                @"callsProcessManagerSharedInstance": @NO,
                @"callsProcessForIdentity": @NO,
                @"callsRequestFactory": @NO,
                @"callsSceneEntityInitializer": @NO,
                @"callsTransactionBegin": @NO,
                @"callsUpdateSceneTransactionBegin": @NO,
                @"callsUpdateSceneTransactionInitializer": @NO,
                @"callsTransitionParametersHelper": @NO,
                @"modifiesScene": @NO,
                @"launchTransactionCreated": @NO,
                @"launchOwnerCodeSurfaceCaptured": @NO,
                @"processManagerResolved": @NO,
                @"processManagerSingletonIdentityMatched": @NO,
                @"targetProcessAlreadyRegistered": @NO,
                @"observationStatus": observationStatus,
                @"policy": @"main-thread cold one-shot TrollOpen-equivalent owner handoff through update transaction begin, followed only by bounded read-only FBScene presentation-manager contract capture; never create a presenter or window",
                @"launchReturnRegisterCaptured": @NO,
                @"launchReturnRegisterMatchesKnownObject": @NO,
                @"launchReturnRegisterWasNull": @NO,
                @"launchReturnMatchesDelayedProcess": @NO,
                @"launchReturnMatchesDelayedScene": @NO,
                @"launchReturnClassContractResolved": @NO,
                @"processLaunchObservationCompleted": @NO,
                @"processExecutionContextCreated": @NO,
                @"processIdentityCreated": @NO,
                @"providerContractResolved": @NO,
                @"sceneDefinitionContractComplete": @NO,
                @"sceneParametersFrameContractComplete": @NO,
                @"sceneParametersSettingsFrameContractComplete": @NO,
                @"sceneParametersDisplayConfigurationContractComplete": @NO,
                @"sceneParametersSettingsUpdateContractComplete": @NO,
                @"sceneFactoryObservationCompleted": @NO,
                @"sceneFactoryReturnedNormally": @NO,
                @"sceneFactoryReturnedNilAsObserved": @NO,
                @"sceneFactoryTransactionReturned": @NO,
                @"scenePresentationReadOnlyContractComplete": @NO,
                @"launchTransactionCompletionBlockInstalled": @NO,
                @"launchTransactionCompletionInvocationCount": @0,
                @"updateSceneTransactionCompletionBlockInstalled": @NO,
                @"updateSceneTransactionCompletionInvocationCount": @0,
                @"updateSceneTransactionCompletionRanOnMainThread": @NO,
                @"updateSceneTransactionBeginReturnedNormally": @NO,
                @"updateSceneTransactionInitialized": @NO,
                @"updateSceneTransactionStoredCopyContractComplete": @NO,
                @"updateSceneTransactionRuntimeContractComplete": @NO,
                @"transactionBeginReturnedNormally": @NO,
                @"transactionBeginIvarContractResolved": @NO,
                @"runsOnMainThread": @([NSThread isMainThread]),
                @"status": @"about-to-run-scene-factory-transaction-probe",
                @"transitionParametersCreated": @NO
            };
            finishingReport = MFReportSnapshotLocked(
                @"running-main-thread-scene-factory-transaction-probe"
            );
        }
        if (MFReportPersistenceQueue != nil) {
            dispatch_sync(MFReportPersistenceQueue, ^{});
        }
        MFPersistReportSynchronously(finishingReport);

        NSDictionary<NSString *, id> *requestFactoryProbe =
            MFRunRequestFactoryProbe();
        NSDictionary<NSString *, id> *finalReport = nil;
        @synchronized(self) {
            if (![generation isEqualToString:MFCaptureGeneration]) {
                return;
            }
            NSMutableDictionary<NSString *, id> *completedProbe =
                [requestFactoryProbe mutableCopy];
            NSDictionary<NSString *, id> *concurrentProbe =
                MFRequestFactoryProbe ?: @{};
            NSArray<NSString *> *completionOwnedKeys = @[
                @"callsUpdateSceneTransactionBegin",
                @"callsUpdateSceneTransactionInitializer",
                @"launchTransactionCompletionInvocationCount",
                @"launchTransactionCompletionRanOnMainThread",
                @"sceneCreatedByUpdateTransactionInitializer",
                @"updateSceneTransactionCompletionBlockInstalled",
                @"updateSceneTransactionCompletionInvocationCount",
                @"updateSceneTransactionCompletionRanOnMainThread",
                @"updateSceneTransactionBeginReturnedNormally",
                @"updateSceneTransactionDefinitionSnapshotValuesMatch",
                @"updateSceneTransactionInitialized",
                @"updateSceneTransactionInputSettingsFrame",
                @"updateSceneTransactionInitializerReturnedNormally",
                @"updateSceneTransactionParametersSnapshotValuesMatch",
                @"updateSceneTransactionStoredCopyContractComplete",
                @"updateSceneTransactionStoredInputsPointerIdentityMatched",
                @"updateSceneTransactionStoredSettingsFrame",
                @"updateSceneTransactionStoredSnapshotClassesMatch",
                @"updateSceneTransactionStoredSnapshotsAreDistinct",
                @"updateSceneTransactionTransitionContextSnapshotValuesMatch",
                @"sceneObservedAtUpdateTransactionCompletion",
                @"sceneObservedImmediatelyAfterUpdateTransactionBegin",
                @"sceneIdentifierAtCompletion",
                @"sceneIdentifierMatchesTarget",
                @"sceneResolvesByIdentifierToSameObject",
                @"sceneLegacyReadableAtCompletion",
                @"sceneLegacyAtCompletion",
                @"sceneForegroundReadableAtCompletion",
                @"sceneForegroundAtCompletion",
                @"sceneLayerCountAtCompletion",
                @"presentationManagerCreatePresenterTypes",
                @"scenePresentationReadOnlyContractComplete",
                @"callsCreatePresenter"
            ];
            for (NSString *key in completionOwnedKeys) {
                if (concurrentProbe[key] != nil) {
                    completedProbe[key] = concurrentProbe[key];
                }
            }
            NSMutableDictionary<NSString *, id> *mergedObjects =
                [requestFactoryProbe[@"objects"] mutableCopy] ?:
                [NSMutableDictionary dictionary];
            [mergedObjects addEntriesFromDictionary:
                concurrentProbe[@"objects"] ?: @{}];
            completedProbe[@"objects"] = [mergedObjects copy];
            if ([concurrentProbe[
                    @"launchTransactionCompletionInvocationCount"]
                        unsignedIntegerValue] > 0) {
                if (concurrentProbe[@"exceptionName"] != nil) {
                    completedProbe[@"exceptionName"] =
                        concurrentProbe[@"exceptionName"];
                }
                if (concurrentProbe[@"failureReason"] != nil) {
                    completedProbe[@"failureReason"] =
                        concurrentProbe[@"failureReason"];
                }
            }
            completedProbe[@"observationStatus"] = observationStatus;
            MFRequestFactoryProbe = [completedProbe copy];
            BOOL processObservationPending = [requestFactoryProbe[
                    @"callsTransactionBegin"] boolValue] &&
                [requestFactoryProbe[
                    @"transactionBeginReturnedNormally"] boolValue] &&
                [requestFactoryProbe[@"status"] isEqualToString:
                    @"public-transaction-begin-returned-observation-pending"];
            NSString *completionStatus = processObservationPending ?
                @"waiting-process-launch-and-update-initializer-observation" :
                @"completed-owner-handoff-probe-before-delayed-observation";
            finalReport = MFReportSnapshotLocked(completionStatus);
        }
        MFPersistReport(finalReport);
    });
}

@end
