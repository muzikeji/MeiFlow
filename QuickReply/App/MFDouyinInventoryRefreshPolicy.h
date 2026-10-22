#ifndef MF_DOUYIN_INVENTORY_REFRESH_POLICY_H
#define MF_DOUYIN_INVENTORY_REFRESH_POLICY_H

#include <stdbool.h>
#include <stdint.h>

typedef struct {
    uint64_t requestedRevision;
    uint64_t committedRevision;
    uint64_t activeRevision;
    bool hasCommittedFullInventory;
    bool loadActive;
} MFDouyinInventoryRefreshState;

MFDouyinInventoryRefreshState MFDouyinInventoryRefreshStateInitial(void);

void MFDouyinInventoryRefreshRequest(
    MFDouyinInventoryRefreshState *state);

bool MFDouyinInventoryRefreshHasPendingWork(
    MFDouyinInventoryRefreshState state);

bool MFDouyinInventoryRefreshTryBegin(
    MFDouyinInventoryRefreshState *state,
    uint64_t *revisionOut);

bool MFDouyinInventoryRefreshCanCommit(
    MFDouyinInventoryRefreshState state,
    uint64_t revision);

bool MFDouyinInventoryRefreshFinish(
    MFDouyinInventoryRefreshState *state,
    uint64_t revision,
    bool loadSucceeded);

bool MFDouyinInventoryRefreshCanCommitAuthoritativeEmpty(
    MFDouyinInventoryRefreshState state,
    bool dictionaryKnownEmpty);

bool MFDouyinInventoryRefreshCommitAuthoritativeEmpty(
    MFDouyinInventoryRefreshState *state);

#endif
