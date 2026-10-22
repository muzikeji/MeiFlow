#include <assert.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>

#include "../QuickReply/App/MFDouyinInventoryRefreshPolicy.h"

typedef struct {
    const char *identities[8];
    size_t count;
} MFPublishedInventory;

static void MFReplacePublishedInventory(MFPublishedInventory *publication,
                                        const char *const *identities,
                                        size_t count) {
    assert(publication != NULL);
    assert(count <= 8);
    memset(publication, 0, sizeof(*publication));
    for (size_t index = 0; index < count; index += 1) {
        publication->identities[index] = identities[index];
    }
    publication->count = count;
}

static void MFAssertPublishedInventory(
    const MFPublishedInventory *publication,
    const char *const *identities,
    size_t count) {
    assert(publication != NULL);
    assert(publication->count == count);
    for (size_t index = 0; index < count; index += 1) {
        assert(strcmp(publication->identities[index], identities[index]) == 0);
    }
}

static uint64_t MFBeginRequired(MFDouyinInventoryRefreshState *state) {
    uint64_t revision = UINT64_MAX;
    assert(MFDouyinInventoryRefreshTryBegin(state, &revision));
    assert(revision != UINT64_MAX);
    return revision;
}

int main(void) {
    static const char *const initial[] = {"A", "B"};
    static const char *const added[] = {"A", "B", "C"};
    static const char *const partiallyDeleted[] = {"A", "C"};
    static const char *const retryReplacement[] = {"D"};
    static const char *const coalescedReplacement[] = {"E", "F"};

    MFDouyinInventoryRefreshState state =
        MFDouyinInventoryRefreshStateInitial();
    MFPublishedInventory publication = {0};

    // The first full load is pending even before a native update has fired.
    assert(MFDouyinInventoryRefreshHasPendingWork(state));
    uint64_t revision = MFBeginRequired(&state);
    assert(MFDouyinInventoryRefreshCanCommit(state, revision));
    assert(MFDouyinInventoryRefreshFinish(&state, revision, true));
    MFReplacePublishedInventory(&publication, initial, 2);
    MFAssertPublishedInventory(&publication, initial, 2);
    assert(state.hasCommittedFullInventory);
    assert(!MFDouyinInventoryRefreshHasPendingWork(state));

    // Add: keep the last atomic publication while the new full load runs.
    MFDouyinInventoryRefreshRequest(&state);
    revision = MFBeginRequired(&state);
    MFAssertPublishedInventory(&publication, initial, 2);
    assert(MFDouyinInventoryRefreshFinish(&state, revision, true));
    MFReplacePublishedInventory(&publication, added, 3);
    MFAssertPublishedInventory(&publication, added, 3);

    // Partial deletion is also a new full generation, not an upsert-only pass.
    MFDouyinInventoryRefreshRequest(&state);
    revision = MFBeginRequired(&state);
    MFAssertPublishedInventory(&publication, added, 3);
    assert(MFDouyinInventoryRefreshFinish(&state, revision, true));
    MFReplacePublishedInventory(&publication, partiallyDeleted, 2);
    MFAssertPublishedInventory(&publication, partiallyDeleted, 2);

    // A known empty dictionary is authoritative only after a prior full commit.
    MFDouyinInventoryRefreshRequest(&state);
    assert(MFDouyinInventoryRefreshCanCommitAuthoritativeEmpty(state, true));
    assert(MFDouyinInventoryRefreshCommitAuthoritativeEmpty(&state));
    MFReplacePublishedInventory(&publication, NULL, 0);
    assert(publication.count == 0);
    assert(!MFDouyinInventoryRefreshHasPendingWork(state));

    // A failed refresh retains the old publication and remains retryable.
    MFDouyinInventoryRefreshRequest(&state);
    revision = MFBeginRequired(&state);
    assert(!MFDouyinInventoryRefreshFinish(&state, revision, false));
    assert(publication.count == 0);
    assert(MFDouyinInventoryRefreshHasPendingWork(state));
    revision = MFBeginRequired(&state);
    assert(MFDouyinInventoryRefreshFinish(&state, revision, true));
    MFReplacePublishedInventory(&publication, retryReplacement, 1);
    MFAssertPublishedInventory(&publication, retryReplacement, 1);

    // An update arriving in flight makes the old result stale. Only one load
    // remains active, then the coalesced revision starts after it finishes.
    MFDouyinInventoryRefreshRequest(&state);
    uint64_t staleRevision = MFBeginRequired(&state);
    uint64_t overlappingRevision = UINT64_MAX;
    assert(!MFDouyinInventoryRefreshTryBegin(
        &state, &overlappingRevision));
    MFDouyinInventoryRefreshRequest(&state);
    assert(!MFDouyinInventoryRefreshCanCommit(state, staleRevision));
    assert(!MFDouyinInventoryRefreshFinish(&state, staleRevision, true));
    MFAssertPublishedInventory(&publication, retryReplacement, 1);
    uint64_t currentRevision = MFBeginRequired(&state);
    assert(currentRevision != staleRevision);

    // A callback from the previous generation cannot cancel or commit the
    // current generation.
    assert(!MFDouyinInventoryRefreshFinish(&state, staleRevision, true));
    assert(MFDouyinInventoryRefreshCanCommit(state, currentRevision));
    assert(MFDouyinInventoryRefreshFinish(&state, currentRevision, true));
    MFReplacePublishedInventory(&publication, coalescedReplacement, 2);
    MFAssertPublishedInventory(&publication, coalescedReplacement, 2);
    assert(!MFDouyinInventoryRefreshHasPendingWork(state));

    // Empty cannot become authoritative during first-load/never-ready state.
    MFDouyinInventoryRefreshState neverReady =
        MFDouyinInventoryRefreshStateInitial();
    assert(!MFDouyinInventoryRefreshCanCommitAuthoritativeEmpty(
        neverReady, true));

    puts("MFDouyinInventoryRefreshPolicyTests passed");
    return 0;
}
