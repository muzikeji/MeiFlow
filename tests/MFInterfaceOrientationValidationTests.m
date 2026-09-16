#import <UIKit/UIKit.h>
#include <limits.h>
#include <stdio.h>
#import "SmallWindow/Geometry/MFSmallWindowInterfaceOrientation.h"

typedef NS_ENUM(NSUInteger, MFMainDisplayOrientationResolutionState) {
    MFMainDisplayOrientationResolutionStateUnresolved = 0,
    MFMainDisplayOrientationResolutionStatePortrait,
    MFMainDisplayOrientationResolutionStateLandscape
};
static NSInteger sample;
static BOOL conflict;
static MFMainDisplayOrientationResolutionState state;
static MFMainDisplayOrientationResolutionState MFResolveMainDisplayOrientation(
    NSDictionary **details
) {
    *details = @{ @"primaryOrientation": @(sample),
                  @"directionalConflict": @(conflict) };
    return state;
}
static BOOL MFSceneSessionIntegerGetter(id object, NSString *selector, NSInteger *value) {
    (void)selector; (void)value;
    return [object boolValue];
}
#include "production.inc"

static NSUInteger failures;
#define CHECK(value) do { if (!(value)) { \
    fprintf(stderr, "FAIL direction=%ld line=%d: %s\n", (long)sample, __LINE__, #value); \
    failures++; } } while (0)

int main(void) {
    @autoreleasepool {
        // Value 4 is LandscapeLeft in UIKit. Rejecting it loses valid native
        // evidence and can bypass cross-orientation presentation admission.
        const NSInteger inputs[] = {1, 2, 3, 4, 0, -1, 5, LONG_MAX, LONG_MIN};
        for (NSUInteger i = 0; i < sizeof(inputs) / sizeof(inputs[0]); i++) {
            sample = inputs[i];
            const BOOL expected = i < 4;
            state = MFMainDisplayOrientationResolutionStateLandscape;
            conflict = NO;
            NSInteger output = -100;
            NSDictionary *details = nil;
            CHECK(MFResolveMainDisplayInterfaceOrientation(&output, &details) == expected);
            CHECK(output == (expected ? sample : 0));
            CHECK([details[@"exactResolved"] boolValue] == expected);
            CHECK([details[@"exactOrientation"] integerValue] == (expected ? sample : 0));
            CHECK(test_currentOrientationResolved(sample, YES, YES) == expected);
            CHECK(test_validContentOrientation(sample, YES, YES) == expected);
            CHECK(test_validContainerOrientation(sample, YES, YES) == expected);
            CHECK(test_existing(sample, YES) == expected);
            CHECK(!test_validContentOrientation(sample, NO, YES));
            CHECK(!test_validContainerOrientation(sample, YES, NO));
            CHECK(!test_existing(sample, NO));
            conflict = YES;
            CHECK(!MFResolveMainDisplayInterfaceOrientation(&output, NULL));
            CHECK(output == 0);
            conflict = NO;
            state = MFMainDisplayOrientationResolutionStateUnresolved;
            CHECK(!MFResolveMainDisplayInterfaceOrientation(NULL, &details));
            CHECK(![details[@"exactResolved"] boolValue]);
        }
        if (failures) return 1;
        puts("MFInterfaceOrientationValidationTests passed (five consumers, four UIKit directions, unavailable/conflict/invalid inputs)");
    }
    return 0;
}
