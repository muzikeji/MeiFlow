#import "MFSmallWindowPreferences.h"
#import "../../Runtime/MFPreferences.h"
#import "../Geometry/MFSmallWindowPresentationMetrics.h"
#include <math.h>

static id MFSmallWindowPreferenceValue(NSString *key) {
    return MFPreferencesCopyValue(key);
}

void MFSmallWindowSynchronizePreferences(void) {
    MFPreferencesSynchronize();
}

BOOL MFSmallWindowPreferenceBool(NSString *key, BOOL defaultValue) {
    id value = MFSmallWindowPreferenceValue(key);
    return [value respondsToSelector:@selector(boolValue)]
        ? [value boolValue]
        : defaultValue;
}

CGFloat MFSmallWindowPreferenceCGFloat(NSString *key, CGFloat defaultValue) {
    id value = MFSmallWindowPreferenceValue(key);
    return [value respondsToSelector:@selector(doubleValue)]
        ? (CGFloat)[value doubleValue]
        : defaultValue;
}

void MFSetSmallWindowPreferenceCGFloat(NSString *key, CGFloat value) {
    if (key.length == 0 || !isfinite(value)) {
        return;
    }
    // Opening re-persists the geometry it just loaded: an unchanged value is
    // no write at all.
    id current = MFSmallWindowPreferenceValue(key);
    if ([current respondsToSelector:@selector(doubleValue)] && fabs([current doubleValue] - value) < 1e-9) {
        return;
    }
    MFPreferencesSetValue(key, @(value));
    MFPreferencesScheduleSynchronize();
}

NSString *MFSmallWindowGlobalGeometryPreferenceKey(NSString *component) {
    if (component.length == 0) {
        return @"";
    }
    return [NSString stringWithFormat:@"SmallWindowGeometry.Global.%@",
                                      component];
}

CGFloat MFSmallWindowGlobalGeometryPreferenceCGFloat(
    NSString *component,
    NSString *legacyBundleIdentifier,
    CGFloat defaultValue
) {
    if ([component isEqualToString:@"Scale"]) defaultValue = MF_SMALL_WINDOW_DEFAULT_SCALE;
    else if ([component isEqualToString:@"CenterXRatio"]) defaultValue = MF_SMALL_WINDOW_DEFAULT_CENTER_X_RATIO;
    else if ([component isEqualToString:@"CenterYRatio"]) defaultValue = MF_SMALL_WINDOW_DEFAULT_CENTER_Y_RATIO;
    NSString *globalKey =
        MFSmallWindowGlobalGeometryPreferenceKey(component);
    id globalValue = MFSmallWindowPreferenceValue(globalKey);
    if ([globalValue respondsToSelector:@selector(doubleValue)]) {
        return (CGFloat)[globalValue doubleValue];
    }
    if (legacyBundleIdentifier.length == 0 || component.length == 0) {
        return defaultValue;
    }
    NSString *legacyKey = [NSString stringWithFormat:
        @"SmallWindowGeometry.%@.%@",
        legacyBundleIdentifier,
        component];
    return MFSmallWindowPreferenceCGFloat(legacyKey, defaultValue);
}

void MFSetSmallWindowGlobalGeometryPreferenceCGFloat(NSString *component,
                                                       CGFloat value) {
    MFSetSmallWindowPreferenceCGFloat(
        MFSmallWindowGlobalGeometryPreferenceKey(component), value);
}

BOOL MFSetSmallWindowGlobalGeometryPreferenceValues(NSDictionary<NSString *, NSNumber *> *values) {
    if (![NSThread isMainThread] || values.count == 0) return NO;
    NSMutableDictionary *batch = [NSMutableDictionary dictionaryWithCapacity:values.count];
    for (NSString *component in values) {
        NSNumber *value = values[component];
        if (![component isKindOfClass:NSString.class] || component.length == 0 ||
            ![value isKindOfClass:NSNumber.class] || !isfinite(value.doubleValue)) return NO;
        batch[MFSmallWindowGlobalGeometryPreferenceKey(component)] = value;
    }
    return MFPreferencesSetValuesAndSynchronize(batch);
}

