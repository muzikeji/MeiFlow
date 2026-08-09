#define MF_SMALL_WINDOW_TASK_BRIDGE_POLICY_ONLY 1
#import "../SmallWindow/MFSmallWindowTaskBridge.h"

#include <stdio.h>

static int failures;

#define MF_ASSERT_TRUE(expression) do {                                      \
    if (!(expression)) {                                                     \
        fprintf(stderr, "FAIL %s:%d: %s\n", __FILE__, __LINE__,            \
                #expression);                                                \
        failures += 1;                                                       \
    }                                                                        \
} while (0)

#define MF_ASSERT_FALSE(expression) MF_ASSERT_TRUE(!(expression))

int main(void) {
    @autoreleasepool {
        MF_ASSERT_FALSE(
            MFSmallWindowTaskPolicyAllowsTaskExistenceMutation(
                MFSmallWindowTaskPersistencePolicySnapshotOnly));
        MF_ASSERT_FALSE(
            MFSmallWindowTaskPolicyAllowsSwitcherOrderMutation(
                MFSmallWindowTaskPersistencePolicySnapshotOnly));

        MF_ASSERT_TRUE(
            MFSmallWindowTaskPolicyAllowsTaskExistenceMutation(
                MFSmallWindowTaskPersistencePolicyEnsureSwitcherTaskExists));
        MF_ASSERT_FALSE(
            MFSmallWindowTaskPolicyAllowsSwitcherOrderMutation(
                MFSmallWindowTaskPersistencePolicyEnsureSwitcherTaskExists));

        MF_ASSERT_TRUE(
            MFSmallWindowTaskPolicyAllowsTaskExistenceMutation(
                MFSmallWindowTaskPersistencePolicyExplicitSwitcherOrder));
        MF_ASSERT_TRUE(
            MFSmallWindowTaskPolicyAllowsSwitcherOrderMutation(
                MFSmallWindowTaskPersistencePolicyExplicitSwitcherOrder));

        MFSmallWindowTaskPersistencePolicy invalidPolicy =
            (MFSmallWindowTaskPersistencePolicy)NSUIntegerMax;
        MF_ASSERT_FALSE(
            MFSmallWindowTaskPolicyAllowsTaskExistenceMutation(invalidPolicy));
        MF_ASSERT_FALSE(
            MFSmallWindowTaskPolicyAllowsSwitcherOrderMutation(invalidPolicy));
    }

    if (failures != 0) {
        return 1;
    }
    puts("MFSmallWindowTaskBridgePolicyTests: PASS");
    return 0;
}
