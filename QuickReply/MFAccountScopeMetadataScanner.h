#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSUInteger, MFAccountScopeMetadataMemberKind) {
    MFAccountScopeMetadataMemberKindInstanceMethod = 1,
    MFAccountScopeMetadataMemberKindClassMethod,
    MFAccountScopeMetadataMemberKindInstanceProperty,
    MFAccountScopeMetadataMemberKindClassProperty,
};

typedef NS_ENUM(NSUInteger, MFAccountScopeMetadataCandidateKind) {
    MFAccountScopeMetadataCandidateKindAccountValueMetadata = 1,
    MFAccountScopeMetadataCandidateKindCurrentAccountGetterMetadata,
    MFAccountScopeMetadataCandidateKindLoginTransitionNamedMetadata,
    MFAccountScopeMetadataCandidateKindLogoutTransitionNamedMetadata,
    MFAccountScopeMetadataCandidateKindSwitchTransitionNamedMetadata,
};

typedef NS_ENUM(NSUInteger, MFAccountScopeMetadataImageOrigin) {
    MFAccountScopeMetadataImageOriginNone = 0,
    MFAccountScopeMetadataImageOriginMainExecutable,
    MFAccountScopeMetadataImageOriginEmbeddedFramework,
    MFAccountScopeMetadataImageOriginEmbeddedDylib,
    MFAccountScopeMetadataImageOriginExternal,
    MFAccountScopeMetadataImageOriginUnresolved,
};

typedef NS_ENUM(NSUInteger, MFAccountScopeMetadataTerminalReason) {
    MFAccountScopeMetadataTerminalReasonComplete = 1,
    MFAccountScopeMetadataTerminalReasonNoCandidate,
    MFAccountScopeMetadataTerminalReasonInvalidConfiguration,
    MFAccountScopeMetadataTerminalReasonClassListUnavailable,
    MFAccountScopeMetadataTerminalReasonImageOwnershipUnresolved,
    MFAccountScopeMetadataTerminalReasonRuntimeClassLimit,
    MFAccountScopeMetadataTerminalReasonOwnerClassLimit,
    MFAccountScopeMetadataTerminalReasonMethodLimit,
    MFAccountScopeMetadataTerminalReasonPropertyLimit,
    MFAccountScopeMetadataTerminalReasonResultLimit,
};

FOUNDATION_EXPORT NSUInteger const MFAccountScopeMetadataMaximumRuntimeClasses;
FOUNDATION_EXPORT NSUInteger const MFAccountScopeMetadataMaximumOwnerClasses;
FOUNDATION_EXPORT NSUInteger const MFAccountScopeMetadataMaximumMethodsPerClass;
FOUNDATION_EXPORT NSUInteger const MFAccountScopeMetadataMaximumPropertiesPerClass;
FOUNDATION_EXPORT NSUInteger const MFAccountScopeMetadataMaximumResults;
FOUNDATION_EXPORT NSUInteger const MFAccountScopeMetadataMaximumIdentifierBytes;
FOUNDATION_EXPORT NSUInteger const MFAccountScopeMetadataMaximumTypeBytes;
FOUNDATION_EXPORT NSUInteger const MFAccountScopeMetadataMaximumPropertyAttributeBytes;
FOUNDATION_EXPORT NSUInteger const MFAccountScopeMetadataMaximumTokensPerIdentifier;

@interface MFAccountScopeMetadataScanConfiguration : NSObject
@property (nonatomic, copy, readonly) NSString *platformIdentifier;
@property (nonatomic, copy, readonly) NSSet<NSString *> *ownerDiscoveryTokens;
@property (nonatomic, copy, readonly) NSSet<NSString *> *strongAccountAnchorTokens;
@property (nonatomic, copy, readonly) NSSet<NSString *> *currentTokens;
@property (nonatomic, copy, readonly) NSSet<NSString *> *loginTokens;
@property (nonatomic, copy, readonly) NSSet<NSString *> *logoutTokens;
@property (nonatomic, copy, readonly) NSSet<NSString *> *switchTokens;
@property (nonatomic, copy, readonly) NSSet<NSString *> *conversationExclusionTokens;
- (instancetype)init NS_UNAVAILABLE;
- (nullable instancetype)initWithPlatformIdentifier:(NSString *)platformIdentifier
                                 ownerDiscoveryTokens:(NSSet<NSString *> *)ownerDiscoveryTokens
                             strongAccountAnchorTokens:(NSSet<NSString *> *)strongAccountAnchorTokens
                                         currentTokens:(NSSet<NSString *> *)currentTokens
                                           loginTokens:(NSSet<NSString *> *)loginTokens
                                          logoutTokens:(NSSet<NSString *> *)logoutTokens
                                          switchTokens:(NSSet<NSString *> *)switchTokens
                           conversationExclusionTokens:(NSSet<NSString *> *)conversationExclusionTokens
    NS_DESIGNATED_INITIALIZER;
@end

@interface MFAccountScopeMetadataCandidate : NSObject <NSCopying>
@property (nonatomic, copy, readonly) NSString *className;
@property (nonatomic, copy, readonly) NSString *memberName;
@property (nonatomic, assign, readonly) MFAccountScopeMetadataMemberKind memberKind;
@property (nonatomic, assign, readonly) MFAccountScopeMetadataCandidateKind candidateKind;
@property (nonatomic, copy, readonly) NSString *typeEncoding;
@property (nonatomic, assign, readonly) NSUInteger argumentCount;
@property (nonatomic, copy, readonly) NSString *propertyAttributes;
@property (nonatomic, copy, readonly) NSString *directOwnerName;
@property (nonatomic, assign, readonly) BOOL ownerIdentityMatchesScannedClass;
@property (nonatomic, copy, readonly) NSString *ownerImageName;
@property (nonatomic, copy, readonly) NSString *implementationImageName;
@property (nonatomic, assign, readonly) MFAccountScopeMetadataImageOrigin ownerImageOrigin;
@property (nonatomic, assign, readonly) MFAccountScopeMetadataImageOrigin implementationImageOrigin;
@property (nonatomic, assign, readonly) BOOL implementationOffsetKnown;
@property (nonatomic, assign, readonly) uint64_t implementationOffset;
@property (nonatomic, assign, readonly) BOOL strongAccountAnchorMatched;
@property (nonatomic, assign, readonly) BOOL memberStrongAccountAnchorMatched;
@property (nonatomic, assign, readonly) BOOL derivedCurrentUserSubjectMatched;
@property (nonatomic, assign, readonly) BOOL genericContainerOnly;
@property (nonatomic, assign, readonly) BOOL conversationExcluded;
@property (nonatomic, assign, readonly) BOOL getterShapeMatched;
@property (nonatomic, assign, readonly) BOOL transitionNameMatched;
@property (nonatomic, assign, readonly) BOOL classificationRuleMatched;
@property (nonatomic, copy, readonly) NSString *ruleVersion;
@end

@interface MFAccountScopeMetadataScanResult : NSObject <NSCopying>
@property (nonatomic, copy, readonly) NSArray<MFAccountScopeMetadataCandidate *> *candidates;
@property (nonatomic, assign, readonly) NSUInteger runtimeClassCount;
@property (nonatomic, assign, readonly) NSUInteger ownerClassCount;
@property (nonatomic, assign, readonly) NSUInteger scannedClassCount;
@property (nonatomic, assign, readonly) NSUInteger examinedMethodCount;
@property (nonatomic, assign, readonly) NSUInteger examinedPropertyCount;
@property (nonatomic, assign, readonly) NSUInteger appOwnedImageCount;
@property (nonatomic, assign, readonly) NSUInteger externalImageCount;
@property (nonatomic, assign, readonly) NSUInteger unresolvedImageCount;
@property (nonatomic, assign, readonly) NSUInteger conversationExcludedMemberCount;
@property (nonatomic, assign, readonly) BOOL truncated;
@property (nonatomic, assign, readonly) BOOL evidenceComplete;
@property (nonatomic, assign, readonly) MFAccountScopeMetadataTerminalReason terminalReason;
@end

FOUNDATION_EXPORT NSArray<NSString *> *MFAccountScopeMetadataTokenizeIdentifier(NSString *identifier);
FOUNDATION_EXPORT NSString * _Nullable MFAccountScopeMetadataPercentEncodeLogValue(NSString *value, NSUInteger maximumUTF8Bytes);
FOUNDATION_EXPORT BOOL MFAccountScopeMetadataIdentifierLooksLikeAccountSurface(NSString *className);
FOUNDATION_EXPORT NSString *MFAccountScopeMetadataMemberKindToken(MFAccountScopeMetadataMemberKind kind);
FOUNDATION_EXPORT NSString *MFAccountScopeMetadataCandidateKindToken(MFAccountScopeMetadataCandidateKind kind);
FOUNDATION_EXPORT NSString *MFAccountScopeMetadataImageOriginToken(MFAccountScopeMetadataImageOrigin origin);
FOUNDATION_EXPORT NSString *MFAccountScopeMetadataTerminalReasonToken(MFAccountScopeMetadataTerminalReason reason);
FOUNDATION_EXPORT MFAccountScopeMetadataImageOrigin MFAccountScopeMetadataClassifyImagePath(NSString *imagePath, NSString *mainBundlePath, NSString *mainExecutablePath);
FOUNDATION_EXPORT MFAccountScopeMetadataScanResult *MFAccountScopeMetadataScanRuntime(MFAccountScopeMetadataScanConfiguration *configuration);

NS_ASSUME_NONNULL_END
