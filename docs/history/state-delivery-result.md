# Scene state delivery result — 2026-09-05

Revalidation confirmed the reported loss against the production App publisher,
Scene facade, bridge queue and receiving validator. The producer records its
semantic generation before calling the asynchronous bridge; profile application
already in progress, an unavailable remote port or a send timeout previously
discarded that only sample. Identical later samples remained de-duplicated.
`sh tests/audit_20260905_bridge.sh` reproduced both original branches before edits.

The bridge now owns one serialized pending payload (maximum 4096 bytes), its
original capture time, a 1.5-second monotonic retry deadline and one scheduled
drain on the existing state queue. Every new publication replaces that mailbox.
Brief state-lock swaps permit replacement while loader work is running; loading
and CFMessagePort calls never execute under the bridge lock. A failed attempt
retries after 0.10 seconds while the sample remains inside both the deadline and
the receiver's existing capture-age limit. Neither retries nor loader delays
refresh capture time. The drain captures no previous sample in a timer block,
and successful completion clears only the payload it actually sent. Already
issued IPC may complete before a newer sample; it cannot run after the newer
sample's delivery on the serial queue. Transport success ends retries and makes
no claim of receiver acceptance or native Surface readiness.

TDD evidence:

- Before production edits, `sh tests/MFSceneStateDeliveryTests.sh` compiled then
  failed at the correct-behavior profile readiness assertion (exit 134).
- Separate baseline runs of `no-port`, `latest`, `burst`, `bounded`, `stale` and
  `timeout` each failed their intended behavior assertion (exit 134).
- Additional review scenarios `loader-latest` and `loader-expired` also failed
  against the untouched HEAD bridge compiled in a temporary directory. The
  `in-flight` case passed the baseline and protects existing delivery ordering.
- After implementation, `sh tests/MFSceneStateDeliveryTests.sh` passed all eleven
  scenarios: profile, no-port, latest, burst, bounded, stale, rejected, timeout,
  loader-latest, loader-expired and in-flight.
- The harness executes real production publisher/bridge/receiver methods and
  real dispatch queues/timers. Only UIKit, libSandy loading and CFMessagePort are
  boundary fakes. Profile loading explicitly proves another thread can acquire
  the bridge state lock during the loader call. The rejected-sample scenario
  proves successful transport does not establish business Scene readiness.
- `cc -fobjc-arc -Wall -Wextra -Werror -framework Foundation Runtime/MFInterprocessBridgeCore.m tests/MFInterprocessForegroundStateTests.m -o /private/tmp/mf-state-delivery-existing-foreground`
  then `/private/tmp/mf-state-delivery-existing-foreground`: passed.
- `sh tests/MFNotificationKeyboardBoundarySourceTests.sh`: passed.
- `git diff --check`: passed for the shared worktree at this check.

Self-review covered the single scheduled drain's lifetime, update during loader
work, update during an issued send, loader reentrancy, the successful-send clear
condition, queue bursts, capture expiry and idle traffic. Publisher APIs and
dedup behavior, receiver validation and keyboard delivery remain unchanged.

Integration: add `sh "$MF_TEST_DIR/MFSceneStateDeliveryTests.sh"` to the official
runner. New test files are the shell runner, its Objective-C harness and
`tests/fixtures/SceneStateUIKit/UIKit/UIKit.h`. No new production Makefile entry
is needed. The dated audit reproducer intentionally remains historical evidence;
its old bug assertions are not an acceptance test for the fixed bridge.

Validation is macOS source/behavior boundary evidence only. Device sandbox
readiness, SpringBoard delivery and native Surface behavior still require the
root's planned candidate/device validation; no install, restart or commit was
performed by this task.
