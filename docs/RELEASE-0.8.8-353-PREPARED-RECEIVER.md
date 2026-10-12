# 0.8.8-353 — prepared receiver / fullscreen visual transfer

## Scope and input evidence

Based on the 352 source SHA `e4c637c92bfdb2d04b74789cd0cbbb32647ada76dfd987456ca022b15dc37195`, verified against the shipped package at the start of this change. The user confirmed Mini ↔ Lightweight has no black field. The 677E99EB video/log audit identifies black fields at native fullscreen boundaries, especially full → Mini.

No change to the ordinary `minimizeHostViewForRequest:` / `restoreLightweightHostViewForRequest:` implementations, geometry constants, Settings resources, cold-launch policy, Camera authorization, conversation routing, or collection/export quotas. No reset or device installation is performed by the build.

## Fullscreen → floating

1. The existing exact-Scene registry waiter optionally receives a preparation callback. It is enabled only for an existing fullscreen Scene with a captured valid native source; reservations and other consumers retain the legacy path.
2. The owner obtains the inactive native presentation view, and the consumer mounts its real `MFSceneSurfaceContainerView` in the final shell before `activate`. The shell stays transparent with no client input. Source geometry is applied in the physical coordinate basis; no snapshot, App icon or launch placeholder is substituted.
3. The registry holds the claimed publication while the native setter is on the activation stack. Delivery happens after `activate` returns. A later native publication also delivers outside its setter and within the existing bounded waiter lifetime.
4. The exact pre-mounted container is adopted by the Session, without constructing another container or removing/re-adding the native view. Coordinator completes this specific pre-mounted path on main without an extra queued attach turn. Ordinary/cold providers remain asynchronous.
5. Capturing source geometry no longer grants permission to show the interactive shrink preview. The exact Session/host/window and matching remote context must be present. A missing context leaves preview pending in the existing SurfaceReadiness path; the underlay release is not requested merely because geometry exists.

Ownership/activation failure does not invoke a second speculative activation. The existing rollback/cleanup policy remains responsible for recovery. A prepared receiver that cannot be mounted is rejected rather than labelled ready.

## Lightweight → native fullscreen

The existing paired source/target predicate is shared between the original owner poll and a short-lived display-refresh monitor. The monitor can yield an empty source canvas only when the same current transaction still owns it and the exact native target has matching, visible remote content. It does not consume owner-adoption samples, change lease state, reactivate an App or extend execution protection.

The monitor has a weak target, weak transaction/context/Session references through its evaluation callback, an uptime deadline, and explicit cancellation at shell detach or rollback. It runs only during a native fullscreen handoff, not during Mini ↔ Lightweight. The 50 ms owner poll remains as authority/timeout fallback. The 352 exact-request native animation policy is retained.

This is not a GPU fence or proof that a frame reached the physical display. Context, attachment and visibility remain structural evidence; device video is still required for final no-black-frame acceptance.

## Verification

Final `bash tests/run.sh` exited **0**. Final iOS build and actual `.deb` verification also exited **0**. New tests cover actual registry and Coordinator behavior for pre-mounted/legacy/rejected/stale/timeout/delayed deliveries; publication must not invoke the consumer on the native setter stack. Presenter tests reject missing Session/remote context before preview authorization. Monitor tests cover completion, deadline, cancellation, exceptions and retain cycles. Native system calls and UIKit are controlled test boundaries, not device tests.

## 已验证的交付身份

包：`packages/com.xcode.meiflow_0.8.8-353_iphoneos-arm64e.deb`，**1,039,066 字节**。

SHA-256：`de05c4098d9e34930a93134cd4795aa57239d8feb8e7b735a0b4b305a2cc7ecc`

源码摘要：`200b029acf78836619683f2f30e4dc3beb77c3942bd94cf6cd0932a3643ab2f6`

主插件 UUID：`FAFBD709-5197-3287-9AD4-8C7C258F49C7`

设置图标与 352 逐项相同，352 原包哈希保持不变；安装脚本、签名与 RootHide 基础权限通过包内核验。本轮没有安装或重载设备，不能将离线测试当作实机无黑帧证明。

## Device acceptance

Install the complete 353 deb over the current package after stopping collection, then reload through the existing RootHide process. Keep all settings.

With a single existing WeChat page and portrait display:

* Test native fullscreen → the same lower-corner entry used in 677E99EB → Mini, then restore Lightweight and pull down to native fullscreen. Keep the entry and gestures identical to the recorded baseline.
* Repeat three times without ending the App. Record full → Mini and Lightweight → full results separately.
* Mini ↔ Lightweight is an already-passed control, not an asserted defect. Only report it if a new regression appears.

Capture one complete ZIP and matching short video. Check `native-receiver-prepared-v353` (`mounted=1`, before activation), `prepared-receiver-awaiting-content-v353` if content was delayed, and `trigger=display-refresh-v353` on early canvas yield. Preserve 352 animation-policy and post-release target facts. Do not declare a physical first frame merely from these markers.
