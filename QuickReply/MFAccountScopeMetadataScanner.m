#import "MFAccountScopeMetadataScanner.h"

#import <dlfcn.h>
#import <objc/runtime.h>

#if __has_include(<ptrauth.h>)
#import <ptrauth.h>
#endif

NSUInteger const MFAccountScopeMetadataMaximumRuntimeClasses = 32768;
NSUInteger const MFAccountScopeMetadataMaximumOwnerClasses = 2048;
NSUInteger const MFAccountScopeMetadataMaximumMethodsPerClass = 256;
NSUInteger const MFAccountScopeMetadataMaximumPropertiesPerClass = 128;
NSUInteger const MFAccountScopeMetadataMaximumResults = 96;
NSUInteger const MFAccountScopeMetadataMaximumIdentifierBytes = 256;
NSUInteger const MFAccountScopeMetadataMaximumTypeBytes = 256;
NSUInteger const MFAccountScopeMetadataMaximumPropertyAttributeBytes = 512;
NSUInteger const MFAccountScopeMetadataMaximumTokensPerIdentifier = 32;

static NSString * const MFAccountScopeMetadataRuleVersion = @"account-metadata-v2";

@interface MFAccountScopeMetadataCandidate ()
@property (nonatomic, copy, readwrite) NSString *className;
@property (nonatomic, copy, readwrite) NSString *memberName;
@property (nonatomic, assign, readwrite) MFAccountScopeMetadataMemberKind memberKind;
@property (nonatomic, assign, readwrite) MFAccountScopeMetadataCandidateKind candidateKind;
@property (nonatomic, copy, readwrite) NSString *typeEncoding;
@property (nonatomic, assign, readwrite) NSUInteger argumentCount;
@property (nonatomic, copy, readwrite) NSString *propertyAttributes;
@property (nonatomic, copy, readwrite) NSString *directOwnerName;
@property (nonatomic, assign, readwrite) BOOL ownerIdentityMatchesScannedClass;
@property (nonatomic, copy, readwrite) NSString *ownerImageName;
@property (nonatomic, copy, readwrite) NSString *implementationImageName;
@property (nonatomic, assign, readwrite) MFAccountScopeMetadataImageOrigin ownerImageOrigin;
@property (nonatomic, assign, readwrite) MFAccountScopeMetadataImageOrigin implementationImageOrigin;
@property (nonatomic, assign, readwrite) BOOL implementationOffsetKnown;
@property (nonatomic, assign, readwrite) uint64_t implementationOffset;
@property (nonatomic, assign, readwrite) BOOL strongAccountAnchorMatched;
@property (nonatomic, assign, readwrite) BOOL memberStrongAccountAnchorMatched;
@property (nonatomic, assign, readwrite) BOOL derivedCurrentUserSubjectMatched;
@property (nonatomic, assign, readwrite) BOOL genericContainerOnly;
@property (nonatomic, assign, readwrite) BOOL conversationExcluded;
@property (nonatomic, assign, readwrite) BOOL getterShapeMatched;
@property (nonatomic, assign, readwrite) BOOL transitionNameMatched;
@property (nonatomic, assign, readwrite) BOOL classificationRuleMatched;
@property (nonatomic, copy, readwrite) NSString *ruleVersion;
@end

@interface MFAccountScopeMetadataScanResult ()
@property (nonatomic, copy, readwrite) NSArray<MFAccountScopeMetadataCandidate *> *candidates;
@property (nonatomic, assign, readwrite) NSUInteger runtimeClassCount;
@property (nonatomic, assign, readwrite) NSUInteger ownerClassCount;
@property (nonatomic, assign, readwrite) NSUInteger scannedClassCount;
@property (nonatomic, assign, readwrite) NSUInteger examinedMethodCount;
@property (nonatomic, assign, readwrite) NSUInteger examinedPropertyCount;
@property (nonatomic, assign, readwrite) NSUInteger appOwnedImageCount;
@property (nonatomic, assign, readwrite) NSUInteger externalImageCount;
@property (nonatomic, assign, readwrite) NSUInteger unresolvedImageCount;
@property (nonatomic, assign, readwrite) NSUInteger conversationExcludedMemberCount;
@property (nonatomic, assign, readwrite) BOOL truncated;
@property (nonatomic, assign, readwrite) BOOL evidenceComplete;
@property (nonatomic, assign, readwrite) MFAccountScopeMetadataTerminalReason terminalReason;
@end

@implementation MFAccountScopeMetadataScanConfiguration

- (instancetype)initWithPlatformIdentifier:(NSString *)platformIdentifier
                     ownerDiscoveryTokens:(NSSet<NSString *> *)ownerDiscoveryTokens
                 strongAccountAnchorTokens:(NSSet<NSString *> *)strongAccountAnchorTokens
                             currentTokens:(NSSet<NSString *> *)currentTokens
                               loginTokens:(NSSet<NSString *> *)loginTokens
                              logoutTokens:(NSSet<NSString *> *)logoutTokens
                              switchTokens:(NSSet<NSString *> *)switchTokens
               conversationExclusionTokens:(NSSet<NSString *> *)conversationExclusionTokens {
    self = [super init];
    if (self) {
        _platformIdentifier = [platformIdentifier copy];
        _ownerDiscoveryTokens = [ownerDiscoveryTokens copy];
        _strongAccountAnchorTokens = [strongAccountAnchorTokens copy];
        _currentTokens = [currentTokens copy];
        _loginTokens = [loginTokens copy];
        _logoutTokens = [logoutTokens copy];
        _switchTokens = [switchTokens copy];
        _conversationExclusionTokens = [conversationExclusionTokens copy];
    }
    return self;
}

@end

@implementation MFAccountScopeMetadataCandidate
- (id)copyWithZone:(NSZone *)zone { (void)zone; return self; }
@end

@implementation MFAccountScopeMetadataScanResult
- (id)copyWithZone:(NSZone *)zone { (void)zone; return self; }
@end

static BOOL MFAccountScopeMetadataIsControlByte(unsigned char byte) {
    return byte < 0x20 || byte == 0x7f;
}

static BOOL MFAccountScopeMetadataContainsControlScalar(NSString *value) {
    return [value rangeOfCharacterFromSet:NSCharacterSet.controlCharacterSet].location != NSNotFound;
}

static BOOL MFAccountScopeMetadataIsASCIILetter(unsigned char byte) {
    return (byte >= 'A' && byte <= 'Z') || (byte >= 'a' && byte <= 'z');
}

static BOOL MFAccountScopeMetadataIsASCIIDigit(unsigned char byte) {
    return byte >= '0' && byte <= '9';
}

static BOOL MFAccountScopeMetadataIsASCIIUpper(unsigned char byte) {
    return byte >= 'A' && byte <= 'Z';
}

static BOOL MFAccountScopeMetadataIsASCIILower(unsigned char byte) {
    return byte >= 'a' && byte <= 'z';
}

static NSString *MFAccountScopeMetadataBoundedUTF8String(const char *value, NSUInteger maximumBytes) {
    if (value == NULL) {
        return nil;
    }
    size_t length = strnlen(value, maximumBytes + 1);
    if (length > maximumBytes) {
        return nil;
    }
    return [[NSString alloc] initWithBytes:value length:length encoding:NSUTF8StringEncoding];
}

NSArray<NSString *> *MFAccountScopeMetadataTokenizeIdentifier(NSString *identifier) {
    if (identifier.length == 0 || MFAccountScopeMetadataContainsControlScalar(identifier)) {
        return @[];
    }
    NSData *data = [identifier dataUsingEncoding:NSUTF8StringEncoding allowLossyConversion:NO];
    if (data == nil || data.length == 0 || data.length > MFAccountScopeMetadataMaximumIdentifierBytes) {
        return @[];
    }
    const unsigned char *bytes = data.bytes;
    for (NSUInteger index = 0; index < data.length; index++) {
        if (MFAccountScopeMetadataIsControlByte(bytes[index])) {
            return @[];
        }
    }
    NSMutableArray<NSString *> *tokens = [NSMutableArray array];
    NSMutableString *token = [NSMutableString string];
    unsigned char previous = 0;
    BOOL hadPreviousTokenByte = NO;
    for (NSUInteger index = 0; index < data.length; index++) {
        unsigned char current = bytes[index];
        BOOL currentIsTokenByte = MFAccountScopeMetadataIsASCIILetter(current) || MFAccountScopeMetadataIsASCIIDigit(current);
        if (!currentIsTokenByte) {
            if (token.length > 0) {
                [tokens addObject:[token copy]];
                [token setString:@""];
            }
            hadPreviousTokenByte = NO;
            continue;
        }
        unsigned char next = index + 1 < data.length ? bytes[index + 1] : 0;
        BOOL split = NO;
        if (hadPreviousTokenByte) {
            split = (MFAccountScopeMetadataIsASCIILower(previous) && MFAccountScopeMetadataIsASCIIUpper(current)) ||
                    ((MFAccountScopeMetadataIsASCIILetter(previous) && MFAccountScopeMetadataIsASCIIDigit(current)) ||
                     (MFAccountScopeMetadataIsASCIIDigit(previous) && MFAccountScopeMetadataIsASCIILetter(current))) ||
                    (MFAccountScopeMetadataIsASCIIUpper(previous) && MFAccountScopeMetadataIsASCIIUpper(current) && MFAccountScopeMetadataIsASCIILower(next));
        }
        if (split && token.length > 0) {
            [tokens addObject:[token copy]];
            [token setString:@""];
        }
        unsigned char lowercase = MFAccountScopeMetadataIsASCIIUpper(current) ? (unsigned char)(current + ('a' - 'A')) : current;
        [token appendFormat:@"%c", lowercase];
        previous = current;
        hadPreviousTokenByte = YES;
    }
    if (token.length > 0) {
        [tokens addObject:[token copy]];
    }
    return tokens.count <= MFAccountScopeMetadataMaximumTokensPerIdentifier ? [tokens copy] : @[];
}

NSString *MFAccountScopeMetadataPercentEncodeLogValue(NSString *value, NSUInteger maximumUTF8Bytes) {
    if (MFAccountScopeMetadataContainsControlScalar(value)) {
        return nil;
    }
    NSData *data = [value dataUsingEncoding:NSUTF8StringEncoding allowLossyConversion:NO];
    if (data == nil || data.length > maximumUTF8Bytes) {
        return nil;
    }
    const unsigned char *bytes = data.bytes;
    NSMutableString *encoded = [NSMutableString string];
    for (NSUInteger index = 0; index < data.length; index++) {
        unsigned char byte = bytes[index];
        if (MFAccountScopeMetadataIsControlByte(byte)) {
            return nil;
        }
        BOOL safe = MFAccountScopeMetadataIsASCIILetter(byte) || MFAccountScopeMetadataIsASCIIDigit(byte) || byte == '-' || byte == '_' || byte == '.' || byte == ':';
        if (safe) {
            [encoded appendFormat:@"%c", byte];
        } else {
            [encoded appendFormat:@"%%%02X", byte];
        }
    }
    return [encoded copy];
}

static BOOL MFAccountScopeMetadataTokensIntersect(NSSet<NSString *> *left, NSSet<NSString *> *right) {
    for (NSString *token in left) {
        if ([right containsObject:token]) {
            return YES;
        }
    }
    return NO;
}

static NSSet<NSString *> *MFAccountScopeMetadataTokenSet(NSString *identifier) {
    return [NSSet setWithArray:MFAccountScopeMetadataTokenizeIdentifier(identifier)];
}

BOOL MFAccountScopeMetadataIdentifierLooksLikeAccountSurface(NSString *className) {
    NSSet<NSString *> *tokens = MFAccountScopeMetadataTokenSet(className);
    NSSet<NSString *> *singleAnchors = [NSSet setWithArray:@[@"account", @"profile", @"login", @"logout", @"passport", @"security", @"setting", @"settings", @"switch", @"auth", @"authentication", @"authorization", @"identity"]];
    if (MFAccountScopeMetadataTokensIntersect(tokens, singleAnchors)) {
        return YES;
    }
    return ([tokens containsObject:@"user"] && [tokens containsObject:@"center"]) ||
           ([tokens containsObject:@"personal"] && [tokens containsObject:@"center"]);
}

NSString *MFAccountScopeMetadataMemberKindToken(MFAccountScopeMetadataMemberKind kind) {
    switch (kind) {
        case MFAccountScopeMetadataMemberKindInstanceMethod: return @"instance-method";
        case MFAccountScopeMetadataMemberKindClassMethod: return @"class-method";
        case MFAccountScopeMetadataMemberKindInstanceProperty: return @"instance-property";
        case MFAccountScopeMetadataMemberKindClassProperty: return @"class-property";
    }
    return @"";
}

NSString *MFAccountScopeMetadataCandidateKindToken(MFAccountScopeMetadataCandidateKind kind) {
    switch (kind) {
        case MFAccountScopeMetadataCandidateKindAccountValueMetadata: return @"account-value-metadata";
        case MFAccountScopeMetadataCandidateKindCurrentAccountGetterMetadata: return @"current-account-getter-metadata";
        case MFAccountScopeMetadataCandidateKindLoginTransitionNamedMetadata: return @"login-transition-named-metadata";
        case MFAccountScopeMetadataCandidateKindLogoutTransitionNamedMetadata: return @"logout-transition-named-metadata";
        case MFAccountScopeMetadataCandidateKindSwitchTransitionNamedMetadata: return @"switch-transition-named-metadata";
    }
    return @"";
}

NSString *MFAccountScopeMetadataImageOriginToken(MFAccountScopeMetadataImageOrigin origin) {
    switch (origin) {
        case MFAccountScopeMetadataImageOriginNone: return @"none";
        case MFAccountScopeMetadataImageOriginMainExecutable: return @"main-executable";
        case MFAccountScopeMetadataImageOriginEmbeddedFramework: return @"embedded-framework";
        case MFAccountScopeMetadataImageOriginEmbeddedDylib: return @"embedded-dylib";
        case MFAccountScopeMetadataImageOriginExternal: return @"external";
        case MFAccountScopeMetadataImageOriginUnresolved: return @"unresolved";
    }
    return @"";
}

NSString *MFAccountScopeMetadataTerminalReasonToken(MFAccountScopeMetadataTerminalReason reason) {
    switch (reason) {
        case MFAccountScopeMetadataTerminalReasonComplete: return @"complete";
        case MFAccountScopeMetadataTerminalReasonNoCandidate: return @"no-candidate";
        case MFAccountScopeMetadataTerminalReasonInvalidConfiguration: return @"invalid-configuration";
        case MFAccountScopeMetadataTerminalReasonClassListUnavailable: return @"class-list-unavailable";
        case MFAccountScopeMetadataTerminalReasonImageOwnershipUnresolved: return @"image-ownership-unresolved";
        case MFAccountScopeMetadataTerminalReasonRuntimeClassLimit: return @"runtime-class-limit";
        case MFAccountScopeMetadataTerminalReasonOwnerClassLimit: return @"owner-class-limit";
        case MFAccountScopeMetadataTerminalReasonMethodLimit: return @"method-limit";
        case MFAccountScopeMetadataTerminalReasonPropertyLimit: return @"property-limit";
        case MFAccountScopeMetadataTerminalReasonResultLimit: return @"result-limit";
    }
    return @"";
}

static NSString *MFAccountScopeMetadataCanonicalPath(NSString *path) {
    if (path.length == 0) {
        return nil;
    }
    return [[path stringByStandardizingPath] stringByResolvingSymlinksInPath];
}

static BOOL MFAccountScopeMetadataPathExists(NSString *path) {
    BOOL directory = NO;
    return [[NSFileManager defaultManager] fileExistsAtPath:path isDirectory:&directory];
}

MFAccountScopeMetadataImageOrigin MFAccountScopeMetadataClassifyImagePath(NSString *imagePath, NSString *mainBundlePath, NSString *mainExecutablePath) {
    NSString *image = MFAccountScopeMetadataCanonicalPath(imagePath);
    NSString *bundle = MFAccountScopeMetadataCanonicalPath(mainBundlePath);
    NSString *executable = MFAccountScopeMetadataCanonicalPath(mainExecutablePath);
    if (image == nil || bundle == nil || executable == nil || !MFAccountScopeMetadataPathExists(bundle) || !MFAccountScopeMetadataPathExists(executable)) {
        return MFAccountScopeMetadataImageOriginUnresolved;
    }
    if ([image isEqualToString:executable]) {
        return MFAccountScopeMetadataPathExists(image) ? MFAccountScopeMetadataImageOriginMainExecutable : MFAccountScopeMetadataImageOriginUnresolved;
    }
    NSString *prefix = [bundle stringByAppendingString:@"/"];
    if (![image hasPrefix:prefix]) {
        return ([image hasPrefix:@"/System/"] || [image hasPrefix:@"/usr/lib/"] || MFAccountScopeMetadataPathExists(image)) ? MFAccountScopeMetadataImageOriginExternal : MFAccountScopeMetadataImageOriginUnresolved;
    }
    if (!MFAccountScopeMetadataPathExists(image)) {
        return MFAccountScopeMetadataImageOriginUnresolved;
    }
    NSString *lowercaseName = image.lastPathComponent.lowercaseString;
    if ([lowercaseName isEqualToString:@"meiflow.dylib"] || [lowercaseName containsString:@"injected"]) {
        return MFAccountScopeMetadataImageOriginExternal;
    }
    for (NSString *component in image.pathComponents) {
        if (component.pathExtension.lowercaseString.length > 0 && [component.pathExtension.lowercaseString isEqualToString:@"framework"]) {
            return MFAccountScopeMetadataImageOriginEmbeddedFramework;
        }
    }
    if ([image.pathExtension.lowercaseString isEqualToString:@"dylib"]) {
        return MFAccountScopeMetadataImageOriginEmbeddedDylib;
    }
    return MFAccountScopeMetadataImageOriginExternal;
}

static BOOL MFAccountScopeMetadataIsOwnedOrigin(MFAccountScopeMetadataImageOrigin origin) {
    return origin == MFAccountScopeMetadataImageOriginMainExecutable || origin == MFAccountScopeMetadataImageOriginEmbeddedFramework || origin == MFAccountScopeMetadataImageOriginEmbeddedDylib;
}

static BOOL MFAccountScopeMetadataConfigurationIsValid(MFAccountScopeMetadataScanConfiguration *configuration) {
    return configuration.platformIdentifier.length > 0 &&
           configuration.ownerDiscoveryTokens.count > 0 &&
           configuration.strongAccountAnchorTokens.count > 0 &&
           configuration.currentTokens.count > 0 &&
           configuration.loginTokens.count > 0 &&
           configuration.logoutTokens.count > 0 &&
           configuration.switchTokens.count > 0 &&
           configuration.conversationExclusionTokens.count > 0;
}

static NSComparisonResult MFAccountScopeMetadataCompareClasses(Class left, Class right) {
    return [@(class_getName(left)) compare:@(class_getName(right))];
}

static NSArray<NSString *> *MFAccountScopeMetadataSortedMethodNames(Method *methods, unsigned int count) {
    NSMutableArray<NSString *> *names = [NSMutableArray arrayWithCapacity:count];
    for (unsigned int index = 0; index < count; index++) {
        NSString *name = NSStringFromSelector(method_getName(methods[index]));
        if ([name lengthOfBytesUsingEncoding:NSUTF8StringEncoding] > MFAccountScopeMetadataMaximumIdentifierBytes) {
            name = nil;
        }
        if (name != nil) {
            [names addObject:name];
        }
    }
    return [names sortedArrayUsingSelector:@selector(compare:)];
}

static NSArray<NSString *> *MFAccountScopeMetadataSortedPropertyNames(objc_property_t *properties, unsigned int count) {
    NSMutableArray<NSString *> *names = [NSMutableArray arrayWithCapacity:count];
    for (unsigned int index = 0; index < count; index++) {
        NSString *name = MFAccountScopeMetadataBoundedUTF8String(property_getName(properties[index]), MFAccountScopeMetadataMaximumIdentifierBytes);
        if (name != nil) {
            [names addObject:name];
        }
    }
    return [names sortedArrayUsingSelector:@selector(compare:)];
}

static Method MFAccountScopeMetadataFindDirectMethod(Method *methods, unsigned int count, NSString *name) {
    for (unsigned int index = 0; index < count; index++) {
        NSString *directName = NSStringFromSelector(method_getName(methods[index]));
        if ([name isEqualToString:directName]) {
            return methods[index];
        }
    }
    return NULL;
}

static objc_property_t MFAccountScopeMetadataFindDirectProperty(objc_property_t *properties, unsigned int count, NSString *name) {
    for (unsigned int index = 0; index < count; index++) {
        const char *rawName = property_getName(properties[index]);
        if (rawName != NULL && [name isEqualToString:@(rawName)]) {
            return properties[index];
        }
    }
    return NULL;
}

static BOOL MFAccountScopeMetadataMethodGetterShape(NSString *name, NSString *typeEncoding, NSUInteger argumentCount) {
    if (argumentCount != 2 || [name containsString:@":"] || typeEncoding.length == 0) {
        return NO;
    }
    unichar returnCode = [typeEncoding characterAtIndex:0];
    return returnCode == '@' || returnCode == 'q' || returnCode == 'Q' || returnCode == 'i' || returnCode == 'I';
}

static BOOL MFAccountScopeMetadataPropertyGetterShape(NSString *attributes) {
    return [attributes hasPrefix:@"T@"] || [attributes hasPrefix:@"Tq"] || [attributes hasPrefix:@"TQ"] || [attributes hasPrefix:@"Ti"] || [attributes hasPrefix:@"TI"];
}

static void *MFAccountScopeMetadataNormalizedImplementation(IMP implementation) {
#if __has_feature(ptrauth_calls)
    return ptrauth_strip((void *)implementation, ptrauth_key_function_pointer);
#else
    return (void *)implementation;
#endif
}

static MFAccountScopeMetadataCandidate *MFAccountScopeMetadataCandidateForMember(
    NSString *className,
    NSString *memberName,
    MFAccountScopeMetadataMemberKind memberKind,
    NSString *typeEncoding,
    NSUInteger argumentCount,
    NSString *propertyAttributes,
    NSString *ownerImageName,
    MFAccountScopeMetadataImageOrigin ownerOrigin,
    NSString *implementationImageName,
    MFAccountScopeMetadataImageOrigin implementationOrigin,
    BOOL offsetKnown,
    uint64_t offset,
    NSSet<NSString *> *classTokens,
    NSSet<NSString *> *memberTokens,
    MFAccountScopeMetadataScanConfiguration *configuration,
    BOOL getterShape,
    NSUInteger *conversationExcludedCount
) {
    NSMutableSet<NSString *> *combined = [classTokens mutableCopy];
    [combined unionSet:memberTokens];
    BOOL strong = MFAccountScopeMetadataTokensIntersect(combined, configuration.strongAccountAnchorTokens);
    BOOL memberStrong = MFAccountScopeMetadataTokensIntersect(memberTokens, configuration.strongAccountAnchorTokens);
    BOOL excluded = MFAccountScopeMetadataTokensIntersect(combined, configuration.conversationExclusionTokens);
    BOOL derived = getterShape && [memberTokens containsObject:@"current"] && [memberTokens containsObject:@"user"];
    BOOL genericOnly = !strong;
    if (excluded) {
        (*conversationExcludedCount)++;
        return nil;
    }
    BOOL logout = strong && MFAccountScopeMetadataTokensIntersect(memberTokens, configuration.logoutTokens);
    BOOL login = strong && MFAccountScopeMetadataTokensIntersect(memberTokens, configuration.loginTokens);
    BOOL switching = strong && MFAccountScopeMetadataTokensIntersect(memberTokens, configuration.switchTokens);
    BOOL current = getterShape && MFAccountScopeMetadataTokensIntersect(memberTokens, configuration.currentTokens) && (strong || derived);
    BOOL accountValue = getterShape && memberStrong;
    MFAccountScopeMetadataCandidateKind kind = 0;
    BOOL transition = NO;
    if (logout) {
        kind = MFAccountScopeMetadataCandidateKindLogoutTransitionNamedMetadata;
        transition = YES;
    } else if (login) {
        kind = MFAccountScopeMetadataCandidateKindLoginTransitionNamedMetadata;
        transition = YES;
    } else if (switching) {
        kind = MFAccountScopeMetadataCandidateKindSwitchTransitionNamedMetadata;
        transition = YES;
    } else if (current) {
        kind = MFAccountScopeMetadataCandidateKindCurrentAccountGetterMetadata;
    } else if (accountValue) {
        kind = MFAccountScopeMetadataCandidateKindAccountValueMetadata;
    } else {
        return nil;
    }
    MFAccountScopeMetadataCandidate *candidate = [MFAccountScopeMetadataCandidate new];
    candidate.className = className;
    candidate.memberName = memberName;
    candidate.memberKind = memberKind;
    candidate.candidateKind = kind;
    candidate.typeEncoding = typeEncoding ?: @"";
    candidate.argumentCount = argumentCount;
    candidate.propertyAttributes = propertyAttributes ?: @"";
    candidate.directOwnerName = className;
    candidate.ownerIdentityMatchesScannedClass = YES;
    candidate.ownerImageName = ownerImageName;
    candidate.implementationImageName = implementationImageName ?: @"";
    candidate.ownerImageOrigin = ownerOrigin;
    candidate.implementationImageOrigin = implementationOrigin;
    candidate.implementationOffsetKnown = offsetKnown;
    candidate.implementationOffset = offset;
    candidate.strongAccountAnchorMatched = strong;
    candidate.memberStrongAccountAnchorMatched = memberStrong;
    candidate.derivedCurrentUserSubjectMatched = derived;
    candidate.genericContainerOnly = genericOnly;
    candidate.conversationExcluded = NO;
    candidate.getterShapeMatched = getterShape;
    candidate.transitionNameMatched = transition;
    candidate.classificationRuleMatched = YES;
    candidate.ruleVersion = MFAccountScopeMetadataRuleVersion;
    return candidate;
}

MFAccountScopeMetadataScanResult *MFAccountScopeMetadataScanRuntime(MFAccountScopeMetadataScanConfiguration *configuration) {
    MFAccountScopeMetadataScanResult *result = [MFAccountScopeMetadataScanResult new];
    result.candidates = @[];
    if (!MFAccountScopeMetadataConfigurationIsValid(configuration)) {
        result.terminalReason = MFAccountScopeMetadataTerminalReasonInvalidConfiguration;
        result.evidenceComplete = NO;
        return result;
    }
    NSString *bundlePath = [[NSBundle mainBundle].bundlePath stringByStandardizingPath];
    NSString *executablePath = [[NSBundle mainBundle].executablePath stringByStandardizingPath];
    unsigned int copiedClassCount = 0;
    Class *copiedClasses = objc_copyClassList(&copiedClassCount);
    if (copiedClasses == NULL) {
        result.terminalReason = MFAccountScopeMetadataTerminalReasonClassListUnavailable;
        result.evidenceComplete = NO;
        return result;
    }
    result.runtimeClassCount = copiedClassCount;
    NSMutableArray<NSValue *> *classes = [NSMutableArray arrayWithCapacity:MIN((NSUInteger)copiedClassCount, MFAccountScopeMetadataMaximumRuntimeClasses)];
    for (unsigned int index = 0; index < copiedClassCount; index++) {
        NSString *name = MFAccountScopeMetadataBoundedUTF8String(class_getName(copiedClasses[index]), MFAccountScopeMetadataMaximumIdentifierBytes);
        if (name != nil) {
            [classes addObject:[NSValue valueWithPointer:(__bridge const void *)copiedClasses[index]]];
        }
    }
    free(copiedClasses);
    [classes sortUsingComparator:^NSComparisonResult(NSValue *left, NSValue *right) {
        return MFAccountScopeMetadataCompareClasses(left.pointerValue, right.pointerValue);
    }];
    BOOL runtimeLimit = classes.count > MFAccountScopeMetadataMaximumRuntimeClasses;
    NSUInteger runtimeEnd = MIN(classes.count, MFAccountScopeMetadataMaximumRuntimeClasses);
    NSMutableArray<NSValue *> *owners = [NSMutableArray array];
    for (NSUInteger index = 0; index < runtimeEnd; index++) {
        Class owner = classes[index].pointerValue;
        NSString *className = MFAccountScopeMetadataBoundedUTF8String(class_getName(owner), MFAccountScopeMetadataMaximumIdentifierBytes);
        NSSet<NSString *> *classTokens = MFAccountScopeMetadataTokenSet(className);
        BOOL relevant = MFAccountScopeMetadataTokensIntersect(classTokens, configuration.ownerDiscoveryTokens) || MFAccountScopeMetadataTokensIntersect(classTokens, configuration.strongAccountAnchorTokens);
        if (!relevant) {
            continue;
        }
        NSString *ownerPath = MFAccountScopeMetadataBoundedUTF8String(class_getImageName(owner), MFAccountScopeMetadataMaximumIdentifierBytes * 4);
        MFAccountScopeMetadataImageOrigin origin = MFAccountScopeMetadataClassifyImagePath(ownerPath, bundlePath, executablePath);
        if (origin == MFAccountScopeMetadataImageOriginUnresolved) {
            result.unresolvedImageCount++;
            continue;
        }
        if (!MFAccountScopeMetadataIsOwnedOrigin(origin)) {
            result.externalImageCount++;
            continue;
        }
        result.appOwnedImageCount++;
        [owners addObject:[NSValue valueWithPointer:(__bridge const void *)owner]];
    }
    result.ownerClassCount = owners.count;
    BOOL ownerLimit = owners.count > MFAccountScopeMetadataMaximumOwnerClasses;
    NSUInteger ownerEnd = MIN(owners.count, MFAccountScopeMetadataMaximumOwnerClasses);
    NSMutableArray<MFAccountScopeMetadataCandidate *> *candidates = [NSMutableArray array];
    BOOL methodLimit = NO;
    BOOL propertyLimit = NO;
    BOOL resultLimit = NO;
    NSUInteger conversationExcludedCount = 0;
    for (NSUInteger ownerIndex = 0; ownerIndex < ownerEnd; ownerIndex++) {
        Class owner = owners[ownerIndex].pointerValue;
        NSString *className = @(class_getName(owner));
        NSSet<NSString *> *classTokens = MFAccountScopeMetadataTokenSet(className);
        NSString *ownerPath = @(class_getImageName(owner));
        MFAccountScopeMetadataImageOrigin ownerOrigin = MFAccountScopeMetadataClassifyImagePath(ownerPath, bundlePath, executablePath);
        NSString *ownerImageName = ownerPath.lastPathComponent;
        result.scannedClassCount++;
        for (NSUInteger classPass = 0; classPass < 2; classPass++) {
            Class scanClass = classPass == 0 ? owner : object_getClass(owner);
            MFAccountScopeMetadataMemberKind methodKind = classPass == 0 ? MFAccountScopeMetadataMemberKindInstanceMethod : MFAccountScopeMetadataMemberKindClassMethod;
            MFAccountScopeMetadataMemberKind propertyKind = classPass == 0 ? MFAccountScopeMetadataMemberKindInstanceProperty : MFAccountScopeMetadataMemberKindClassProperty;
            unsigned int methodCount = 0;
            Method *methods = class_copyMethodList(scanClass, &methodCount);
            methodLimit = methodLimit || methodCount > MFAccountScopeMetadataMaximumMethodsPerClass;
            NSArray<NSString *> *methodNames = MFAccountScopeMetadataSortedMethodNames(methods, methodCount);
            for (NSUInteger methodIndex = 0; methodIndex < MIN(methodNames.count, MFAccountScopeMetadataMaximumMethodsPerClass); methodIndex++) {
                Method method = MFAccountScopeMetadataFindDirectMethod(methods, methodCount, methodNames[methodIndex]);
                if (method == NULL) {
                    continue;
                }
                result.examinedMethodCount++;
                NSString *memberName = methodNames[methodIndex];
                NSString *typeEncoding = MFAccountScopeMetadataBoundedUTF8String(method_getTypeEncoding(method), MFAccountScopeMetadataMaximumTypeBytes) ?: @"";
                NSUInteger argumentCount = method_getNumberOfArguments(method);
                NSSet<NSString *> *memberTokens = MFAccountScopeMetadataTokenSet(memberName);
                NSMutableSet<NSString *> *combinedTokens = [classTokens mutableCopy];
                [combinedTokens unionSet:memberTokens];
                BOOL excludedByName = MFAccountScopeMetadataTokensIntersect(combinedTokens, configuration.conversationExclusionTokens);
                BOOL strongByName = MFAccountScopeMetadataTokensIntersect(combinedTokens, configuration.strongAccountAnchorTokens);
                BOOL memberStrongByName = MFAccountScopeMetadataTokensIntersect(memberTokens, configuration.strongAccountAnchorTokens);
                BOOL getterByShape = MFAccountScopeMetadataMethodGetterShape(memberName, typeEncoding, argumentCount);
                BOOL derivedByName = getterByShape && [memberTokens containsObject:@"current"] && [memberTokens containsObject:@"user"];
                BOOL potential = excludedByName ||
                                 (strongByName && (MFAccountScopeMetadataTokensIntersect(memberTokens, configuration.logoutTokens) || MFAccountScopeMetadataTokensIntersect(memberTokens, configuration.loginTokens) || MFAccountScopeMetadataTokensIntersect(memberTokens, configuration.switchTokens))) ||
                                 (getterByShape && ((MFAccountScopeMetadataTokensIntersect(memberTokens, configuration.currentTokens) && (strongByName || derivedByName)) || memberStrongByName));
                if (!potential) {
                    continue;
                }
                void *normalizedImplementation = MFAccountScopeMetadataNormalizedImplementation(method_getImplementation(method));
                Dl_info info = {0};
                if (normalizedImplementation == NULL || dladdr(normalizedImplementation, &info) == 0 || info.dli_fname == NULL) {
                    result.unresolvedImageCount++;
                    continue;
                }
                NSString *implementationPath = MFAccountScopeMetadataBoundedUTF8String(info.dli_fname, MFAccountScopeMetadataMaximumIdentifierBytes * 4);
                MFAccountScopeMetadataImageOrigin implementationOrigin = MFAccountScopeMetadataClassifyImagePath(implementationPath, bundlePath, executablePath);
                if (implementationOrigin == MFAccountScopeMetadataImageOriginUnresolved) {
                    result.unresolvedImageCount++;
                    continue;
                }
                if (!MFAccountScopeMetadataIsOwnedOrigin(implementationOrigin)) {
                    result.externalImageCount++;
                    continue;
                }
                BOOL offsetKnown = info.dli_fbase != NULL;
                uint64_t offset = offsetKnown ? (uint64_t)((uintptr_t)normalizedImplementation - (uintptr_t)info.dli_fbase) : 0;
                MFAccountScopeMetadataCandidate *candidate = MFAccountScopeMetadataCandidateForMember(className, memberName, methodKind, typeEncoding, argumentCount, @"", ownerImageName, ownerOrigin, implementationPath.lastPathComponent, implementationOrigin, offsetKnown, offset, classTokens, memberTokens, configuration, getterByShape, &conversationExcludedCount);
                if (candidate != nil) {
                    if (candidates.count >= MFAccountScopeMetadataMaximumResults) {
                        resultLimit = YES;
                    } else {
                        [candidates addObject:candidate];
                    }
                }
            }
            free(methods);
            unsigned int propertyCount = 0;
            objc_property_t *properties = class_copyPropertyList(scanClass, &propertyCount);
            propertyLimit = propertyLimit || propertyCount > MFAccountScopeMetadataMaximumPropertiesPerClass;
            NSArray<NSString *> *propertyNames = MFAccountScopeMetadataSortedPropertyNames(properties, propertyCount);
            for (NSUInteger propertyIndex = 0; propertyIndex < MIN(propertyNames.count, MFAccountScopeMetadataMaximumPropertiesPerClass); propertyIndex++) {
                objc_property_t property = MFAccountScopeMetadataFindDirectProperty(properties, propertyCount, propertyNames[propertyIndex]);
                if (property == NULL) {
                    continue;
                }
                result.examinedPropertyCount++;
                NSString *attributes = MFAccountScopeMetadataBoundedUTF8String(property_getAttributes(property), MFAccountScopeMetadataMaximumPropertyAttributeBytes) ?: @"";
                MFAccountScopeMetadataCandidate *candidate = MFAccountScopeMetadataCandidateForMember(className, propertyNames[propertyIndex], propertyKind, @"", 0, attributes, ownerImageName, ownerOrigin, @"", MFAccountScopeMetadataImageOriginNone, NO, 0, classTokens, MFAccountScopeMetadataTokenSet(propertyNames[propertyIndex]), configuration, MFAccountScopeMetadataPropertyGetterShape(attributes), &conversationExcludedCount);
                if (candidate != nil) {
                    if (candidates.count >= MFAccountScopeMetadataMaximumResults) {
                        resultLimit = YES;
                    } else {
                        [candidates addObject:candidate];
                    }
                }
            }
            free(properties);
        }
    }
    [candidates sortUsingComparator:^NSComparisonResult(MFAccountScopeMetadataCandidate *left, MFAccountScopeMetadataCandidate *right) {
        NSComparisonResult classOrder = [left.className compare:right.className];
        if (classOrder != NSOrderedSame) return classOrder;
        if (left.memberKind != right.memberKind) return left.memberKind < right.memberKind ? NSOrderedAscending : NSOrderedDescending;
        return [left.memberName compare:right.memberName];
    }];
    result.candidates = [candidates copy];
    result.conversationExcludedMemberCount = conversationExcludedCount;
    result.truncated = runtimeLimit || ownerLimit || methodLimit || propertyLimit || resultLimit;
    result.evidenceComplete = !result.truncated && result.unresolvedImageCount == 0;
    if (result.unresolvedImageCount > 0) {
        result.terminalReason = MFAccountScopeMetadataTerminalReasonImageOwnershipUnresolved;
    } else if (runtimeLimit) {
        result.terminalReason = MFAccountScopeMetadataTerminalReasonRuntimeClassLimit;
    } else if (ownerLimit) {
        result.terminalReason = MFAccountScopeMetadataTerminalReasonOwnerClassLimit;
    } else if (methodLimit) {
        result.terminalReason = MFAccountScopeMetadataTerminalReasonMethodLimit;
    } else if (propertyLimit) {
        result.terminalReason = MFAccountScopeMetadataTerminalReasonPropertyLimit;
    } else if (resultLimit) {
        result.terminalReason = MFAccountScopeMetadataTerminalReasonResultLimit;
    } else if (result.candidates.count == 0) {
        result.terminalReason = MFAccountScopeMetadataTerminalReasonNoCandidate;
    } else {
        result.terminalReason = MFAccountScopeMetadataTerminalReasonComplete;
    }
    return result;
}
