# Cross-Aspect Application-Underlay Bootstrap Handoff Design

## Status and evidence

Approved for `0.8.8-186` after the 185 device capture
`/private/tmp/meiflow-088185-fullscreen-underlay.ceBwIz`.

The same build produced a controlled comparison:

- full-screen Douyin underlay + cold King of Glory selected
  `direct-system-scene`, kept the client at `393x852 / orientation=1`, and
  timed out with `client-native-orientation-surface-timeout`;
- full-screen Douyin underlay + warm King of Glory selected Direct again,
  kept `orientation=3` but a `393x852` client/host, and timed out;
- Home + the same warm King of Glory Scene selected
  `cross-aspect-bootstrap-handoff`, produced the coherent native
  `852x393 / orientation=3` client, and committed through one 184 Atomic
  Reveal in 1.198 seconds.

This proves that Direct is not a valid fallback for a constrained
cross-aspect App underlay. The 186 change generalizes scheme A; scheme B
remains out of scope.

## Goal

When App A is the exact full-screen Workspace owner and the user launches a
cross-aspect App B as a MeiFlow small window, use the normal system Workspace
to create or activate B's native Scene, acquire B's floating owner, restore
the exact App A Scene, then reveal B only after App A is authoritative and
B's system source owner has released.

The same transaction must serve cold and warm B. Home behavior from 185,
same-aspect Direct, exact frontmost-owner handoff, Mini geometry, and close
backgrounding remain unchanged.

## Non-goals

- Do not enable or implement scheme B.
- Do not repair `MFSceneSystemBackgroundTransition` or retained close in 186.
- Do not add a screenshot, full-screen mask, synthetic Surface, client
  rotation, second Scene, or retry through Direct.
- Do not modify QuickReply, avatar Dock, Barrage, keyboard, Mini dimensions,
  or the fixed white-bar contract.
- Do not broaden UIKit injection scope.

## Route policy

### Underlay kinds

The route classifies the original Workspace underlay as one of:

- `Home`: SpringBoard Home is authoritative; no App identity is stored.
- `Application`: a non-target App is frontmost and its Scene, Handle, and
  client process resolve to one exact identity.
- `Unresolved`: neither authority is proven.

`Application` is admissible only when its exact identity is complete before
the target Workspace request is issued. A target bundle, unresolved owner,
multi-Scene underlay, or incomplete ABI fails closed.

### Cross-aspect rule

For a non-frontmost target with a constrained aspect different from the
current main display aspect:

- exact background target + admissible Home/Application underlay -> warm
  Bootstrap Handoff;
- authoritative zero-Scene target + admissible Home/Application underlay ->
  cold Bootstrap Handoff;
- no admissible Bootstrap identity -> reject;
- never fall back to Direct.

Same-aspect requests keep `DirectSystemScene`. A target that is already the
exact full-screen Workspace owner keeps the exact owner-handoff route.

## Exact underlay snapshot

`MFSmallWindowSessionContext` owns one request-scoped snapshot:

- kind;
- bundle identifier;
- Scene object;
- Scene Handle object;
- client process object;
- resolver diagnostics;
- whether a restore request has been issued.
- a cancellable Workspace issuance gate;
- a sticky competing-owner witness and its bundle.

The snapshot is captured before target Workspace issuance and cleared on
every terminal success, cancellation, superseding request, lock failure, or
open failure. The existing session record's `underlayBundleIdentifier`
remains the user-facing/session contract and is not replaced by a second
persistent source of truth.

## Underlay transaction

The current Home-only demotion logic becomes an underlay handoff slice with
four phases:

1. `Captured`: exact expected underlay stored before target activation.
2. `TargetAcquired`: target floating Presenter and Surface lease target owner
   are live, but target content remains hidden.
3. `RestoreRequested`: request Home through the existing Home API or request
   the exact application bundle through `MFOpenApplicationWithSystemWorkspace`.
4. `UnderlayAuthoritative`: two consecutive samples prove the expected
   underlay and exact target source release; release the lease source and
   allow 184 Surface readiness/Atomic Reveal.

For an application underlay, a sample is authoritative only when:

- frontmost bundle equals the expected underlay bundle;
- the current unique identity equals the captured Scene, Handle, and process;
- target Scene identity remains exact;
- target source owner release is observed by the existing handoff session;
- the Surface lease is still in the current generation.

Home keeps the existing Home authority rules.

## Competing owner and failures

- If the target is frontmost, issue the expected underlay restoration once.
- If the expected underlay is already frontmost, do not issue a duplicate
  request; begin exact sampling.
- If a third App, AppSwitcher, lock screen, or unresolved authority appears,
  preserve that owner and abort the target transaction.
- If Home appears while an application underlay is expected, preserve Home
  and abort; do not force the old App back over a newer user action.
- If underlay identity changes, restore request is rejected, source release
  times out, or any callback generation differs, cancel the target and do not
  enter Direct.
- A queued application-underlay restore must win the same one-shot
  issuance/cancellation race as the target Bootstrap launch. A third App
  front-display event latches a sticky witness and immediately cancels the
  target even if the Coordinator has not been created yet.
- A failed cold target must not be killed by MeiFlow. Only MeiFlow's
  reservation, Presenter, lease, and report state are revoked.

## Components and file ownership

- `MFSmallWindowBootstrapUnderlayPolicy.{h,c}`: pure underlay classification
  and restoration-disposition rules.
- `MFSmallWindowOpenRoutePolicy.{h,c}`: route result only; rejects mandatory
  cross-aspect Bootstrap when neither warm nor cold admission is valid.
- `MFSmallWindowColdBootstrapPolicy.{h,c}`: target cold identity rules; accepts
  an already-classified Home or exact Application underlay.
- `MFSmallWindowSessionContext.{h,m}`: request-scoped exact underlay snapshot.
- `MFSmallWindowService+UnderlayHandoff.inc`: capture, restore request,
  authority polling, source release, abort, and cleanup.
- `MFSmallWindowService+OpenPipeline.inc`: compute cross-aspect requirement,
  invoke underlay capture, and select the route; it no longer owns the
  underlay transaction implementation.
- `MFSmallWindowService+BootstrapHandoff.inc` and
  `MFSmallWindowService+ColdBootstrapHandoff.inc`: continue to own warm/cold
  target acquisition; both hand off to the shared underlay slice.

## Logging contract

Application-underlay runs must include:

- `bootstrap-underlay-captured-v186` with exact underlay tokens;
- `bootstrap-underlay-restore-requested-v186` with route and issued result;
- `bootstrap-underlay-authority-sample-v186` with expected/current bundle,
  identity equality, target release authority, and consecutive count;
- `bootstrap-underlay-authoritative-v186` before source lease release;
- `bootstrap-underlay-unexpected-owner-abort-v186` on a competing owner;
- existing `source-owner-released-v172`, `bootstrap-atomic-reveal-v184`, and
  `bootstrap-handoff-floating-committed-v182` on success.

No application-underlay cross-aspect run may log
`route=direct-system-scene`.

## Automated verification

Pure tests cover:

- Home and exact Application underlays are admissible;
- incomplete Application underlay is not admissible;
- expected underlay already frontmost, target frontmost, competing App, Home,
  and unresolved states produce distinct dispositions;
- cold and warm cross-aspect Application underlays select Bootstrap;
- mandatory cross-aspect requests reject instead of Direct fallback;
- same-aspect and exact current-owner routes are unchanged.

Source/structure tests ensure the shared underlay slice owns restoration and
that the old test requiring another-App cross-aspect Direct is removed.

## Device acceptance

On iPhone16,1 / iOS 17.1.1:

1. Full-screen Douyin -> cold King of Glory Lightweight.
2. Full-screen Douyin -> warm King of Glory Lightweight.
3. Both restore the same exact Douyin Scene as the visible underlay.
4. King of Glory reports `orientation=3 / 852x393`.
5. One Atomic Reveal occurs only after exact underlay authority and source
   release.
6. No Direct route, black Shell, second Scene, or 12-second Surface timeout.
7. Home cold/warm behavior remains the verified 185 behavior.
8. Same-aspect portrait/landscape Direct remains unchanged.
9. Initial Mini uses the same transaction and only changes final geometry.
10. A third App taking foreground aborts the target and remains frontmost.

Static tests and package checks do not satisfy these device conditions.
