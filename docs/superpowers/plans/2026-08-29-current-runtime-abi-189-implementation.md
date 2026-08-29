# Current-Runtime ABI Evidence 0.8.8-189 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build an observer-only 0.8.8-189 package that decomposes every composite WeChat, QQ, and Douyin capability failure observed on 188 into exact Objective-C runtime metadata without enabling a new private invocation or changing Dock/navigation behavior.

**Architecture:** Add one receiver-free runtime metadata helper, call it before WeChat's inventory early return, and refactor the existing uncompiled QQ/Douyin ABI probe into a passive helper fed by the production runtime's single `UIViewController viewDidAppear:` hook. Expected metadata remains platform-local; the helper only extracts class/method metadata and never receives an App object.

**Tech Stack:** Objective-C, Foundation, UIKit public topology, Objective-C runtime, dladdr/ptrauth, Theos RootHide arm64e, host Clang/source-contract tests.

**Spec:** `docs/superpowers/specs/2026-08-29-versionless-dock-and-launcher-isolation-design.md`

## Global Constraints

- Production and diagnostic code must not read, compare, transmit, log, or branch on App version/build.
- Exact platform process identity is the only process admission; metadata contract state is independent.
- No new private getter, setter, selector invocation, IMP call, KVC, ivar read, navigation action, Store mutation, Dock mutation, activation, or transport publication.
- The metadata helper accepts no object receiver and contains no logging.
- Preserve every current private capability predicate, offset, call order, retry, hook predecessor, single-flight, settled identity, and cleanup path byte-for-byte except for added metadata reads/logs.
- `MFPlatformQuickReplyRuntime` remains the only owner of the public UIKit `viewDidAppear:` hook.
- Do not compile or invoke `MFPlatformConversationGetterDiagnosticProbe`.
- Logs may contain only class/selector/type/argument/owner/image-basename/relative-offset/property metadata, bounded public UIKit topology/counts, and booleans. No identity, nickname, URL/path, message/content, avatar bytes, object/IMP/image-base address, or full filesystem path.
- Exact rows emit once per process. Startup availability scans are bounded to two; appeared pages to 24; public view traversal to 128 nodes/depth 6; visible lists to 8; runtime topology classes to 4; token rows to 24 methods and 24 properties per class.
- No periodic timer, no second hook, and no scan on every production retry.
- 188 is the device-validated foundation baseline. This plan advances package revision to 0.8.8-189 and does not reuse 188 identity.
- Landscape-display small-window routes are explicitly deferred by the user and out of scope.
- Commits are authorized; never push remotely or stage `.superpowers`.

---

### Task 1: Add a receiver-free ABI metadata helper

**Files:**
- Create: `QuickReply/MFABIContractMetadata.h`
- Create: `QuickReply/MFABIContractMetadata.m`
- Create: `tests/MFABIContractMetadataTests.m`
- Modify: `Makefile`
- Modify: `tests/run.sh`

**Interfaces:**
- Produces:

~~~objc
FOUNDATION_EXPORT NSDictionary<NSString *, id> *
MFABIContractMetadataSnapshot(
    NSString *className,
    NSString *selectorName,
    BOOL classMethod,
    NSString *expectedOwnerName,
    NSString *expectedTypes,
    NSUInteger expectedArgumentCount,
    NSString *expectedImageName,
    NSNumber * _Nullable expectedOffset
);
~~~

- Output exact keys:

~~~text
class
classMethod
classAvailable
selector
methodAvailable
directOwner
ownerMatches
types
typesMatch
arguments
argumentsMatch
image
imageMatches
offsetKnown
offset
offsetRequired
offsetMatches
contract
metadataOnly
privateInvocation
receiverRead
objectValueRead
~~~

- No interface accepts `id receiver`, UIView, collection, or native model.

- [ ] **Step 1: Write failing synthetic runtime tests**

Create synthetic classes with direct/inherited instance methods, class method, missing selector, and a sentinel getter whose body increments a global counter. Assert literal owner/type/argument expectations, missing fail-closed behavior, optional offset behavior, nonempty image basename, relative offset, and invocation counter remaining zero.

- [ ] **Step 2: Run focused RED**

Compile the new test with Foundation plus the nonexistent helper. Expected: missing-header/symbol failure caused by the new API, not unrelated include setup.

- [ ] **Step 3: Implement minimal metadata extraction**

Use only `NSClassFromString`, `class_getInstanceMethod`, `class_getClassMethod`, direct-method owner traversal, `method_getTypeEncoding`, `method_getNumberOfArguments`, ptrauth stripping, and `dladdr`. Use `lastPathComponent`; never retain/log addresses.

`expectedImageName.length == 0` means image comparison is not required. `expectedOffset == nil` means offset is diagnostic only and `offsetRequired=NO`.

- [ ] **Step 4: Wire build/test membership**

Add helper implementation exactly once to `MF_QUICK_REPLY_FILES`; add the host test once to `tests/run.sh`.

- [ ] **Step 5: Run GREEN**

Run focused helper test, `./tests/run.sh`, compiled membership count, forbidden-invocation scan, and `git diff --check`. Commit only Task 1 files.

---

### Task 2: Emit WeChat exact metadata before inventory rejection

**Files:**
- Modify: `QuickReply/MFWeChatSessionInventoryProbe.m`
- Modify: `tests/MFWeChatSessionInventoryProbeSourceTests.sh`
- Modify: `tests/MFQuickReplyIntegrationSourceTests.sh`

**Interfaces:**
- Consumes `MFABIContractMetadataSnapshot`.
- Produces one-shot `abi-189 event=contract platform=wechat` rows before `if (!allContracts)`.

- [ ] **Step 1: Add failing source contracts**

Require a one-shot `abiMetadataEmitted` guard and call before the early rejection. Require every exact gate below and full privacy markers. Require `lookupContract` remain outside `allContracts`. Reject new getter/IMP/objc_msgSend/NSInvocation/KVC call sites in the metadata slice.

- [ ] **Step 2: Run RED**

Run WeChat inventory and QuickReply integration source tests. Expected: missing one-shot metadata boundary and exact rows.

- [ ] **Step 3: Emit the eleven inventory rows**

Use existing source expectations without modifying them:

~~~text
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
~~~

Expected owner/type/args/image/offset come from the unchanged `MFInventory*` constants and current method-contract calls. Emit metadata before any contract return. Do not invoke any method.

- [ ] **Step 4: Emit downstream WeChat rows needed after inventory**

Exact rows:

~~~text
CContact lookup / CBaseContact owner:
- m_nsUsrName      @16@0:8, image WeChat, expected offset 0x00cadd10
- m_nsNickName     @16@0:8, image WeChat, expected offset 0x00caa130
- getContactHeadImage @16@0:8, image WeChat, expected offset 0x00cacfd0
CContact:
- isBrandContact   B16@0:8, image WeChat, expected offset 0x00cb5284
CBaseContact:
- isChatroom       B16@0:8, image WeChat, offset diagnostic only
- isOpenIMChatroom B16@0:8, image WeChat, offset diagnostic only
MMKernelUtil class method:
- IsOpenIMChatRoom: B24@0:8@16, image WeChat, offset diagnostic only
~~~

For inherited rows, snapshot lookup on `CContact` with expected direct owner `CBaseContact`, then log whether a direct CContact override exists using metadata only.

- [ ] **Step 5: Log bounded class availability/chains**

Classes: `MMServiceCenter`, `MMContext`, `MMServiceWrapper`, `MMNewSessionMgr`, `MMSessionInfo`, `CContact`, `CBaseContact`. Maximum chain depth 8. No object instance required.

- [ ] **Step 6: Run GREEN**

Run helper host test, both source tests, full suite, privacy/forbidden-call scan, and diff check. Commit Task 2 files.

---

### Task 3: Refactor platform ABI diagnostic into a passive helper

**Files:**
- Modify: `QuickReply/MFPlatformConversationABIDiagnosticProbe.h`
- Modify: `QuickReply/MFPlatformConversationABIDiagnosticProbe.m`
- Modify: `QuickReply/MFPlatformQuickReplyRuntime.m`
- Modify: `Makefile`
- Modify: `tests/MFPlatformConversationABIDiagnosticSourceTests.sh`
- Modify: `tests/MFPlatformQuickReplyProductionSourceTests.sh`
- Modify: `tests/MFResponsibilitySliceSourceTests.sh`
- Modify: `tests/run.sh`

**Interfaces:**
- Passive API:

~~~objc
- (void)startPassiveForPlatform:(MFQuickReplyPlatform)platform;
- (void)observeViewControllerDidAppear:(UIViewController *)controller;
~~~

- Runtime call order remains:

~~~text
original viewDidAppear:
-> existing MFPlatformQuickReplyRuntime observeControllerDidAppear:
-> passive ABI observer
~~~

- [ ] **Step 1: Replace old diagnostic tests with failing passive contracts**

Tests must require the diagnostic implementation compiled exactly once, getter diagnostic excluded, no App version/build reads, no self-hook symbols, exactly one production UIViewController hook, no Tweak startup, and runtime forwarding after existing behavior.

- [ ] **Step 2: Run RED**

Run diagnostic, platform production, responsibility, and full-suite source slices. Expected: old diagnostic is uncompiled, version-pinned, and self-hooking.

- [ ] **Step 3: Remove hook ownership and version pins**

Delete diagnostic original IMP, hook function, method-set/hook contract, and all version/build constants/reads/logs. Start only when supplied platform is QQ or Douyin and `MFQuickReplyCurrentProcessMatchesPlatform(platform)` is true.

- [ ] **Step 4: Bound the passive observer**

Set maximum pages 24, list snapshots 8, view nodes 128, depth 6, navigation depth 12, topology classes 4, token methods 24, token properties 24. Exact rows never depend on token caps. Two startup scans maximum; second only revisits unavailable exact candidates.

- [ ] **Step 5: Integrate with the unique runtime hook**

Runtime starts passive helper after platform selection and forwards appeared controllers after existing production observation. No change to original IMP call or production hook admission.

- [ ] **Step 6: Run GREEN**

Run the named source tests, verify one hook owner, forbidden API/privacy scans, full suite, and diff check. Commit Task 3 files.

---

### Task 4: Add exact QQ and Douyin gate tables and bounded topology

**Files:**
- Modify: `QuickReply/MFPlatformConversationABIDiagnosticProbe.m`
- Modify: `QuickReply/MFPlatformQuickReplyRuntime.m`
- Modify: `QuickReply/MFQQQuickReplyAdapter+Topology.inc`
- Modify: `QuickReply/MFQQQuickReplyAdapter+Inventory.inc`
- Modify: `QuickReply/MFDouyinQuickReplyAdapter.inc`
- Modify: `tests/MFPlatformConversationABIDiagnosticSourceTests.sh`
- Modify: `tests/MFPlatformQuickReplyProductionSourceTests.sh`
- Modify: `tests/MFPerformanceSourceTests.sh`

**Interfaces:**
- Consumes helper and passive lifecycle.
- Produces exact `abi-189` rows plus public topology and already-returned object-shape booleans.

- [ ] **Step 1: Add failing exact-row and no-extra-call tests**

Require all groups below, stable phase/gate names, full privacy markers, and no increase in production private getter call-site counts.

- [ ] **Step 2: QQ exact rows**

Always emit metadata for:

~~~text
QQRecentController -msgListViewPart
NTMsgList.NTMsgListViewPartDeprecated -view
- sessionRawData
- sessionIndexMap

OCRecentContactInfo:
id, contactId, diffIdentifier, chatType, sessionType,
peerUid, peerUin, peerName, avatarUrl, avatarPath, unreadCnt

QZNTKernelServiceWrapper -currentSession
KernelSession property/service candidates already named by production constants
recent-service add-listener contract
QQ avatar view/service bind/load/getImage/memory/load/path contracts
AIO controller/context/chatType/peerUid/peerUin contracts
~~~

Expected type/image/offset are copied from the unchanged `MFObservedQQ*` constants. If two production paths intentionally expect different signedness for the same selector, emit both expectation rows with distinct gate names; do not fix in 189.

- [ ] **Step 3: QQ public topology and returned shapes**

For controllers forwarded by the existing hook, log bounded controller/navigation/tab/window/scene class chains and up to 8 visible UITableView/UICollectionView snapshots. Always log actual list/delegate/data-source/cell classes and exact selection method metadata.

Extend existing `qq-list-context` only with objects already returned by current production calls:

~~~text
partGetterContract
partPresent / partRuntimeClass
expectedPartClassAvailable / partExact
rawDataPresent / rawDataRuntimeClass
indexMapPresent / indexMapRuntimeClass
partViewPresent / partViewRuntimeClass
~~~

No contents, keys, identities, or extra getter calls.

- [ ] **Step 4: Douyin five hook rows**

Exact metadata rows for production hook contracts:

~~~text
AWEIMChatListViewController collectionView:didSelectItemAtIndexPath:
AWEIMChatListViewController setChatList:
AWEIMChatListDataControllerManager chatsDidUpdate:
AWEIMChatListDataControllerManager chatsDidUpdate:inserted:
AWEIMChatListDataControllerManager didLoadAll
~~~

Use the exact owner/type/image/offset expectations already present in `installHooksAttempt:`; do not alter admission.

- [ ] **Step 5: Douyin bootstrap decomposition**

Exact rows and already-returned shapes for:

~~~text
IESIMCoreServiceFactory +sharedInstance
IESIMCoreServiceFactory -chatDataManager
IESIMChatDataManager -chatDict
IESIMChatDataManager -loadSessions
~~~

Add `factoryPresent/factoryClass`, `managerPresent/managerClass`, and `chatDictPresent/chatDictClass` from existing returned objects only. Preserve factory→manager→dictionary→optional-load order and ten-attempt bound.

- [ ] **Step 6: Douyin downstream exact rows**

Always emit production expectations for:

~~~text
AWEIMChatListViewController -chatList
AWEIMChatModel -conversation, -sessionId, -type, -serviceType,
-isFromIMSDK and avatar/unread capability selectors
TIMXOConversation -identifier, -shortID, -type, -sortOrder, -name, -icon
AWEIMBaseDataController shared/create/setup/hasMore/load/chatArray/chatDict/
finishedFirstPage/chatDataController
AWEIMRefactorChatDataController loadRemaining/hasMore/hasMoreRemote/chatCount/
chatDataManager/config
AWEIMCoreConversationUtil +awe_convertToChatModel:
AWEIMTransferUtility +transferToMessageVCWithConversationID:
conversationType:fromVC:extension:completion:
AWEIMMessageListViewController -msg_conversationID,
-msg_conversationShortID
~~~

Use unchanged production constants. Class-only rows for `AWEIMMessageBaseViewController` and `AWEIMMessageListViewController`. Do not read a conversation/model/value.

- [ ] **Step 7: Run GREEN**

Run diagnostic/platform/performance source tests, helper host test, full suite, exact-row completeness scan, private-call-site count comparison against Task 3 base, privacy scan, and diff check. Commit Task 4 files.

---

### Task 5: Advance candidate identity to 0.8.8-189

**Files:**
- Modify: `control`
- Modify the six current package-contract tests that require 188.

- [ ] **Step 1: RED**

Change tests to require `Version: 0.8.8-189`; run while control is 188 and confirm revision-only failures.

- [ ] **Step 2: GREEN**

Change only control revision to 189; run six scripts and diff check. Runtime `0.8.8`, build `808`, schema `68`, firmware/dependencies/architecture remain unchanged. Commit.

---

### Task 6: Verify, package, install, and capture 189

**Files:** verification and ignored package/log artifacts only; documentation follows evidence.

- [ ] **Step 1: Offline verification**

Run focused diagnostic/WeChat/platform/privacy/performance tests, full suite, `git diff --check`, and Makefile membership/one-hook/private-invocation scans.

- [ ] **Step 2: Final package**

Run `./build.sh FINALPACKAGE=1`. Require exact `packages/com.xcode.meiflow_0.8.8-189_iphoneos-arm64e.deb`. Audit control, payload, arm64e UUID/minOS/SDK/entitlements, all plist, three Sandy profiles, no debug/source/cache payload.

- [ ] **Step 3: Install with pre-start logging**

Start USB syslog before upload/install/reload. Verify device upload size/SHA/control, install 189, reload SpringBoard, terminate old WeChat/QQ/Aweme processes.

- [ ] **Step 4: Device scenario**

One fresh launch each:

~~~text
WeChat small window -> wait 8 seconds
QQ small window -> visit current recent list, wait 8 seconds
Douyin small window -> visit message list, wait 12 seconds
~~~

Do not click Dock avatars or invoke unverified routes. Landscape-display small-window failures remain out of scope.

- [ ] **Step 5: Acceptance evidence**

Require:

- WeChat eleven inventory rows plus downstream identity/avatar/nickname/eligibility/kind rows before inventory rejection.
- QQ exact old-bridge/contact/avatar/unread rows plus bounded current list topology.
- Douyin five hook, four bootstrap, downstream inventory, high-level transfer, and settled-class rows.
- No second UIKit hook, diagnostic private invocation, mutation, identity/nickname/URL/content/avatar-byte/address logs.
- Three profile/handshake paths still work.
- No target/SpringBoard crash, watchdog, or unbounded logs.

Extract focused decision log, record sizes/SHA/time window, and stop capture cleanly.

- [ ] **Step 6: Next decision**

Classify every gate as:

~~~text
offset-only drift
owner/type drift
class/selector drift
contract matches but object nil (lifecycle)
no bounded candidate
~~~

Do not implement capability fixes in 189.

---

### Task 7: Document 188/189 evidence and deferred boundaries

**Files:**
- Modify current docs: `docs/DEVELOPMENT.md`, `docs/PROJECT.md`, `docs/CONSTRAINTS.md`, `docs/PITFALLS.md`, `docs/SMALL_WINDOW_ARCHITECTURE.md`
- Add one focused evidence document for 188/189 if current structure needs raw evidence identity/detail.

**Requirements:**
- Record Launcher device acceptance on 188.
- Record 188 isolated endpoint/profile/handshake success and platform capability failures.
- Record 189 as observer-only; no capability fixed.
- Rename Scheme A/B consistently with the approved names and keep B frozen.
- Record landscape→landscape and landscape→portrait opens as user-deferred, not fixed.
- Distinguish tests/build/package/device logs/user acceptance.
- Current development guidance contains no version-gating direction and no claim that fixed offsets are cross-version production policy.
- Historical fixed-version/offset paths stay in PITFALLS/evidence, not current architecture guidance.

Run link/path/placeholder scan, `git diff --check`, relevant source tests if docs are asserted, and commit documentation only after device evidence.
