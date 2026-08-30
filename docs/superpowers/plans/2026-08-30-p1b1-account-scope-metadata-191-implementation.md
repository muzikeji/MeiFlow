# P1B-1 Account-Scope Metadata 191 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build candidate `0.8.8-191` as a metadata-only QQ/Douyin account-scope discovery package that can return a bounded candidate ledger or an explicit NO-GO without reading account values, invoking candidate selectors, computing HMAC, publishing snapshots, or changing product behavior.

**Architecture:** Add one Foundation/Objective-C-runtime receiver-free scanner that tokenizes runtime metadata against closed strong-account rules and emits immutable method/property candidate records without accepting receivers or calling implementations. Discover all already-loaded Mach-O code owned by the exact target main App bundle—including its main executable and embedded frameworks/dylibs—without fixed image-basename admission, and run each platform's full scan on its own serial background queue. Wrap the scanner in separate exact-host QQ and Douyin probes, start one finite scan from the existing platform runtime, reuse the existing central `UIViewController -viewDidAppear:` hook only to forward bounded controller-class-name metadata for at most four deduplicated account-surface scans, and preserve every P1A/production/WeChat/SmallWindow behavior byte outside that seam. Candidate 191 ends with a durable metadata classification report and a hard user-review stop before 192.

**Tech Stack:** Objective-C, Foundation, Objective-C runtime (`objc_copyClassList`, `class_copyMethodList`, `class_copyPropertyList`), `dladdr`, ptrauth normalization, UIKit class identity only at the existing lifecycle seam, Theos/RootHide arm64e, shell/Perl source-contract tests, host Clang tests, USB `idevicesyslog` evidence capture.

**Spec:** `docs/superpowers/specs/2026-08-30-p1b1-account-scoped-dock-snapshot-design.md`

## Global Constraints

- Candidate identity is exactly package revision `0.8.8-191`; runtime remains `0.8.8`, build remains `808`, report schema remains `68`, target remains iPhone16,1 / iOS 17.1.1 / arm64e, and existing firmware/dependency contracts remain unchanged.
- Baseline source commit is `f887deaa4bb19cc7e344b1992ed1230237ac772b`; use it for protected-file diff guards.
- Candidate 191 is real development and device evidence, but it is not a session snapshot, Store, Dock, activation, HMAC, key, account transition, or behavior-recovery candidate.
- Exact bundle/process identity is mandatory: QQ=`com.tencent.mqq`/`QQ`; Douyin=`com.ss.iphone.ugc.Aweme`/`Aweme`; extensions and all other processes return without scanning.
- Do not preassert any account getter class, selector, property, type encoding, transition callback, or returned value. The scanner may produce zero candidates; zero is an accepted 191 outcome and a mandatory P1B-192 NO-GO.
- Relative offsets are diagnostic metadata only. They never filter candidates, rank candidates, or create admission.
- No candidate selector/IMP/property getter invocation; no receiver parameter; no `objc_msgSend`, `NSInvocation`, `performSelector`, KVC, ivar/object-value read, Swift reflection, raw memory read, or object retention.
- No account value read, identity read, HMAC, key/keyID, secret, TLV, stable pseudonym, current opaque handle, snapshot, rebind, transport request, Store/CFPreferences write, Dock mutation, activation, navigation, avatar, unread, retry timer, periodic timer, or new hook.
- Image admission is exact target-main-App-bundle ownership, never a fixed basename list: canonical main executable plus canonical component-boundary descendants that are embedded frameworks or `.dylib` files. System images, `/usr/lib`, MeiFlow and other injected images are excluded. Full paths exist only as transient comparison inputs; candidates/logs retain only owner/implementation basenames and closed image-origin tokens.
- Logs may contain runtime metadata names, type encodings, property attributes, owner/implementation image basenames, image-origin tokens, diagnostic offsets, counts, booleans, closed trigger/category/member/reason tokens, duration measurements, thread-state booleans, and limits. They must not contain account/session values, UIN/UID/openID, nickname, URL/full path, content, avatar bytes, native/IMP addresses, key material, HMAC, scope tokens, pseudonyms, or opaque handles.
- QQ and Douyin use independent probe objects, configuration functions, scan state, dedup sets, sequence counters, logs, device classifications, and user review decisions. Evidence from one platform cannot select the other platform's 192 candidate.
- WeChat files, WeChat behavior, SmallWindow files/behavior, existing QuickReply transports/Store/Dock, QQ/Douyin production inventory/avatar/unread/activation slices, P1A 189/190 ledgers, and existing hook count remain unchanged.
- One startup scan and at most four distinct account-surface scans per platform process. Full scans run only on that platform probe's independent serial background queue; main thread forwards a bounded controller class-name string and schedules work. No UIKit receiver crosses queues. No `dispatch_after`, retry loop, recurring timer, polling, or scan-on-every-page storm.
- Every task follows RED → minimal GREEN → focused/full verification → efficacy mutation → restore → commit. Never push remotely.
- Every efficacy mutation must use `apply_patch` on the real tracked working file, run the named test to observe RED, then use an
  explicit reverse `apply_patch` immediately and rerun GREEN. A mutation against an unused temporary copy is invalid evidence.
- 191 ends after durable evidence classification and user review request. Do not implement or plan 192 inside execution of this plan.

---

## Scope Check Ruling

The approved P1B-1 spec contains Protocol v2, HMAC, namespaces, snapshot publication, Douyin route recovery, and QQ snapshot work, but those later subsystems depend on one currently absent fact: an independently verified account-scope getter and committed account transition surface for each platform. This plan therefore implements only candidate 191 metadata discovery. It deliberately produces no working account identity feature; its independently testable result is a privacy-safe candidate ledger or a conclusive bounded NO-GO.

## File Structure

### New focused units

| File | Responsibility |
| --- | --- |
| `QuickReply/MFAccountScopeMetadataScanner.h` | Receiver-free configuration, closed enums, immutable candidate/result models, tokenizer and runtime scan API |
| `QuickReply/MFAccountScopeMetadataScanner.m` | Deterministic bounded App-bundle image ownership, class/method/property metadata enumeration and rule classification; no platform-specific selector or UIKit policy |
| `QuickReply/MFQQAccountScopeMetadataProbe.h/.m` | Exact QQ host guard, QQ closed vocabulary, independent serial scan state, QQ `account-abi-191` emission |
| `QuickReply/MFDouyinAccountScopeMetadataProbe.h/.m` | Exact Douyin host guard, Douyin closed vocabulary, independent serial scan state, Douyin `account-abi-191` emission |
| `tests/MFAccountScopeMetadataScannerTests.m` | Executable tokenizer/classification/direct-method/property/limit/no-invocation tests |
| `tests/MFAccountScopeMetadataScannerSourceTests.sh` | Receiver-free API, forbidden-call, deterministic-bound, Makefile and runner membership guards |
| `tests/MFQQAccountScopeMetadataProbeSourceTests.sh` | QQ exact host/config/state/log/privacy/truncation tests |
| `tests/MFDouyinAccountScopeMetadataProbeSourceTests.sh` | Douyin exact host/config/state/log/privacy/truncation tests |
| `tests/MFAccountScopeMetadata191BoundarySourceTests.sh` | Runtime integration, no-new-hook, no-timer, zero-mutation, protected-domain and revision guards |
| `docs/evidence/191_ACCOUNT_SCOPE_METADATA_DISCOVERY.md` | Source/package/device ledger, per-platform NO-GO or metadata-review-required classification, and hard stop before 192 |

### Existing files modified only at narrow seams

| File | Exact 191 change |
| --- | --- |
| `QuickReply/MFPlatformQuickReplyRuntime.m` | Import/start the exact platform probe and forward controller Class identity after the existing original/runtime/P1A observer order; no hook or business change |
| `Makefile` | Compile scanner and two probes exactly once |
| `tests/run.sh` | Run four new source suites and one host suite exactly once; clean one new temp binary |
| `control` | Change `Version: 0.8.8-190` to `Version: 0.8.8-191` only |
| Six package-contract source tests | Change their exact expected package revision from 190 to 191 only |

The six revision tests are:

```text
tests/MFWorkspaceOrientationCleanControlSourceTests.sh
tests/MFBootstrapHandoff182SourceTests.sh
tests/MFCrossAspectPresentation183SourceTests.sh
tests/MFAtomicBootstrapReveal184SourceTests.sh
tests/MFColdBootstrapHandoff185SourceTests.sh
tests/MFApplicationUnderlayBootstrap186SourceTests.sh
```

## Common Interfaces and Closed Contracts

Task implementers must use these names and types consistently.

```objc
// QuickReply/MFAccountScopeMetadataScanner.h
#import <Foundation/Foundation.h>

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

FOUNDATION_EXPORT NSArray<NSString *> *
MFAccountScopeMetadataTokenizeIdentifier(NSString *identifier);
FOUNDATION_EXPORT NSString * _Nullable
MFAccountScopeMetadataPercentEncodeLogValue(
    NSString *value,
    NSUInteger maximumUTF8Bytes
);
FOUNDATION_EXPORT BOOL
MFAccountScopeMetadataIdentifierLooksLikeAccountSurface(NSString *className);
FOUNDATION_EXPORT NSString *
MFAccountScopeMetadataMemberKindToken(MFAccountScopeMetadataMemberKind kind);
FOUNDATION_EXPORT NSString *
MFAccountScopeMetadataCandidateKindToken(MFAccountScopeMetadataCandidateKind kind);
FOUNDATION_EXPORT NSString *
MFAccountScopeMetadataImageOriginToken(MFAccountScopeMetadataImageOrigin origin);
FOUNDATION_EXPORT NSString *
MFAccountScopeMetadataTerminalReasonToken(MFAccountScopeMetadataTerminalReason reason);
FOUNDATION_EXPORT MFAccountScopeMetadataImageOrigin
MFAccountScopeMetadataClassifyImagePath(
    NSString *imagePath,
    NSString *mainBundlePath,
    NSString *mainExecutablePath
);
FOUNDATION_EXPORT MFAccountScopeMetadataScanResult *
MFAccountScopeMetadataScanRuntime(MFAccountScopeMetadataScanConfiguration *configuration);
```

Exact numeric limits:

```text
runtime classes copied/sorted       32768
discovery owner classes scanned      2048
direct methods inspected per class    256
direct properties per class            128
candidate records emitted               96
identifier UTF-8 bytes                  256
type encoding bytes                     256
property attributes bytes               512
tokens per identifier                     32
startup scans per process                  1
distinct account-surface scans             4
remembered visible controller classes      24
```

Exact member-kind tokens:

```text
instance-method
class-method
instance-property
class-property
```

Exact candidate-kind tokens:

```text
account-value-metadata
current-account-getter-metadata
login-transition-named-metadata
logout-transition-named-metadata
switch-transition-named-metadata
```

Exact image-origin tokens:

```text
none
main-executable
embedded-framework
embedded-dylib
external
unresolved
```

The requested candidate `imageOrigin` evidence is represented without ambiguity by the exact pair
`ownerImageOrigin` + `implementationImageOrigin`; method rows require both, while property rows use owner origin plus
implementation origin `none`.

Exact scanner terminal-reason tokens:

```text
complete
no-candidate
invalid-configuration
class-list-unavailable
image-ownership-unresolved
runtime-class-limit
owner-class-limit
method-limit
property-limit
result-limit
```

Exact probe trigger/reason tokens:

```text
startup
account-surface
startup-background-queue
existing-platform-view-did-appear
duplicate-surface
surface-not-relevant
observed-class-limit
surface-scan-limit
```

Closed account-surface class-name rules:

```text
single-token surface anchors:
account profile login logout passport security setting settings switch auth authentication authorization identity

exact paired surface anchors:
user + center
personal + center
```

`MFAccountScopeMetadataIdentifierLooksLikeAccountSurface` returns true only for a single-token anchor or one complete exact
pair. `user`, `personal` or `center` alone is not a trigger. This lets a late-loaded `UserCenterViewController` cause one bounded
rescan without allowing generic user/list/center pages to consume the four-surface budget independently.

Exact metadata rule version and vocabularies:

```text
ruleVersion=account-metadata-v2
strong account anchors: account profile passport login auth authentication authorization identity
generic discovery containers: user manager service center context current active default
derived current-user subject: exact current token + exact user token + getter shape
current tokens: current active self local default
login transition tokens: login signin signon authorize authorization
logout transition tokens: logout signout logoff
switch transition tokens: switch change changed update updated replace replaced
conversation exclusions: peer contact conversation chat message session
```

Bare `uid`, `uin`, `id`, `open`, `user`, `manager`, `service`, `center`, `context`, `current`, `active`, `default` and
`session` never create account-value metadata. The one narrow derived exception is an exact `current` + exact `user` pair with
getter shape and no conversation exclusion; it may emit `current-account-getter-metadata` with
`derivedCurrentUserSubjectMatched=1`, but it never creates `account-value-metadata`. This preserves common `currentUser`
discovery without admitting `peerUid`, `currentUID` or generic user-manager methods.

Tokenizer algorithm:

1. Reject nil, empty, invalid UTF-8 conversion, control characters, or input over 256 UTF-8 bytes.
2. Accept ASCII letters/digits only as token bytes; every other scalar is a separator.
3. Split at lower→upper, letter↔digit, and before the last uppercase of an uppercase run followed by lowercase; `QQAccountView2FA` becomes `qq`, `account`, `view`, `2`, `fa`.
4. Lowercase with POSIX ASCII rules only; do not use locale-sensitive matching.
5. Omit empty tokens; cap at 32 tokens; over-cap input returns an empty array so it cannot create a partial candidate.
6. Candidate matching uses exact token equality, never substring/regex/fuzzy similarity.

Candidate classification priority for a relevant App-owned owner/member pair:

```text
conversation exclusion -> reject and count
logout-transition-named-metadata
login-transition-named-metadata
switch-transition-named-metadata
current-account-getter-metadata
account-value-metadata
```

Rules:

1. Image ownership is evaluated before member classification. Method candidates require both the direct owner image from
   `class_getImageName` and the implementation image from `dladdr` to be owned by the exact target main App bundle. Property
   candidates require the direct owner image to be App-owned and set implementation origin to `none`.
2. Canonical path comparison accepts only the exact main executable or a component-boundary descendant of the exact
   standardized/resolved `.app` root whose Mach-O is inside a `.framework` component or has `.dylib` extension. It rejects
   `/System/Library`, `/usr/lib`, MeiFlow, other injected images, sibling/prefix-collision bundles, unresolved paths and any
   path escaping the App root. Full paths are discarded immediately after origin/basename calculation.
3. A class enters bounded discovery when its tokens intersect either strong anchors or generic discovery containers. For each
   evaluated member, `genericContainerOnly=YES` means the combined class/member tokens contain no strong anchor. Such a member
   cannot emit a candidate except the exact derived current-user getter rule in item 5; a member-level strong anchor changes the
   flag to `NO` even when the class entered discovery through generic tokens.
4. If combined class/member tokens contain `peer`, `contact`, `conversation`, `chat`, `message` or `session`, set
   `conversationExcluded=YES`, increment the exclusion count and emit no candidate.
5. `current-account-getter-metadata` requires a current token, getter shape, and either a strong account anchor or the exact
   derived current-user subject pair. Bare `currentUID`, `currentUIN`, `currentID` and `currentValue` do not satisfy the pair.
6. `account-value-metadata` requires a strong account anchor in the member tokens themselves and getter shape. A strong anchor
   that exists only in the owner class does not turn unrelated members such as `sharedInstance`, `description` or setters into
   account-value metadata. This category remains auxiliary and is never counted as current-account getter metadata in Task 8.
7. A transition-named row requires its exact login/logout/switch token and a strong account anchor. It records only name/ABI
   metadata. It does not prove registration, callback delivery, commit ordering or observer authority.
8. Getter shape is: property metadata with a bounded scalar/object attribute, or a method with exactly two Objective-C
   arguments, no colon, and return encoding beginning with `@`, `q`, `Q`, `i` or `I`. No method is invoked to verify value.
9. The first matching transition/current/account category wins. Every emitted candidate records all eight rule booleans and
   `ruleVersion=account-metadata-v2`.
10. `no-candidate` is permitted only when no truncation and no unresolved image ownership occurred. External, fully resolved
    images are counted and deliberately excluded; unresolved ownership makes `evidenceComplete=NO` and terminal reason
    `image-ownership-unresolved`, never `no-candidate`.

---

### Task 1: Add the receiver-free metadata scanner and executable model tests

**Files:**
- Create: `QuickReply/MFAccountScopeMetadataScanner.h`
- Create: `QuickReply/MFAccountScopeMetadataScanner.m`
- Create: `tests/MFAccountScopeMetadataScannerTests.m`
- Create: `tests/MFAccountScopeMetadataScannerSourceTests.sh`
- Modify: `Makefile`
- Modify: `tests/run.sh`

**Interfaces:**
- Consumes: Foundation, Objective-C runtime metadata, `dladdr`, ptrauth normalization.
- Produces: every interface, enum, constant and token function in “Common Interfaces and Closed Contracts”.
- Does not consume: bundle/process identity, UIKit objects, account values, App receivers, transport, Store or Dock.

- [ ] **Step 1: Write the failing tokenizer/model tests**

Create synthetic direct metadata owners in `tests/MFAccountScopeMetadataScannerTests.m`:

```objc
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
```

Implement every synthetic method as a sentinel that increments `MFAccountScopeSyntheticInvocationCount`; scanner tests
must finish with the count still zero. Declare `@dynamic currentAccountProfile` in the synthetic manager implementation so
the property contributes direct property metadata without compiler-synthesized getter/setter methods changing the exact
candidate count.

Tokenizer assertions:

```objc
NSCAssert([MFAccountScopeMetadataTokenizeIdentifier(@"QQAccountView2FA")
    isEqualToArray:@[@"qq", @"account", @"view", @"2", @"fa"]], @"");
NSCAssert([MFAccountScopeMetadataTokenizeIdentifier(@"current_account-user")
    isEqualToArray:@[@"current", @"account", @"user"]], @"");
NSCAssert(MFAccountScopeMetadataTokenizeIdentifier(
    [@"A" stringByPaddingToLength:257 withString:@"A" startingAtIndex:0]).count == 0, @"");
NSCAssert(MFAccountScopeMetadataTokenizeIdentifier(@"account\nvalue").count == 0, @"");
NSCAssert(MFAccountScopeMetadataIdentifierLooksLikeAccountSurface(@"UserCenterViewController"), @"");
NSCAssert(MFAccountScopeMetadataIdentifierLooksLikeAccountSurface(@"AccountSecurityViewController"), @"");
NSCAssert(!MFAccountScopeMetadataIdentifierLooksLikeAccountSurface(@"UserListViewController"), @"");
NSCAssert(!MFAccountScopeMetadataIdentifierLooksLikeAccountSurface(@"GenericCenterViewController"), @"");
NSCAssert([MFAccountScopeMetadataPercentEncodeLogValue(@"setAccount:value", 256)
    isEqualToString:@"setAccount:value"], @"");
NSCAssert([MFAccountScopeMetadataPercentEncodeLogValue(@"@16@0:8 ^v", 256)
    isEqualToString:@"%4016%400:8%20%5Ev"], @"");
NSCAssert(MFAccountScopeMetadataPercentEncodeLogValue(@"bad\nvalue", 256) == nil, @"");
```

Require exact enum→token mappings and immutable-copy behavior for candidate/result arrays.

Create one real `mkdtemp`/`NSTemporaryDirectory` fixture tree during the host test: an exact `QQ.app` directory with an empty
main-executable file, an embedded framework file, an embedded dylib file, an in-bundle `MeiFlow.dylib`, a sibling
`QQ.app.fake`, an outside file, and an in-bundle symlink that resolves to that outside file. Use the actual created paths so
standardization/symlink resolution is exercised rather than classifying nonexistent lexical strings. Require:

```text
<fixture>/QQ.app/QQ
  -> main-executable
<fixture>/QQ.app/Frameworks/AccountKit.framework/AccountKit
  -> embedded-framework
<fixture>/QQ.app/Frameworks/libPassport.dylib
  -> embedded-dylib
<fixture>/QQ.app/Frameworks/MeiFlow.dylib
  -> external
<fixture>/QQ.app.fake/Frameworks/AccountKit.framework/AccountKit
  -> external
<fixture>/Outside/Accounts.framework/Accounts
  -> external
<fixture>/QQ.app/Frameworks/Escape.framework/Escape -> symlink to <fixture>/Outside/Escape
  -> external
empty/unresolvable path
  -> unresolved
```

Require that returned candidates retain only basenames/origin tokens and never retain any fixture full path; remove only this
test-owned temporary fixture at test teardown.

- [ ] **Step 2: Write the failing direct metadata scan tests**

Build a configuration whose discovery/strong-anchor/transition/exclusion vocabularies admit the synthetic account names, call
`MFAccountScopeMetadataScanRuntime`, and assert:

```objc
NSMutableArray<MFAccountScopeMetadataCandidate *> *syntheticCandidates =
    [NSMutableArray array];
for (MFAccountScopeMetadataCandidate *row in result.candidates) {
    if ([row.className hasPrefix:@"MFAccountScopeSynthetic"] ||
        [row.className isEqualToString:@"MFUserManager"]) {
        [syntheticCandidates addObject:row];
    }
}
NSCAssert(syntheticCandidates.count == 7, @"");
NSCAssert(MFAccountScopeSyntheticInvocationCount == 0, @"");
NSCAssert(result.terminalReason == MFAccountScopeMetadataTerminalReasonComplete, @"");
NSCAssert(!result.truncated, @"");
NSCAssert(result.evidenceComplete, @"");
```

Index results by `className/memberKind/memberName` and require:

```text
MFAccountScopeSyntheticManager/currentAccountProfile/instance-property/current-account-getter-metadata
MFAccountScopeSyntheticManager/sharedAccountCenter/class-method/account-value-metadata
MFAccountScopeSyntheticManager/currentUserAccount/instance-method/current-account-getter-metadata
MFAccountScopeSyntheticManager/accountDidChange:/instance-method/switch-transition-named-metadata
MFAccountScopeSyntheticManager/logoutCompleted/instance-method/logout-transition-named-metadata
MFAccountScopeSyntheticChild/loginCompleted/instance-method/login-transition-named-metadata
MFUserManager/currentUser/instance-method/current-account-getter-metadata
```

Filter/index the seven required rows through `syntheticCandidates`, not the global result count. The scanner/model classes are
compiled into the host test executable and therefore share its main-executable origin; they may legitimately contribute extra
host-only metadata rows that cannot occur in the target App because `MeiFlow.dylib` is external there. The test must still fail
on truncation and must verify the exact synthetic subset.

Require `MFUserManager/currentUser` to set `derivedCurrentUserSubjectMatched=1` and
`strongAccountAnchorMatched=0`, `memberStrongAccountAnchorMatched=0` and `genericContainerOnly=1`. Require
`MFUserManager/currentUID` to be absent because bare UID plus generic user/manager has
no strong or derived current-user anchor. Require
`peerAccountSession` to be absent and increment `conversationExcludedMemberCount` because `peer`/`session` excludes the otherwise
strong `account` token. Require `MFUserManager/currentValue` to produce no candidate.

The child result must not duplicate inherited parent methods/properties because scanner uses only
`class_copyMethodList`/`class_copyPropertyList` on each exact class/metaclass. Method records require bounded type encoding,
argument count, exact direct owner identity, App-owned owner/implementation basenames and origins, diagnostic offset, ruleVersion,
and eight rule booleans. Property records require bounded attributes, argumentCount=0, empty typeEncoding, App-owned owner image,
implementation origin `none`, offsetKnown=NO and offset=0.

- [ ] **Step 3: Run RED**

Run:

```bash
xcrun --sdk macosx clang -fobjc-arc -Wall -Wextra -Werror \
  -framework Foundation \
  QuickReply/MFAccountScopeMetadataScanner.m \
  tests/MFAccountScopeMetadataScannerTests.m \
  -o /private/tmp/mf-account-scope-metadata-scanner-tests
```

Expected: compile fails because the scanner header/symbols do not exist, not because the SDK is missing.

- [ ] **Step 4: Implement deterministic bounded enumeration**

Use only these metadata operations:

```objc
objc_copyClassList
class_getName
class_getImageName
object_getClass
class_copyMethodList
method_getName
method_getTypeEncoding
method_getNumberOfArguments
method_getImplementation
class_copyPropertyList
property_getName
property_getAttributes
dladdr
```

Algorithm:

1. Resolve `NSBundle.mainBundle.bundlePath` and `executablePath` once per scan, standardize and resolve symlinks, use them only
   during image ownership comparisons, and discard full paths before creating a result.
2. Copy classes once, convert bounded names, sort by class name, then cap at 32768.
3. Token-filter strong-anchor/generic-discovery owner classes. For each relevant class, classify its owner image path by exact
   component boundary as main executable, embedded framework, embedded dylib, external or unresolved. Count external/unresolved;
   scan only App-owned classes; sort, then cap owner classes at 2048.
4. For each class and metaclass, copy direct methods/properties, sort by member name, inspect first 256/128, and set the
   corresponding truncation flag when the direct count exceeds the cap.
5. For a method, resolve the IMP image with `dladdr` and require both owner and implementation images App-owned. For a property,
   require owner App-owned and set implementation image/origin empty/none.
6. Apply conversation exclusion, strong-anchor, getter-shape and transition-named rules; append at most 96 candidates.
7. Sort final candidates by className, memberKind numeric value, memberName.
8. Terminal reason uses first-failure priority:

```text
invalid-configuration
class-list-unavailable
image-ownership-unresolved
runtime-class-limit
owner-class-limit
method-limit
property-limit
result-limit
no-candidate
complete
```

9. Any truncation or unresolved ownership means `evidenceComplete=NO`; even emitted candidates remain evidence only and cannot
   be selected for 192 until
   a later design changes the bound and obtains new evidence.

Normalize an IMP only to call `dladdr`; never call it and never expose its address. Retain only `lastPathComponent` and
relative offset.

- [ ] **Step 5: Add source guards and test-run membership**

`tests/MFAccountScopeMetadataScannerSourceTests.sh` must require:

```text
public API contains no id/Class/UIViewController/native receiver input except internal runtime Class metadata
no objc_msgSend/NSInvocation/performSelector/valueForKey/object_getIvar/method_invoke
no NSLog, account values, HMAC, key, snapshot, Store, Dock, activation or transport import
exact constants 32768/2048/256/128/96/256/256/512/32
exact image-origin/account-rule enums, single/paired surface rules, closed tokens, ruleVersion and classification priority
component-boundary main executable/framework/dylib ownership; no fixed QQ/Aweme/AwemeCore basename admission
system/usr/lib/MeiFlow/injected/prefix-collision/unresolved images excluded
method requires App-owned owner+implementation; property requires App-owned owner
result/model/log contains no full path or address
bare uid/uin/id and generic container cannot qualify; current requires strong anchor or exact derived current-user getter;
transition requires strong anchor; account-value requires member-level strong anchor plus getter shape
peer/contact/conversation/chat/message/session excludes candidate and increments count
class/method/property/result sorting before cap/use
method/property enumeration is direct-list only
offset never participates in classification
free every copied runtime list
Makefile scanner membership exactly one
tests/run.sh source suite exactly one
tests/run.sh host compile/run exactly one
tests/run.sh trap cleans the scanner binary
```

Add `QuickReply/MFAccountScopeMetadataScanner.m` to `MF_QUICK_REPLY_FILES`. Add one source test invocation and one host
binary compile/run block to `tests/run.sh`.

- [ ] **Step 6: Run GREEN and efficacy mutations**

Run:

```bash
sh tests/MFAccountScopeMetadataScannerSourceTests.sh
xcrun --sdk macosx clang -fobjc-arc -Wall -Wextra -Werror \
  -framework Foundation \
  QuickReply/MFAccountScopeMetadataScanner.m \
  tests/MFAccountScopeMetadataScannerTests.m \
  -o /private/tmp/mf-account-scope-metadata-scanner-tests
/private/tmp/mf-account-scope-metadata-scanner-tests
git diff --check
```

Efficacy mutations, one at a time with `apply_patch` against the real tracked scanner source, followed immediately by the reverse
`apply_patch` and a GREEN rerun:

1. Replace exact token equality with `containsString:`; tokenizer/source test must RED.
2. Use `class_getInstanceMethod` instead of direct method lists; inherited-method test must RED.
3. Call one synthetic method while scanning; sentinel test must RED.
4. Remove result sorting; deterministic-order test must RED.
5. Allow offsetKnown/offset to affect classification; source guard must RED.
6. Restore fixed basename filtering; embedded-framework ownership test must RED.
7. Allow bare UID or `peerAccountSession`; false-positive tests must RED.
8. Remove one full-path/address rejection; privacy model/source test must RED.

Never commit a mutation; verify `git diff` returns to the intended implementation after each reverse patch.

- [ ] **Step 7: Commit**

```bash
git add QuickReply/MFAccountScopeMetadataScanner.h \
        QuickReply/MFAccountScopeMetadataScanner.m \
        tests/MFAccountScopeMetadataScannerTests.m \
        tests/MFAccountScopeMetadataScannerSourceTests.sh \
        Makefile tests/run.sh
git commit -m "Add bounded account metadata scanner"
```

---

### Task 2: Add the exact-host QQ metadata probe

**Files:**
- Create: `QuickReply/MFQQAccountScopeMetadataProbe.h`
- Create: `QuickReply/MFQQAccountScopeMetadataProbe.m`
- Create: `tests/MFQQAccountScopeMetadataProbeSourceTests.sh`
- Modify: `Makefile`
- Modify: `tests/run.sh`

**Interfaces:**
- Consumes: `MFAccountScopeMetadataScanConfiguration`, `MFAccountScopeMetadataScanRuntime`, token functions and
  `MFQuickReplyCurrentProcessMatchesPlatform(MFQuickReplyPlatformQQ)`.
- Produces:

```objc
@interface MFQQAccountScopeMetadataProbe : NSObject
+ (instancetype)sharedProbe;
- (void)start;
- (void)observeVisibleControllerClassName:(NSString *)controllerClassName;
@end

FOUNDATION_EXPORT MFAccountScopeMetadataScanConfiguration *
MFQQAccountScope191Configuration(void);
```

- Does not consume a controller instance or any QQ native object/value.

- [ ] **Step 1: Write the failing QQ configuration and host-guard source tests**

Require exact configuration with no image basenames:

```objc
ownerDiscoveryTokens = account profile passport login auth authentication authorization identity user manager service center context current active default;
strongAccountAnchorTokens = account profile passport login auth authentication authorization identity;
currentTokens = current active self local default;
loginTokens = login signin signon authorize authorization;
logoutTokens = logout signout logoff;
switchTokens = switch change changed update updated replace replaced;
conversationExclusionTokens = peer contact conversation chat message session;
```

Reject fixed `QQ` image-basename admission, bare `uid/uin/id/open` account anchors, generic-container-only qualification and
conversation-member candidates.

Require `start` and `observeVisibleControllerClassName:` to call
`MFQuickReplyCurrentProcessMatchesPlatform(MFQuickReplyPlatformQQ)` before state mutation or scan. Reject bundle-only checks,
App version/build reads, extension admission and Douyin configuration symbols. A host mismatch returns immediately with no
`account-abi-191` row: scheduling a background summary solely for a mismatched host would itself violate the pre-schedule gate.

- [ ] **Step 2: Define exact finite scan state**

The QQ probe owns only:

```objc
@property (nonatomic, assign) BOOL started;
@property (nonatomic, assign) BOOL startupScanScheduled;
@property (nonatomic, assign) BOOL startupScanCompleted;
@property (nonatomic, assign) NSUInteger executedSurfaceScanCount;
@property (nonatomic, assign) NSUInteger observedControllerClassCount;
@property (nonatomic, assign) uint64_t processSequence;
@property (nonatomic, assign) uint64_t scanSequence;
@property (nonatomic, strong) dispatch_queue_t scanQueue;
@property (nonatomic, strong) NSMutableSet<NSString *> *observedControllerClassNames;
@property (nonatomic, strong) NSMutableSet<NSString *> *scannedAccountSurfaceClassNames;
```

Initialize `processSequence=1` once for the singleton lifetime; device PID/process-start markers distinguish App restarts without
logging process-generation UUIDs. `scanSequence` increases only for executed scans; suppressed summaries report the current
sequence and `executed=0`.

Constants:

```objc
static NSUInteger const MFQQAccountScope191MaximumSurfaceScans = 4;
static NSUInteger const MFQQAccountScope191MaximumObservedControllerClasses = 24;
```

Create exactly one serial queue named `com.xcode.meiflow.account-abi-191.qq`. `start` schedules the startup scan directly on
that queue exactly once. It contains no `dispatch_after`, retry counter, timer or notification observer.
`observeVisibleControllerClassName:` receives a copied bounded NSString produced on main, immediately schedules that metadata on
the serial queue, and performs all dedup/scanner/result/log state on the queue. The probe remembers at most 24 distinct names and
runs a scan only for the first four distinct names accepted by
`MFAccountScopeMetadataIdentifierLooksLikeAccountSurface`. No UIKit object or Class pointer crosses the queue boundary.

- [ ] **Step 3: Implement exact `account-abi-191` emission**

Candidate log schema:

Every log line uses strict space-separated `key=value` fields. Keys match `[A-Za-z][A-Za-z0-9]*`; values are decimal integers,
closed tokens, or percent-encoded bounded metadata using uppercase `%HH`. Metadata is encoded from UTF-8 with unreserved bytes
`A-Z a-z 0-9 . _ ~ : -`; every other byte is percent-encoded. Duplicate keys, missing keys, control characters, raw spaces,
unescaped `%`, full paths and address-shaped values are schema errors.

Candidate exact key order/set:

```text
event platform processSequence scan trigger triggerSource existingHookReused
category memberKind ruleVersion class member directOwner ownerIdentityMatchesScannedClass
types arguments propertyAttributes ownerImage implementationImage ownerImageOrigin implementationImageOrigin
offsetKnown offset offsetDiagnosticOnly
strongAccountAnchorMatched memberStrongAccountAnchorMatched derivedCurrentUserSubjectMatched genericContainerOnly conversationExcluded getterShapeMatched transitionNameMatched classificationRuleMatched
metadataOnly mainThread privateInvocation receiverRead getterInvoked impCalled kvcRead ivarRead objectValueRead
accountValueRead accountValueLogged uinRead uinLogged uidRead uidLogged nicknameRead nicknameLogged
identityRead identityLogged hmacComputed keyRead secretCreated scopeTokenComputed scopeTokenLogged
opaqueHandleRead opaqueHandleLogged urlRead urlLogged pathRead pathLogged objectAddressLogged impAddressLogged contentCaptured
snapshotPublished storeMutated dockInteractionMutated activationMutated navigationMutated transportMutated
newAccountScopeHookInstalled hookInstallCountDelta behaviorMutated
```

Fixed candidate values include:

```text
event=candidate
platform=qq
ruleVersion=account-metadata-v2
offsetDiagnosticOnly=1
metadataOnly=1
mainThread=0
all privacy/read/log/mutation fields=0
newAccountScopeHookInstalled=0
hookInstallCountDelta=0
```

Every executed/suppressed trigger emits one summary:

Summary uses an exact separate key set:

```text
event platform processSequence scan trigger triggerSource existingHookReused executed reason ruleVersion
runtimeClasses ownerClasses scannedClasses methods properties candidates
accountValue currentAccount login logout switch conversationExcluded
appOwnedImages externalImages unresolvedImages truncated evidenceComplete durationMs mainThread
runtimeClassLimit ownerClassLimit methodLimit propertyLimit resultLimit surfaceScanLimit observedClassLimit
metadataOnly privateInvocation receiverRead getterInvoked impCalled kvcRead ivarRead objectValueRead
accountValueRead accountValueLogged uinRead uinLogged uidRead uidLogged nicknameRead nicknameLogged
identityRead identityLogged hmacComputed keyRead secretCreated scopeTokenComputed scopeTokenLogged
opaqueHandleRead opaqueHandleLogged urlRead urlLogged pathRead pathLogged objectAddressLogged impAddressLogged contentCaptured
snapshotPublished storeMutated dockInteractionMutated activationMutated navigationMutated transportMutated
newAccountScopeHookInstalled hookInstallCountDelta behaviorMutated
```

For startup: `triggerSource=startup-background-queue existingHookReused=0`. For account surface:
`triggerSource=existing-platform-view-did-appear existingHookReused=1`. Measure scan duration on the serial queue with
`mach_continuous_time`/`mach_timebase_info`, emit integer `durationMs`, and always emit `mainThread=0`. Device maximum duration,
visible jank observations and watchdog/fatal evidence are measured facts; 191 defines no invented pass/fail millisecond threshold.

Executed scanner reasons use scanner terminal tokens. In-host suppressed reasons use `duplicate-surface`,
`surface-not-relevant`, `observed-class-limit`, or `surface-scan-limit`. A host mismatch produces no probe row. `no-candidate` is a successful completed 191 scan,
not an exception.

- [ ] **Step 4: Add QQ privacy, dedup and truncation guards**

`tests/MFQQAccountScopeMetadataProbeSourceTests.sh` must preprocess the implementation and prove:

```text
exact QQ host gate precedes every queue schedule/scan/state mutation
QQ config is independent and has no fixed image basename
no preasserted class/selector/property candidate array
one platform serial background queue and one startup schedule only
maximum four account-surface scans and 24 remembered classes
duplicate/nonrelevant/over-limit paths emit executed=0 summary
every executed scan emits candidate rows then one summary
truncated/unresolved result is evidence-incomplete and can never emit no-candidate
main forwards only bounded class-name NSString; no receiver/Class/native object crosses queue
no timer/retry/notification/hook installation
no HMAC/key/account raw/snapshot/Store/Dock/activation/navigation/transport call
exact key set/order, percent grammar, no duplicates/control/full path/address
exact expanded privacy zero fields in both log schemas
newAccountScopeHookInstalled=0, hookInstallCountDelta=0 and trigger-specific existingHookReused
Makefile membership exactly one; tests/run membership exactly one
```

- [ ] **Step 5: Run RED then GREEN and mutations**

RED before implementation:

```bash
sh tests/MFQQAccountScopeMetadataProbeSourceTests.sh
```

Expected: missing QQ probe/config/log schema.

GREEN:

```bash
sh tests/MFAccountScopeMetadataScannerSourceTests.sh
sh tests/MFQQAccountScopeMetadataProbeSourceTests.sh
git diff --check
```

Mutations use `apply_patch` on the real tracked QQ probe/source test target, run RED, then reverse `apply_patch` and rerun GREEN:

1. Replace exact process guard with bundle equality: test RED.
2. Add a fifth surface scan: bound test RED.
3. Add `dispatch_after`: no-timer test RED.
4. Add one preasserted selector string to configuration: no-preassertion test RED.
5. Remove `accountValueLogged=0`: schema test RED.
6. Restore `allowedImageBasenames=@[@"QQ"]`: image-scope test RED.
7. Run the scanner on main: `mainThread=0`/queue test RED.
8. Restore ambiguous `hookInstalled=0`: hook-semantics test RED.

- [ ] **Step 6: Commit**

```bash
git add QuickReply/MFQQAccountScopeMetadataProbe.h \
        QuickReply/MFQQAccountScopeMetadataProbe.m \
        tests/MFQQAccountScopeMetadataProbeSourceTests.sh \
        Makefile tests/run.sh
git commit -m "Add QQ account metadata probe"
```

---

### Task 3: Add the exact-host Douyin metadata probe

**Files:**
- Create: `QuickReply/MFDouyinAccountScopeMetadataProbe.h`
- Create: `QuickReply/MFDouyinAccountScopeMetadataProbe.m`
- Create: `tests/MFDouyinAccountScopeMetadataProbeSourceTests.sh`
- Modify: `Makefile`
- Modify: `tests/run.sh`

**Interfaces:**
- Consumes: common scanner APIs and
  `MFQuickReplyCurrentProcessMatchesPlatform(MFQuickReplyPlatformDouyin)`.
- Produces:

```objc
@interface MFDouyinAccountScopeMetadataProbe : NSObject
+ (instancetype)sharedProbe;
- (void)start;
- (void)observeVisibleControllerClassName:(NSString *)controllerClassName;
@end

FOUNDATION_EXPORT MFAccountScopeMetadataScanConfiguration *
MFDouyinAccountScope191Configuration(void);
```

- State shape and emission contract match Task 2 by interface, but all objects, sets, counters and configuration are
  independent.

- [ ] **Step 1: Write failing exact Douyin config tests**

Require the same rule engine with independent Douyin configuration and no fixed image basenames:

```objc
ownerDiscoveryTokens = account profile passport login auth authentication authorization identity user manager service center context current active default aweme;
strongAccountAnchorTokens = account profile passport login auth authentication authorization identity;
currentTokens = current active self local default;
loginTokens = login signin signon authorize authorization;
logoutTokens = logout signout logoff;
switchTokens = switch change changed update updated replace replaced;
conversationExclusionTokens = peer contact conversation chat message session;
```

Reject QQ vocabulary/probe symbols, fixed `Aweme`/`AwemeCore` image admission and any preasserted `AWE*` account
class/selector/property candidate. Existing conversation ABI names elsewhere in the repo do not become 191 candidates.

- [ ] **Step 2: Implement independent finite state and exact host gate**

Use the same property names with `MFDouyin...` constants:

```objc
static NSUInteger const MFDouyinAccountScope191MaximumSurfaceScans = 4;
static NSUInteger const MFDouyinAccountScope191MaximumObservedControllerClasses = 24;
```

Create one serial queue named `com.xcode.meiflow.account-abi-191.douyin`. `start` schedules one background startup scan.
`observeVisibleControllerClassName:` receives only a copied bounded class name from main and performs all state/scan/log work on
the queue. Both entrypoints return without scheduling, state mutation or logging when the exact Douyin host gate fails. No
receiver or Class pointer crosses queues. No timer/retry/notification/new hook is installed.

- [ ] **Step 3: Emit the exact Douyin schema**

Use Task 2 exact candidate/summary key sets, percent grammar, rule booleans, image ownership fields, expanded privacy zeros,
duration/thread fields and hook semantics with `platform=douyin`. Candidate rows and summary counts remain separate from QQ;
no shared singleton or global scan sequence is allowed. A zero-candidate summary may use `reason=no-candidate executed=1` only
when `evidenceComplete=1`, `truncated=0` and `unresolvedImages=0`.

- [ ] **Step 4: Add Douyin source/privacy guards**

`tests/MFDouyinAccountScopeMetadataProbeSourceTests.sh` repeats all QQ structural checks with the exact Douyin host and
configuration, and additionally rejects these production tokens from the new probe:

```text
chatDict
loadSessions
BaseDataController
RefactorDataController
valueForKey
transferToMessageVC
didSelectRow
cellForRow
conversationID
shortID
```

These are behavior/value surfaces, not account metadata discovery.

Also require App-bundle-owned main executable/framework/dylib policy with no literal image-basename whitelist; unresolved image
ownership makes evidence incomplete and cannot produce no-candidate.

- [ ] **Step 5: Run RED then GREEN and mutations**

```bash
sh tests/MFDouyinAccountScopeMetadataProbeSourceTests.sh
```

Expected RED before implementation. After implementation:

```bash
sh tests/MFAccountScopeMetadataScannerSourceTests.sh
sh tests/MFDouyinAccountScopeMetadataProbeSourceTests.sh
git diff --check
```

Mutations use real-file `apply_patch`, immediate RED, reverse `apply_patch`, then GREEN:

1. Add `chatDict` candidate token: test RED.
2. Share QQ probe state: independent-state test RED.
3. Remove exact Douyin process guard: host test RED.
4. Add a timer/retry: finite-scan test RED.
5. Log a full image path instead of basename: privacy test RED.
6. Add `uid` as a strong account anchor: false-positive rule test RED.
7. Scan on main or pass a Class pointer across the queue: queue-boundary test RED.
8. Remove `scopeTokenLogged=0` or `impAddressLogged=0`: exact schema test RED.

- [ ] **Step 6: Commit**

```bash
git add QuickReply/MFDouyinAccountScopeMetadataProbe.h \
        QuickReply/MFDouyinAccountScopeMetadataProbe.m \
        tests/MFDouyinAccountScopeMetadataProbeSourceTests.sh \
        Makefile tests/run.sh
git commit -m "Add Douyin account metadata probe"
```

---

### Task 4: Integrate both probes at the existing runtime lifecycle seam and freeze behavior domains

**Files:**
- Modify: `QuickReply/MFPlatformQuickReplyRuntime.m`
- Create: `tests/MFAccountScopeMetadata191BoundarySourceTests.sh`
- Modify: `tests/run.sh`

**Interfaces:**
- Consumes: `MFQQAccountScopeMetadataProbe`, `MFDouyinAccountScopeMetadataProbe`, current
  `MFPlatformQuickReplyRuntime.start`, and current `MFObservedViewDidAppearHook`.
- Produces: exact startup and bounded controller-class-name forwarding; no new hook, cross-queue UIKit receiver/Class, receiver
  read or behavior result.

- [ ] **Step 1: Write failing integration-order tests**

Require startup ordering after exact host/platform assignment and existing P1A observer startup:

```objc
[[MFPlatformConversationABIDiagnosticProbe sharedProbe]
    startPassiveForPlatform:self.platform];
if (self.platform == MFQuickReplyPlatformQQ) {
    [[MFQQAccountScopeMetadataProbe sharedProbe] start];
} else if (self.platform == MFQuickReplyPlatformDouyin) {
    [[MFDouyinAccountScopeMetadataProbe sharedProbe] start];
}
```

Require existing central hook order:

```text
MFObservedOriginalViewDidAppear
MFPlatformQuickReplyRuntime observeControllerDidAppear
MFPlatformConversationABIDiagnosticProbe observeViewControllerDidAppear
object_getClass(controller)
class_getName / bounded NSString copy on main
exact current-platform account probe observeVisibleControllerClassName
```

`object_getClass(controller)` and `class_getName` are the only new uses of the lifecycle receiver/Class on main. The main-thread
slice creates a bounded metadata string and forwards only that immutable copy. No controller instance or Class pointer enters
either serial scan queue.

- [ ] **Step 2: Add protected-domain guards**

`tests/MFAccountScopeMetadata191BoundarySourceTests.sh` must prove:

```text
exactly one UIViewController MSHookMessageEx remains in MFPlatformQuickReplyRuntime.m
no new hook function or Logos group
new integration calls do not branch on scan results/candidate counts
no dispatch_after/timer/retry in scanner/probes/integration slice
exactly one serial background queue per platform probe; full scanner never runs on main
main integration forwards only bounded class-name NSString, never controller/Class
no HMAC/CommonCrypto/key/secret/TLV/account value getter
no snapshot/rebind/publish/Store/CFPreferences/Dock/activation/navigation calls in new units
no App version/build reads
account-abi-191 logs exact expanded privacy zeros, newAccountScopeHookInstalled=0 and hookInstallCountDelta=0
startup/account-surface triggerSource and existingHookReused semantics are exact
191 units are absent from WeChat startup
```

Compare baseline `f887deaa4bb19cc7e344b1992ed1230237ac772b` and current tree. Only the following production source files may differ
before the revision task:

```text
QuickReply/MFAccountScopeMetadataScanner.h
QuickReply/MFAccountScopeMetadataScanner.m
QuickReply/MFQQAccountScopeMetadataProbe.h
QuickReply/MFQQAccountScopeMetadataProbe.m
QuickReply/MFDouyinAccountScopeMetadataProbe.h
QuickReply/MFDouyinAccountScopeMetadataProbe.m
QuickReply/MFPlatformQuickReplyRuntime.m
Makefile
tests/run.sh
tests/MFAccountScopeMetadataScannerTests.m
tests/MFAccountScopeMetadataScannerSourceTests.sh
tests/MFQQAccountScopeMetadataProbeSourceTests.sh
tests/MFDouyinAccountScopeMetadataProbeSourceTests.sh
tests/MFAccountScopeMetadata191BoundarySourceTests.sh
```

The source test and execution checklist must reject changes under:

```text
QuickReply/MFQuickReplyTransport.*
QuickReply/MFPlatformQuickReplyTransport.*
QuickReply/MFQuickReplySpringBoardStore.*
QuickReply/MFQuickSessionDockCoordinator.*
QuickReply/MFQuickSessionDockView.*
QuickReply/MFWeChat*
QuickReply/MFQQQuickReplyAdapter*
QuickReply/MFDouyinQuickReplyAdapter*
QuickReply/MFQuickReplyAvatarPipeline.inc
QuickReply/MFQuickReplyUnreadPipeline.inc
QuickReply/MFQuickReplyActivationPipeline.inc
SmallWindow/**
Tweak.xm
MFVersion.h
```

Existing behavior/source tests must remain green:

```bash
sh tests/MFPlatformConversationABIDiagnosticSourceTests.sh
sh tests/MFABICapabilityResolverSourceTests.sh
sh tests/MFPlatformQuickReplyProductionSourceTests.sh
sh tests/MFQuickReplyIntegrationSourceTests.sh
sh tests/MFWeChatSessionInventoryProbeSourceTests.sh
sh tests/MFWeChatUnreadEventProbeSourceTests.sh
sh tests/MFQuickSessionDockSourceTests.sh
sh tests/MFSmallWindowHardBoundarySourceTests.sh
sh tests/MFPerformanceSourceTests.sh
```

- [ ] **Step 3: Run integration RED**

```bash
sh tests/MFAccountScopeMetadata191BoundarySourceTests.sh
```

Expected: fails because runtime forwarding is absent.

- [ ] **Step 4: Implement the minimal integration**

Import the two probe headers. Start only the current platform probe. In the existing hook, compute
`Class controllerClass = object_getClass(controller);`, obtain `class_getName(controllerClass)`, validate/copy at most 256 UTF-8
bytes with no control characters, then forward only the NSString after the existing observer calls to the current exact platform
probe. The probe schedules it on its own serial background queue. Do not modify `installHooksAttempt:`, hook predecessors,
original-call order, App runtime observation, P1A observer logic or any platform business branch.

- [ ] **Step 5: Run GREEN and mutation efficacy**

```bash
sh tests/MFAccountScopeMetadataScannerSourceTests.sh
sh tests/MFQQAccountScopeMetadataProbeSourceTests.sh
sh tests/MFDouyinAccountScopeMetadataProbeSourceTests.sh
sh tests/MFAccountScopeMetadata191BoundarySourceTests.sh
sh tests/MFPlatformConversationABIDiagnosticSourceTests.sh
sh tests/MFPlatformQuickReplyProductionSourceTests.sh
sh tests/MFQuickReplyIntegrationSourceTests.sh
sh tests/MFPerformanceSourceTests.sh
git diff --check
```

Mutations use real-file `apply_patch`, immediate RED, reverse `apply_patch`, then GREEN:

1. Move probe call before `%orig` predecessor: order test RED.
2. Pass `controller` or a Class pointer instead of a bounded class-name NSString: receiver/queue-boundary test RED.
3. Add a second hook: hook-count test RED.
4. Branch production runtime on candidates.count: non-consumption test RED.
5. Touch one protected WeChat/SmallWindow/transport line: protected-domain diff test RED.
6. Emit `hookInstalled=0` instead of scoped hook fields: hook-semantics test RED.

- [ ] **Step 6: Commit**

```bash
git add QuickReply/MFPlatformQuickReplyRuntime.m \
        tests/MFAccountScopeMetadata191BoundarySourceTests.sh \
        tests/run.sh
git commit -m "Wire account metadata probes to runtime"
```

---

### Task 5: Advance only package revision 190→191 and bind the six package tests

**Files:**
- Modify: `control`
- Modify: `tests/MFWorkspaceOrientationCleanControlSourceTests.sh`
- Modify: `tests/MFBootstrapHandoff182SourceTests.sh`
- Modify: `tests/MFCrossAspectPresentation183SourceTests.sh`
- Modify: `tests/MFAtomicBootstrapReveal184SourceTests.sh`
- Modify: `tests/MFColdBootstrapHandoff185SourceTests.sh`
- Modify: `tests/MFApplicationUnderlayBootstrap186SourceTests.sh`

**Interfaces:**
- Consumes: completed Tasks 1–4 source tree.
- Produces: package revision `0.8.8-191` while runtime `MFMeiFlowVersion`, build and schema stay `0.8.8`/`808`/`68`.

- [ ] **Step 1: Write the six failing expectations**

Change each of the six tests from exact `Version: 0.8.8-190` to exact `Version: 0.8.8-191`. Do not broaden with a regex or
accept both revisions.

- [ ] **Step 2: Run RED**

```bash
sh tests/MFWorkspaceOrientationCleanControlSourceTests.sh
sh tests/MFBootstrapHandoff182SourceTests.sh
sh tests/MFCrossAspectPresentation183SourceTests.sh
sh tests/MFAtomicBootstrapReveal184SourceTests.sh
sh tests/MFColdBootstrapHandoff185SourceTests.sh
sh tests/MFApplicationUnderlayBootstrap186SourceTests.sh
```

Expected: all six fail because `control` still says 190.

- [ ] **Step 3: Change only the control revision**

```diff
-Version: 0.8.8-190
+Version: 0.8.8-191
```

Require these exact unchanged runtime macros:

```text
MFMeiFlowVersion @"0.8.8"
MFMeiFlowBuild @"808"
MFMeiFlowReportSchema @68
```

- [ ] **Step 4: Run GREEN and exact-diff guards**

```bash
sh tests/MFWorkspaceOrientationCleanControlSourceTests.sh
sh tests/MFBootstrapHandoff182SourceTests.sh
sh tests/MFCrossAspectPresentation183SourceTests.sh
sh tests/MFAtomicBootstrapReveal184SourceTests.sh
sh tests/MFColdBootstrapHandoff185SourceTests.sh
sh tests/MFApplicationUnderlayBootstrap186SourceTests.sh
git diff --check
git diff -- control MFVersion.h
```

Expected: six PASS; control has one-line revision change; `MFVersion.h` has no diff.

- [ ] **Step 5: Mutation efficacy**

Use `apply_patch` on the real tracked `control` to set `0.8.8-1911`; require all six tests RED. Immediately reverse the exact
patch to `0.8.8-191`, rerun all six GREEN, and verify `git diff -- control` contains only the intended 190→191 change.

- [ ] **Step 6: Commit**

```bash
git add control \
        tests/MFWorkspaceOrientationCleanControlSourceTests.sh \
        tests/MFBootstrapHandoff182SourceTests.sh \
        tests/MFCrossAspectPresentation183SourceTests.sh \
        tests/MFAtomicBootstrapReveal184SourceTests.sh \
        tests/MFColdBootstrapHandoff185SourceTests.sh \
        tests/MFApplicationUnderlayBootstrap186SourceTests.sh
git commit -m "Advance account metadata candidate to 191"
```

---

### Task 6: Run focused/full verification, build the package, and create the initial evidence record

**Files:**
- Create: `docs/evidence/191_ACCOUNT_SCOPE_METADATA_DISCOVERY.md`

**Interfaces:**
- Consumes: Tasks 1–5 commits, current build tooling and package contract.
- Produces: one audited `0.8.8-191` package and a durable evidence file containing source/offline/package facts only.

- [ ] **Step 1: Run all focused tests and capture output**

```bash
MF191_VERIFY_DIR=$(mktemp -d /private/tmp/meiflow-088191-verify.XXXXXX)
sh tests/MFAccountScopeMetadataScannerSourceTests.sh \
  > "$MF191_VERIFY_DIR/scanner-source.log" 2>&1
sh tests/MFQQAccountScopeMetadataProbeSourceTests.sh \
  > "$MF191_VERIFY_DIR/qq-probe-source.log" 2>&1
sh tests/MFDouyinAccountScopeMetadataProbeSourceTests.sh \
  > "$MF191_VERIFY_DIR/douyin-probe-source.log" 2>&1
sh tests/MFAccountScopeMetadata191BoundarySourceTests.sh \
  > "$MF191_VERIFY_DIR/boundary-source.log" 2>&1
```

Run the executable host test exactly as Task 1, save output, then record `wc -c`, `wc -l` and `shasum -a 256` for every
focused log.

- [ ] **Step 2: Run full tests and diff verification**

```bash
./tests/run.sh > "$MF191_VERIFY_DIR/tests-run.log" 2>&1
git diff --check
git status --short
```

Expected: full suite exit 0; no uncommitted source changes before build; only evidence file becomes new in Step 5.

- [ ] **Step 3: Build Final RootHide arm64e package**

```bash
touch "$MF191_VERIFY_DIR/build-start.marker"
./build.sh FINALPACKAGE=1 > "$MF191_VERIFY_DIR/build-final.log" 2>&1
MF191_PACKAGE=packages/com.xcode.meiflow_0.8.8-191_iphoneos-arm64e.deb
test -f "$MF191_PACKAGE"
find packages -type f -name '*.deb' -newer "$MF191_VERIFY_DIR/build-start.marker" \
  -print | sort > "$MF191_VERIFY_DIR/generated-packages.txt"
test "$(wc -l < "$MF191_VERIFY_DIR/generated-packages.txt" | tr -d ' ')" -eq 1
test "$(sed -n '1p' "$MF191_VERIFY_DIR/generated-packages.txt")" = "$MF191_PACKAGE"
```

This proves only that the target path exists and this build generated exactly that one `.deb`; it does not require the entire
`packages/` directory to contain only one historical artifact. Do not install in this task.

- [ ] **Step 4: Audit package identity, every plist and new 191 object symbols using `ar` + `tar`**

The current Mac has no `dpkg-deb`; local audit must not call it. The current 190/expected 191 container layout is exactly
`debian-binary`, `control.tar.gz`, `data.tar.lzma`. Run:

```bash
MF191_AUDIT_DIR=$(mktemp -d /private/tmp/meiflow-088191-package-audit.XXXXXX)
ar t "$MF191_PACKAGE" > "$MF191_AUDIT_DIR/ar-members.txt"
printf '%s\n' debian-binary control.tar.gz data.tar.lzma \
  > "$MF191_AUDIT_DIR/expected-ar-members.txt"
diff -u "$MF191_AUDIT_DIR/expected-ar-members.txt" \
        "$MF191_AUDIT_DIR/ar-members.txt"

mkdir "$MF191_AUDIT_DIR/control" "$MF191_AUDIT_DIR/payload"
ar p "$MF191_PACKAGE" control.tar.gz \
  > "$MF191_AUDIT_DIR/control.tar.gz"
ar p "$MF191_PACKAGE" data.tar.lzma \
  > "$MF191_AUDIT_DIR/data.tar.lzma"
tar -xzf "$MF191_AUDIT_DIR/control.tar.gz" -C "$MF191_AUDIT_DIR/control"
tar -xf "$MF191_AUDIT_DIR/data.tar.lzma" -C "$MF191_AUDIT_DIR/payload"

MF191_CONTROL=$(find "$MF191_AUDIT_DIR/control" -type f -name control -print)
test "$(printf '%s\n' "$MF191_CONTROL" | sed '/^$/d' | wc -l | tr -d ' ')" -eq 1
sed -n '/^Package:/p;/^Version:/p;/^Architecture:/p;/^Depends:/p;/^Installed-Size:/p' \
  "$MF191_CONTROL" > "$MF191_AUDIT_DIR/control-fields.txt"
rg -x 'Package: com.xcode.meiflow' "$MF191_AUDIT_DIR/control-fields.txt"
rg -x 'Version: 0.8.8-191' "$MF191_AUDIT_DIR/control-fields.txt"
rg -x 'Architecture: iphoneos-arm64e' "$MF191_AUDIT_DIR/control-fields.txt"
rg 'firmware \(>= 17[.]1[.]1\).*firmware \(<< 17[.]1[.]2\)' \
  "$MF191_AUDIT_DIR/control-fields.txt"

find "$MF191_AUDIT_DIR/payload" -type f -name '*.plist' -print | sort \
  > "$MF191_AUDIT_DIR/payload-plists.txt"
test "$(wc -l < "$MF191_AUDIT_DIR/payload-plists.txt" | tr -d ' ')" -eq 8
while IFS= read -r plist; do plutil -lint "$plist"; done \
  < "$MF191_AUDIT_DIR/payload-plists.txt" \
  > "$MF191_AUDIT_DIR/plutil-lint.txt"

MF191_MAIN="$MF191_AUDIT_DIR/payload/Library/MobileSubstrate/DynamicLibraries/MeiFlow.dylib"
MF191_PREFS="$MF191_AUDIT_DIR/payload/Library/PreferenceBundles/MeiFlowPrefs.bundle/MeiFlowPrefs"
test -f "$MF191_MAIN"
test -f "$MF191_PREFS"
file "$MF191_MAIN" "$MF191_PREFS" > "$MF191_AUDIT_DIR/file.txt"
dwarfdump --uuid "$MF191_MAIN" "$MF191_PREFS" > "$MF191_AUDIT_DIR/uuid.txt"
vtool -show-build "$MF191_MAIN" > "$MF191_AUDIT_DIR/main-vtool.txt"
vtool -show-build "$MF191_PREFS" > "$MF191_AUDIT_DIR/prefs-vtool.txt"
test "$(rg -c 'arm64e' "$MF191_AUDIT_DIR/file.txt")" -eq 2
test "$(rg -c 'UUID: [0-9A-Fa-f-]{36}' "$MF191_AUDIT_DIR/uuid.txt")" -eq 2
for build_record in \
  "$MF191_AUDIT_DIR/main-vtool.txt" \
  "$MF191_AUDIT_DIR/prefs-vtool.txt"; do
  rg '^ platform IOS$' "$build_record"
  rg '^    minos 17[.]1$' "$build_record"
  rg '^      sdk [0-9]+([.][0-9]+)*$' "$build_record"
done
nm -m "$MF191_MAIN" | rg 'MFAccountScopeMetadataScanner|MFQQAccountScopeMetadataProbe|MFDouyinAccountScopeMetadataProbe' \
  > "$MF191_AUDIT_DIR/account-scope-symbols.txt"
test "$(rg -c 'MFAccountScopeMetadataScanner' "$MF191_AUDIT_DIR/account-scope-symbols.txt")" -gt 0
test "$(rg -c 'MFQQAccountScopeMetadataProbe' "$MF191_AUDIT_DIR/account-scope-symbols.txt")" -gt 0
test "$(rg -c 'MFDouyinAccountScopeMetadataProbe' "$MF191_AUDIT_DIR/account-scope-symbols.txt")" -gt 0

wc -c "$MF191_PACKAGE" > "$MF191_AUDIT_DIR/package-bytes.txt"
shasum -a 256 "$MF191_PACKAGE" > "$MF191_AUDIT_DIR/package.sha256"
```

The eight plists are discovered from the target tar, not a hard-coded six-file list: DynamicLibraries 1, Prefs Info/Root 2,
PreferenceLoader 1 and libSandy 4 are the current expected count. Record the enumerated paths and lint every one.

Do not use absence of old business strings in the linked binary as a 191 safety gate; those strings legitimately remain in
unchanged production objects. Safety is proved by new-object symbol presence, focused source guards, exact new log schema, and
the protected baseline diff below.

Run protected-domain diff:

```bash
git diff --name-only f887deaa4bb19cc7e344b1992ed1230237ac772b -- \
  QuickReply/MFQuickReplyTransport.h QuickReply/MFQuickReplyTransport.m \
  QuickReply/MFPlatformQuickReplyTransport.h QuickReply/MFPlatformQuickReplyTransport.m \
  QuickReply/MFQuickReplySpringBoardStore.h QuickReply/MFQuickReplySpringBoardStore.m \
  QuickReply/MFQuickSessionDockCoordinator.h QuickReply/MFQuickSessionDockCoordinator.m \
  QuickReply/MFQuickSessionDockView.h QuickReply/MFQuickSessionDockView.m \
  QuickReply/MFWeChatConversationAdapter.h QuickReply/MFWeChatConversationAdapter.m \
  QuickReply/MFWeChatQuickReplyProbe.h QuickReply/MFWeChatQuickReplyProbe.m \
  QuickReply/MFQQQuickReplyAdapter+Inventory.inc \
  QuickReply/MFQQQuickReplyAdapter+Topology.inc \
  QuickReply/MFDouyinQuickReplyAdapter.inc \
  QuickReply/MFDouyinQuickReplyAdapter+Selection.inc \
  QuickReply/MFQuickReplyAvatarPipeline.inc \
  QuickReply/MFQuickReplyUnreadPipeline.inc \
  QuickReply/MFQuickReplyActivationPipeline.inc \
  SmallWindow Tweak.xm MFVersion.h
```

Expected: empty output.

Record bytes/lines/SHA-256 for `build-final.log`, all audit text outputs, the target package and generated-package list.

- [ ] **Step 5: Write the initial evidence document with observed facts**

Create `docs/evidence/191_ACCOUNT_SCOPE_METADATA_DISCOVERY.md` with these sections, filled from actual command outputs rather
than future-tense placeholders:

```text
Title/date/status=P1B-1 191 source/package complete; device evidence not collected; 192 STOP
Scope and explicit non-behavior boundary
Source commit and changed-file list
Focused/full test logs with bytes/lines/SHA-256
Package path/bytes/SHA-256/control/Mach-O UUID/minOS/SDK/plist audit
Protected-domain diff result
Device evidence state: not collected
Per-platform classification state: not classified
Hard stop before 192
```

“not collected” and “not classified” are exact current states, not placeholders. Do not include account candidate guesses.

- [ ] **Step 6: Commit**

```bash
git add docs/evidence/191_ACCOUNT_SCOPE_METADATA_DISCOVERY.md
git commit -m "Record 191 source and package evidence"
```

---

### Task 7: Install 191 and capture one continuous two-platform account-surface matrix

**Files:**
- Modify: `docs/evidence/191_ACCOUNT_SCOPE_METADATA_DISCOVERY.md`

**Interfaces:**
- Consumes: audited package and evidence document from Task 6, canonical USB/SSH constraints.
- Produces: sealed continuous raw/focused evidence with package/PID/process boundaries and no raw account values.

- [ ] **Step 1: Apply the canonical unique-device, listener and SSH identity gates**

Terminal B:

```bash
MF191_UDID_LINES=$(idevice_id -l)
test "$(printf '%s\n' "$MF191_UDID_LINES" | sed '/^$/d' | wc -l | tr -d ' ')" -eq 1
MF191_UDID=$(printf '%s\n' "$MF191_UDID_LINES" | sed -n '1p')
test "$MF191_UDID" = '<device-udid>'
idevicepair -u "$MF191_UDID" validate
lsof -nP -iTCP:2222 -sTCP:LISTEN
ssh meiflow-iphone -o BatchMode=yes 'id -u'
```

Require pair validation success and remote UID `0`. If `lsof` shows an existing listener, retain/reuse it; never kill it. If it
shows none, start exactly this blocking controller in Terminal A and leave it foreground:

```bash
iproxy -u <device-udid> 2222:22
```

Do not put Terminal B commands after `iproxy` in Terminal A. Do not expose private-key contents.

- [ ] **Step 2: Start the foreground logger and prove continuity before any device mutation**

Terminal B creates the unique directory and exactly four canonical variables, then prints assignments for Terminal C:

```bash
MEIFLOW_LIVE_DIR="$(mktemp -d /private/tmp/meiflow-088191-live.XXXXXX)"
MEIFLOW_RAW="$MEIFLOW_LIVE_DIR/idevicesyslog-full.txt"
MEIFLOW_SAMPLES="$MEIFLOW_LIVE_DIR/continuity-samples.txt"
MEIFLOW_MANIFEST="$MEIFLOW_LIVE_DIR/manifest.txt"
test -d "$MEIFLOW_LIVE_DIR"
printf "MEIFLOW_LIVE_DIR='%s'\n" "$MEIFLOW_LIVE_DIR"
printf "MEIFLOW_RAW='%s'\n" "$MEIFLOW_RAW"
printf "MEIFLOW_SAMPLES='%s'\n" "$MEIFLOW_SAMPLES"
printf "MEIFLOW_MANIFEST='%s'\n" "$MEIFLOW_MANIFEST"
```

Terminal C pastes the four actual assignments, validates parent directories, and keeps the final command foreground:

```bash
test -d "$(dirname "$MEIFLOW_RAW")"
test -d "$(dirname "$MEIFLOW_SAMPLES")"
test -d "$(dirname "$MEIFLOW_MANIFEST")"
printf 'capture_started_at=' > "$MEIFLOW_MANIFEST"
date '+%Y-%m-%dT%H:%M:%S%z' >> "$MEIFLOW_MANIFEST"
idevicesyslog > "$MEIFLOW_RAW"
printf 'capture_stopped_at=' >> "$MEIFLOW_MANIFEST"
date '+%Y-%m-%dT%H:%M:%S%z' >> "$MEIFLOW_MANIFEST"
```

Before any `scp`, `dpkg -i` or `/usr/bin/sbreload`, Terminal B must run this exact continuity sample twice and prove bytes,
lines and tail device time all advance:

```bash
{
  printf 'sampled_at='; date '+%Y-%m-%dT%H:%M:%S%z'
  printf 'bytes='; wc -c < "$MEIFLOW_RAW"
  printf 'lines='; wc -l < "$MEIFLOW_RAW"
  printf 'tail='; tail -n 1 "$MEIFLOW_RAW"
} >> "$MEIFLOW_SAMPLES"
tail -n 4 "$MEIFLOW_SAMPLES"
lsof "$MEIFLOW_RAW"
```

If the foreground writer is absent or either sample does not advance, stop before mutation and classify the capture
discontinuous.

- [ ] **Step 3: Snapshot pre-mutation crash state, then upload/verify/install/reload in canonical separate stages**

Create an analysis directory outside the live sealed directory and capture preexisting crash filenames:

```bash
MF191_ANALYSIS_DIR=$(mktemp -d /private/tmp/meiflow-088191-analysis.XXXXXX)
ssh meiflow-iphone -o BatchMode=yes \
  "launchctl print system/com.apple.SpringBoard | sed -n '/state = /p;/pid = /p'" \
  > "$MF191_ANALYSIS_DIR/springboard-before-reload.txt"
ssh meiflow-iphone -o BatchMode=yes \
  "find /var/mobile/Library/Logs/CrashReporter -type f \
   \( -name 'SpringBoard*' -o -name 'MeiFlow*' -o -name 'QQ*' -o -name 'Aweme*' \) -print" \
  | sort > "$MF191_ANALYSIS_DIR/crashes-before.txt"
```

Only after Step 2 continuity succeeds:

```bash
scp -o BatchMode=yes \
  packages/com.xcode.meiflow_0.8.8-191_iphoneos-arm64e.deb \
  meiflow-iphone:/var/mobile/meiflow-0.8.8-191.deb
ssh meiflow-iphone -o BatchMode=yes \
  'wc -c < /var/mobile/meiflow-0.8.8-191.deb; \
   sha256sum /var/mobile/meiflow-0.8.8-191.deb; \
   dpkg-deb -f /var/mobile/meiflow-0.8.8-191.deb Package Version Architecture Depends Installed-Size'
```

Compare every field to Task 6, then execute three separate stages:

```bash
ssh meiflow-iphone -o BatchMode=yes 'dpkg -i /var/mobile/meiflow-0.8.8-191.deb'
ssh meiflow-iphone -o BatchMode=yes \
  "dpkg-query -s com.xcode.meiflow | sed -n '/^Status:/p;/^Version:/p;/^Architecture:/p'"
ssh meiflow-iphone -o BatchMode=yes '/usr/bin/sbreload'
ssh meiflow-iphone -o BatchMode=yes \
  "launchctl print system/com.apple.SpringBoard | sed -n '/state = /p;/pid = /p'" \
  | tee "$MF191_ANALYSIS_DIR/springboard-after-reload.txt"
MF191_SB_PID_BEFORE=$(awk -F'= ' '/pid = /{gsub(/[^0-9]/, "", $2); print $2; exit}' \
  "$MF191_ANALYSIS_DIR/springboard-before-reload.txt")
MF191_SB_PID_AFTER=$(awk -F'= ' '/pid = /{gsub(/[^0-9]/, "", $2); print $2; exit}' \
  "$MF191_ANALYSIS_DIR/springboard-after-reload.txt")
test -n "$MF191_SB_PID_BEFORE"
test -n "$MF191_SB_PID_AFTER"
test "$MF191_SB_PID_BEFORE" != "$MF191_SB_PID_AFTER"
rg 'state = running' "$MF191_ANALYSIS_DIR/springboard-before-reload.txt"
rg 'state = running' "$MF191_ANALYSIS_DIR/springboard-after-reload.txt"
```

Require `Status: install ok installed`, `Version: 0.8.8-191`, `Architecture: iphoneos-arm64e`, SpringBoard
`state = running` and a new PID. Do not use `pgrep` for SpringBoard.

After reload, before the first user UI action, run the Step 2 continuity sample twice again and prove advancement.

- [ ] **Step 4: Copy and compare actual main/Prefs binaries, build metadata and new crashes**

```bash
mkdir "$MF191_ANALYSIS_DIR/package-payload"
ar p packages/com.xcode.meiflow_0.8.8-191_iphoneos-arm64e.deb data.tar.lzma \
  > "$MF191_ANALYSIS_DIR/package-data.tar.lzma"
tar -xf "$MF191_ANALYSIS_DIR/package-data.tar.lzma" \
  -C "$MF191_ANALYSIS_DIR/package-payload"
MF191_PACKAGE_MAIN="$MF191_ANALYSIS_DIR/package-payload/Library/MobileSubstrate/DynamicLibraries/MeiFlow.dylib"
MF191_PACKAGE_PREFS="$MF191_ANALYSIS_DIR/package-payload/Library/PreferenceBundles/MeiFlowPrefs.bundle/MeiFlowPrefs"
test -f "$MF191_PACKAGE_MAIN"
test -f "$MF191_PACKAGE_PREFS"

MF191_REMOTE_MAIN_LINES=$(ssh meiflow-iphone -o BatchMode=yes \
  "dpkg -L com.xcode.meiflow | awk '/\/MeiFlow[.]dylib$/{print}'")
MF191_REMOTE_PREFS_LINES=$(ssh meiflow-iphone -o BatchMode=yes \
  "dpkg -L com.xcode.meiflow | awk '/\/MeiFlowPrefs[.]bundle\/MeiFlowPrefs$/{print}'")
test "$(printf '%s\n' "$MF191_REMOTE_MAIN_LINES" | sed '/^$/d' | wc -l | tr -d ' ')" -eq 1
test "$(printf '%s\n' "$MF191_REMOTE_PREFS_LINES" | sed '/^$/d' | wc -l | tr -d ' ')" -eq 1
MF191_REMOTE_MAIN=$(printf '%s\n' "$MF191_REMOTE_MAIN_LINES" | sed -n '1p')
MF191_REMOTE_PREFS=$(printf '%s\n' "$MF191_REMOTE_PREFS_LINES" | sed -n '1p')
case "$MF191_REMOTE_MAIN" in /*/MeiFlow.dylib) ;; *) exit 1 ;; esac
case "$MF191_REMOTE_PREFS" in /*/MeiFlowPrefs.bundle/MeiFlowPrefs) ;; *) exit 1 ;; esac

scp -o BatchMode=yes "meiflow-iphone:$MF191_REMOTE_MAIN" \
  "$MF191_ANALYSIS_DIR/device-MeiFlow.dylib"
scp -o BatchMode=yes "meiflow-iphone:$MF191_REMOTE_PREFS" \
  "$MF191_ANALYSIS_DIR/device-MeiFlowPrefs"
dwarfdump --uuid "$MF191_ANALYSIS_DIR/device-MeiFlow.dylib" \
                  "$MF191_ANALYSIS_DIR/device-MeiFlowPrefs" \
  > "$MF191_ANALYSIS_DIR/device-uuid.txt"
vtool -show-build "$MF191_ANALYSIS_DIR/device-MeiFlow.dylib" \
  > "$MF191_ANALYSIS_DIR/device-main-vtool.txt"
vtool -show-build "$MF191_ANALYSIS_DIR/device-MeiFlowPrefs" \
  > "$MF191_ANALYSIS_DIR/device-prefs-vtool.txt"
dwarfdump --uuid "$MF191_PACKAGE_MAIN" "$MF191_PACKAGE_PREFS" \
  > "$MF191_ANALYSIS_DIR/package-uuid.txt"
vtool -show-build "$MF191_PACKAGE_MAIN" \
  > "$MF191_ANALYSIS_DIR/package-main-vtool.txt"
vtool -show-build "$MF191_PACKAGE_PREFS" \
  > "$MF191_ANALYSIS_DIR/package-prefs-vtool.txt"

for uuid_record in package-uuid device-uuid; do
  rg -o '[0-9A-Fa-f]{8}(-[0-9A-Fa-f]{4}){3}-[0-9A-Fa-f]{12}' \
    "$MF191_ANALYSIS_DIR/${uuid_record}.txt" | tr '[:lower:]' '[:upper:]' | sort \
    > "$MF191_ANALYSIS_DIR/${uuid_record}-normalized.txt"
done
diff -u "$MF191_ANALYSIS_DIR/package-uuid-normalized.txt" \
        "$MF191_ANALYSIS_DIR/device-uuid-normalized.txt"

for binary in main prefs; do
  rg '^ platform IOS$|^    minos |^      sdk ' \
    "$MF191_ANALYSIS_DIR/package-${binary}-vtool.txt" \
    > "$MF191_ANALYSIS_DIR/package-${binary}-build-normalized.txt"
  rg '^ platform IOS$|^    minos |^      sdk ' \
    "$MF191_ANALYSIS_DIR/device-${binary}-vtool.txt" \
    > "$MF191_ANALYSIS_DIR/device-${binary}-build-normalized.txt"
  diff -u "$MF191_ANALYSIS_DIR/package-${binary}-build-normalized.txt" \
          "$MF191_ANALYSIS_DIR/device-${binary}-build-normalized.txt"
done
```

Both normalized UUID sets and both normalized platform/minOS/SDK records must match the exact package payload before user
actions. Capture post-reload crash filenames and diff:

```bash
ssh meiflow-iphone -o BatchMode=yes \
  "find /var/mobile/Library/Logs/CrashReporter -type f \
   \( -name 'SpringBoard*' -o -name 'MeiFlow*' -o -name 'QQ*' -o -name 'Aweme*' \) -print" \
  | sort > "$MF191_ANALYSIS_DIR/crashes-after-reload.txt"
comm -13 "$MF191_ANALYSIS_DIR/crashes-before.txt" \
         "$MF191_ANALYSIS_DIR/crashes-after-reload.txt" \
  > "$MF191_ANALYSIS_DIR/new-crashes-after-reload.txt"
```

Any new target crash is retained/copied as separate evidence and prevents a clean success claim.

- [ ] **Step 5: Define privacy-safe action markers and continuity sampling**

In Terminal B define helpers that append only host timestamp, monotonic action sequence, platform, closed action ID, phase,
role label, raw byte/line counts and a SHA-256 of the current tail line; they never append an account value or raw tail content
to an action marker:

```bash
MF191_ACTION_SEQUENCE=0
mf191_sample() {
  MF191_SAMPLE_BYTES=$(wc -c < "$MEIFLOW_RAW" | tr -d ' ')
  MF191_SAMPLE_LINES=$(wc -l < "$MEIFLOW_RAW" | tr -d ' ')
  MF191_SAMPLE_TAIL_SHA256=$(tail -n 1 "$MEIFLOW_RAW" | shasum -a 256 | awk '{print $1}')
  {
    printf 'sampled_at='; date '+%Y-%m-%dT%H:%M:%S%z'
    printf 'bytes=%s\n' "$MF191_SAMPLE_BYTES"
    printf 'lines=%s\n' "$MF191_SAMPLE_LINES"
    printf 'tail='; tail -n 1 "$MEIFLOW_RAW"
  } >> "$MEIFLOW_SAMPLES"
  tail -n 4 "$MEIFLOW_SAMPLES"
}
mf191_mark() {
  case "$1:$2:$4" in
    qq:qq-a-cold-launch:A|qq:qq-a-account-surfaces:A|qq:qq-a-restart:A|qq:qq-b-account-surfaces:B|qq:qq-b-restart:B) ;;
    qq:qq-a-to-b:A-to-B|qq:qq-b-to-a:B-to-A|qq:qq-a-logout:none|qq:qq-logged-out-surfaces:none) ;;
    douyin:douyin-a-cold-launch:A|douyin:douyin-a-account-surfaces:A|douyin:douyin-a-restart:A|douyin:douyin-b-account-surfaces:B|douyin:douyin-b-restart:B) ;;
    douyin:douyin-a-to-b:A-to-B|douyin:douyin-b-to-a:B-to-A|douyin:douyin-a-logout:none|douyin:douyin-logged-out-surfaces:none) ;;
    *) return 64 ;;
  esac
  case "$3" in before|after) ;; *) return 64 ;; esac
  MF191_ACTION_SEQUENCE=$((MF191_ACTION_SEQUENCE + 1))
  mf191_sample
  printf 'action_at=%s sequence=%s platform=%s action=%s phase=%s role=%s rawBytes=%s rawLines=%s tailSHA256=%s\n' \
    "$(date '+%Y-%m-%dT%H:%M:%S%z')" "$MF191_ACTION_SEQUENCE" "$1" "$2" "$3" "$4" \
    "$MF191_SAMPLE_BYTES" "$MF191_SAMPLE_LINES" "$MF191_SAMPLE_TAIL_SHA256" \
    >> "$MEIFLOW_MANIFEST"
}
```

Every action below requires `mf191_mark ... before ...`, the user action, then `mf191_mark ... after ...`. The marker proves
coverage timing only; it does not prove an account callback fired. The exact tuple table prevents a QQ marker from naming a
Douyin action or an action from carrying the wrong A/B role. Task 8 must independently revalidate the same tuple table and
require, for each action ID, exactly one before row and one after row with a strictly increasing sequence, strictly greater
`rawBytes` and `rawLines`, and a different `tailSHA256`. Host timestamps have one-second precision and therefore need only be
nondecreasing; sequence must increase strictly. These fields prove raw growth across a host-timestamped action interval;
unless the concrete syslog prefix timestamp parser is separately validated, they must not be described as proof of device-time
ordering or callback delivery.

For a clean process restart use fixed absolute commands and accept remote exit 1 only as “already absent”:

```bash
if ssh meiflow-iphone -o BatchMode=yes '/usr/bin/killall -TERM QQ'; then
  MF191_KILL_RC=0
else
  MF191_KILL_RC=$?
fi
test "$MF191_KILL_RC" -eq 0 || test "$MF191_KILL_RC" -eq 1
```

Use the same form with `Aweme`. After each user launch/restart, require exactly one target main PID:

```bash
mf191_require_qq_pid() {
  case "$1" in qq-*) ;; *) return 64 ;; esac
  if ! MF191_PID_VALUE=$(ssh meiflow-iphone -o BatchMode=yes \
    'set -- $(/usr/bin/pgrep -x QQ); test "$#" -eq 1; printf "%s\n" "$1"'); then
    echo 'QQ target process identity is not exactly one PID' >&2
    return 1
  fi
  printf 'pid_at=%s platform=qq action=%s process=QQ pid=%s\n' \
    "$(date '+%Y-%m-%dT%H:%M:%S%z')" "$1" "$MF191_PID_VALUE" \
    | tee -a "$MF191_ANALYSIS_DIR/process-pids.txt"
}
mf191_require_aweme_pid() {
  case "$1" in douyin-*) ;; *) return 64 ;; esac
  if ! MF191_PID_VALUE=$(ssh meiflow-iphone -o BatchMode=yes \
    'set -- $(/usr/bin/pgrep -x Aweme); test "$#" -eq 1; printf "%s\n" "$1"'); then
    echo 'Aweme target process identity is not exactly one PID' >&2
    return 1
  fi
  printf 'pid_at=%s platform=douyin action=%s process=Aweme pid=%s\n' \
    "$(date '+%Y-%m-%dT%H:%M:%S%z')" "$1" "$MF191_PID_VALUE" \
    | tee -a "$MF191_ANALYSIS_DIR/process-pids.txt"
}
```

Zero, multiple, process-name-mismatched or action-window-unbound PIDs are
`NO-GO-TARGET-PROCESS-INVALID`; do not continue that platform matrix. For each explicit restart, compare the recorded PID with
the immediately preceding PID for that platform and require a different positive integer. The action marker timestamps, PID
ledger and raw syslog `processName[pid]` prefix must bind the same process instance; a printed PID alone is not evidence of an
executed startup scan.

PID binding is mandatory after every one of the nine action IDs for each platform; “when applicable” is not permitted. Apply
this fixed rule table:

| Action kind | Required after-action PID relation |
| --- | --- |
| cold launch | exactly one PID; establish current platform process instance; bind an executed startup scan in raw |
| explicit restart | exactly one PID; must differ from the preceding current PID; bind a new executed startup scan |
| account surfaces | exactly one PID; must equal the current process instance |
| A→B / B→A completion | exactly one PID; if unchanged, retain current instance; if changed, require a new executed startup scan before accepting the new current instance |
| logout completion | exactly one PID; same change rule as transition; do not infer account state from PID |
| logged-out surfaces | exactly one PID; must equal the current process instance |

Invoke `mf191_require_qq_pid <exact-action-id>` or `mf191_require_aweme_pid <exact-action-id>` after the user action and before
its after marker. Task 8 must reject a missing action/PID row, platform/action mismatch, same PID across an explicit restart,
surface PID drift, or a changed transition/logout PID without a matching startup scan.

- [ ] **Step 6: Execute and mark the QQ coverage matrix**

Use closed action IDs and role labels only:

```text
qq-a-cold-launch       role=A
qq-a-account-surfaces  role=A
qq-a-restart           role=A
qq-a-to-b              role=A-to-B
qq-b-account-surfaces  role=B
qq-b-restart           role=B
qq-b-to-a              role=B-to-A
qq-a-logout            role=none
qq-logged-out-surfaces role=none
```

For each action: before marker/sample → user action → mandatory exact-action PID helper and relation check → after marker/sample. Account
surfaces mean naturally available settings/profile/login-management/account/security pages. Do not write account names/IDs,
open chats, tap Dock, trigger notification actions or enter DataLine.

- [ ] **Step 7: Execute and mark the Douyin coverage matrix**

Repeat independently:

```text
douyin-a-cold-launch       role=A
douyin-a-account-surfaces  role=A
douyin-a-restart           role=A
douyin-a-to-b              role=A-to-B
douyin-b-account-surfaces  role=B
douyin-b-restart           role=B
douyin-b-to-a              role=B-to-A
douyin-a-logout            role=none
douyin-logged-out-surfaces role=none
```

Apply the same before/after markers, continuity samples, mandatory per-action PID relation table and exactly-one PID gate. Do not enter chats, tap
Dock, invoke high-level transfer, or trigger `chatDict`/`loadSessions` behavior.

- [ ] **Step 8: Final-sample, foreground-stop and canonically seal the raw evidence**

Run one final continuity sample and prove its device tail covers the last action. In Terminal C press `Ctrl-C`, wait for the
foreground `idevicesyslog` to exit and for `capture_stopped_at` to be appended. Then Terminal B:

```bash
if lsof "$MEIFLOW_RAW"; then
  echo 'raw still has an open handle; do not seal' >&2
  exit 1
fi
chmod 0444 "$MEIFLOW_RAW"
{
  printf 'sealed_at='; date '+%Y-%m-%dT%H:%M:%S%z'
  printf 'bytes='; wc -c < "$MEIFLOW_RAW"
  printf 'lines='; wc -l < "$MEIFLOW_RAW"
  printf 'tail='; tail -n 1 "$MEIFLOW_RAW"
  sha256sum "$MEIFLOW_RAW"
} >> "$MEIFLOW_MANIFEST"
chmod 0444 "$MEIFLOW_SAMPLES" "$MEIFLOW_MANIFEST"
```

A disconnect, nonadvancing sample, open handle, missing stop/seal time or tail that does not cover the final action yields
`NO-GO-CAPTURE-DISCONTINUOUS`; preserve the failed raw honestly.

- [ ] **Step 9: Extract focused evidence in the independent analysis directory and check post-matrix crashes**

```bash
rg 'account-abi-191|MeiFlow.*loaded|FrontBoard|RunningBoard|ReportCrash|watchdog|jetsam' \
  "$MEIFLOW_RAW" > "$MF191_ANALYSIS_DIR/focused-evidence.txt"
chmod 0444 "$MF191_ANALYSIS_DIR/focused-evidence.txt"
shasum -a 256 "$MF191_ANALYSIS_DIR/focused-evidence.txt" \
  > "$MF191_ANALYSIS_DIR/focused-evidence.sha256"
ssh meiflow-iphone -o BatchMode=yes \
  "find /var/mobile/Library/Logs/CrashReporter -type f \
   \( -name 'SpringBoard*' -o -name 'MeiFlow*' -o -name 'QQ*' -o -name 'Aweme*' \) -print" \
  | sort > "$MF191_ANALYSIS_DIR/crashes-after-matrix.txt"
comm -13 "$MF191_ANALYSIS_DIR/crashes-before.txt" \
         "$MF191_ANALYSIS_DIR/crashes-after-matrix.txt" \
  > "$MF191_ANALYSIS_DIR/new-crashes-after-matrix.txt"
```

Hash every analysis output. Reject privacy schema if any `account-abi-191` row has a nonexact key set, duplicate/control field,
full path, address, raw UID/UIN/nickname/account value, scope token, opaque handle, URL/path or content.

- [ ] **Step 10: Update the evidence document and commit capture boundaries**

Record actual package/install/UUID/build/PID/crash/capture facts, four-variable continuity samples, action marker coverage,
raw/focused bytes/lines/SHA, durationMs maxima per scan/platform, `mainThread` values, user-observed jank notes and
watchdog/fatal facts without inventing a duration/jank threshold. Call A/B/logout only action coverage; do not claim any
callback occurred. Keep 192 STOP and classification pending until Task 8.

```bash
git add docs/evidence/191_ACCOUNT_SCOPE_METADATA_DISCOVERY.md
git commit -m "Record 191 device capture boundaries"
```

---

### Task 8: Classify the 191 ledger, publish the durable decision, and stop before 192

**Files:**
- Modify: `docs/evidence/191_ACCOUNT_SCOPE_METADATA_DISCOVERY.md`

**Interfaces:**
- Consumes: sealed Task 7 raw/focused files and scanner closed schemas.
- Produces: deterministic per-platform classification and one final state per platform:

```text
NO-GO-EVIDENCE-INVALID
NO-GO-PRIVACY-SCHEMA
NO-GO-CAPTURE-DISCONTINUOUS
NO-GO-ACTION-MATRIX-INCOMPLETE
NO-GO-TARGET-PROCESS-INVALID
NO-GO-IMAGE-OWNERSHIP-UNRESOLVED
NO-GO-TRUNCATED
NO-GO-NO-CANDIDATE
NO-GO-MISSING-GETTER-METADATA
NO-GO-MISSING-LOGIN-METADATA
NO-GO-MISSING-LOGOUT-METADATA
NO-GO-MISSING-SWITCH-METADATA
METADATA-REVIEW-REQUIRED
```

None of these states authorizes 192 automatically.

- [ ] **Step 1: Validate every log row against the exact schema**

Write a temporary Perl parser under the independent `MF191_ANALYSIS_DIR`, never under the sealed live directory or repository.
Hash the parser before execution and hash its TSV/summary outputs. Require:

```text
candidate and scan-summary rows each have the exact Task 2 ordered key set, with no missing/extra/duplicate key
field names and percent-encoded values obey the exact grammar; decoded metadata has no control character
platform is qq or douyin; trigger/category/memberKind/reason/ownerImageOrigin/implementationImageOrigin/ruleVersion are closed tokens
numeric/boolean fields have exact grammar and range
syslog prefix binds platform=qq only to process QQ and platform=douyin only to process Aweme; group restarts by exact PID
manifest action rows obey the exact platform/action/role tuple table and have one before plus one after row per required action
each after action has rawBytes/rawLines strictly greater than before, a different tailSHA256 and a strictly greater sequence
every required action has exactly one bound PID ledger row; restart/surface/transition/logout relations obey the fixed PID table
ownerImage/implementationImage are basenames only; no decoded full path
no raw or percent-decoded pointer/IMP/object address shape
every candidate row has one matching executed scan-summary
candidate counts, five category counts, conversation exclusion and image ownership counts reconcile
scan sequence is monotonic per platform process
startup executed at most once per process
account-surface executed at most four times per process
observed-class/surface limits are respected
suppressed scans have executed=0 and zero candidate counts
mainThread=0 for every executed scan/candidate; durationMs is present
triggerSource/existingHookReused/newAccountScopeHookInstalled/hookInstallCountDelta are exact
every expanded privacy/read/log/mutation field is present and zero
no non-metadata field carries an accountValue/uid/uin/nickname/scopeToken/opaqueHandle/url/path/content/address value;
the required zero-field names themselves are allowed
no positive/nonzero HMAC/key/value/snapshot/Store/Dock/activation behavior marker appears beyond the required zero fields
unresolved ownership or truncation cannot use reason=no-candidate
```

Before parsing the real raw file, give the temporary parser/classifier a `--self-test` mode and generate privacy-safe synthetic
fixtures in `MF191_ANALYSIS_DIR` (never in the sealed directory). The self-test must fail until the corresponding validation and
decision rule exists, then require these exact outcomes:

| Synthetic fixture | Required result |
| --- | --- |
| exact schema, exact markers/PID, current getter plus all three transition-named categories | `METADATA-REVIEW-REQUIRED` |
| source/package SHA/control/install/UUID/build binding mismatch | `NO-GO-EVIDENCE-INVALID` |
| raw disconnect, missing capture stop/seal, nonadvancing canonical samples or open raw handle | `NO-GO-CAPTURE-DISCONTINUOUS` |
| duplicate/extra/missing key or malformed percent value | `NO-GO-PRIVACY-SCHEMA` |
| any expanded zero field set to `1` | `NO-GO-PRIVACY-SCHEMA` |
| missing before/after action marker or uncovered tail | `NO-GO-ACTION-MATRIX-INCOMPLETE` |
| platform/action/role tuple mismatch | `NO-GO-ACTION-MATRIX-INCOMPLETE` |
| before/after rows exist but bytes/lines/tail hash do not advance | `NO-GO-ACTION-MATRIX-INCOMPLETE` |
| zero/multiple/mismatched target PID | `NO-GO-TARGET-PROCESS-INVALID` |
| missing after-action PID, surface PID drift or same PID across explicit restart | `NO-GO-TARGET-PROCESS-INVALID` |
| `truncated=1` | `NO-GO-TRUNCATED` |
| unresolved image ownership with no truncation | `NO-GO-IMAGE-OWNERSHIP-UNRESOLVED` |
| valid complete zero-candidate ledger | `NO-GO-NO-CANDIDATE` |
| getter-shaped `account-value-metadata` only | `NO-GO-MISSING-GETTER-METADATA` |
| current getter plus logout/switch but no login row | `NO-GO-MISSING-LOGIN-METADATA` |
| current getter plus login/switch but no logout row | `NO-GO-MISSING-LOGOUT-METADATA` |
| current getter plus login/logout but no switch row | `NO-GO-MISSING-SWITCH-METADATA` |

Run `perl "$MF191_ANALYSIS_DIR/account-abi-191-parser.pl" --self-test`, capture its exit/output, and hash the parser, fixtures,
self-test output and later real TSV/summary independently. Do not parse or classify the real evidence if any self-test fails.

Parser output is a TSV with metadata only:

```text
platform processSequence scan trigger triggerSource category memberKind ruleVersion class member types arguments
propertyAttributes directOwner ownerImage implementationImage ownerImageOrigin implementationImageOrigin
offsetKnown offset strongAccountAnchorMatched memberStrongAccountAnchorMatched derivedCurrentUserSubjectMatched genericContainerOnly conversationExcluded getterShapeMatched
transitionNameMatched classificationRuleMatched
```

- [ ] **Step 2: Deduplicate and classify without selecting a candidate**

Dedup key:

```text
platform + class + memberKind + member + types + arguments + propertyAttributes + ownerImage + implementationImage
```

For each platform report:

```text
process count
executed/suppressed scans by trigger/reason
truncation flags
app-owned/external/unresolved image counts and conversation exclusion counts
unique account-value/current-getter/login-named/logout-named/switch-named metadata counts
getter-shaped strong-anchor rows separated from generic account-value rows
candidate metadata rows
same metadata rows covered by action windows A restart, A->B, B restart, B->A and logout
per-platform maximum observed durationMs, mainThread values, user-observed jank notes and watchdog/fatal evidence
```

Action windows prove scan coverage only; they do not prove a login/logout/switch callback occurred. Do not label a row “correct
account getter”, “callback”, “observer”, “registered observer”, “committed transition” or “observer authority”; 191 has not
invoked values, discovered registration, or observed callback delivery.

- [ ] **Step 3: Apply the exact final-decision algorithm**

```text
if source commit, package SHA/control, installed package version/architecture,
        target device identity, or package-to-installed main/Prefs UUID/build binding is invalid:
    NO-GO-EVIDENCE-INVALID
else if exact log key/grammar/privacy/address/path gate fails:
    NO-GO-PRIVACY-SCHEMA
else if foreground capture/continuity/seal gate fails:
    NO-GO-CAPTURE-DISCONTINUOUS
else if any required before/after action marker or action-tail coverage is missing:
    NO-GO-ACTION-MATRIX-INCOMPLETE
else if any required QQ/Aweme action window has zero, multiple, mismatched or unbound target main PIDs:
    NO-GO-TARGET-PROCESS-INVALID
else if any executed scan is truncated:
    NO-GO-TRUNCATED
else if unresolvedImages > 0 or terminalReason == image-ownership-unresolved:
    NO-GO-IMAGE-OWNERSHIP-UNRESOLVED
else if evidenceComplete == 0:
    NO-GO-EVIDENCE-INVALID
else if total unique candidates == 0:
    NO-GO-NO-CANDIDATE
else if no row has getterShapeMatched=1
        and (strongAccountAnchorMatched=1 or derivedCurrentUserSubjectMatched=1)
        and category == current-account-getter-metadata:
    NO-GO-MISSING-GETTER-METADATA
else if no strong-anchored login-transition-named-metadata row exists:
    NO-GO-MISSING-LOGIN-METADATA
else if no strong-anchored logout-transition-named-metadata row exists:
    NO-GO-MISSING-LOGOUT-METADATA
else if no strong-anchored switch-transition-named-metadata row exists:
    NO-GO-MISSING-SWITCH-METADATA
else:
    METADATA-REVIEW-REQUIRED
```

The first guard is deliberately limited to source/package/install/device identity binding. It does not absorb log schema/privacy,
raw continuity/seal, action marker/tail completeness or action PID validity; those failure domains belong exclusively to the
following dedicated states, in the shown priority order.

`account-value-metadata` is auxiliary discovery output only and never satisfies the current-account getter gate, even when it
has getter shape; this prevents service locators such as `sharedAccountCenter` from being promoted to a current-account source.
Bare UID/UIN/ID, generic-container-only rows outside the exact derived current-user rule, and getterShapeMatched=0 rows never
satisfy getter metadata. Transition
rows must separately carry their corresponding transition token and a strong account anchor. `METADATA-REVIEW-REQUIRED` is the
highest possible 191 state: it means only that the user may inspect metadata and explicitly select one current-account
getter-shaped row plus one transition-named row as bounded hypotheses for a separately designed 192 proof. The transition row
must not be renamed an observer candidate: 191 cannot distinguish a callback/registration surface from an internal action by
metadata name alone. This state is not registration discovery, observer authority, ABI admission,
value proof, HMAC proof, account transition proof, snapshot authority or implementation authorization.

- [ ] **Step 4: Complete the durable evidence document**

Replace Task 6/7 interim states with actual source/package/device/classification facts. Include:

```text
191 scope and non-behavior statement
package/source commit identity
continuous capture integrity
action marker and exactly-one process coverage (not callback claims)
per-platform scan/row/category tables
image ownership/truncation/dedup/conversation-exclusion summaries
getter-shape and transition-named metadata classification
privacy and zero-mutation verification
durationMs/mainThread/jank/watchdog facts without an invented threshold
fatal/watchdog/jetsam boundary separated from nonfatal diagnostics
QQ decision
Douyin decision
what 191 proves / does not prove
explicit hard stop before 192
user review questions listing metadata rows only
```

Do not include raw account values, user account labels beyond A/B action roles, token values, full paths from device rows,
addresses, HMAC/key/pseudonym material, callback-occurrence claims, observer-authority claims, or claims that a candidate is
correct.

- [ ] **Step 5: Run final repository verification**

```bash
./tests/run.sh
git diff --check
git status --short
git log --oneline --decorate -12
```

Re-run package structure checks if the evidence document identifies a different artifact than Task 6. Otherwise do not rebuild
after device capture; rebuilding would create a new uninstalled artifact identity.

- [ ] **Step 6: Commit the final evidence decision**

```bash
git add docs/evidence/191_ACCOUNT_SCOPE_METADATA_DISCOVERY.md
git commit -m "Classify 191 account metadata evidence"
```

- [ ] **Step 7: Stop and request user review**

Report the two platform decisions, evidence path, source/package commit, installed UUID/PIDs and exact unresolved boundary.
Do not invoke `writing-plans` for 192 and do not implement HMAC/account-value reads. The next task exists only if the user
reviews 191 metadata and explicitly selects one current-account getter-shaped row plus one transition-named hypothesis per
platform for a new 192 design; that design must first establish whether the transition hypothesis is an observer/callback or an
internal action before invoking it or relying on it.

---

## Dependency and Review Graph

```text
Task 1 common scanner/model/tests
  -> Task 2 QQ probe
  -> Task 3 Douyin probe
  -> Task 4 runtime integration/protected-domain freeze
  -> Task 5 package revision 191
  -> Task 6 full/package evidence
  -> Task 7 install/continuous device matrix
  -> Task 8 deterministic classification/user stop
```

Review rejection is local:

- Task 1 can be rejected for tokenizer/runtime enumeration without prejudging either platform.
- Task 2 can be rejected while Task 3 remains reviewable, and vice versa.
- Task 4 cannot proceed until both probes pass their independent guards.
- Task 6 cannot build until all source/protected-domain/revision gates pass.
- Task 7 cannot install an unaudited artifact.
- Task 8 cannot classify a discontinuous or privacy-unsafe capture.

## Plan Self-Review Checklist

Before executing this plan, the executor must confirm:

- [ ] The approved spec path resolves and still says 191 is metadata-only.
- [ ] No task contains a preasserted account class/selector/property/type or claims a candidate exists.
- [ ] All public scanner/probe interfaces and enum/token names match the Common Interfaces section.
- [ ] All numeric limits are identical in scanner, probes, logs and tests.
- [ ] Fixed QQ/Aweme/AwemeCore basename admission is absent; exact component-boundary App-bundle image ownership and dynamic
      embedded framework/dylib coverage are tested.
- [ ] Method owner and implementation images are both App-owned; property owner image is App-owned; full paths/addresses never
      enter result/log/evidence.
- [ ] Strong-anchor/derived-current-user/getter-shape/transition-named/conversation-exclusion rules and `account-metadata-v2` are identical across
      model, probes, parser and classification.
- [ ] Bare UID/UIN/ID and generic containers cannot satisfy getter metadata; only exact current+user+getter shape may use the
      derived subject rule; conversation/session names cannot become account candidates.
- [ ] `account-value-metadata` remains auxiliary and cannot satisfy the Task 8 current-account getter gate, even when its ABI
      has getter shape; it also requires a member-level strong account anchor so an account-named owner does not emit all of its
      unrelated methods.
- [ ] Every scan path is finite and executes on the independent platform serial background queue; there is no timer, retry or
      new hook, and main forwards only bounded class-name metadata.
- [ ] QQ/Douyin host/config/state/results are independent.
- [ ] Every candidate/summary log uses an exact key set, percent grammar, rule booleans, image origins, durationMs/mainThread,
      expanded privacy zeros, `newAccountScopeHookInstalled=0`, `hookInstallCountDelta=0`, triggerSource and existingHookReused.
- [ ] HMAC/key/account value/snapshot/Store/Dock/activation are absent from 191 implementation tasks.
- [ ] QQ/Douyin production, WeChat, SmallWindow and P1A 189/190 behavior remain protected.
- [ ] Package revision is exactly 191 while runtime/build/schema remain `0.8.8`/`808`/`68`.
- [ ] Zero candidates, unresolved image ownership, incomplete action coverage, invalid target-process identity and truncated
      scans lead to distinct exact NO-GO states, not broader scanning or guessed invocation.
- [ ] Local package audit uses `ar p` + `tar`, enumerates and lints every target plist with current expected count 8, and does
      not require the whole packages directory to contain one file or use old business-token absence as a gate.
- [ ] Foreground Terminal C logger and two advancing continuity samples exist before any upload/install/reload mutation.
- [ ] Device capture includes privacy-safe before/after markers and samples for A restart, A→B, B restart, B→A and logout for
      QQ and Douyin under one continuous logger; exact platform/action/role tuples, strictly advancing sequence/bytes/lines and
      changed tail hashes are parser-checked, and markers are described only as coverage.
- [ ] Device identity uses unique idevice_id, lsof/proxy gate, canonical dpkg-query/sbreload/launchctl, actual main+Prefs
      paths uniquely resolved from `dpkg -L`, dwarfdump/vtool comparison, crash checks, mandatory per-action exact-one target PID
      and absolute killall exit-1 semantics; missing, multiple or mismatched PIDs are never mislabeled as merely absent or as
      scanner truncation.
- [ ] Task 8 parser lives in an independent analysis directory, is hashed, enforces exact schema/privacy/path/address rules and
      never calls transition-named metadata an observer.
- [ ] `METADATA-REVIEW-REQUIRED` is the maximum state and still requires user selection of one current-account getter-shaped row
      plus one transition-named hypothesis per platform before a separate 192 design; the plan never relabels that hypothesis as
      a confirmed observer.
- [ ] Evidence levels remain separate and Task 8 stops for user review before 192.
