# Dock inventory implementation result — 2026-09-05

Scope: Task 3 in `2026-09-05-business-contracts.md`, plus the root-approved exact-request transport cancellation bridge needed by SmallWindow supersession. All work was performed in `/private/tmp/meiflow-business-20260905-xq0pfaej`; this implementer did not edit the original checkout, Makefile, global docs or `tests/run.sh`, and did not commit.

## Revalidation and behavior

The former 4096 check bounded the lifetime count of native keys and server record IDs. A new test against the original implementations failed at replacement 4097 despite every current inventory containing one item. Client registry replacement now atomically retains only the complete current native membership. IDs for retained keys remain stable; a removed and later reappearing key receives a new client record ID. The server retains opaque handles only for the accepted current display inventory, replacing the catalog rather than accumulating history. Reappearing removed records receive new handles. Existing same-revision/content replay remains idempotent; divergent replay and stale revisions reject without changing accepted state.

Native membership, ready display assets, and activation capability remain separate:

| Evidence | Publication | Mapping and local capability effect |
| --- | --- | --- |
| Complete nonzero WeChat enumeration, every exact row structurally hidden/folded | Available, empty items | Retire current native/display mappings; preferences unchanged |
| Complete nonzero QQ enumeration, every row successfully typed and structurally excluded | Available, empty items | Retire current native/display mappings; preferences unchanged |
| Raw count zero, failed read, malformed or duplicate identity, incomplete enumeration | Unavailable, empty items | Hide exported Dock, preserve last valid internal mappings/preferences, clear local activation dictionaries |
| Complete native membership with some avatars ready | Available, ready subset | Keep the ready items; client registry retains the full validated native membership |
| Complete nonempty native membership with no ready avatar | Unavailable, empty items | Do not claim native membership is empty; retain native IDs and hide stale display |

Raw zero still has no evidence distinguishing an empty list from an unready private manager. No new private readiness selector, account boundary or fallback identity was introduced. Malformed metadata cannot authorize destructive pruning. QQ validates every identity/duplicate/pseudonym before replacing the registry or deleting sessions. WeChat validates a complete values batch before committing registry changes and accepts a separate complete native-key membership when ready assets form only a subset.

For a partial ready display, an item that remains visible preserves its client ID and opaque handle. A native-current item omitted from the display while its avatar is unavailable retains its client ID; because the server catalog represents the current display, the item gets a new opaque handle when it reappears. A wholly unavailable publication preserves the previous server catalog, so restoring the same valid records preserves their handles. No additional native-membership field was added to the wire protocol.

## Wire and callback contract

The existing live-v2 message shape, operation, endpoint and profile remain unchanged. The existing strict Boolean `rebindComplete` now distinguishes available (`YES`) from unavailable (`NO`). Unavailable requires exactly an empty items array. New `inventoryAvailable:` overloads on State and PlatformTransport carry this distinction; existing API wrappers imply available. Unavailability participates in revision/replay validation, exports `rebindComplete=NO/items=[]`, and rejects current-handle lookup and selection. Higher complete revisions can restore display; older successful publication replies cannot revive invalidated local contact/session dictionaries.

WeChat tracks an inventory epoch across in-flight/pending publication and selection callbacks. QQ uses its native inventory revision and publication revision. Both clear local activation handle lookup before invalidation and require the current publication before installing returned mappings.

Actual server-handler testing found another necessary boundary: before this change, a pending activation could return a positive ACK after the server had accepted an unavailable inventory. On a changed live inventory, an unissued command whose target is no longer actionable now completes as failure. If the command was already fetched by the App, the server keeps its busy ownership until ACK/TTL, marks it invalidated, stops exporting it for another fetch, and converts a later positive ACK to `inventory-unavailable` failure. This does not claim to undo native work that may already have started.

## Exact cancellation API for the window owner

`+[MFPlatformQuickReplyTransport cancelPendingRequestForBundleIdentifier:requestIdentifier:]` is main-thread only and requires the exact pending request ID. Wrong IDs leave state unchanged. Read-only notification lookup remains cancellable even after fetch, so a late lookup reply cannot become an activation command. Activation can be cancelled only before the first fetch; a dispatched activation returns `NO` and remains serialized through ACK/TTL. Successful cancellation completes with `acknowledged=NO`, `success=NO`, reason `superseded-before-dispatch`. No cancellation wire operation was added.

The signature and ownership boundary were delivered to the SmallWindow implementer. Caller integration is owned by that implementer/root.

## Source entrypoints

- `QuickReply/MFQuickReplyLiveDisplayState.[hm]`: atomic registry replacement, bounded current server handles, available/unavailable and replay state.
- `QuickReply/MFWeChatLiveDisplayItemBuilder.[hm]`: complete membership and ready-value batch validation.
- `QuickReply/MFWeChatSessionInventoryProbe.m`: real enumeration/structural visibility admission and invalidation.
- `QuickReply/MFWeChatLiveDisplayProducer.[hm]`: separate asset projection, pending publication and selection epochs, local capability invalidation.
- `QuickReply/MFQQQuickReplyAdapter+Inventory.inc`: complete QQ identity projection before replacement; malformed/zero read invalidation.
- `QuickReply/MFPlatformQuickReplyRuntime.m`: QQ availability publication and local mapping completion guards only; root's other implementer independently extracted ABI/helper bodies.
- `QuickReply/MFPlatformQuickReplyTransport.[hm]`: strict availability transport, invalidated pending activation result, exact cancellation before dispatch.

## Tests and evidence

All commands below completed with exit 0 in the final focused run on 2026-09-05. Root owns official full-suite/build integration.

| Command | Evidence |
| --- | --- |
| `sh tests/run_quick_reply_live_mapping_lifecycle.sh` | Actual State and builder; 4100 sequential one-item replacements each; current catalog count, retired ID/handle safety, replay, malformed batch preservation, availability, and partial asset projection |
| `sh tests/run_quick_reply_transport_boundary.sh` | Actual server handlers, strict request validation; unavailable vs clear, old positive ACK safety, wrong-ID cancellation, unissued activation cancellation, dispatched activation serialization, fetched lookup cancellation and late reply rejection |
| `sh tests/run_live_inventory_completeness.sh` | Exact WeChat production admission block; complete all-hidden passes, raw-zero/partial/nil/failed visibility/missing identity reject |
| `sh tests/run_live_inventory_publication_epoch.sh` | Exact WeChat publication completion; late epoch cannot restore contacts, current epoch installs them |
| `sh tests/run_qq_live_inventory_projection.sh` | Exact QQ production admission/pruning block with actual registry, native-key and HMAC implementations; malformed/duplicate/zero preserve registry, complete excluded projection clears |
| `sh tests/run_wechat_live_asset_projection.sh` | Exact producer asset decision with actual builder; one missing avatar retains ready item, all missing invalidates display without erasing native membership, true empty remains valid |
| `sh tests/run_wechat_live_display_item_builder.sh` | Existing builder valid ordering, stable current ID, nickname/unread/schema test |
| `git diff --check` | No whitespace errors |

The first root iOS build found the two new QQ availability properties declared on `MFPlatformQuickReplySession` instead of the `MFPlatformQuickReplyRuntime` extension. This was an insertion-location error in this task, not a loss caused by the independent helper extraction. Both declarations were moved to the Runtime owner; the QQ projection runner now checks declaration ownership. Subsequent `xcrun --sdk iphoneos clang -fobjc-arc -fblocks -fsyntax-only -arch arm64e -miphoneos-version-min=17.1 -Wall -Wextra` checks completed without diagnostics for Runtime (including its Inventory slice), WeChat producer/builder/inventory, State and PlatformTransport. These syntax checks are separate from the root's real package build.

Red evidence observed before the corresponding implementation: server/builder replacement 4097 failed; missing availability contract failed; the real handler rejected unavailable publication; all-hidden native enumeration was rejected; the real handler accepted success after unavailable; the exact cancellation API was absent. The new epoch regression also fails against `MF_LIVE_EPOCH_BASELINE=HEAD` with a stale callback restoring contact capability. The asset regression fails against `MF_LIVE_ASSET_BASELINE=HEAD` because all unavailable avatars were interpreted as authoritative empty.

The tests run Foundation/C and extracted production blocks on macOS. They do not exercise private framework ABI, actual QQ/WeChat native enumeration, UIKit rendering, libSandy, device navigation, or device notification timing. The complete device acceptance remains pending after the root builds the candidate.

## Final cross-review corrections

Independent review exposed a client ordering regression: the successful publication attempt resumed notification lookup before enqueueing the producer completion, so the main-queue lookup could read the deliberately cleared identity table before the producer installed the newly accepted records. `MFPlatformClientPublishLiveDisplayAttempt` now enqueues producer completion on main first, then performs the existing direct fetch. That fetch only enqueues its handler on main. Darwin fetches received during the synchronous publication IPC are queued behind the same serial client attempt, so they also enqueue their main handlers after the completion. Existing readiness Boolean validation, session handling, direct-fetch conditions and completion ownership remain unchanged.

`tests/MFLivePublicationLookupOrderingTests.sh` extracts the entire actual publication attempt and actual WeChat completion, runs real main/client queues, and spies only IPC/fetch boundaries. The pre-fix run failed with exit 134 because lookup ran before its single completion. Direct, queued Darwin, both triggers, false readiness, malformed readiness and stale producer epoch all pass after the ordering change. The original reviewer independently reran these six cases and concurred.

Root review also identified a stale dedup cache sequence: a confirmed unavailable R0, available R1 accepted by the server but rejected locally as an old epoch, then pending unavailable R2 could be skipped against the old R0 cache. Both producers now invalidate dedup eligibility when submitting a flight and restore it only when the current successful completion installs its mappings. WeChat uses `lastPublicationConfirmed`; QQ reuses `liveDisplayHasCompletedPublication`. Enhanced `run_live_inventory_publication_epoch.sh` and new `run_qq_live_publication_epoch.sh` execute the actual submission, completion and unchanged gate together. Both failed the R0/R1/R2 sequence before correction and now pass; they also preserve normal unchanged-success dedup and prevent an uncertain/failed flight from trusting the old server-state cache.

After both corrections, the real server transport boundary suite and iOS arm64e syntax checks for Runtime, Producer and Transport passed without diagnostics, and `git diff --check` passed. Root must rerun the official full suite and package build because these final production corrections postdate the preceding successful package build.
