# P1A Versionless Capability Shadow Evidence Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build an observer-only `0.8.8-190` package that proves a shared, offset-diagnostic-only runtime capability resolver against every P1 Inventory/Avatar/Unread/Douyin-route method without changing any production capability, publication, hook, activation, navigation, or SmallWindow behavior.

**Architecture:** Add one receiver-free `MFABICapabilityResolver` that requires exact class, selector, Class-object owner identity, type, arguments, direct dispatch, and image policy while treating relative offset as evidence only. QQ/Douyin and WeChat emit bounded `abi-capability-190 event=shadow` rows from their existing exact tables; no caller consumes `admitted` or the resolved IMP. Candidate 190 is a hard evidence checkpoint: P1 behavior recovery receives its own plan only after these rows are reviewed.

**Tech Stack:** Objective-C, Foundation, Objective-C runtime, `dladdr`, ptrauth, Theos RootHide arm64e, shell source-contract tests, host Clang tests, USB syslog.

**Spec:** `docs/superpowers/specs/2026-08-29-capability-gated-dock-and-external-smallwindow-architecture-design.md`

## Scope Check Ruling

The approved master P1 spans three independent platform behavior surfaces and contains one unresolved current-runtime fact: `CContact -isBrandContact` has exact class/selector/owner/type/arguments, but no resolvable implementation image or offset. Enabling WeChat publication before resolving that eligibility contract would be a guess. QQ Swift owner-name drift also needs a live Class-identity control before production use.

Therefore this plan is P1A, a complete observer-only deliverable. It ends after package-190 device evidence and a durable evidence report. It does not contain conditional behavior tasks with unknown values. A P1B behavior plan is forbidden until the user reviews the 190 evidence.

### Master P1 Coverage Boundary

| Approved P1 requirement | P1A coverage | Behavior authority after P1A |
| --- | --- | --- |
| Shared versionless resolver | Implemented and device-shadow verified | Resolver may be considered by P1B only after review |
| Offset diagnostic-only | Proved by host mutation and 98 device rows | No production gate changes in P1A |
| QQ Swift owner identity | Observed using exact Class-object identity | QQ Inventory/Avatar plan waits for result |
| WeChat nickname MiYou family | Observed with anchored image policy | WeChat provider plan waits for result |
| WeChat `isBrandContact` provenance | Evidence row expanded; no invocation | WeChat publication remains unavailable until resolved |
| Three-platform session snapshot recovery | Not enabled | Separate P1B plan after 190 review |
| Douyin high-level route recovery | Not enabled | Separate P1B plan after 190 review |
| QQ/WeChat Activation | Explicitly unchanged/unavailable | P2/P3 observer plans, not P1A/P1B shortcut |

## Global Constraints

- Production and diagnostic code must not read, compare, transmit, log, or branch on App version/build.
- Exact bundle/process identity remains the only process admission.
- Relative offset is diagnostic only and must never influence `admitted`.
- Resolver admission requires exact runtime class, selector, Class-object owner identity, type encoding, argument count, direct-dispatch identity, and image policy.
- No new private getter/setter/selector invocation, IMP call, KVC, ivar read, hook, navigation action, Store mutation, Dock mutation, transport publication, retry, or timer.
- Resolver interfaces accept no App receiver or native model. An admitted IMP may be returned for future use, but P1A callers must pass `NULL` and never consume it.
- Existing `abi-189` rows remain semantically unchanged; P1A adds separate `abi-capability-190` rows.
- QQ/WeChat Activation behavior remains unchanged and unavailable on the current drifted runtime. P1A must not call new routes or expand old list/root-reset routes.
- Douyin production inventory, hooks, avatar, unread, and high-level route remain unchanged in P1A; no shadow result may enable them.
- SmallWindow, Launcher, Camera, ExternalApplicationRoute, ProcessVisibility, Scheme A, and Scheme B are out of scope.
- Logs contain metadata, booleans, stable gate/reason names, image basenames, and relative offsets only. No identity, nickname, UIN, username, conversation ID, URL/path, message/content, avatar bytes, object/IMP address, or full filesystem path.
- Candidate identity is exactly `0.8.8-190`; runtime remains `0.8.8`, build `808`, schema `68`, firmware range and dependencies remain unchanged.
- Commits are authorized; never push remotely or stage `.superpowers` scratch artifacts.

---

## File Structure

### New focused units

| File | Responsibility |
| --- | --- |
| `QuickReply/MFABICapabilityResolver.h` | Receiver-free resolver API and image-policy enum |
| `QuickReply/MFABICapabilityResolver.m` | Runtime resolution, admission, stable failure reason, offset evidence |
| `tests/MFABICapabilityResolverTests.m` | Executable owner/type/args/image/offset/zero-invocation tests |
| `tests/MFABICapabilityResolverSourceTests.sh` | No receiver/value API, no address logging, membership and admission guards |
| `docs/evidence/190_VERSIONLESS_CAPABILITY_SHADOW_ANALYSIS.md` | Durable package/device evidence and P1B stop/go decision |

### Existing files changed only for shadow emission or candidate identity

| File | P1A change |
| --- | --- |
| `QuickReply/MFPlatformConversationABIDiagnosticProbe.m` | Emit 78 QQ/Douyin shadow rows |
| `QuickReply/MFWeChatSessionInventoryProbe.m` | Emit 18 WeChat shadow rows |
| `QuickReply/MFWeChatUnreadEventProbe.m` | Emit two unread shadow rows without changing hooks |
| `Makefile` | Compile resolver once |
| `tests/run.sh` | Run resolver tests once |
| `tests/MFPlatformConversationABIDiagnosticSourceTests.sh` | 78-row exact shape and no-consumption boundary |
| `tests/MFPlatformQuickReplyProductionSourceTests.sh` | No behavior/hook/call-site dependency |
| `tests/MFPerformanceSourceTests.sh` | Preserve `92/22/1` private-call baseline |
| `tests/MFWeChatSessionInventoryProbeSourceTests.sh` | 18-row WeChat shadow and 189 preservation |
| `tests/MFWeChatUnreadEventProbeSourceTests.sh` | Two unread shadows; production hook unchanged |
| `tests/MFQuickReplyIntegrationSourceTests.sh` | P1A total rows and no publication/activation use |
| `control` and six current package-contract tests | Advance revision only to 190 |

---

### Task 1: Add the receiver-free capability resolver

**Files:**
- Create: `QuickReply/MFABICapabilityResolver.h`
- Create: `QuickReply/MFABICapabilityResolver.m`
- Create: `tests/MFABICapabilityResolverTests.m`
- Create: `tests/MFABICapabilityResolverSourceTests.sh`
- Modify: `Makefile`
- Modify: `tests/run.sh`

**Interfaces:**
- Produces:

```objc
#import <Foundation/Foundation.h>
#import <objc/runtime.h>

typedef NS_ENUM(NSUInteger, MFABICapabilityImagePolicy) {
    MFABICapabilityImagePolicyExact = 0,
    MFABICapabilityImagePolicyWeChatMiYou = 1,
};

FOUNDATION_EXPORT BOOL MFABICapabilityImageNameMatchesPolicy(
    NSString *actualImageName,
    NSString *expectedImageName,
    MFABICapabilityImagePolicy policy
);

FOUNDATION_EXPORT NSDictionary<NSString *, id> *
MFABICapabilityResolve(
    NSString *className,
    NSString *selectorName,
    BOOL classMethod,
    NSString *expectedOwnerClassName,
    NSString *expectedTypes,
    NSUInteger expectedArgumentCount,
    NSString *expectedImageName,
    MFABICapabilityImagePolicy imagePolicy,
    NSNumber * _Nullable diagnosticExpectedOffset,
    IMP _Nullable * _Nullable admittedImplementationOut
);
```

- P1A consumers pass `admittedImplementationOut=NULL`.
- A later user-approved behavior plan may consume an admitted IMP.

- [ ] **Step 1: Write the failing host test**

Require these exact snapshot keys:

```objc
NSSet *expectedKeys = [NSSet setWithArray:@[
    @"class", @"classMethod", @"classAvailable", @"selector",
    @"methodAvailable", @"expectedOwner", @"directOwner",
    @"ownerNameMatches", @"ownerIdentityMatches",
    @"expectedTypes", @"types", @"typesMatch",
    @"expectedArguments", @"arguments", @"argumentsMatch",
    @"expectedImage", @"image", @"imagePolicy", @"imageResolved",
    @"imageMatches", @"directImplementationPresent",
    @"dispatchImplementationPresent", @"directDispatchMatches",
    @"diagnosticExpectedOffsetPresent", @"diagnosticExpectedOffset",
    @"offsetKnown", @"offset", @"offsetMatches",
    @"offsetDiagnosticOnly", @"admitted", @"reason",
    @"metadataOnly", @"privateInvocation", @"receiverRead",
    @"objectValueRead"
]];
```

Add synthetic direct, inherited, class, dispatch, and sentinel methods. Core assertions:

```objc
#import <dlfcn.h>
#if __has_feature(ptrauth_calls)
#import <ptrauth.h>
#endif

static const void *MFHostNormalizedIMP(IMP implementation) {
#if __has_feature(ptrauth_calls)
    return ptrauth_strip((const void *)implementation,
                         ptrauth_key_function_pointer);
#else
    return (const void *)implementation;
#endif
}

static NSString *MFHostImageNameForMethod(Class cls, SEL selector) {
    Method method = class_getInstanceMethod(cls, selector);
    IMP implementation = method == NULL ? NULL :
        method_getImplementation(method);
    Dl_info info = {0};
    assert(implementation != NULL);
    assert(dladdr(MFHostNormalizedIMP(implementation), &info) != 0);
    assert(info.dli_fname != NULL);
    return [[NSString stringWithUTF8String:info.dli_fname]
        lastPathComponent];
}

NSString *hostImageName = MFHostImageNameForMethod(
    MFSyntheticCapabilitySubclass.class,
    @selector(directValue));

NSDictionary *wrongOffset = MFABICapabilityResolve(
    @"MFSyntheticCapabilitySubclass", @"directValue", NO,
    @"MFSyntheticCapabilitySubclass", @"@16@0:8", 2,
    hostImageName, MFABICapabilityImagePolicyExact, @0, NULL);
assert([wrongOffset[@"admitted"] boolValue]);
assert(![wrongOffset[@"offsetMatches"] boolValue]);
assert([wrongOffset[@"offsetDiagnosticOnly"] boolValue]);

assert([ownerMismatch[@"reason"]
    isEqualToString:@"owner-identity-mismatch"]);
assert([typesMismatch[@"reason"] isEqualToString:@"type-mismatch"]);
assert([argsMismatch[@"reason"] isEqualToString:@"argument-mismatch"]);
assert([imageMismatch[@"reason"] isEqualToString:@"image-mismatch"]);
assert(MFSyntheticCapabilitySentinelInvocationCount == 0);
```

Image-family assertions:

```objc
assert(MFABICapabilityImageNameMatchesPolicy(
    @"GMLite-90786a3f84f28c65-MiYou.dylib",
    @"GMLite-<16hex>-MiYou.dylib",
    MFABICapabilityImagePolicyWeChatMiYou));
assert(!MFABICapabilityImageNameMatchesPolicy(
    @"GMLite-../../MiYou.dylib",
    @"GMLite-<16hex>-MiYou.dylib",
    MFABICapabilityImagePolicyWeChatMiYou));
assert(!MFABICapabilityImageNameMatchesPolicy(
    @"Other-90786a3f84f28c65-MiYou.dylib",
    @"GMLite-<16hex>-MiYou.dylib",
    MFABICapabilityImagePolicyWeChatMiYou));
```

- [ ] **Step 2: Run RED**

Run:

```bash
xcrun --sdk macosx clang -fobjc-arc -Wall -Wextra -Werror \
  -framework Foundation \
  QuickReply/MFABICapabilityResolver.m \
  tests/MFABICapabilityResolverTests.m \
  -o /private/tmp/mf-abi-capability-resolver-tests
```

Expected: compile failure for the new header/symbol, not an SDK error.

- [ ] **Step 3: Implement exact resolution**

Core identity logic:

```objc
static Method MFFirstDirectMethodInHierarchy(Class lookupClass,
                                              SEL selector,
                                              Class *ownerOut);
static const void *MFNormalizedCapabilityIMP(IMP implementation);

Class runtimeClass = NSClassFromString(className);
SEL selector = NSSelectorFromString(selectorName);
Class lookupClass = classMethod ? object_getClass(runtimeClass) : runtimeClass;
Class expectedOwnerClass = NSClassFromString(expectedOwnerClassName);
Class expectedLookupOwner = classMethod ?
    object_getClass(expectedOwnerClass) : expectedOwnerClass;

Method directMethod = MFFirstDirectMethodInHierarchy(
    lookupClass, selector, &directOwner);
BOOL ownerIdentityMatches = directOwner != Nil &&
    expectedLookupOwner != Nil && directOwner == expectedLookupOwner;

IMP directIMP = directMethod == NULL ? NULL :
    method_getImplementation(directMethod);
IMP dispatchIMP = lookupClass == Nil ? NULL :
    class_getMethodImplementation(lookupClass, selector);
BOOL directDispatchMatches = directIMP != NULL && dispatchIMP == directIMP;
```

Admission expression:

```objc
BOOL admitted = runtimeClass != Nil && directMethod != NULL &&
    ownerIdentityMatches && typesMatch && argumentsMatch &&
    directDispatchMatches && imageMatches;
```

`diagnosticExpectedOffset`, `offsetKnown`, and `offsetMatches` must not appear in this expression. Set `*admittedImplementationOut` only when admitted.

Stable first-failure reasons:

```text
invalid-input
class-unavailable
selector-unavailable
expected-owner-unavailable
owner-identity-mismatch
type-mismatch
argument-mismatch
implementation-unavailable
dispatch-mismatch
image-unresolved
image-mismatch
admitted
```

The MiYou policy accepts only `GMLite-` + exactly 16 hexadecimal characters + `-MiYou.dylib`.

- [ ] **Step 4: Add source guards and membership**

`tests/MFABICapabilityResolverSourceTests.sh` must require:

```text
no receiver parameter or App object
no objc_msgSend / NSInvocation / performSelector / KVC / ivar read
no NSLog / %p / full-path retention
offsetDiagnosticOnly=YES
admitted expression excludes all offset fields
owner admission uses Class pointer identity
MiYou policy is anchored and requires exactly 16 hex characters
Makefile membership exactly 1
tests/run.sh membership exactly 1
```

- [ ] **Step 5: Run GREEN and mutation efficacy**

Run:

```bash
sh tests/MFABICapabilityResolverSourceTests.sh
xcrun --sdk macosx clang -fobjc-arc -Wall -Wextra -Werror \
  -framework Foundation \
  QuickReply/MFABICapabilityResolver.m \
  tests/MFABICapabilityResolverTests.m \
  -o /private/tmp/mf-abi-capability-resolver-tests
/private/tmp/mf-abi-capability-resolver-tests
./tests/run.sh
git diff --check
```

Temporary mutations:

1. Require `offsetMatches` in admission; wrong-offset host test must RED.
2. Replace Class identity with name-only owner admission; source test must RED.
3. Allow any `GMLite-*MiYou` substring; image-policy test must RED.

Restore each mutation before the next.

- [ ] **Step 6: Commit**

```bash
git add QuickReply/MFABICapabilityResolver.h \
        QuickReply/MFABICapabilityResolver.m \
        tests/MFABICapabilityResolverTests.m \
        tests/MFABICapabilityResolverSourceTests.sh \
        Makefile tests/run.sh
git commit -m "Add receiver-free ABI capability resolver"
```

---

### Task 2: Emit QQ and Douyin capability-shadow rows

**Files:**
- Modify: `QuickReply/MFPlatformConversationABIDiagnosticProbe.m`
- Modify: `tests/MFPlatformConversationABIDiagnosticSourceTests.sh`
- Modify: `tests/MFPlatformQuickReplyProductionSourceTests.sh`
- Modify: `tests/MFPerformanceSourceTests.sh`

**Interfaces:**
- Consumes: `MFPlatformABI189ExpectedContracts` and `MFABICapabilityResolve`.
- Produces: exactly 78 shadow method rows: QQ 29 and Douyin 49.
- Class-only rows remain 189 class evidence and do not produce shadow rows.

- [ ] **Step 1: Write failing exact-row and non-consumption tests**

Require one call per non-class-only row:

```objc
NSDictionary *capability = MFABICapabilityResolve(
    className, selectorName, classMethod, ownerName, types, arguments,
    imageName, MFABICapabilityImagePolicyExact, offset, NULL);
```

Require this log schema:

```text
abi-capability-190 event=shadow
platform phase gate class selector classMethod
expectedOwner directOwner ownerNameMatches ownerIdentityMatches
expectedTypes types typesMatch
expectedArguments arguments argumentsMatch
expectedImage image imagePolicy imageResolved imageMatches
directImplementationPresent dispatchImplementationPresent directDispatchMatches
diagnosticExpectedOffsetPresent diagnosticExpectedOffset
offsetKnown offset offsetMatches offsetDiagnosticOnly=1
admitted reason
metadataOnly=1 privateInvocation=0 receiverRead=0 getterInvoked=0
impCalled=0 resultConsumedByProduction=0 behaviorMutated=0
```

Preprocess and parse the emitter. Require exactly 78 executable resolver/log rows and every existing `phase/gate` exactly once. Reject:

```text
branch/switch/ternary use of capability.admitted
non-NULL implementation output
publish/store/navigation/activation in shadow slice
App version/build token
identity/nickname/URL/content/avatar-value log
```

- [ ] **Step 2: Run focused RED**

```bash
sh tests/MFPlatformConversationABIDiagnosticSourceTests.sh
sh tests/MFPlatformQuickReplyProductionSourceTests.sh
sh tests/MFPerformanceSourceTests.sh
```

Expected: diagnostic test fails for absent shadow rows. Production/performance tests remain green.

- [ ] **Step 3: Emit shadow rows beside 189 rows**

Import the resolver. After each existing 189 method row, call the resolver with `NULL` IMP output and log only the returned dictionary. Use exact image policy for `QQ` and `AwemeCore`. Do not alter:

```text
MFPlatformABI189ExpectedContracts
platform runtime constants
hook installation
private invocation helpers
inventory/route/avatar/unread behavior
```

- [ ] **Step 4: Prove behavior and call-site counts unchanged**

Using the existing materializer, require:

```text
private getters=92
typed IMPs=22
objc messages=1
UIViewController hook installs=1
diagnostic self-hooks=0
```

Require no behavioral diff in:

```text
MFQuickReplyActivationPipeline.inc
MFDouyinQuickReplyAdapter.inc behavior methods
MFQQQuickReplyAdapter+Inventory.inc
MFQuickReplyUnreadPipeline.inc
```

- [ ] **Step 5: Run GREEN and efficacy mutations**

```bash
sh tests/MFPlatformConversationABIDiagnosticSourceTests.sh
sh tests/MFPlatformQuickReplyProductionSourceTests.sh
sh tests/MFPerformanceSourceTests.sh
sh tests/MFABICapabilityResolverSourceTests.sh
./tests/run.sh
git diff --check
```

Mutations:

1. Pass `&implementation` instead of `NULL`: source test RED.
2. Branch on `capability[@"admitted"]`: non-consumption RED.
3. Remove one QQ row: exact 78-row RED.
4. Add a fake row in `#if 0`: executable count remains GREEN and does not count it.

- [ ] **Step 6: Commit**

```bash
git add QuickReply/MFPlatformConversationABIDiagnosticProbe.m \
        tests/MFPlatformConversationABIDiagnosticSourceTests.sh \
        tests/MFPlatformQuickReplyProductionSourceTests.sh \
        tests/MFPerformanceSourceTests.sh
git commit -m "Emit QQ and Douyin capability shadow evidence"
```

---

### Task 3: Emit WeChat inventory, provider, kind, eligibility, and unread shadows

**Files:**
- Modify: `QuickReply/MFWeChatSessionInventoryProbe.m`
- Modify: `QuickReply/MFWeChatUnreadEventProbe.m`
- Modify: `tests/MFWeChatSessionInventoryProbeSourceTests.sh`
- Modify: `tests/MFWeChatUnreadEventProbeSourceTests.sh`
- Modify: `tests/MFQuickReplyIntegrationSourceTests.sh`

**Interfaces:**
- Consumes: `MFABICapabilityResolve`.
- Produces: 20 WeChat shadow rows: existing 18 surfaces plus two unread-hook surfaces.
- Preserves: 189 rows and every production fixed-offset getter/hook/activation gate.

- [ ] **Step 1: Write failing exact-table tests**

Require the 11 inventory rows:

```text
MMServiceCenter +defaultCenter
MMContext -getService:
MMServiceWrapper -methodSignatureForSelector:
MMNewSessionMgr -GetSessionCount
MMNewSessionMgr -GetSessionAtIndex:
MMNewSessionMgr -GetSessionByUserName:
MMSessionInfo -m_contact
MMSessionInfo -m_nsUserName
MMSessionInfo -isChatSession
MMSessionInfo -isHidden
MMSessionInfo -isInChatBox
```

Require seven downstream rows:

```text
CContact lookup / CBaseContact -m_nsUsrName
CContact direct -m_nsNickName
CContact lookup / CBaseContact -getContactHeadImage
CContact -isBrandContact
CContact lookup / CBaseContact -isChatroom
CContact lookup / CBaseContact -isOpenIMChatroom
MMKernelUtil +IsOpenIMChatRoom:
```

Use this exact shadow descriptor table:

| Class lookup | Selector | Class method | Expected direct owner | Types | Args | Image policy | Diagnostic offset |
| --- | --- | ---: | --- | --- | ---: | --- | --- |
| `MMServiceCenter` | `defaultCenter` | 1 | `MMServiceCenter` | `@@:` | 2 | MiYou family | `MFInventoryDefaultCenterOffset` |
| `MMContext` | `getService:` | 0 | `MMContext` | `@24@0:8#16` | 3 | exact `WeChat` | `MFInventoryContextGetServiceOffset` |
| `MMServiceWrapper` | `methodSignatureForSelector:` | 0 | `MMServiceWrapper` | `@24@0:8:16` | 3 | exact `WeChat` | `MFInventoryWrapperMethodSignatureOffset` |
| `MMNewSessionMgr` | `GetSessionCount` | 0 | `MMNewSessionMgr` | `I16@0:8` | 2 | exact `WeChat` | `MFInventoryGetSessionCountOffset` |
| `MMNewSessionMgr` | `GetSessionAtIndex:` | 0 | `MMNewSessionMgr` | `@20@0:8I16` | 3 | exact `WeChat` | `MFInventoryGetSessionAtIndexOffset` |
| `MMNewSessionMgr` | `GetSessionByUserName:` | 0 | `MMNewSessionMgr` | `@24@0:8@16` | 3 | exact `WeChat` | `MFInventoryGetSessionByUsernameOffset` |
| `MMSessionInfo` | `m_contact` | 0 | `MMSessionInfo` | `@16@0:8` | 2 | exact `WeChat` | `MFInventorySessionInfoContactOffset` |
| `MMSessionInfo` | `m_nsUserName` | 0 | `MMSessionInfo` | `@16@0:8` | 2 | exact `WeChat` | `MFInventorySessionInfoUsernameOffset` |
| `MMSessionInfo` | `isChatSession` | 0 | `MMSessionInfo` | `B16@0:8` | 2 | exact `WeChat` | `MFInventorySessionInfoIsChatSessionOffset` |
| `MMSessionInfo` | `isHidden` | 0 | `MMSessionInfo` | `B16@0:8` | 2 | exact `WeChat` | `MFInventorySessionInfoIsHiddenOffset` |
| `MMSessionInfo` | `isInChatBox` | 0 | `MMSessionInfo` | `B16@0:8` | 2 | exact `WeChat` | `MFInventorySessionInfoIsInChatBoxOffset` |
| `CContact` | `m_nsUsrName` | 0 | `CBaseContact` | `@16@0:8` | 2 | exact `WeChat` | `0x00cadd10` |
| `CContact` | `m_nsNickName` | 0 | `CContact` | `@16@0:8` | 2 | MiYou family | `0x00caa130` |
| `CContact` | `getContactHeadImage` | 0 | `CBaseContact` | `@16@0:8` | 2 | exact `WeChat` | `0x00cacfd0` |
| `CContact` | `isBrandContact` | 0 | `CContact` | `B16@0:8` | 2 | exact `WeChat` | `0x00cb5284` |
| `CContact` | `isChatroom` | 0 | `CBaseContact` | `B16@0:8` | 2 | exact `WeChat` | none |
| `CContact` | `isOpenIMChatroom` | 0 | `CBaseContact` | `B16@0:8` | 2 | exact `WeChat` | none |
| `MMKernelUtil` | `IsOpenIMChatRoom:` | 1 | `MMKernelUtil` | `B24@0:8@16` | 3 | exact `WeChat` | none |

For every MiYou row, pass `expectedImageName=@"GMLite-<16hex>-MiYou.dylib"`; do not pass the current hash-bearing basename as a production expectation.

The current nickname candidate must be literal and separate from the 189 historical expectation:

```objc
className = @"CContact";
expectedOwnerClassName = @"CContact";
expectedTypes = @"@16@0:8";
expectedImageName = @"GMLite-<16hex>-MiYou.dylib";
imagePolicy = MFABICapabilityImagePolicyWeChatMiYou;
diagnosticExpectedOffset = @0x00caa130;
```

Require unread rows:

```text
MMNewSessionMgr -p_notifyNewMsg:withNotifyFlag:
types=v32@0:8@16q24 args=4 image=WeChat
MMNewSessionMgr -OnUnReadCountChange:
types=v24@0:8@16 args=3 image=WeChat
```

Require exactly 18 inventory/provider/kind/eligibility rows plus two unread rows, all with `NULL` implementation output and `resultConsumedByProduction=0`.

- [ ] **Step 2: Run focused RED**

```bash
sh tests/MFWeChatSessionInventoryProbeSourceTests.sh
sh tests/MFWeChatUnreadEventProbeSourceTests.sh
sh tests/MFQuickReplyIntegrationSourceTests.sh
```

Expected: failures only for missing 190 shadow rows/chronology.

- [ ] **Step 3: Emit 18 inventory/provider shadows**

Add `capability190MetadataEmitted`, independent from `abiMetadataEmitted`. Emit after 189 metadata and before the first aggregate inventory rejection.

Image policies:

```text
MMServiceCenter +defaultCenter: WeChatMiYou
CContact -m_nsNickName current candidate: WeChatMiYou
all other rows: Exact
```

For `CContact -isBrandContact`, preserve expected image `WeChat` and old offset as diagnostic. Do not hardcode success or a failure reason.

- [ ] **Step 4: Emit two unread shadows without changing hooks**

At `MFWeChatUnreadEventProbe start`, before the existing delayed install, call the resolver twice with `NULL` output and log the rows. Do not replace `MFUnreadMethodContract`, do not alter offsets, and do not change `MSHookMessageEx` admission.

Use the existing `start` execution; add no timer.

- [ ] **Step 5: Run GREEN and efficacy mutations**

```bash
sh tests/MFWeChatSessionInventoryProbeSourceTests.sh
sh tests/MFWeChatUnreadEventProbeSourceTests.sh
sh tests/MFQuickReplyIntegrationSourceTests.sh
sh tests/MFABICapabilityResolverSourceTests.sh
./tests/run.sh
git diff --check
```

Mutations:

1. Remove current nickname owner: exact row RED.
2. Replace MiYou anchored policy with substring match: source RED.
3. Use resolver IMP output in unread install: source RED.
4. Move shadows after aggregate rejection: chronology RED.
5. Reset either one-shot guard to `NO`: one-shot RED.

Verify `92/22/1` remains unchanged and no new snapshot/publication/activation source appears.

- [ ] **Step 6: Commit**

```bash
git add QuickReply/MFWeChatSessionInventoryProbe.m \
        QuickReply/MFWeChatUnreadEventProbe.m \
        tests/MFWeChatSessionInventoryProbeSourceTests.sh \
        tests/MFWeChatUnreadEventProbeSourceTests.sh \
        tests/MFQuickReplyIntegrationSourceTests.sh
git commit -m "Emit WeChat capability shadow evidence"
```

---

### Task 4: Advance observer candidate identity to 0.8.8-190

**Files:**
- Modify: `control`
- Modify: `tests/MFColdBootstrapHandoff185SourceTests.sh`
- Modify: `tests/MFWorkspaceOrientationCleanControlSourceTests.sh`
- Modify: `tests/MFApplicationUnderlayBootstrap186SourceTests.sh`
- Modify: `tests/MFBootstrapHandoff182SourceTests.sh`
- Modify: `tests/MFAtomicBootstrapReveal184SourceTests.sh`
- Modify: `tests/MFCrossAspectPresentation183SourceTests.sh`

**Interfaces:**
- Produces exact package revision `0.8.8-190`.
- Preserves runtime `0.8.8`, build `808`, schema `68`, architecture, firmware, dependencies, and every behavior field.

- [ ] **Step 1: Change six test expectations to 190**

Update only version assertion/error text. Run all six while `control` remains 189.

Expected: six revision-only REDs and no other failure.

- [ ] **Step 2: Change only control revision**

```diff
-Version: 0.8.8-189
+Version: 0.8.8-190
```

- [ ] **Step 3: Run six tests GREEN**

```bash
bash tests/MFColdBootstrapHandoff185SourceTests.sh
bash tests/MFWorkspaceOrientationCleanControlSourceTests.sh
bash tests/MFApplicationUnderlayBootstrap186SourceTests.sh
bash tests/MFBootstrapHandoff182SourceTests.sh
bash tests/MFAtomicBootstrapReveal184SourceTests.sh
bash tests/MFCrossAspectPresentation183SourceTests.sh
git diff --check
```

- [ ] **Step 4: Commit**

```bash
git add control \
  tests/MFColdBootstrapHandoff185SourceTests.sh \
  tests/MFWorkspaceOrientationCleanControlSourceTests.sh \
  tests/MFApplicationUnderlayBootstrap186SourceTests.sh \
  tests/MFBootstrapHandoff182SourceTests.sh \
  tests/MFAtomicBootstrapReveal184SourceTests.sh \
  tests/MFCrossAspectPresentation183SourceTests.sh
git commit -m "Advance capability shadow candidate to 0.8.8-190"
```

---

### Task 5: Verify and build the exact final 190 package

**Files:**
- No tracked edits; ignored package/audit artifacts only.

**Interfaces:**
- Consumes committed Tasks 1–4.
- Produces `packages/com.xcode.meiflow_0.8.8-190_iphoneos-arm64e.deb` and a local audit directory.

- [ ] **Step 1: Run focused verification**

```bash
sh tests/MFABICapabilityResolverSourceTests.sh
xcrun --sdk macosx clang -fobjc-arc -Wall -Wextra -Werror \
  -framework Foundation \
  QuickReply/MFABICapabilityResolver.m \
  tests/MFABICapabilityResolverTests.m \
  -o /private/tmp/mf-abi-capability-resolver-tests
/private/tmp/mf-abi-capability-resolver-tests
sh tests/MFPlatformConversationABIDiagnosticSourceTests.sh
sh tests/MFPlatformQuickReplyProductionSourceTests.sh
sh tests/MFWeChatSessionInventoryProbeSourceTests.sh
sh tests/MFWeChatUnreadEventProbeSourceTests.sh
sh tests/MFQuickReplyIntegrationSourceTests.sh
sh tests/MFPerformanceSourceTests.sh
./tests/run.sh
git diff --check
```

Require:

```text
QQ/Douyin shadow rows=78
WeChat shadow rows=20
total shadow rows=98
private calls=92/22/1
central UIKit hook installs=1
new behavior hooks=0
shadow result consumers=0
App version/build reads=0
tracked status empty
```

- [ ] **Step 2: Build once**

```bash
./build.sh FINALPACKAGE=1
```

Require exact output:

```text
packages/com.xcode.meiflow_0.8.8-190_iphoneos-arm64e.deb
```

No debug 190 package may coexist.

- [ ] **Step 3: Audit the package**

Create a unique `/private/tmp/meiflow-088190-final-audit-*` directory. Verify:

```text
control package/version/architecture
payload file count and every plist lint
arm64e UUID/minOS/SDK
empty entitlement output
zero debug/source/cache payload
MFABICapabilityResolver compiled exactly once
three isolated QuickReply profiles unchanged
no App version/build gate strings
abi-capability-190 and resultConsumedByProduction=0 strings present
```

Record artifact size/SHA and audit file hashes.

- [ ] **Step 4: Confirm no tracked change**

```bash
git status --short
git rev-parse HEAD
```

Expected: empty status; HEAD is Task 4 commit.

---

### Task 6: Install and capture 190 device shadow evidence

**Files:**
- No product source edits; `/private/tmp` holds raw evidence. The current deployment/capture
  command contract is maintained in `README.md`, `docs/CONSTRAINTS.md` and
  `docs/DEVELOPMENT.md`; this task must follow it exactly.

**Interfaces:**
- Consumes exact audited 190 package.
- Produces immutable raw/focused/decision/shadow-row evidence and a capability classification.

- [ ] **Step 1: Establish the exact USB/SSH path and start full USB syslog before mutation**

Require exactly one paired USB device. First run
`lsof -nP -iTCP:2222 -sTCP:LISTEN`; reuse a confirmed listener, or only when no listener exists
start `iproxy -u <device-udid> 2222:22`. Connect only with
`ssh meiflow-iphone -o BatchMode=yes` and require `id -u` to return `0`. Do not use `22222`, a
password prompt, direct `root@127.0.0.1`, `pgrep`/`ps`, or a guessed credential.

Create a unique `/private/tmp/meiflow-088190-live-*` directory. The controller must own an
**foreground** `idevicesyslog` session that writes the raw file for the entire task; do not use
`&`, an orphan/background child, `nohup`, or a writer that can end when its parent `exec` exits.

**Terminal B — create the unique directory, verify it exists, and print four shell assignments
that can be pasted directly into Terminal C. Keep these variables in Terminal B for later
sampling/sealing:**

```sh
MEIFLOW_LIVE_DIR="$(mktemp -d /private/tmp/meiflow-088190-live.XXXXXX)"
MEIFLOW_RAW="$MEIFLOW_LIVE_DIR/idevicesyslog-full.txt"
MEIFLOW_SAMPLES="$MEIFLOW_LIVE_DIR/continuity-samples.txt"
MEIFLOW_MANIFEST="$MEIFLOW_LIVE_DIR/manifest.txt"
test -d "$MEIFLOW_LIVE_DIR"
printf "MEIFLOW_LIVE_DIR='%s'\n" "$MEIFLOW_LIVE_DIR"
printf "MEIFLOW_RAW='%s'\n" "$MEIFLOW_RAW"
printf "MEIFLOW_SAMPLES='%s'\n" "$MEIFLOW_SAMPLES"
printf "MEIFLOW_MANIFEST='%s'\n" "$MEIFLOW_MANIFEST"
```

**Terminal C — controller: first paste and execute Terminal B's four assignment lines. Do not
use an `XXXXXX` template or re-derive paths. Then run this block; the final command stays in the
foreground until Step 4:**

```sh
test -d "$(dirname "$MEIFLOW_RAW")"
test -d "$(dirname "$MEIFLOW_SAMPLES")"
test -d "$(dirname "$MEIFLOW_MANIFEST")"
printf 'capture_started_at=' > "$MEIFLOW_MANIFEST"
date '+%Y-%m-%dT%H:%M:%S%z' >> "$MEIFLOW_MANIFEST"
idevicesyslog > "$MEIFLOW_RAW"
printf 'capture_stopped_at=' >> "$MEIFLOW_MANIFEST"
date '+%Y-%m-%dT%H:%M:%S%z' >> "$MEIFLOW_MANIFEST"
```

**Terminal B — run this sample twice before upload/install/reload and record that bytes, lines
and tail time advance:**

```sh
{
  printf 'sampled_at='; date '+%Y-%m-%dT%H:%M:%S%z'
  printf 'bytes='; wc -c < "$MEIFLOW_RAW"
  printf 'lines='; wc -l < "$MEIFLOW_RAW"
  printf 'tail='; tail -n 1 "$MEIFLOW_RAW"
} >> "$MEIFLOW_SAMPLES"
tail -n 4 "$MEIFLOW_SAMPLES"
```

Otherwise stop and repair the capture before device mutation.

- [ ] **Step 2: Verify device copy before install**

Upload to the explicit path `/var/mobile/meiflow-0.8.8-190.deb`. Verify device-side with
`wc -c < file` (or `stat -c %s file`), SHA-256 and `dpkg-deb -f`; do not use macOS `stat -f`.
Verify:

```text
size
SHA-256
Package
Version=0.8.8-190
Architecture=iphoneos-arm64e
```

Use the following separated terminals after the Step 1 connection gate. `iproxy` is blocking:
never append the Terminal B commands after it in the same shell.

**Terminal A — proxy controller, only after Terminal B's `lsof` found no listener; keep the
command foreground and do not run the Terminal B block here:**

```sh
iproxy -u <device-udid> 2222:22
```

**Terminal B — listener/UID gate and deploy operations:**

```sh
lsof -nP -iTCP:2222 -sTCP:LISTEN
ssh meiflow-iphone -o BatchMode=yes 'id -u'
scp -o BatchMode=yes packages/com.xcode.meiflow_0.8.8-190_iphoneos-arm64e.deb \
  meiflow-iphone:/var/mobile/meiflow-0.8.8-190.deb
ssh meiflow-iphone -o BatchMode=yes \
  'wc -c < /var/mobile/meiflow-0.8.8-190.deb; sha256sum /var/mobile/meiflow-0.8.8-190.deb; \
   dpkg-deb -f /var/mobile/meiflow-0.8.8-190.deb Package Version Architecture Depends Installed-Size'
ssh meiflow-iphone -o BatchMode=yes 'dpkg -i /var/mobile/meiflow-0.8.8-190.deb'
ssh meiflow-iphone -o BatchMode=yes \
  "dpkg-query -s com.xcode.meiflow | sed -n '/^Status:/p;/^Version:/p;/^Architecture:/p'"
ssh meiflow-iphone -o BatchMode=yes '/usr/bin/sbreload'
ssh meiflow-iphone -o BatchMode=yes \
  "launchctl print system/com.apple.SpringBoard | sed -n '/state = /p;/pid = /p'"
```

Only then run `dpkg -i` as one remote command. Confirm `189 → 190` using
`dpkg-query -s com.xcode.meiflow | sed -n ...` (no custom `Status` format that remote zsh can
expand), then run `/usr/bin/sbreload` as a separate remote command. Read the new SpringBoard
state/PID only via `launchctl print system/com.apple.SpringBoard`; do not infer it with
`pgrep`/`ps`. If clean app processes are required before scenarios, invoke `/usr/bin/killall`
with an explicit path; exit `1` means the app was already absent, not a failure. Remote zsh must
not assign a variable named `status`.

Before Step 3, clear the three App processes one at a time only when required by the scenario;
each command treats exit `1` as “already absent” without assigning a `status` variable:

```sh
ssh meiflow-iphone -o BatchMode=yes '/usr/bin/killall -TERM WeChat || test "$?" -eq 1'
ssh meiflow-iphone -o BatchMode=yes '/usr/bin/killall -TERM QQ || test "$?" -eq 1'
ssh meiflow-iphone -o BatchMode=yes '/usr/bin/killall -TERM Aweme || test "$?" -eq 1'
```

After mutation and again immediately before the first user UI action, repeat bytes/lines/tail
checks by running the Step 1 Terminal B sample twice again; require continuous forward growth.
This is a gate for scenarios, not a post-hoc check.

- [ ] **Step 3: Run the bounded user scenario**

User actions, with no Dock avatar click:

```text
WeChat SmallWindow → wait 8 seconds
QQ SmallWindow → enter current recent list → wait 8 seconds
Douyin SmallWindow → enter message list → wait 12 seconds
```

Do not test landscape-display opens. Do not open a specific conversation. The executor must not automate App UI.

- [ ] **Step 4: Stop and seal capture**

After user confirmation, first run the Step 1 Terminal B sample once more and verify its
`tail=` device time covers the user's completion time. If it does not, preserve it as failed raw
and do not classify it as a successful window. In Terminal C, press `Ctrl-C` for the foreground
`idevicesyslog` and wait until that controller returns to its prompt; it immediately appends the
immutable `capture_stopped_at` to the manifest. Then seal from Terminal B:

```sh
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

Stop forwarding only if it was created and identified by this task; never kill a pre-existing or
unknown listener. A raw/report that did not cover the window remains historical failure evidence
and must not be rewritten as success.

- [ ] **Step 5: Verify shadow evidence**

Require:

```text
legacy abi-189 rows=105
capability-shadow method rows=98
QQ shadow rows=29
Douyin shadow rows=49
WeChat inventory/provider rows=18
WeChat unread rows=2
duplicate shadow gates=0
privateInvocation/receiverRead/getterInvoked/impCalled=0
resultConsumedByProduction=0
behaviorMutated=0
three handshakes pass
exact target fatal events=0
```

Decision checks:

- Every old offset-only method must show its shadow `admitted` result and exact reason.
- QQ signed `peerUin` and unsigned expectation remain distinct; the wrong signedness must not be admitted.
- QQ ProAvatar rows report whether Class-object owner identity resolves the mangled/demangled name difference.
- WeChat nickname current candidate reports owner identity and anchored MiYou image admission.
- `CContact -isBrandContact` remains evidence-driven; expected current outcome is not asserted in advance.
- Shadow results do not change App snapshot publication, hook admission, Dock contents, activation, route, unread state, or SmallWindow behavior.

- [ ] **Step 6: Classify the checkpoint**

Produce exact categories:

```text
shadow-admitted
class/selector unavailable
owner identity mismatch
type mismatch
argument mismatch
dispatch mismatch
image unresolved
image mismatch
unexpected
```

Absence is `missing evidence`, not an inferred failure. Stop P1A if any row is missing, duplicated, consumed by behavior, or privacy/fatal checks fail.

---

### Task 7: Write durable 190 evidence and stop before behavior recovery

**Files:**
- Create: `docs/evidence/190_VERSIONLESS_CAPABILITY_SHADOW_ANALYSIS.md`
- Modify: `docs/DEVELOPMENT.md` only to link the durable evidence and state P1A remains observer-only.
- Modify: `docs/CONSTRAINTS.md` only to record the 190 no-behavior boundary and P1B hold.

**Interfaces:**
- Consumes final Task-6 manifest and classifications.
- Produces the reviewed evidence input for a separate P1B design/plan.

- [ ] **Step 1: Write the evidence document**

Include:

```text
source commit and package identity
raw/focused/decision/shadow paths, sizes, lines, SHA
98-row completeness
per-platform admitted/failure table
offset-independence result
QQ Swift owner identity result
WeChat nickname MiYou result
WeChat isBrandContact provenance result
privacy/hook/call-count/fatal boundaries
offline vs package vs device vs user-action distinction
explicit statement: no capability behavior was enabled
P1B GO/STOP decision
```

Do not paste identity values, URLs, conversation data, native addresses, or full syslog.

- [ ] **Step 2: Update current docs narrowly**

`docs/DEVELOPMENT.md` and `docs/CONSTRAINTS.md` must say:

```text
190 is observer-only shadow evidence.
190 does not restore Dock sessions or routes.
P1B has no authority until user reviews 190 evidence.
Fixed offsets remain historical diagnostics, not production policy.
```

Do not edit SmallWindow, Scheme A/B, Camera, ExternalRoute, or platform route guidance beyond a link to the master spec.

- [ ] **Step 3: Run documentation and repository checks**

```bash
if rg -n 'T[B]D|T[O]DO|F[I]XME|<填''写' \
    docs/evidence/190_VERSIONLESS_CAPABILITY_SHADOW_ANALYSIS.md \
    docs/DEVELOPMENT.md docs/CONSTRAINTS.md; then
  echo 'documentation placeholder scan failed' >&2
  exit 1
fi
git diff --check
./tests/run.sh
git status --short
```

The placeholder scan must have no matches; full suite must exit 0.

- [ ] **Step 4: Commit documentation**

```bash
git add docs/evidence/190_VERSIONLESS_CAPABILITY_SHADOW_ANALYSIS.md \
        docs/DEVELOPMENT.md docs/CONSTRAINTS.md
git commit -m "docs: record versionless capability shadow evidence"
```

- [ ] **Step 5: Independent final review and terminal boundary**

Review the complete P1A range against this plan and the master spec. Any behavior use of shadow results is Critical. After a clean review, stop and ask the user to review the 190 evidence.

Do not write or execute a P1B plan in the same run.

---

## P1A Completion Criteria

P1A is complete only when:

1. Resolver host/source tests prove offset-independent strict admission and zero private invocation.
2. Exactly 98 current-runtime shadow rows are present and nonduplicated.
3. No shadow result affects production behavior.
4. Candidate 190 passes offline, package, install, device, privacy, fatal, and evidence-integrity checks.
5. Durable evidence documents exact unresolved rows without inventing outcomes.
6. User receives the P1B GO/STOP decision and no behavior recovery has begun.
