#include "MFDouyinInventoryRefreshPolicy.h"

#include <limits.h>
#include <stddef.h>

MFDouyinInventoryRefreshState MFDouyinInventoryRefreshStateInitial(void) {
    MFDouyinInventoryRefreshState state = {0};
    return state;
}

void MFDouyinInventoryRefreshRequest(
    MFDouyinInventoryRefreshState *state) {
    if (state == NULL) {
        return;
    }
    state->requestedRevision = state->requestedRevision == UINT64_MAX ?
        1 : state->requestedRevision + 1;
    if (state->requestedRevision == state->committedRevision) {
        state->requestedRevision += 1;
    }
}

bool MFDouyinInventoryRefreshHasPendingWork(
    MFDouyinInventoryRefreshState state) {
    return !state.hasCommittedFullInventory ||
        state.requestedRevision != state.committedRevision;
}

bool MFDouyinInventoryRefreshTryBegin(
    MFDouyinInventoryRefreshState *state,
    uint64_t *revisionOut) {
    if (state == NULL || revisionOut == NULL || state->loadActive ||
        !MFDouyinInventoryRefreshHasPendingWork(*state)) {
        return false;
    }
    state->activeRevision = state->requestedRevision;
    state->loadActive = true;
    *revisionOut = state->activeRevision;
    return true;
}

bool MFDouyinInventoryRefreshCanCommit(
    MFDouyinInventoryRefreshState state,
    uint64_t revision) {
    return state.loadActive && state.activeRevision == revision &&
        state.requestedRevision == revision;
}

bool MFDouyinInventoryRefreshFinish(
    MFDouyinInventoryRefreshState *state,
    uint64_t revision,
    bool loadSucceeded) {
    if (state == NULL || !state->loadActive ||
        state->activeRevision != revision) {
        return false;
    }
    bool committed = loadSucceeded &&
        MFDouyinInventoryRefreshCanCommit(*state, revision);
    state->loadActive = false;
    state->activeRevision = 0;
    if (committed) {
        state->hasCommittedFullInventory = true;
        state->committedRevision = revision;
    }
    return committed;
}

bool MFDouyinInventoryRefreshCanCommitAuthoritativeEmpty(
    MFDouyinInventoryRefreshState state,
    bool dictionaryKnownEmpty) {
    return dictionaryKnownEmpty && state.hasCommittedFullInventory &&
        !state.loadActive &&
        MFDouyinInventoryRefreshHasPendingWork(state);
}

bool MFDouyinInventoryRefreshCommitAuthoritativeEmpty(
    MFDouyinInventoryRefreshState *state) {
    if (state == NULL ||
        !MFDouyinInventoryRefreshCanCommitAuthoritativeEmpty(*state, true)) {
        return false;
    }
    state->committedRevision = state->requestedRevision;
    state->activeRevision = 0;
    state->loadActive = false;
    return true;
}
