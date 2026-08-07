#import "MFFrontBoardCodeProbe.h"

#import <dlfcn.h>
#import <mach/mach.h>
#import <mach/vm_map.h>
#import <objc/runtime.h>
#import <string.h>
#if __has_include(<ptrauth.h>)
#import <ptrauth.h>
#endif

static CFStringRef const MFFrontBoardCodePreferencesDomain =
    CFSTR("com.xcode.meiflow");
static CFStringRef const MFFrontBoardCodeReportKey =
    CFSTR("SmallWindowFrontBoardCodeReport");

static uintptr_t MFFrontBoardCodeAddress(IMP implementation) {
#if __has_feature(ptrauth_calls)
    return (uintptr_t)ptrauth_strip(implementation,
                                    ptrauth_key_function_pointer);
#else
    return (uintptr_t)implementation;
#endif
}

static NSString *MFFrontBoardHexAddress(uintptr_t address) {
    return [NSString stringWithFormat:@"0x%llx",
                                      (unsigned long long)address];
}

static BOOL MFFrontBoardReadableRegion(
    uintptr_t address,
    NSUInteger requestedLength,
    vm_address_t *regionStart,
    vm_size_t *regionSize,
    vm_prot_t *protection
) {
    vm_address_t candidateStart = (vm_address_t)address;
    vm_size_t candidateSize = 0;
    vm_region_basic_info_data_64_t regionInfo = {0};
    mach_msg_type_number_t regionInfoCount = VM_REGION_BASIC_INFO_COUNT_64;
    mach_port_t objectName = MACH_PORT_NULL;
    kern_return_t result = vm_region_64(
        mach_task_self(),
        &candidateStart,
        &candidateSize,
        VM_REGION_BASIC_INFO_64,
        (vm_region_info_t)&regionInfo,
        &regionInfoCount,
        &objectName
    );
    if (objectName != MACH_PORT_NULL) {
        mach_port_deallocate(mach_task_self(), objectName);
    }
    if (regionStart != NULL) {
        *regionStart = candidateStart;
    }
    if (regionSize != NULL) {
        *regionSize = candidateSize;
    }
    if (protection != NULL) {
        *protection = regionInfo.protection;
    }
    if (result != KERN_SUCCESS ||
        address < (uintptr_t)candidateStart ||
        !(regionInfo.protection & VM_PROT_READ)) {
        return NO;
    }
    uintptr_t regionEnd = (uintptr_t)candidateStart + (uintptr_t)candidateSize;
    return requestedLength <= regionEnd - address;
}

static NSData *MFFrontBoardReadableData(
    uintptr_t address,
    NSUInteger requestedLength
) {
    if (requestedLength == 0 ||
        !MFFrontBoardReadableRegion(address, requestedLength, NULL, NULL, NULL)) {
        return nil;
    }
    return [NSData dataWithBytes:(const void *)address length:requestedLength];
}

static NSDictionary<NSString *, id> *MFFrontBoardAddressCodeSnapshot(
    uintptr_t codeAddress,
    NSUInteger requestedLength,
    NSString *captureMode
) {
    NSMutableDictionary<NSString *, id> *report = [@{
        @"codeAddress": MFFrontBoardHexAddress(codeAddress),
        @"requestedBytes": @(requestedLength),
        @"capturedBytes": @0,
        @"captureMode": captureMode
    } mutableCopy];

    Dl_info symbolInfo = {0};
    if (dladdr((const void *)codeAddress, &symbolInfo) != 0) {
        uintptr_t imageBase = (uintptr_t)symbolInfo.dli_fbase;
        uintptr_t symbolAddress = (uintptr_t)symbolInfo.dli_saddr;
        report[@"imagePath"] = symbolInfo.dli_fname == NULL ? @"" :
            [NSString stringWithUTF8String:symbolInfo.dli_fname];
        report[@"symbolName"] = symbolInfo.dli_sname == NULL ? @"" :
            [NSString stringWithUTF8String:symbolInfo.dli_sname];
        report[@"imageBase"] = MFFrontBoardHexAddress(imageBase);
        report[@"offsetInImage"] = @(codeAddress - imageBase);
        if (symbolAddress != 0 && codeAddress >= symbolAddress) {
            report[@"offsetInSymbol"] = @(codeAddress - symbolAddress);
        }
    }

    vm_address_t regionAddress = 0;
    vm_size_t regionSize = 0;
    vm_prot_t regionProtection = VM_PROT_NONE;
    BOOL readable = MFFrontBoardReadableRegion(
        codeAddress,
        1,
        &regionAddress,
        &regionSize,
        &regionProtection
    );
    report[@"regionStart"] = MFFrontBoardHexAddress((uintptr_t)regionAddress);
    report[@"regionSize"] = @(regionSize);
    report[@"regionProtection"] = @(regionProtection);
    if (!readable) {
        report[@"error"] = @"implementation-region-not-readable";
        return [report copy];
    }

    uintptr_t regionEnd = (uintptr_t)regionAddress + (uintptr_t)regionSize;
    NSUInteger availableLength = regionEnd > codeAddress ?
        (NSUInteger)(regionEnd - codeAddress) : 0;
    NSUInteger captureLength = MIN(MIN(requestedLength, availableLength),
                                   (NSUInteger)2048);
    NSData *code = MFFrontBoardReadableData(codeAddress, captureLength);
    if (code.length == 0) {
        report[@"error"] = @"implementation-region-empty";
        return [report copy];
    }
    report[@"capturedBytes"] = @(code.length);
    report[@"codeBase64"] = [code base64EncodedStringWithOptions:0];
    report[@"success"] = @YES;
    return [report copy];
}

static NSString *MFFrontBoardReadableCString(uintptr_t address) {
    vm_address_t regionAddress = 0;
    vm_size_t regionSize = 0;
    if (!MFFrontBoardReadableRegion(address, 1, &regionAddress, &regionSize, NULL)) {
        return nil;
    }
    uintptr_t regionEnd = (uintptr_t)regionAddress + (uintptr_t)regionSize;
    NSUInteger length = MIN((NSUInteger)(regionEnd - address), (NSUInteger)192);
    NSData *data = MFFrontBoardReadableData(address, length);
    if (data.length == 0) {
        return nil;
    }
    const void *terminator = memchr(data.bytes, '\0', data.length);
    if (terminator == NULL) {
        return nil;
    }
    NSUInteger stringLength = (const uint8_t *)terminator -
        (const uint8_t *)data.bytes;
    return [[NSString alloc] initWithBytes:data.bytes
                                   length:stringLength
                                 encoding:NSUTF8StringEncoding];
}

static NSDictionary<NSString *, id> *MFFrontBoardSelectorStubReport(
    uintptr_t stubAddress
) {
    NSMutableDictionary<NSString *, id> *report = [@{
        @"stubAddress": MFFrontBoardHexAddress(stubAddress),
        @"resolved": @NO,
        @"decoder": @"arm64-adrp-x1-ldr-x1"
    } mutableCopy];
    NSData *stubData = MFFrontBoardReadableData(stubAddress, 32);
    if (stubData.length < 8) {
        report[@"error"] = @"stub-not-readable";
        return [report copy];
    }
    report[@"stubCodeBase64"] = [stubData base64EncodedStringWithOptions:0];
    const uint32_t *instructions = stubData.bytes;
    for (NSUInteger index = 0; index + 1 < stubData.length / 4; index++) {
        uint32_t adrp = instructions[index];
        uint32_t ldr = instructions[index + 1];
        BOOL isAdrpX1 = (adrp & 0x9F00001F) == 0x90000001;
        BOOL isLdrX1FromX1 = (ldr & 0xFFC003FF) == 0xF9400021;
        if (!isAdrpX1 || !isLdrX1FromX1) {
            continue;
        }
        int64_t immediate = (int64_t)(((adrp >> 5) & 0x7FFFF) << 2) |
            (int64_t)((adrp >> 29) & 0x3);
        if (immediate & (1LL << 20)) {
            immediate -= (1LL << 21);
        }
        uintptr_t instructionAddress = stubAddress + index * 4;
        uintptr_t selectorPage = (instructionAddress & ~(uintptr_t)0xFFF) +
            (uintptr_t)(immediate << 12);
        uintptr_t selectorReferenceAddress = selectorPage +
            (uintptr_t)(((ldr >> 10) & 0xFFF) * sizeof(uintptr_t));
        report[@"selectorReferenceAddress"] =
            MFFrontBoardHexAddress(selectorReferenceAddress);
        NSData *selectorReference = MFFrontBoardReadableData(
            selectorReferenceAddress,
            sizeof(uintptr_t)
        );
        if (selectorReference.length != sizeof(uintptr_t)) {
            report[@"error"] = @"selector-reference-not-readable";
            return [report copy];
        }
        uintptr_t selectorAddress = 0;
        [selectorReference getBytes:&selectorAddress length:sizeof(selectorAddress)];
        report[@"selectorAddressRaw"] = MFFrontBoardHexAddress(selectorAddress);
        NSString *selectorName = MFFrontBoardReadableCString(selectorAddress);
#if __has_feature(ptrauth_calls)
        if (selectorName.length == 0) {
            selectorAddress = (uintptr_t)ptrauth_strip(
                (void *)selectorAddress,
                ptrauth_key_process_independent_data
            );
            report[@"selectorAddressStripped"] =
                MFFrontBoardHexAddress(selectorAddress);
            selectorName = MFFrontBoardReadableCString(selectorAddress);
        }
#endif
        if (selectorName.length == 0) {
            report[@"error"] = @"selector-name-not-readable";
            return [report copy];
        }
        report[@"selectorName"] = selectorName;
        report[@"resolved"] = @YES;
        return [report copy];
    }
    report[@"error"] = @"unsupported-selector-stub-shape";
    return [report copy];
}

static NSDictionary<NSString *, id> *MFFrontBoardBranchTargetReport(
    uintptr_t functionAddress,
    NSUInteger instructionOffset,
    NSString *label
) {
    NSMutableDictionary<NSString *, id> *report = [@{
        @"label": label,
        @"functionAddress": MFFrontBoardHexAddress(functionAddress),
        @"instructionOffset": @(instructionOffset),
        @"instructionAddress": MFFrontBoardHexAddress(
            functionAddress + instructionOffset
        ),
        @"resolved": @NO
    } mutableCopy];
    NSData *instructionData = MFFrontBoardReadableData(
        functionAddress + instructionOffset,
        sizeof(uint32_t)
    );
    if (instructionData.length != sizeof(uint32_t)) {
        report[@"error"] = @"branch-instruction-not-readable";
        return [report copy];
    }
    uint32_t instruction = 0;
    [instructionData getBytes:&instruction length:sizeof(instruction)];
    report[@"instruction"] = [NSString stringWithFormat:@"0x%08x", instruction];
    uint32_t opcode = instruction & 0xFC000000;
    if (opcode != 0x94000000 && opcode != 0x14000000) {
        report[@"error"] = @"instruction-is-not-b-or-bl";
        return [report copy];
    }
    int64_t immediate = instruction & 0x03FFFFFF;
    if (immediate & 0x02000000) {
        immediate |= ~0x03FFFFFFLL;
    }
    int64_t displacement = immediate << 2;
    uintptr_t targetAddress = (uintptr_t)(
        (int64_t)(functionAddress + instructionOffset) + displacement
    );
    report[@"branchKind"] = opcode == 0x94000000 ? @"bl" : @"b";
    report[@"targetAddress"] = MFFrontBoardHexAddress(targetAddress);
    report[@"targetCode"] = MFFrontBoardAddressCodeSnapshot(
        targetAddress,
        64,
        @"read-only-branch-target-bytes"
    );
    report[@"selectorStub"] = MFFrontBoardSelectorStubReport(targetAddress);
    report[@"resolved"] = @YES;
    return [report copy];
}

static NSDictionary<NSString *, id> *MFFrontBoardMethodCodeSnapshot(
    NSString *className,
    NSString *selectorName,
    NSUInteger requestedLength
) {
    Class candidate = NSClassFromString(className);
    SEL selector = NSSelectorFromString(selectorName);
    Method method = candidate == Nil ? NULL :
        class_getInstanceMethod(candidate, selector);
    const char *types = method == NULL ? NULL : method_getTypeEncoding(method);
    NSMutableDictionary<NSString *, id> *report = [@{
        @"className": className,
        @"selectorName": selectorName,
        @"available": @(method != NULL),
        @"types": types == NULL ? @"" : [NSString stringWithUTF8String:types],
        @"requestedBytes": @(requestedLength),
        @"capturedBytes": @0,
        @"captureMode": @"read-only-method-implementation-bytes"
    } mutableCopy];
    if (method == NULL) {
        return [report copy];
    }

    uintptr_t codeAddress = MFFrontBoardCodeAddress(method_getImplementation(method));
    [report addEntriesFromDictionary:MFFrontBoardAddressCodeSnapshot(
        codeAddress,
        requestedLength,
        @"read-only-method-implementation-bytes"
    )];
    return [report copy];
}

@implementation MFFrontBoardCodeProbe

+ (void)captureTransactionCodeSurface {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self captureTransactionCodeSurface];
        });
        return;
    }

    NSDictionary<NSString *, id> *methods = @{
        @"transactionInitializer": MFFrontBoardMethodCodeSnapshot(
            @"FBUpdateSceneTransaction",
            @"initWithSceneToUpdate:newSettings:transitionContext:",
            1024
        ),
        @"transactionDefinitionInitializer": MFFrontBoardMethodCodeSnapshot(
            @"FBUpdateSceneTransaction",
            @"_initWithSceneDefinition:parameters:transitionContext:",
            768
        ),
        @"sceneIsLegacy": MFFrontBoardMethodCodeSnapshot(
            @"FBScene", @"isLegacy", 128
        ),
        @"scenePrivateIsLegacy": MFFrontBoardMethodCodeSnapshot(
            @"FBScene", @"_isLegacy", 128
        ),
        @"sceneUpdateSettings": MFFrontBoardMethodCodeSnapshot(
            @"FBScene", @"updateSettings:withTransitionContext:completion:", 768
        ),
        @"workspaceHandleUpdate": MFFrontBoardMethodCodeSnapshot(
            @"FBSceneWorkspace",
            @"scene:handleUpdateToSettings:withTransitionContext:completion:",
            768
        )
    };

    Method transactionMethod = class_getInstanceMethod(
        NSClassFromString(@"FBUpdateSceneTransaction"),
        NSSelectorFromString(@"initWithSceneToUpdate:newSettings:transitionContext:")
    );
    Method sceneIsLegacyMethod = class_getInstanceMethod(
        NSClassFromString(@"FBScene"),
        NSSelectorFromString(@"isLegacy")
    );
    uintptr_t transactionAddress = transactionMethod == NULL ? 0 :
        MFFrontBoardCodeAddress(method_getImplementation(transactionMethod));
    uintptr_t sceneIsLegacyAddress = sceneIsLegacyMethod == NULL ? 0 :
        MFFrontBoardCodeAddress(method_getImplementation(sceneIsLegacyMethod));
    NSDictionary<NSString *, id> *branchAnalysis = @{
        @"preflightFactoryCall": transactionAddress == 0 ? @{} :
            MFFrontBoardBranchTargetReport(
                transactionAddress,
                0x58,
                @"first-object-producing-call-before-legacy-guard"
            ),
        @"preflightSceneTransformCall": transactionAddress == 0 ? @{} :
            MFFrontBoardBranchTargetReport(
                transactionAddress,
                0x68,
                @"scene-transform-call-before-legacy-guard"
            ),
        @"legacyPredicateCall": transactionAddress == 0 ? @{} :
            MFFrontBoardBranchTargetReport(
                transactionAddress,
                0x7C,
                @"boolean-call-guarding-0.5.9-breakpoint"
            ),
        @"parametersSourceCall": transactionAddress == 0 ? @{} :
            MFFrontBoardBranchTargetReport(
                transactionAddress,
                0x88,
                @"object-call-after-legacy-guard"
            ),
        @"settingsMergeCall": transactionAddress == 0 ? @{} :
            MFFrontBoardBranchTargetReport(
                transactionAddress,
                0x98,
                @"new-settings-argument-call"
            ),
        @"sceneDefinitionSourceCall": transactionAddress == 0 ? @{} :
            MFFrontBoardBranchTargetReport(
                transactionAddress,
                0xA0,
                @"scene-definition-producing-call"
            ),
        @"definitionInitializerDispatch": transactionAddress == 0 ? @{} :
            MFFrontBoardBranchTargetReport(
                transactionAddress,
                0xBC,
                @"dispatch-after-legacy-guard"
            ),
        @"sceneIsLegacyForwarder": sceneIsLegacyAddress == 0 ? @{} :
            MFFrontBoardBranchTargetReport(
                sceneIsLegacyAddress,
                0,
                @"public-isLegacy-forward-branch"
            )
    };

    BOOL allRequiredAvailable =
        [methods[@"transactionInitializer"][@"success"] boolValue] &&
        [methods[@"sceneIsLegacy"][@"success"] boolValue] &&
        [methods[@"sceneUpdateSettings"][@"success"] boolValue] &&
        [methods[@"workspaceHandleUpdate"][@"success"] boolValue];
    NSDictionary<NSString *, id> *report = @{
        @"capturedAt": [NSDate date],
        @"generation": NSUUID.UUID.UUIDString,
        @"packageVersion": @"0.5.15",
        @"reportSchemaVersion": @3,
        @"trigger": @"settings-button",
        @"processIdentifier": @(NSProcessInfo.processInfo.processIdentifier),
        @"operatingSystem": NSProcessInfo.processInfo.operatingSystemVersionString,
        @"probeMode": @"read-only-frontboard-method-code",
        @"status": allRequiredAvailable ? @"completed" : @"partial",
        @"success": @(allRequiredAvailable),
        @"callsCapturedMethods": @NO,
        @"createsScene": @NO,
        @"createsTransaction": @NO,
        @"updatesSceneSettings": @NO,
        @"activatesScene": @NO,
        @"createsWindow": @NO,
        @"createsHostView": @NO,
        @"acquiresAssertion": @NO,
        @"methods": methods,
        @"branchAnalysis": branchAnalysis,
        @"knownCrashEvidence": @{
            @"initializerBreakpointOffset": @0x214,
            @"guardedBooleanCallOffset": @0x7C,
            @"guardBranchOffset": @0x80,
            @"guardBranchKind": @"tbz-w0-bit0"
        }
    };
    CFPreferencesSetAppValue(MFFrontBoardCodeReportKey,
                             (__bridge CFPropertyListRef)report,
                             MFFrontBoardCodePreferencesDomain);
    Boolean synchronized = CFPreferencesAppSynchronize(
        MFFrontBoardCodePreferencesDomain
    );
    NSLog(@"[MeiFlow] frontboard-code probe stage=%@ mode=read-only persisted=%@",
          report[@"status"], synchronized ? @"yes" : @"no");
}

@end
