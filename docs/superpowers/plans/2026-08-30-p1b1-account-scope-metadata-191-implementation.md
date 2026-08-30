# P1B-1 Account-Scope Metadata 191 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build candidate `0.8.8-191` as a metadata-only QQ/Douyin account-scope discovery package that can return a bounded candidate ledger or an explicit NO-GO without reading account values, invoking candidate selectors, computing HMAC, publishing snapshots, or changing product behavior.

**Architecture:** Add one Foundation/Objective-C-runtime receiver-free scanner that tokenizes runtime metadata against closed vocabularies and emits immutable method/property candidate records without accepting receivers or calling implementations. Wrap it in separate exact-host QQ and Douyin probes, start one finite scan from the existing platform runtime, reuse the existing central `UIViewController -viewDidAppear:` hook for at most four deduplicated account-surface scans, and preserve every P1A/production/WeChat/SmallWindow behavior byte outside the explicitly listed integration seam. Candidate 191 ends with a durable classification report and a hard user-review stop before 192.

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
- Logs may contain runtime metadata names, type encodings, property attributes, image basenames, diagnostic offsets, counts, booleans, closed trigger/category/member/reason tokens, and limits. They must not contain account/session values, UIN/UID/openID, nickname, URL/path, content, avatar bytes, native/IMP addresses, full image paths, key material, HMAC, pseudonyms, or opaque handles.
- QQ and Douyin use independent probe objects, configuration functions, scan state, dedup sets, sequence counters, logs, device classifications, and user review decisions. Evidence from one platform cannot select the other platform's 192 candidate.
- WeChat files, WeChat behavior, SmallWindow files/behavior, existing QuickReply transports/Store/Dock, QQ/Douyin production inventory/avatar/unread/activation slices, P1A 189/190 ledgers, and existing hook count remain unchanged.
- One startup scan and at most four distinct account-surface scans per platform process. No `dispatch_after`, retry loop, recurring timer, polling, or scan-on-every-page storm.
- Every task follows RED → minimal GREEN → focused/full verification → efficacy mutation → restore → commit. Never push remotely.
- 191 ends after durable evidence classification and user review request. Do not implement or plan 192 inside execution of this plan.

---

## Scope Check Ruling

The approved P1B-1 spec contains Protocol v2, HMAC, namespaces, snapshot publication, Douyin route recovery, and QQ snapshot work, but those later subsystems depend on one currently absent fact: an independently verified account-scope getter and committed account transition surface for each platform. This plan therefore implements only candidate 191 metadata discovery. It deliberately produces no working account identity feature; its independently testable result is a privacy-safe candidate ledger or a conclusive bounded NO-GO.

## File Structure

### New focused units

| File | Responsibility |
| --- | --- |
| `QuickReply/MFAccountScopeMetadataScanner.h` | Receiver-free configuration, closed enums, immutable candidate/result models, tokenizer and runtime scan API |
| `QuickReply/MFAccountScopeMetadataScanner.m` | Deterministic bounded class/method/property metadata enumeration and candidate classification; no host or UIKit policy |
| `QuickReply/MFQQAccountScopeMetadataProbe.h/.m` | Exact QQ host guard, QQ vocabulary/image configuration, startup/surface scan state, QQ `account-abi-191` emission |
| `QuickReply/MFDouyinAccountScopeMetadataProbe.h/.m` | Exact Douyin host guard, Douyin vocabulary/image configuration, startup/surface scan state, Douyin `account-abi-191` emission |
| `tests/MFAccountScopeMetadataScannerTests.m` | Executable tokenizer/classification/direct-method/property/limit/no-invocation tests |
| `tests/MFAccountScopeMetadataScannerSourceTests.sh` | Receiver-free API, forbidden-call, deterministic-bound, Makefile and runner membership guards |
| `tests/MFQQAccountScopeMetadataProbeSourceTests.sh` | QQ exact host/config/state/log/privacy/truncation tests |
| `tests/MFDouyinAccountScopeMetadataProbeSourceTests.sh` | Douyin exact host/config/state/log/privacy/truncation tests |
| `tests/MFAccountScopeMetadata191BoundarySourceTests.sh` | Runtime integration, no-new-hook, no-timer, zero-mutation, protected-domain and revision guards |
| `docs/evidence/191_ACCOUNT_SCOPE_METADATA_DISCOVERY.md` | Source/package/device ledger, per-platform classification, NO-GO/eligible-for-review result, and hard stop before 192 |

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
    MFAccountScopeMetadataCandidateKindAccountValue = 1,
    MFAccountScopeMetadataCandidateKindCurrentAccount,
    MFAccountScopeMetadataCandidateKindLoginTransition,
    MFAccountScopeMetadataCandidateKindLogoutTransition,
    MFAccountScopeMetadataCandidateKindSwitchTransition,
};

typedef NS_ENUM(NSUInteger, MFAccountScopeMetadataTerminalReason) {
    MFAccountScopeMetadataTerminalReasonComplete = 1,
    MFAccountScopeMetadataTerminalReasonNoCandidate,
    MFAccountScopeMetadataTerminalReasonInvalidConfiguration,
    MFAccountScopeMetadataTerminalReasonClassListUnavailable,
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
@property (nonatomic, copy, readonly) NSSet<NSString *> *allowedImageBasenames;
@property (nonatomic, copy, readonly) NSSet<NSString *> *ownerScopeTokens;
@property (nonatomic, copy, readonly) NSSet<NSString *> *accountValueTokens;
@property (nonatomic, copy, readonly) NSSet<NSString *> *currentTokens;
@property (nonatomic, copy, readonly) NSSet<NSString *> *loginTokens;
@property (nonatomic, copy, readonly) NSSet<NSString *> *logoutTokens;
@property (nonatomic, copy, readonly) NSSet<NSString *> *switchTokens;
- (instancetype)init NS_UNAVAILABLE;
- (nullable instancetype)initWithPlatformIdentifier:(NSString *)platformIdentifier
                              allowedImageBasenames:(NSSet<NSString *> *)allowedImageBasenames
                                    ownerScopeTokens:(NSSet<NSString *> *)ownerScopeTokens
                                   accountValueTokens:(NSSet<NSString *> *)accountValueTokens
                                         currentTokens:(NSSet<NSString *> *)currentTokens
                                           loginTokens:(NSSet<NSString *> *)loginTokens
                                          logoutTokens:(NSSet<NSString *> *)logoutTokens
                                          switchTokens:(NSSet<NSString *> *)switchTokens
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
@property (nonatomic, copy, readonly) NSString *imageName;
@property (nonatomic, assign, readonly) BOOL implementationOffsetKnown;
@property (nonatomic, assign, readonly) uint64_t implementationOffset;
@end

@interface MFAccountScopeMetadataScanResult : NSObject <NSCopying>
@property (nonatomic, copy, readonly) NSArray<MFAccountScopeMetadataCandidate *> *candidates;
@property (nonatomic, assign, readonly) NSUInteger runtimeClassCount;
@property (nonatomic, assign, readonly) NSUInteger ownerClassCount;
@property (nonatomic, assign, readonly) NSUInteger scannedClassCount;
@property (nonatomic, assign, readonly) NSUInteger examinedMethodCount;
@property (nonatomic, assign, readonly) NSUInteger examinedPropertyCount;
@property (nonatomic, assign, readonly) BOOL truncated;
@property (nonatomic, assign, readonly) MFAccountScopeMetadataTerminalReason terminalReason;
@end

FOUNDATION_EXPORT NSArray<NSString *> *
MFAccountScopeMetadataTokenizeIdentifier(NSString *identifier);
FOUNDATION_EXPORT BOOL
MFAccountScopeMetadataIdentifierLooksLikeAccountSurface(NSString *className);
FOUNDATION_EXPORT NSString *
MFAccountScopeMetadataMemberKindToken(MFAccountScopeMetadataMemberKind kind);
FOUNDATION_EXPORT NSString *
MFAccountScopeMetadataCandidateKindToken(MFAccountScopeMetadataCandidateKind kind);
FOUNDATION_EXPORT NSString *
MFAccountScopeMetadataTerminalReasonToken(MFAccountScopeMetadataTerminalReason reason);
FOUNDATION_EXPORT MFAccountScopeMetadataScanResult *
MFAccountScopeMetadataScanRuntime(MFAccountScopeMetadataScanConfiguration *configuration);
```

Exact numeric limits:

```text
runtime classes copied/sorted       32768
eligible owner classes scanned       2048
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
account-value
current-account
login-transition
logout-transition
switch-transition
```

Exact scanner terminal-reason tokens:

```text
complete
no-candidate
invalid-configuration
class-list-unavailable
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
host-mismatch
duplicate-surface
surface-not-relevant
observed-class-limit
surface-scan-limit
```

Closed account-surface class-name vocabulary:

```text
account profile login logout passport security setting settings switch
```

Tokenizer algorithm:

1. Reject nil, empty, invalid UTF-8 conversion, control characters, or input over 256 UTF-8 bytes.
2. Accept ASCII letters/digits only as token bytes; every other scalar is a separator.
3. Split at lower→upper, letter↔digit, and before the last uppercase of an uppercase run followed by lowercase; `QQAccountView2FA` becomes `qq`, `account`, `view`, `2`, `fa`.
4. Lowercase with POSIX ASCII rules only; do not use locale-sensitive matching.
5. Omit empty tokens; cap at 32 tokens; over-cap input returns an empty array so it cannot create a partial candidate.
6. Candidate matching uses exact token equality, never substring/regex/fuzzy similarity.

Candidate classification priority for a relevant owner class:

```text
logout-transition
login-transition
switch-transition
current-account
account-value
```

The first matching category wins. A class is relevant only when its exact class-name tokens intersect the platform's
`ownerScopeTokens` and its exact image basename is in `allowedImageBasenames`. A member is a candidate only when its tokens
match one closed category; names alone never imply a callable ABI.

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
@end

@interface MFAccountScopeSyntheticChild : MFAccountScopeSyntheticManager
- (void)loginCompleted;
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
```

Require exact enum→token mappings and immutable-copy behavior for candidate/result arrays.

- [ ] **Step 2: Write the failing direct metadata scan tests**

Derive the synthetic image basename with `class_getImageName(MFAccountScopeSyntheticManager.class)`. Build a configuration
whose owner and member vocabularies admit the synthetic names, call `MFAccountScopeMetadataScanRuntime`, and assert:

```objc
NSCAssert(result.candidates.count == 6, @"");
NSCAssert(MFAccountScopeSyntheticInvocationCount == 0, @"");
NSCAssert(result.terminalReason == MFAccountScopeMetadataTerminalReasonComplete, @"");
NSCAssert(!result.truncated, @"");
```

Index results by `className/memberKind/memberName` and require:

```text
MFAccountScopeSyntheticManager/currentAccountProfile/instance-property/current-account
MFAccountScopeSyntheticManager/sharedAccountCenter/class-method/account-value
MFAccountScopeSyntheticManager/currentUserAccount/instance-method/current-account
MFAccountScopeSyntheticManager/accountDidChange:/instance-method/switch-transition
MFAccountScopeSyntheticManager/logoutCompleted/instance-method/logout-transition
MFAccountScopeSyntheticChild/loginCompleted/instance-method/login-transition
```

The child result must not duplicate inherited parent methods/properties because scanner uses only
`class_copyMethodList`/`class_copyPropertyList` on each exact class/metaclass. Method records require bounded type encoding,
argument count, exact direct owner identity, image basename and diagnostic offset. Property records require bounded attributes,
argumentCount=0, empty typeEncoding, class image basename, offsetKnown=NO and offset=0.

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

1. Copy classes once, convert bounded names/image basenames, sort by class name, then cap at 32768.
2. Filter exact allowed image basename and owner token vocabulary; sort, then cap owner classes at 2048.
3. For each class and metaclass, copy direct methods/properties, sort by member name, inspect first 256/128, and set the
   corresponding truncation flag when the direct count exceeds the cap.
4. Classify with the fixed priority; append at most 96 candidates.
5. Sort final candidates by className, memberKind numeric value, memberName.
6. Terminal reason uses first-failure priority:

```text
invalid-configuration
class-list-unavailable
runtime-class-limit
owner-class-limit
method-limit
property-limit
result-limit
no-candidate
complete
```

7. Any truncation means `truncated=YES`; even emitted candidates remain evidence only and cannot be selected for 192 until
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
exact closed enum tokens and classification priority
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

Efficacy mutations, one at a time on a temporary copy:

1. Replace exact token equality with `containsString:`; tokenizer/source test must RED.
2. Use `class_getInstanceMethod` instead of direct method lists; inherited-method test must RED.
3. Call one synthetic method while scanning; sentinel test must RED.
4. Remove result sorting; deterministic-order test must RED.
5. Allow offsetKnown/offset to affect classification; source guard must RED.

Restore the real source after each mutation.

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
- (void)observeVisibleControllerClass:(Class)controllerClass;
@end

FOUNDATION_EXPORT MFAccountScopeMetadataScanConfiguration *
MFQQAccountScope191Configuration(void);
```

- Does not consume a controller instance or any QQ native object/value.

- [ ] **Step 1: Write the failing QQ configuration and host-guard source tests**

Require exact configuration:

```objc
allowedImageBasenames = [NSSet setWithArray:@[@"QQ"]];
ownerScopeTokens = account user login profile passport session service manager center context;
accountValueTokens = account user uid uin open id profile;
currentTokens = current active self local default;
loginTokens = login signin signon authorize authorization;
logoutTokens = logout signout logoff;
switchTokens = switch change changed update updated replace replaced;
```

The scanner receives tokens as exact strings; `open` + `id` is intentional tokenizer output for `openID`, not substring
matching.

Require `start` and `observeVisibleControllerClass:` to call
`MFQuickReplyCurrentProcessMatchesPlatform(MFQuickReplyPlatformQQ)` before state mutation or scan. Reject bundle-only checks,
App version/build reads, extension admission and Douyin configuration symbols.

- [ ] **Step 2: Define exact finite scan state**

The QQ probe owns only:

```objc
@property (nonatomic, assign) BOOL started;
@property (nonatomic, assign) BOOL startupScanScheduled;
@property (nonatomic, assign) BOOL startupScanCompleted;
@property (nonatomic, assign) NSUInteger executedSurfaceScanCount;
@property (nonatomic, assign) NSUInteger observedControllerClassCount;
@property (nonatomic, assign) uint64_t scanSequence;
@property (nonatomic, strong) NSMutableSet<NSString *> *observedControllerClassNames;
@property (nonatomic, strong) NSMutableSet<NSString *> *scannedAccountSurfaceClassNames;
```

Constants:

```objc
static NSUInteger const MFQQAccountScope191MaximumSurfaceScans = 4;
static NSUInteger const MFQQAccountScope191MaximumObservedControllerClasses = 24;
```

`start` may `dispatch_async(dispatch_get_main_queue(), ...)` exactly once for the startup scan. It contains no
`dispatch_after`, retry counter, timer or notification observer. `observeVisibleControllerClass:` receives a Class pointer,
extracts only its bounded name, remembers at most 24 distinct names, and runs a scan only for the first four distinct names
accepted by `MFAccountScopeMetadataIdentifierLooksLikeAccountSurface`.

- [ ] **Step 3: Implement exact `account-abi-191` emission**

Candidate log schema:

```text
[MeiFlow] account-abi-191 event=candidate
platform=qq scan=<uint64> trigger=startup|account-surface
category=account-value|current-account|login-transition|logout-transition|switch-transition
memberKind=instance-method|class-method|instance-property|class-property
class=<runtime metadata> member=<runtime metadata>
directOwner=<runtime metadata> ownerIdentityMatchesScannedClass=0|1
types=<bounded metadata> arguments=<count> propertyAttributes=<bounded metadata>
image=<basename> offsetKnown=0|1 offset=<uint64> offsetDiagnosticOnly=1
metadataOnly=1 privateInvocation=0 receiverRead=0 getterInvoked=0 impCalled=0
kvcRead=0 ivarRead=0 objectValueRead=0 accountValueRead=0 identityRead=0
identityLogged=0 hmacComputed=0 keyRead=0 secretCreated=0
snapshotPublished=0 storeMutated=0 dockInteractionMutated=0
activationMutated=0 navigationMutated=0 transportMutated=0
hookInstalled=0 behaviorMutated=0
```

Every executed/suppressed trigger emits one summary:

```text
[MeiFlow] account-abi-191 event=scan-summary
platform=qq scan=<uint64> trigger=<closed token> executed=0|1 reason=<closed token>
runtimeClasses=<count> ownerClasses=<count> scannedClasses=<count>
methods=<count> properties=<count> candidates=<count>
accountValue=<count> currentAccount=<count> login=<count> logout=<count> switch=<count>
truncated=0|1 runtimeClassLimit=32768 ownerClassLimit=2048
methodLimit=256 propertyLimit=128 resultLimit=96 surfaceScanLimit=4 observedClassLimit=24
metadataOnly=1 privateInvocation=0 receiverRead=0 getterInvoked=0 impCalled=0
accountValueRead=0 identityRead=0 identityLogged=0 hmacComputed=0 keyRead=0
snapshotPublished=0 storeMutated=0 dockInteractionMutated=0
activationMutated=0 navigationMutated=0 transportMutated=0
hookInstalled=0 behaviorMutated=0
```

Executed scanner reasons use scanner terminal tokens. Suppressed reasons use `host-mismatch`, `duplicate-surface`,
`surface-not-relevant`, `observed-class-limit`, or `surface-scan-limit`. `no-candidate` is a successful completed 191 scan,
not an exception.

- [ ] **Step 4: Add QQ privacy, dedup and truncation guards**

`tests/MFQQAccountScopeMetadataProbeSourceTests.sh` must preprocess the implementation and prove:

```text
exact QQ host gate precedes every scan/state mutation
QQ config is independent and uses QQ image only
no preasserted class/selector/property candidate array
one startup dispatch_async only
maximum four account-surface scans and 24 remembered classes
duplicate/nonrelevant/over-limit paths emit executed=0 summary
every executed scan emits candidate rows then one summary
truncated result remains metadata evidence and has no behavior consumer
no receiver/native object storage
no timer/retry/notification/hook installation
no HMAC/key/account raw/snapshot/Store/Dock/activation/navigation/transport call
exact zero-mutation flags in both log schemas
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

Mutations:

1. Replace exact process guard with bundle equality: test RED.
2. Add a fifth surface scan: bound test RED.
3. Add `dispatch_after`: no-timer test RED.
4. Add one preasserted selector string to configuration: no-preassertion test RED.
5. Remove `accountValueRead=0`: schema test RED.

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
- (void)observeVisibleControllerClass:(Class)controllerClass;
@end

FOUNDATION_EXPORT MFAccountScopeMetadataScanConfiguration *
MFDouyinAccountScope191Configuration(void);
```

- State shape and emission contract match Task 2 by interface, but all objects, sets, counters and configuration are
  independent.

- [ ] **Step 1: Write failing exact Douyin config tests**

Require:

```objc
allowedImageBasenames = [NSSet setWithArray:@[@"Aweme", @"AwemeCore"]];
ownerScopeTokens = account user login profile passport session service manager center context aweme;
accountValueTokens = account user uid open id profile;
currentTokens = current active self local default;
loginTokens = login signin signon authorize authorization;
logoutTokens = logout signout logoff;
switchTokens = switch change changed update updated replace replaced;
```

Reject QQ image/vocabulary/probe symbols and reject any preasserted `AWE*` account class/selector/property candidate. Existing
conversation ABI names elsewhere in the repo do not become 191 candidates.

- [ ] **Step 2: Implement independent finite state and exact host gate**

Use the same property names with `MFDouyin...` constants:

```objc
static NSUInteger const MFDouyinAccountScope191MaximumSurfaceScans = 4;
static NSUInteger const MFDouyinAccountScope191MaximumObservedControllerClasses = 24;
```

`start` schedules one main-queue startup scan. `observeVisibleControllerClass:` performs only Class/name metadata handling.
No receiver is stored. No timer/retry/notification/new hook is installed.

- [ ] **Step 3: Emit the exact Douyin schema**

Use Task 2 candidate/summary schemas with `platform=douyin`. Candidate rows and summary counts remain separate from QQ;
no shared singleton or global scan sequence is allowed. A zero-candidate summary must use `reason=no-candidate executed=1`.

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

Mutations:

1. Add `chatDict` candidate token: test RED.
2. Share QQ probe state: independent-state test RED.
3. Remove exact Douyin process guard: host test RED.
4. Add a timer/retry: finite-scan test RED.
5. Log a full image path instead of basename: privacy test RED.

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
- Produces: exact startup and controller-Class forwarding; no new hook, receiver read or behavior result.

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
exact current-platform account probe observeVisibleControllerClass
```

`object_getClass(controller)` is the only new use of the lifecycle receiver. The Class pointer is forwarded; no controller
instance enters either probe.

- [ ] **Step 2: Add protected-domain guards**

`tests/MFAccountScopeMetadata191BoundarySourceTests.sh` must prove:

```text
exactly one UIViewController MSHookMessageEx remains in MFPlatformQuickReplyRuntime.m
no new hook function or Logos group
new integration calls do not branch on scan results/candidate counts
no dispatch_after/timer/retry in scanner/probes/integration slice
no HMAC/CommonCrypto/key/secret/TLV/account value getter
no snapshot/rebind/publish/Store/CFPreferences/Dock/activation/navigation calls in new units
no App version/build reads
account-abi-191 logs all zero mutation flags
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
`Class controllerClass = object_getClass(controller);` after the existing observer calls and forward it only to the current
exact platform probe. Do not modify `installHooksAttempt:`, hook predecessors, original-call order, App runtime observation,
P1A observer logic or any platform business branch.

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

Mutations:

1. Move probe call before `%orig` predecessor: order test RED.
2. Pass `controller` instead of `object_getClass(controller)`: receiver-boundary test RED.
3. Add a second hook: hook-count test RED.
4. Branch production runtime on candidates.count: non-consumption test RED.
5. Touch one protected WeChat/SmallWindow/transport line: protected-domain diff test RED.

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

Temporarily set control to `0.8.8-1911`: all six tests RED. Restore exact 191.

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
./build.sh FINALPACKAGE=1 > "$MF191_VERIFY_DIR/build-final.log" 2>&1
```

Require exactly one target artifact:

```text
packages/com.xcode.meiflow_0.8.8-191_iphoneos-arm64e.deb
```

Do not install in this task.

- [ ] **Step 4: Audit package identity and forbidden payload tokens**

Create a fresh `mktemp -d` expansion. Verify:

```text
Package=com.xcode.meiflow
Version=0.8.8-191
Architecture=iphoneos-arm64e
Depends firmware >=17.1.1 and <17.1.2
main/prefs Mach-O arm64e, minOS 17.1, SDK and UUID recorded
six payload plists parse
account scanner/probes appear once in linked symbols/source manifest
no account value/HMAC/key/TLV/snapshot/Store/Dock/activation behavior marker added
no target App version/build token
```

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

- [ ] **Step 1: Start/verify the USB tunnel without exposing credentials**

Reuse an already verified `127.0.0.1:2222` listener when present. Otherwise run the blocking controller in its own terminal:

```bash
iproxy -u <device-udid> 2222:22
```

In another terminal:

```bash
ssh meiflow-iphone -o BatchMode=yes 'id -u; launchctl print system/com.apple.SpringBoard | head -n 20'
```

Require remote UID `0`. Do not display or copy private-key contents.

- [ ] **Step 2: Upload, verify, install and establish new process boundaries**

```bash
scp packages/com.xcode.meiflow_0.8.8-191_iphoneos-arm64e.deb \
  meiflow-iphone:/var/mobile/meiflow-0.8.8-191.deb
ssh meiflow-iphone -o BatchMode=yes \
  'wc -c < /var/mobile/meiflow-0.8.8-191.deb; \
   sha256sum /var/mobile/meiflow-0.8.8-191.deb; \
   dpkg-deb -f /var/mobile/meiflow-0.8.8-191.deb Package Version Architecture Depends Installed-Size'
```

Compare remote bytes/SHA with Task 6. Install and SpringBoard reload in separate commands, then verify installed dpkg version,
new SpringBoard PID, actual injected dylib UUID, and newly launched QQ/Douyin PIDs. Upload/install/reload is not feature proof.

```bash
ssh meiflow-iphone -o BatchMode=yes \
  'dpkg -i /var/mobile/meiflow-0.8.8-191.deb'
ssh meiflow-iphone -o BatchMode=yes \
  "dpkg-query -W -f='\${Package} \${Version} \${Architecture}\n' com.xcode.meiflow"
ssh meiflow-iphone -o BatchMode=yes 'sbreload'
ssh meiflow-iphone -o BatchMode=yes \
  'launchctl print system/com.apple.SpringBoard | head -n 20'
```

Resolve and copy the installed main dylib without guessing its RootHide path:

```bash
MF191_INSTALL_DIR=$(mktemp -d /private/tmp/meiflow-088191-install.XXXXXX)
MF191_REMOTE_DYLIB=$(ssh meiflow-iphone -o BatchMode=yes \
  "dpkg -L com.xcode.meiflow | awk '/\\/MeiFlow[.]dylib$/{print; exit}'")
test -n "$MF191_REMOTE_DYLIB"
scp "meiflow-iphone:$MF191_REMOTE_DYLIB" \
  "$MF191_INSTALL_DIR/device-MeiFlow.dylib"
dwarfdump --uuid "$MF191_INSTALL_DIR/device-MeiFlow.dylib"
```

After the user launches each target App, record exact main-process PIDs without reading account state:

```bash
ssh meiflow-iphone -o BatchMode=yes 'pgrep -x QQ; pgrep -x Aweme'
```

- [ ] **Step 3: Start one continuous logger and seal its lifecycle metadata**

On the Mac:

```bash
MF191_LIVE_DIR=$(mktemp -d /private/tmp/meiflow-088191-live.XXXXXX)
date -u +%Y-%m-%dT%H:%M:%SZ > "$MF191_LIVE_DIR/capture-started-at.txt"
idevicesyslog -u <device-udid> \
  > "$MF191_LIVE_DIR/idevicesyslog-full.txt" 2>&1
```

Keep this single process running through both platform matrices. Record its PID in `logger-pid.txt`. Stop it exactly once after
the last Douyin logout sample, then write `capture-stopped-at.txt`, final tail, bytes, lines, mode `0444`, SHA-256 and
`sealed-at.txt`. A disconnect/restart invalidates continuity and requires a new directory.

- [ ] **Step 4: Execute the QQ user-action matrix**

With no account names/IDs spoken into logs:

```text
QQ Account A cold launch
visit ordinary home/list pages
visit settings/profile/login-management/account/security pages naturally available
kill QQ
restart QQ as Account A
switch Account A -> Account B using QQ UI
visit the same account-related surfaces
kill QQ
restart QQ as Account B
switch Account B -> Account A
visit the same account-related surfaces
logout Account A
leave QQ at logged-out/login landing state
```

Do not open chats for evidence, tap Dock, trigger notification actions, or enter DataLine. 191 may observe only controller Class
identity and runtime metadata.

- [ ] **Step 5: Execute the Douyin user-action matrix**

Repeat independently:

```text
Douyin Account A cold launch
visit ordinary home/list pages
visit settings/profile/login-management/account/security pages naturally available
kill Douyin
restart Douyin as Account A
switch Account A -> Account B using Douyin UI
visit the same account-related surfaces
kill Douyin
restart Douyin as Account B
switch Account B -> Account A
visit the same account-related surfaces
logout Account A
leave Douyin at logged-out/login landing state
```

Do not enter chats, tap Dock, invoke high-level transfer, or trigger `chatDict`/`loadSessions` behavior.

- [ ] **Step 6: Extract privacy-safe focused evidence**

After sealing raw:

```bash
rg 'account-abi-191|client-started|handshake|MeiFlow.*loaded|FrontBoard|RunningBoard|ReportCrash|watchdog|jetsam' \
  "$MF191_LIVE_DIR/idevicesyslog-full.txt" \
  > "$MF191_LIVE_DIR/focused-evidence.txt"
chmod 0444 "$MF191_LIVE_DIR/focused-evidence.txt"
shasum -a 256 "$MF191_LIVE_DIR/focused-evidence.txt" \
  > "$MF191_LIVE_DIR/focused-evidence.sha256"
```

Run a forbidden-value review before using focused output. Reject the capture if `account-abi-191` rows contain anything beyond
metadata names/types/attributes/image basenames/offsets/counts/booleans/closed tokens. Do not copy unrelated system content into
the evidence document.

- [ ] **Step 7: Update the evidence document with install/capture facts**

Record actual package bytes/SHA, installed version, SpringBoard/QQ/Douyin PIDs, actual dylib UUID, capture directory, lifecycle
timestamps, raw/focused bytes/lines/SHA and continuity verdict. Keep classification state `pending classification` only while
Task 8 has not run; keep 192 STOP.

- [ ] **Step 8: Commit**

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
NO-GO-NO-CANDIDATE
NO-GO-TRUNCATED
NO-GO-MISSING-GETTER-SURFACE
NO-GO-MISSING-TRANSITION-SURFACE
ELIGIBLE-FOR-USER-REVIEW
```

None of these states authorizes 192 automatically.

- [ ] **Step 1: Validate every log row against the exact schema**

Write a temporary Perl parser under the sealed evidence directory, not the repository. Require:

```text
platform is qq or douyin
trigger/category/memberKind/reason are closed tokens
numeric/boolean fields have exact types
every candidate row has one matching executed scan-summary
candidate counts and five category counts reconcile
scan sequence is monotonic per platform process
startup executed at most once per process
account-surface executed at most four times per process
observed-class/surface limits are respected
suppressed scans have executed=0 and zero candidate counts
every zero-mutation flag is present and zero
no HMAC/key/value/snapshot/Store/Dock/activation marker appears
```

Parser output is a TSV with metadata only:

```text
platform processSequence scan trigger category memberKind class member types arguments attributes image offsetKnown offset
```

- [ ] **Step 2: Deduplicate and classify without selecting a candidate**

Dedup key:

```text
platform + class + memberKind + member + types + arguments + propertyAttributes + image
```

For each platform report:

```text
process count
executed/suppressed scans by trigger/reason
truncation flags
unique account-value/current/login/logout/switch candidate counts
candidate metadata rows
same rows observed across A restart, A->B, B restart, B->A, logout surfaces
```

Do not label a candidate “correct account getter” or “correct account-switch observer”; 191 has not invoked or observed values.

- [ ] **Step 3: Apply the exact final-decision algorithm**

```text
if any required capture/schema/privacy/continuity gate fails:
    NO-GO-TRUNCATED (and describe the exact failing evidence boundary)
else if any executed scan is truncated:
    NO-GO-TRUNCATED
else if total unique candidates == 0:
    NO-GO-NO-CANDIDATE
else if account-value + current-account == 0:
    NO-GO-MISSING-GETTER-SURFACE
else if login + logout + switch == 0:
    NO-GO-MISSING-TRANSITION-SURFACE
else:
    ELIGIBLE-FOR-USER-REVIEW
```

`ELIGIBLE-FOR-USER-REVIEW` means only that the user may choose one bounded 192 candidate after reviewing metadata. It is not
an ABI admission, value proof, HMAC proof, account transition proof, snapshot authority or implementation authorization.

- [ ] **Step 4: Complete the durable evidence document**

Replace Task 6/7 interim states with actual source/package/device/classification facts. Include:

```text
191 scope and non-behavior statement
package/source commit identity
continuous capture integrity
per-platform scan/row/category tables
truncation/dedup summaries
privacy and zero-mutation verification
fatal/watchdog/jetsam boundary separated from nonfatal diagnostics
QQ decision
Douyin decision
what 191 proves / does not prove
explicit hard stop before 192
user review questions listing metadata rows only
```

Do not include raw account values, user account labels beyond A/B action roles, token values, full paths from device rows,
addresses, HMAC/key/pseudonym material, or claims that a candidate is correct.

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
reviews 191 and explicitly authorizes one 192 candidate per platform.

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
- [ ] Every scan path is finite; there is no timer, retry or new hook.
- [ ] QQ/Douyin host/config/state/results are independent.
- [ ] Every log schema includes all zero-mutation/privacy fields.
- [ ] HMAC/key/account value/snapshot/Store/Dock/activation are absent from 191 implementation tasks.
- [ ] QQ/Douyin production, WeChat, SmallWindow and P1A 189/190 behavior remain protected.
- [ ] Package revision is exactly 191 while runtime/build/schema remain `0.8.8`/`808`/`68`.
- [ ] Zero candidates and truncated scans lead to explicit NO-GO, not broader scanning or guessed invocation.
- [ ] Device capture includes A restart, A→B, B restart, B→A and logout for QQ and Douyin under one continuous logger.
- [ ] Evidence levels remain separate and Task 8 stops for user review before 192.
