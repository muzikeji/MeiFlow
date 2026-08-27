#define MF_SMALL_WINDOW_TASK_BRIDGE_POLICY_ONLY 1
#import "../SmallWindow/Scene/MFSceneTaskLifecycleBridge.h"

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
            MFSceneTaskPolicyAllowsTaskExistenceMutation(
                MFSceneTaskPersistencePolicySnapshotOnly));
        MF_ASSERT_FALSE(
            MFSceneTaskPolicyAllowsSwitcherOrderMutation(
                MFSceneTaskPersistencePolicySnapshotOnly));

        MF_ASSERT_TRUE(
            MFSceneTaskPolicyAllowsTaskExistenceMutation(
                MFSceneTaskPersistencePolicyEnsureSwitcherTaskExists));
        MF_ASSERT_FALSE(
            MFSceneTaskPolicyAllowsSwitcherOrderMutation(
                MFSceneTaskPersistencePolicyEnsureSwitcherTaskExists));

        MF_ASSERT_TRUE(
            MFSceneTaskPolicyAllowsTaskExistenceMutation(
                MFSceneTaskPersistencePolicyExplicitSwitcherOrder));
        MF_ASSERT_TRUE(
            MFSceneTaskPolicyAllowsSwitcherOrderMutation(
                MFSceneTaskPersistencePolicyExplicitSwitcherOrder));

        MFSceneTaskPersistencePolicy invalidPolicy =
            (MFSceneTaskPersistencePolicy)NSUIntegerMax;
        MF_ASSERT_FALSE(
            MFSceneTaskPolicyAllowsTaskExistenceMutation(invalidPolicy));
        MF_ASSERT_FALSE(
            MFSceneTaskPolicyAllowsSwitcherOrderMutation(invalidPolicy));
    }

    if (failures != 0) {
        return 1;
    }
    puts("MFSceneTaskLifecycleBridgePolicyTests: PASS");
    return 0;
}
