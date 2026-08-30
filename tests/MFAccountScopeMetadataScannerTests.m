#import <Foundation/Foundation.h>

#import "../QuickReply/MFAccountScopeMetadataScanner.h"

static NSUInteger MFAccountScopeSyntheticInvocationCount = 0;

@interface MFAccountScopeSyntheticManager : NSObject
@property (nonatomic, copy) NSString *currentAccountProfile;
+ (id)sharedAccountCenter;
- (id)currentUserAccount;
- (void)accountDidChange:(id)value;
- (void)logoutCompleted;
- (id)peerAccountSession;
@end

@interface MFAccountScopeSyntheticChild : MFAccountScopeSyntheticManager
- (void)loginCompleted;
@end

@interface MFUserManager : NSObject
- (id)currentUser;
- (id)currentUID;
- (id)currentValue;
@end

@implementation MFAccountScopeSyntheticManager
@dynamic currentAccountProfile;
+ (id)sharedAccountCenter { MFAccountScopeSyntheticInvocationCount++; return nil; }
- (id)currentUserAccount { MFAccountScopeSyntheticInvocationCount++; return nil; }
- (void)accountDidChange:(id)value { (void)value; MFAccountScopeSyntheticInvocationCount++; }
- (void)logoutCompleted { MFAccountScopeSyntheticInvocationCount++; }
- (id)peerAccountSession { MFAccountScopeSyntheticInvocationCount++; return nil; }
@end

@implementation MFAccountScopeSyntheticChild
- (void)loginCompleted { MFAccountScopeSyntheticInvocationCount++; }
@end

@implementation MFUserManager
- (id)currentUser { MFAccountScopeSyntheticInvocationCount++; return nil; }
- (id)currentUID { MFAccountScopeSyntheticInvocationCount++; return nil; }
- (id)currentValue { MFAccountScopeSyntheticInvocationCount++; return nil; }
@end

static void MFAssertTokens(NSString *identifier, NSArray<NSString *> *expected) {
    NSCAssert([MFAccountScopeMetadataTokenizeIdentifier(identifier) isEqualToArray:expected], @"unexpected identifier tokens");
}

static NSString *MFCreateFixtureTree(void) {
    char template[] = "/private/tmp/mf-account-scope-image.XXXXXX";
    char *path = mkdtemp(template);
    NSCAssert(path != NULL, @"mkdtemp failed");
    NSString *root = [[NSFileManager defaultManager] stringWithFileSystemRepresentation:path length:strlen(path)];
    NSFileManager *manager = [NSFileManager defaultManager];
    NSArray<NSString *> *directories = @[
        @"QQ.app/Frameworks/AccountKit.framework",
        @"QQ.app/Frameworks/Escape.framework",
        @"QQ.app.fake/Frameworks/AccountKit.framework",
        @"Outside/Accounts.framework",
    ];
    for (NSString *relativePath in directories) {
        NSError *error = nil;
        BOOL created = [manager createDirectoryAtPath:[root stringByAppendingPathComponent:relativePath]
                         withIntermediateDirectories:YES attributes:nil error:&error];
        NSCAssert(created && error == nil, @"fixture directory failed");
    }
    NSArray<NSString *> *files = @[
        @"QQ.app/QQ",
        @"QQ.app/Frameworks/AccountKit.framework/AccountKit",
        @"QQ.app/Frameworks/libPassport.dylib",
        @"QQ.app/Frameworks/MeiFlow.dylib",
        @"QQ.app.fake/Frameworks/AccountKit.framework/AccountKit",
        @"Outside/Accounts.framework/Accounts",
        @"Outside/Escape",
    ];
    for (NSString *relativePath in files) {
        NSString *filePath = [root stringByAppendingPathComponent:relativePath];
        BOOL created = [manager createFileAtPath:filePath contents:[NSData data] attributes:nil];
        NSCAssert(created, @"fixture file failed");
    }
    NSError *symlinkError = nil;
    BOOL symlinked = [manager createSymbolicLinkAtPath:[root stringByAppendingPathComponent:@"QQ.app/Frameworks/Escape.framework/Escape"]
                                     withDestinationPath:[root stringByAppendingPathComponent:@"Outside/Escape"]
                                                error:&symlinkError];
    NSCAssert(symlinked && symlinkError == nil, @"fixture symlink failed");
    return root;
}

static void MFTestTokenizerAndImageClassification(void) {
    MFAssertTokens(@"QQAccountView2FA", (@[@"qq", @"account", @"view", @"2", @"fa"]));
    MFAssertTokens(@"current_account-user", (@[@"current", @"account", @"user"]));
    NSCAssert(MFAccountScopeMetadataTokenizeIdentifier([@"A" stringByPaddingToLength:257 withString:@"A" startingAtIndex:0]).count == 0, @"overlong identifier accepted");
    NSCAssert(MFAccountScopeMetadataTokenizeIdentifier(@"account\nvalue").count == 0, @"control identifier accepted");
    NSCAssert(MFAccountScopeMetadataIdentifierLooksLikeAccountSurface(@"UserCenterViewController"), @"exact user-center pair rejected");
    NSCAssert(MFAccountScopeMetadataIdentifierLooksLikeAccountSurface(@"AccountSecurityViewController"), @"single surface anchor rejected");
    NSCAssert(!MFAccountScopeMetadataIdentifierLooksLikeAccountSurface(@"UserListViewController"), @"generic user page admitted");
    NSCAssert(!MFAccountScopeMetadataIdentifierLooksLikeAccountSurface(@"GenericCenterViewController"), @"generic center page admitted");
    NSCAssert([MFAccountScopeMetadataPercentEncodeLogValue(@"setAccount:value", 256) isEqualToString:@"setAccount:value"], @"safe log text changed");
    NSCAssert([MFAccountScopeMetadataPercentEncodeLogValue(@"@16@0:8 ^v", 256) isEqualToString:@"%4016%400:8%20%5Ev"], @"unsafe log text not encoded");
    NSCAssert(MFAccountScopeMetadataPercentEncodeLogValue(@"bad\nvalue", 256) == nil, @"control log text accepted");

    NSCAssert([MFAccountScopeMetadataMemberKindToken(MFAccountScopeMetadataMemberKindInstanceMethod) isEqualToString:@"instance-method"], @"member token mismatch");
    NSCAssert([MFAccountScopeMetadataMemberKindToken(MFAccountScopeMetadataMemberKindClassMethod) isEqualToString:@"class-method"], @"member token mismatch");
    NSCAssert([MFAccountScopeMetadataMemberKindToken(MFAccountScopeMetadataMemberKindInstanceProperty) isEqualToString:@"instance-property"], @"member token mismatch");
    NSCAssert([MFAccountScopeMetadataMemberKindToken(MFAccountScopeMetadataMemberKindClassProperty) isEqualToString:@"class-property"], @"member token mismatch");
    NSCAssert([MFAccountScopeMetadataCandidateKindToken(MFAccountScopeMetadataCandidateKindAccountValueMetadata) isEqualToString:@"account-value-metadata"], @"candidate token mismatch");
    NSCAssert([MFAccountScopeMetadataCandidateKindToken(MFAccountScopeMetadataCandidateKindCurrentAccountGetterMetadata) isEqualToString:@"current-account-getter-metadata"], @"candidate token mismatch");
    NSCAssert([MFAccountScopeMetadataCandidateKindToken(MFAccountScopeMetadataCandidateKindLoginTransitionNamedMetadata) isEqualToString:@"login-transition-named-metadata"], @"candidate token mismatch");
    NSCAssert([MFAccountScopeMetadataCandidateKindToken(MFAccountScopeMetadataCandidateKindLogoutTransitionNamedMetadata) isEqualToString:@"logout-transition-named-metadata"], @"candidate token mismatch");
    NSCAssert([MFAccountScopeMetadataCandidateKindToken(MFAccountScopeMetadataCandidateKindSwitchTransitionNamedMetadata) isEqualToString:@"switch-transition-named-metadata"], @"candidate token mismatch");
    NSCAssert([MFAccountScopeMetadataImageOriginToken(MFAccountScopeMetadataImageOriginNone) isEqualToString:@"none"], @"image token mismatch");
    NSCAssert([MFAccountScopeMetadataImageOriginToken(MFAccountScopeMetadataImageOriginMainExecutable) isEqualToString:@"main-executable"], @"image token mismatch");
    NSCAssert([MFAccountScopeMetadataImageOriginToken(MFAccountScopeMetadataImageOriginEmbeddedFramework) isEqualToString:@"embedded-framework"], @"image token mismatch");
    NSCAssert([MFAccountScopeMetadataImageOriginToken(MFAccountScopeMetadataImageOriginEmbeddedDylib) isEqualToString:@"embedded-dylib"], @"image token mismatch");
    NSCAssert([MFAccountScopeMetadataImageOriginToken(MFAccountScopeMetadataImageOriginExternal) isEqualToString:@"external"], @"image token mismatch");
    NSCAssert([MFAccountScopeMetadataImageOriginToken(MFAccountScopeMetadataImageOriginUnresolved) isEqualToString:@"unresolved"], @"image token mismatch");
    NSCAssert([MFAccountScopeMetadataTerminalReasonToken(MFAccountScopeMetadataTerminalReasonComplete) isEqualToString:@"complete"], @"terminal token mismatch");
    NSCAssert([MFAccountScopeMetadataTerminalReasonToken(MFAccountScopeMetadataTerminalReasonNoCandidate) isEqualToString:@"no-candidate"], @"terminal token mismatch");
    NSCAssert([MFAccountScopeMetadataTerminalReasonToken(MFAccountScopeMetadataTerminalReasonInvalidConfiguration) isEqualToString:@"invalid-configuration"], @"terminal token mismatch");
    NSCAssert([MFAccountScopeMetadataTerminalReasonToken(MFAccountScopeMetadataTerminalReasonClassListUnavailable) isEqualToString:@"class-list-unavailable"], @"terminal token mismatch");
    NSCAssert([MFAccountScopeMetadataTerminalReasonToken(MFAccountScopeMetadataTerminalReasonImageOwnershipUnresolved) isEqualToString:@"image-ownership-unresolved"], @"terminal token mismatch");
    NSCAssert([MFAccountScopeMetadataTerminalReasonToken(MFAccountScopeMetadataTerminalReasonRuntimeClassLimit) isEqualToString:@"runtime-class-limit"], @"terminal token mismatch");
    NSCAssert([MFAccountScopeMetadataTerminalReasonToken(MFAccountScopeMetadataTerminalReasonOwnerClassLimit) isEqualToString:@"owner-class-limit"], @"terminal token mismatch");
    NSCAssert([MFAccountScopeMetadataTerminalReasonToken(MFAccountScopeMetadataTerminalReasonMethodLimit) isEqualToString:@"method-limit"], @"terminal token mismatch");
    NSCAssert([MFAccountScopeMetadataTerminalReasonToken(MFAccountScopeMetadataTerminalReasonPropertyLimit) isEqualToString:@"property-limit"], @"terminal token mismatch");
    NSCAssert([MFAccountScopeMetadataTerminalReasonToken(MFAccountScopeMetadataTerminalReasonResultLimit) isEqualToString:@"result-limit"], @"terminal token mismatch");

    NSString *root = MFCreateFixtureTree();
    NSString *bundle = [root stringByAppendingPathComponent:@"QQ.app"];
    NSString *executable = [bundle stringByAppendingPathComponent:@"QQ"];
    NSDictionary<NSString *, NSNumber *> *expectations = @{
        [bundle stringByAppendingPathComponent:@"QQ"]: @(MFAccountScopeMetadataImageOriginMainExecutable),
        [bundle stringByAppendingPathComponent:@"Frameworks/AccountKit.framework/AccountKit"]: @(MFAccountScopeMetadataImageOriginEmbeddedFramework),
        [bundle stringByAppendingPathComponent:@"Frameworks/libPassport.dylib"]: @(MFAccountScopeMetadataImageOriginEmbeddedDylib),
        [bundle stringByAppendingPathComponent:@"Frameworks/MeiFlow.dylib"]: @(MFAccountScopeMetadataImageOriginExternal),
        [root stringByAppendingPathComponent:@"QQ.app.fake/Frameworks/AccountKit.framework/AccountKit"]: @(MFAccountScopeMetadataImageOriginExternal),
        [root stringByAppendingPathComponent:@"Outside/Accounts.framework/Accounts"]: @(MFAccountScopeMetadataImageOriginExternal),
        [bundle stringByAppendingPathComponent:@"Frameworks/Escape.framework/Escape"]: @(MFAccountScopeMetadataImageOriginExternal),
    };
    for (NSString *imagePath in expectations) {
        MFAccountScopeMetadataImageOrigin actual = MFAccountScopeMetadataClassifyImagePath(imagePath, bundle, executable);
        NSCAssert(actual == expectations[imagePath].unsignedIntegerValue, @"image ownership mismatch");
    }
    NSCAssert(MFAccountScopeMetadataClassifyImagePath(@"", bundle, executable) == MFAccountScopeMetadataImageOriginUnresolved, @"empty image path resolved");
    NSCAssert(MFAccountScopeMetadataClassifyImagePath([root stringByAppendingPathComponent:@"Missing"], bundle, executable) == MFAccountScopeMetadataImageOriginUnresolved, @"missing image path resolved");
    NSError *removalError = nil;
    BOOL removed = [[NSFileManager defaultManager] removeItemAtPath:root error:&removalError];
    NSCAssert(removed && removalError == nil, @"fixture removal failed");
}

static MFAccountScopeMetadataScanConfiguration *MFCreateConfiguration(void) {
    NSMutableSet<NSString *> *discovery = [NSMutableSet setWithArray:@[@"account", @"profile", @"user"]];
    MFAccountScopeMetadataScanConfiguration *configuration = [[MFAccountScopeMetadataScanConfiguration alloc]
        initWithPlatformIdentifier:@"host-test"
        ownerDiscoveryTokens:discovery
        strongAccountAnchorTokens:[NSSet setWithArray:@[@"account", @"profile"]]
        currentTokens:[NSSet setWithArray:@[@"current"]]
        loginTokens:[NSSet setWithArray:@[@"login"]]
        logoutTokens:[NSSet setWithArray:@[@"logout"]]
        switchTokens:[NSSet setWithArray:@[@"change"]]
        conversationExclusionTokens:[NSSet setWithArray:@[@"peer", @"session"]]];
    [discovery removeObject:@"account"];
    NSCAssert([configuration.ownerDiscoveryTokens containsObject:@"account"], @"configuration did not defensively copy vocabularies");
    return configuration;
}

static NSString *MFMetadataKey(MFAccountScopeMetadataCandidate *candidate) {
    return [NSString stringWithFormat:@"%@/%@/%@", candidate.className, MFAccountScopeMetadataMemberKindToken(candidate.memberKind), candidate.memberName];
}

static void MFTestDirectMetadataScan(void) {
    MFAccountScopeSyntheticInvocationCount = 0;
    MFAccountScopeMetadataScanResult *result = MFAccountScopeMetadataScanRuntime(MFCreateConfiguration());
    NSMutableArray<MFAccountScopeMetadataCandidate *> *syntheticCandidates = [NSMutableArray array];
    for (MFAccountScopeMetadataCandidate *row in result.candidates) {
        if ([row.className hasPrefix:@"MFAccountScopeSynthetic"] || [row.className isEqualToString:@"MFUserManager"]) {
            [syntheticCandidates addObject:row];
        }
    }
    NSCAssert(syntheticCandidates.count == 7, @"synthetic candidate set differs");
    NSCAssert(MFAccountScopeSyntheticInvocationCount == 0, @"scanner invoked a candidate member");
    NSCAssert(result.terminalReason == MFAccountScopeMetadataTerminalReasonComplete, @"unexpected scan terminal reason");
    NSCAssert(!result.truncated, @"host scan unexpectedly truncated");
    NSCAssert(result.evidenceComplete, @"host scan evidence incomplete");
    NSCAssert([[result.candidates class] isSubclassOfClass:[NSArray class]], @"result candidates are not an array");
    MFAccountScopeMetadataScanResult *resultCopy = [result copy];
    NSCAssert([resultCopy.candidates isEqualToArray:result.candidates], @"result copy changed candidate contents");

    NSMutableDictionary<NSString *, MFAccountScopeMetadataCandidate *> *index = [NSMutableDictionary dictionary];
    for (MFAccountScopeMetadataCandidate *candidate in syntheticCandidates) {
        index[MFMetadataKey(candidate)] = candidate;
        NSCAssert(candidate.ownerIdentityMatchesScannedClass, @"candidate owner is not direct scanned class");
        NSCAssert(candidate.ownerImageName.length > 0, @"candidate leaks no owner basename");
        NSCAssert(![candidate.ownerImageName containsString:@"/"], @"candidate retained full owner path");
        NSCAssert(candidate.ruleVersion.length > 0, @"candidate lacks rule version");
    }
    NSDictionary<NSString *, NSString *> *expectedKinds = @{
        @"MFAccountScopeSyntheticManager/instance-property/currentAccountProfile": @"current-account-getter-metadata",
        @"MFAccountScopeSyntheticManager/class-method/sharedAccountCenter": @"account-value-metadata",
        @"MFAccountScopeSyntheticManager/instance-method/currentUserAccount": @"current-account-getter-metadata",
        @"MFAccountScopeSyntheticManager/instance-method/accountDidChange:": @"switch-transition-named-metadata",
        @"MFAccountScopeSyntheticManager/instance-method/logoutCompleted": @"logout-transition-named-metadata",
        @"MFAccountScopeSyntheticChild/instance-method/loginCompleted": @"login-transition-named-metadata",
        @"MFUserManager/instance-method/currentUser": @"current-account-getter-metadata",
    };
    for (NSString *key in expectedKinds) {
        MFAccountScopeMetadataCandidate *candidate = index[key];
        NSCAssert(candidate != nil, @"required direct metadata candidate missing");
        NSCAssert([MFAccountScopeMetadataCandidateKindToken(candidate.candidateKind) isEqualToString:expectedKinds[key]], @"candidate classification mismatch");
        NSCAssert([candidate.ruleVersion isEqualToString:@"account-metadata-v2"], @"rule version mismatch");
    }
    MFAccountScopeMetadataCandidate *property = index[@"MFAccountScopeSyntheticManager/instance-property/currentAccountProfile"];
    NSCAssert(property.argumentCount == 0 && property.typeEncoding.length == 0, @"property ABI metadata mismatch");
    NSCAssert(property.implementationImageOrigin == MFAccountScopeMetadataImageOriginNone && !property.implementationOffsetKnown && property.implementationOffset == 0, @"property implementation metadata mismatch");
    MFAccountScopeMetadataCandidate *method = index[@"MFAccountScopeSyntheticManager/instance-method/currentUserAccount"];
    NSCAssert(method.argumentCount == 2 && method.typeEncoding.length > 0, @"method ABI metadata mismatch");
    NSCAssert(method.implementationImageOrigin == MFAccountScopeMetadataImageOriginMainExecutable, @"method implementation ownership mismatch");
    MFAccountScopeMetadataCandidate *currentUser = index[@"MFUserManager/instance-method/currentUser"];
    NSCAssert(currentUser.derivedCurrentUserSubjectMatched && !currentUser.strongAccountAnchorMatched && !currentUser.memberStrongAccountAnchorMatched && currentUser.genericContainerOnly, @"derived current-user rule mismatch");
    NSCAssert(index[@"MFUserManager/instance-method/currentUID"] == nil, @"bare current UID admitted");
    NSCAssert(index[@"MFAccountScopeSyntheticManager/instance-method/peerAccountSession"] == nil, @"conversation member admitted");
    NSCAssert(result.conversationExcludedMemberCount > 0, @"conversation exclusion was not counted");
    NSCAssert(index[@"MFUserManager/instance-method/currentValue"] == nil, @"generic current value admitted");

    NSArray<MFAccountScopeMetadataCandidate *> *copied = [[result.candidates copy] mutableCopy];
    NSUInteger originalCount = result.candidates.count;
    [(NSMutableArray *)copied removeAllObjects];
    NSCAssert(result.candidates.count == originalCount, @"result candidates are mutable through a returned copy");
}

int main(void) {
    @autoreleasepool {
        MFTestTokenizerAndImageClassification();
        MFTestDirectMetadataScan();
    }
    return 0;
}
