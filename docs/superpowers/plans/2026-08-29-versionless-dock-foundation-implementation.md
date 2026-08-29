# Versionless Dock Foundation Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Start the three target-platform transports and safe runtime capability discovery without reading, transmitting, or branching on App version/build values.

**Architecture:** Centralize exact bundle/process/extension identity in `MFQuickReplyPlatform`, remove version fields from both QuickReply handshake schemas, and replace every compiled platform host gate with that identity helper. Existing selector/type/owner/offset guards remain fail-closed for this foundation package; no old offset is newly invoked merely because the process gate opens.

**Tech Stack:** Objective-C, Foundation/CoreFoundation CFMessagePort, UIKit runtime introspection, Theos/Logos, host-side Clang and shell source-contract tests.

**Spec:** `docs/superpowers/specs/2026-08-29-versionless-dock-and-launcher-isolation-design.md`

## Global Constraints

- Production QuickReply code must not read, transmit, compare, or branch on `CFBundleShortVersionString` or `CFBundleVersion`.
- App versions may be recorded only by the external device-verification workflow, outside production messages and state.
- Exact bundle identifier, exact process name, and non-extension status remain mandatory.
- Protocol version, nonces, process generation, exact schemas, limits, TTL, single-flight, ACK idempotency, and privacy boundaries remain unchanged.
- Removing a version gate must not remove a selector/type/owner/receiver/input/postcondition gate.
- Fixed private offsets remain fail-closed evidence fingerprints in this foundation phase; they are not broadened or updated here.
- Do not enable unverified QQ/WeChat high-level activation or change the accepted Douyin activation route in this plan.
- Preserve unrelated dirty worktree changes. The user authorized commits on
  2026-08-29; each commit may contain only the task-owned files named by that
  task and must never stage unrelated 0.8.8-187 changes.

---

### Task 1: Centralize versionless process identity

**Files:**
- Modify: `QuickReply/MFQuickReplyPlatform.h`
- Modify: `QuickReply/MFQuickReplyPlatform.m`
- Modify: `tests/MFQuickReplyPlatformTests.m`

**Interfaces:**
- Consumes: `MFQuickReplyPlatform`, bundle identifiers, process names, and an extension boolean.
- Produces: `MFQuickReplyPlatformProcessIdentityMatches` and `MFQuickReplyCurrentProcessMatchesPlatform`.

- [ ] **Step 1: Write failing identity tests**

Add to `MFQuickReplyPlatformTests.m`:

~~~objc
assert(MFQuickReplyPlatformProcessIdentityMatches(
    MFQuickReplyPlatformWeChat, @"com.tencent.xin", @"WeChat", NO));
assert(MFQuickReplyPlatformProcessIdentityMatches(
    MFQuickReplyPlatformQQ, @"com.tencent.mqq", @"QQ", NO));
assert(MFQuickReplyPlatformProcessIdentityMatches(
    MFQuickReplyPlatformDouyin,
    @"com.ss.iphone.ugc.Aweme", @"Aweme", NO));

assert(!MFQuickReplyPlatformProcessIdentityMatches(
    MFQuickReplyPlatformWeChat, @"com.tencent.xin", @"WeChat", YES));
assert(!MFQuickReplyPlatformProcessIdentityMatches(
    MFQuickReplyPlatformWeChat, @"com.tencent.mqq", @"WeChat", NO));
assert(!MFQuickReplyPlatformProcessIdentityMatches(
    MFQuickReplyPlatformQQ, @"com.tencent.mqq", @"Aweme", NO));
assert(!MFQuickReplyPlatformProcessIdentityMatches(
    MFQuickReplyPlatformUnknown, @"com.tencent.xin", @"WeChat", NO));
~~~

- [ ] **Step 2: Run the focused platform test and verify failure**

Run:

~~~bash
MF_TEST_BIN=$(mktemp /private/tmp/mf-quick-reply-platform.XXXXXX)
cc -fobjc-arc -Wall -Wextra -Werror -framework Foundation QuickReply/MFQuickReplyPlatform.m tests/MFQuickReplyPlatformTests.m -o "$MF_TEST_BIN"
"$MF_TEST_BIN"
rm -f "$MF_TEST_BIN"
~~~

Expected: compilation fails because the process-identity functions are undefined.

- [ ] **Step 3: Add declarations and implementation**

Add to `MFQuickReplyPlatform.h`:

~~~objc
FOUNDATION_EXPORT NSString *MFQuickReplyPlatformProcessName(
    MFQuickReplyPlatform platform
);
FOUNDATION_EXPORT BOOL MFQuickReplyPlatformProcessIdentityMatches(
    MFQuickReplyPlatform platform,
    NSString *bundleIdentifier,
    NSString *processName,
    BOOL extensionProcess
);
FOUNDATION_EXPORT BOOL MFQuickReplyCurrentProcessMatchesPlatform(
    MFQuickReplyPlatform platform
);
~~~

Implement in `MFQuickReplyPlatform.m`:

~~~objc
NSString *MFQuickReplyPlatformProcessName(MFQuickReplyPlatform platform) {
    switch (platform) {
        case MFQuickReplyPlatformWeChat: return @"WeChat";
        case MFQuickReplyPlatformQQ: return @"QQ";
        case MFQuickReplyPlatformDouyin: return @"Aweme";
        case MFQuickReplyPlatformUnknown: return @"";
    }
    return @"";
}

BOOL MFQuickReplyPlatformProcessIdentityMatches(
    MFQuickReplyPlatform platform,
    NSString *bundleIdentifier,
    NSString *processName,
    BOOL extensionProcess
) {
    NSString *expectedBundle =
        MFQuickReplyPlatformBundleIdentifier(platform);
    NSString *expectedProcess = MFQuickReplyPlatformProcessName(platform);
    return !extensionProcess && platform != MFQuickReplyPlatformUnknown &&
        expectedBundle.length > 0 && expectedProcess.length > 0 &&
        [bundleIdentifier isEqualToString:expectedBundle] &&
        [processName isEqualToString:expectedProcess];
}

BOOL MFQuickReplyCurrentProcessMatchesPlatform(
    MFQuickReplyPlatform platform
) {
    NSBundle *bundle = NSBundle.mainBundle;
    BOOL extensionProcess =
        [bundle.bundlePath.pathExtension.lowercaseString
            isEqualToString:@"appex"];
    return MFQuickReplyPlatformProcessIdentityMatches(
        platform,
        bundle.bundleIdentifier ?: @"",
        NSProcessInfo.processInfo.processName ?: @"",
        extensionProcess
    );
}
~~~

- [ ] **Step 4: Re-run the focused test**

Run the Step 2 command again.

Expected: exit 0.

- [ ] **Step 5: Review checkpoint**

Run:

~~~bash
rg -n 'CFBundleShortVersionString|CFBundleVersion' QuickReply/MFQuickReplyPlatform.h QuickReply/MFQuickReplyPlatform.m
~~~

Expected: no matches. Do not commit.

---

### Task 2: Make the WeChat CFMessagePort handshake versionless

**Files:**
- Modify: `QuickReply/MFQuickReplyTransport.m`
- Modify: `QuickReply/MFQuickReplyTransport.h`
- Modify: `tests/MFQuickReplyIntegrationSourceTests.sh`

**Interfaces:**
- Consumes: `MFQuickReplyCurrentProcessMatchesPlatform(MFQuickReplyPlatformWeChat)`.
- Produces: exact hello schema `{protocolVersion, operation, bundleIdentifier, processName, processGeneration, clientNonce}`.

- [ ] **Step 1: Replace source expectations with failing versionless expectations**

In `MFQuickReplyIntegrationSourceTests.sh`, keep the protocol version assertion but remove assertions requiring App version/build. Add:

~~~sh
excludes "$MF_TRANSPORT" 'MFQuickReplyWeChatVersion' \
    "production transport must not pin the WeChat App version"
excludes "$MF_TRANSPORT" 'MFQuickReplyWeChatBuild' \
    "production transport must not pin the WeChat App build"
excludes "$MF_TRANSPORT" 'CFBundleShortVersionString' \
    "production transport must not read the WeChat App version"
excludes "$MF_TRANSPORT" 'CFBundleVersion' \
    "production transport must not read the WeChat App build"
excludes "$MF_TRANSPORT" '@"bundleVersion"' \
    "hello must not transmit the App version"
excludes "$MF_TRANSPORT" '@"bundleBuild"' \
    "hello must not transmit the App build"
contains "$MF_TRANSPORT" 'MFQuickReplyCurrentProcessMatchesPlatform(' \
    "client startup must use centralized process identity"
~~~

Update the hello sequence assertion to require bundle + process + generation + nonce before the server nonce.

- [ ] **Step 2: Run the source test and verify failure**

Run `sh tests/MFQuickReplyIntegrationSourceTests.sh`.

Expected: failure because production still contains version/build constants and hello fields.

- [ ] **Step 3: Replace the process gate and hello schema**

Import `MFQuickReplyPlatform.h`. Delete `MFQuickReplyWeChatVersion`, `MFQuickReplyWeChatBuild`, and `MFQuickReplyIsExactWeChatProcess`. Add:

~~~objc
static BOOL MFQuickReplyIsWeChatProcess(void) {
    return MFQuickReplyCurrentProcessMatchesPlatform(
        MFQuickReplyPlatformWeChat);
}
~~~

Replace every old exact-version helper call.

Use this exact server key set:

~~~objc
@[
    @"protocolVersion", @"operation", @"bundleIdentifier",
    @"processName", @"processGeneration", @"clientNonce"
]
~~~

Validate bundle and process with `MFQuickReplyPlatformBundleIdentifier` and `MFQuickReplyPlatformProcessName`. Build the client hello without reading `NSBundle.infoDictionary`:

~~~objc
@{
    @"protocolVersion": @(MFQuickReplyProtocolVersion),
    @"operation": @"hello",
    @"bundleIdentifier": MFQuickReplyPlatformBundleIdentifier(
        MFQuickReplyPlatformWeChat),
    @"processName": MFQuickReplyPlatformProcessName(
        MFQuickReplyPlatformWeChat),
    @"processGeneration": generation ?: @"",
    @"clientNonce": clientNonce ?: @""
}
~~~

- [ ] **Step 4: Update header documentation**

Replace exact App-version wording with an exact bundle/process/non-extension contract and state that private capabilities remain independently fail-closed.

- [ ] **Step 5: Run the focused source test**

Run `sh tests/MFQuickReplyIntegrationSourceTests.sh`.

Expected: exit 0. Protocol version, generation, both nonces, sandbox profile, wire limits, and ACK state remain unchanged.

- [ ] **Step 6: Review checkpoint**

Confirm server/client exact key counts changed together and no version/build field remains. Do not commit.

---

### Task 3: Make QQ/Douyin platform transport versionless

**Files:**
- Modify: `QuickReply/MFPlatformQuickReplyTransport.m`
- Modify: `tests/MFPlatformQuickReplyProductionSourceTests.sh`

**Interfaces:**
- Consumes: Task 1 helpers.
- Produces: platform configuration containing only `bundle`, `platform`, and `process`; hello contains no version/build.

- [ ] **Step 1: Add failing source assertions**

Reject these tokens in the platform transport source:

~~~text
MFPlatformQQVersion
MFPlatformQQBuild
MFPlatformDouyinVersion
MFPlatformDouyinBuild
CFBundleShortVersionString
CFBundleVersion
bundleVersion
bundleBuild
~~~

Require `MFQuickReplyCurrentProcessMatchesPlatform` and `processName`.

- [ ] **Step 2: Run the source test and verify failure**

Run `sh tests/MFPlatformQuickReplyProductionSourceTests.sh`.

Expected: failure on old version/build constants or fields.

- [ ] **Step 3: Reduce configuration to identity**

Delete the four App version/build constants. `MFPlatformConfigurationForBundle` returns only:

~~~objc
@{
    @"bundle": MFQuickReplyPlatformBundleIdentifier(platform),
    @"platform": MFQuickReplyPlatformIdentifier(platform),
    @"process": MFQuickReplyPlatformProcessName(platform)
}
~~~

`MFPlatformConfigurationForCurrentProcess` derives the platform from the current bundle and calls `MFQuickReplyCurrentProcessMatchesPlatform(platform)`; it does not read `infoDictionary`.

- [ ] **Step 4: Remove hello version/build fields and checks**

Client hello keys are:

~~~text
protocolVersion
op
platform
bundleIdentifier
processName
processGeneration
clientNonce
~~~

Server validation checks exact platform, bundle, process, UUID generation, and UUID client nonce. Delete `bundleVersion` and `bundleBuild` from both sides.

- [ ] **Step 5: Run the focused platform test**

Run `sh tests/MFPlatformQuickReplyProductionSourceTests.sh`.

Expected: exit 0.

- [ ] **Step 6: Review checkpoint**

Confirm server state remains bundle-owned so QQ cannot authenticate into Douyin state and vice versa. Do not commit.

---

### Task 4: Replace compiled adapter version gates with process identity

**Files:**
- Modify: `QuickReply/MFPlatformQuickReplyRuntime.m`
- Modify: `QuickReply/MFWeChatAvatarProvider.m`
- Modify: `QuickReply/MFWeChatConversationAdapter.m`
- Modify: `QuickReply/MFWeChatConversationKindProbe.m`
- Modify: `QuickReply/MFWeChatDockEligibilityProbe.m`
- Modify: `QuickReply/MFWeChatExistingSurfaceConnector.m`
- Modify: `QuickReply/MFWeChatNicknameProvider.m`
- Modify: `QuickReply/MFWeChatOneShotActivationProbe.m`
- Modify: `QuickReply/MFWeChatQuickReplyPassiveNavigationProbe.m`
- Modify: `QuickReply/MFWeChatSessionInventoryProbe.m`
- Modify: `QuickReply/MFWeChatStableIdentityProbe.m`
- Modify: `QuickReply/MFWeChatUnreadEventProbe.m`
- Modify: corresponding `tests/MFWeChat*SourceTests.sh`

**Interfaces:**
- Consumes: centralized identity helpers and unchanged per-capability ABI checks.
- Produces: every compiled adapter/probe starts by platform identity, not App version.

- [ ] **Step 1: Convert source tests to the new invariant**

For each affected source test, replace version/build requirements with:

~~~sh
require_text "$SOURCE" 'MFQuickReplyCurrentProcessMatchesPlatform(' \
    "component must use centralized platform process identity"
reject_text "$SOURCE" 'CFBundleShortVersionString' \
    "component must not read App version"
reject_text "$SOURCE" 'CFBundleVersion' \
    "component must not read App build"
~~~

Reject obsolete local `*Version` and `*Build` constants. Preserve all method type, exact class, owner image, offset fingerprint, invocation-cap, privacy, and settled-behavior assertions.

- [ ] **Step 2: Run affected tests and verify failure**

Run each existing WeChat component source test plus the integration and platform production source tests. Expected: at least one fails on an old version gate.

- [ ] **Step 3: Refactor QQ/Douyin runtime startup**

Delete `MFObservedQQVersion`, `MFObservedQQBuild`, `MFObservedDouyinVersion`, and `MFObservedDouyinBuild`. `MFPlatformRuntimeHostMatches` becomes:

~~~objc
MFQuickReplyPlatform platform =
    MFQuickReplyPlatformFromBundleIdentifier(bundle);
BOOL matched = MFQuickReplyCurrentProcessMatchesPlatform(platform) &&
    (platform == MFQuickReplyPlatformQQ ||
     platform == MFQuickReplyPlatformDouyin);
~~~

Change the startup log to `processIdentity=1 capabilityDiscovery=started versionRead=0`.

- [ ] **Step 4: Refactor each WeChat host helper mechanically**

Each component helper becomes:

~~~objc
static BOOL MFComponentHostMatches(void) {
    return MFQuickReplyCurrentProcessMatchesPlatform(
        MFQuickReplyPlatformWeChat);
}
~~~

Import `MFQuickReplyPlatform.h`, remove obsolete local bundle/version/build constants, and replace inline literal checks with the component helper.

- [ ] **Step 5: Keep private capabilities closed**

Do not change:

~~~text
expected type encodings
argument counts
unique direct-method checks
owner class/image checks
fixed offset comparisons
receiver exact-class checks
request-in-flight flags
settled identity checks
bounded observation/invocation counts
~~~

This foundation package may discover current runtime contracts, but cannot call an old offset merely because process identity passes.

- [ ] **Step 6: Run all affected source tests**

Expected: all exit 0.

- [ ] **Step 7: Global production scan**

Run:

~~~bash
rg -n 'CFBundleShortVersionString|CFBundleVersion|8\.0\.75|8\.0\.75\.33|9\.3\.35|9\.3\.35\.609|39\.9\.0|399017' QuickReply -g 'MFQuickReplyTransport.*' -g 'MFPlatformQuickReplyTransport.*' -g 'MFPlatformQuickReplyRuntime.*' -g 'MFWeChat*.m' -g 'MFWeChat*.h'
~~~

Expected: no matches in compiled production files. Intentionally uncompiled historical diagnostic sources must not be added to `MeiFlow_FILES`.

- [ ] **Step 8: Review checkpoint**

Inspect every diff. Any selector, offset, invocation, navigation, Store, or identity mutation is out of scope. Do not commit.

---

### Task 5: Verify the versionless foundation offline

**Files:**
- Verify only: QuickReply sources/tests and current worktree.

**Interfaces:**
- Consumes: Tasks 1–4.
- Produces: an offline-verified evidence candidate; it does not claim current private capabilities work on device.

- [ ] **Step 1: Run focused tests**

Run the platform host test, QuickReply integration source test, platform production source test, and every changed WeChat component source test.

Expected: all exit 0.

- [ ] **Step 2: Run the full repository suite**

Run `./tests/run.sh`.

Expected: exit 0. On a concrete failure, use `superpowers:systematic-debugging`; do not restore version checks merely to satisfy an obsolete assertion.

- [ ] **Step 3: Compile/package without installing**

Run `./build.sh`.

Expected: RootHide arm64e build/package succeeds. Record artifact path, package metadata, size, SHA-256, Mach-O UUIDs, minimum OS, and linked SDK. Do not delete previous packages unless separately authorized.

- [ ] **Step 4: Diff and workspace checks**

Run:

~~~bash
git diff --check
git diff -- QuickReply tests
git status --short
~~~

Expected: no whitespace errors; unrelated dirty entries remain unchanged; no staged files and no commit.

- [ ] **Step 5: Device evidence boundary**

Only after a later install step, collect live logs before opening each App. Required first evidence:

~~~text
process identity admitted
transport client started
hello accepted
capability-specific contract admitted/rejected
private invocation count
snapshot revision/items/rebindComplete
SpringBoard projection items/renderable
~~~

The evidence package must not call a capability whose existing runtime ABI gate rejects. Current-version ABI and direct-route implementation plans are written only from these logs.
