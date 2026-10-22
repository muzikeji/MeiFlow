#import "MFPreferences.h"
#import "MFConstants.h"

#include <math.h>
#include <stdatomic.h>

NSString * const MFPreferencesDomain = MF_NS(MF_PREFERENCES_DOMAIN);
NSNotificationName const MFPreferencesDidChangeNotification =
    @"com.xcode.meiflow.preferences.did-change";

static CFStringRef MFPreferencesDomainRef(NSString *domain) {
    return (__bridge CFStringRef)(domain.length > 0 ? domain : MFPreferencesDomain);
}

BOOL MFPreferencesSynchronizeDomain(NSString *domain) {
    return CFPreferencesAppSynchronize(MFPreferencesDomainRef(domain));
}

void MFPreferencesSynchronize(void) {
    CFPreferencesAppSynchronize(MFPreferencesDomainRef(nil));
}

id MFPreferencesCopyValueInDomain(NSString *domain, NSString *key) {
    if (key.length == 0) {
        return nil;
    }
    CFPropertyListRef value = CFPreferencesCopyAppValue((__bridge CFStringRef)key, MFPreferencesDomainRef(domain));
    return value == NULL ? nil : CFBridgingRelease(value);
}

id MFPreferencesCopyValue(NSString *key) {
    return MFPreferencesCopyValueInDomain(nil, key);
}

NSDictionary<NSString *, id> *MFPreferencesCopyAllInDomain(NSString *domain) {
    CFDictionaryRef all = CFPreferencesCopyMultiple(NULL, MFPreferencesDomainRef(domain),
                                                    kCFPreferencesCurrentUser, kCFPreferencesAnyHost);
    return all == NULL ? @{} : CFBridgingRelease(all);
}

BOOL MFPreferencesBool(NSString *key, BOOL defaultValue) {
    id value = MFPreferencesCopyValue(key);
    return [value respondsToSelector:@selector(boolValue)] ? [value boolValue] : defaultValue;
}

double MFPreferencesDouble(NSString *key, double defaultValue) {
    id value = MFPreferencesCopyValue(key);
    return [value respondsToSelector:@selector(doubleValue)] ? [value doubleValue] : defaultValue;
}

void MFPreferencesSetValueInDomain(NSString *domain, NSString *key, id value) {
    if (key.length == 0) {
        return;
    }
    CFPreferencesSetAppValue((__bridge CFStringRef)key, (__bridge CFPropertyListRef)value, MFPreferencesDomainRef(domain));
}

void MFPreferencesSetValue(NSString *key, id value) {
    MFPreferencesSetValueInDomain(nil, key, value);
}

BOOL MFPreferencesSetValuesAndSynchronize(NSDictionary<NSString *, id> *values) {
    if (values.count == 0) {
        return NO;
    }
    CFPreferencesSetMultiple((__bridge CFDictionaryRef)values, NULL, MFPreferencesDomainRef(nil),
                             kCFPreferencesCurrentUser, kCFPreferencesAnyHost);
    return CFPreferencesAppSynchronize(MFPreferencesDomainRef(nil));
}

static dispatch_queue_t MFPreferencesSynchronizeQueue(void) {
    static dispatch_queue_t queue;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        queue = dispatch_queue_create("com.xcode.meiflow.preferences.synchronize", DISPATCH_QUEUE_SERIAL);
    });
    return queue;
}

void MFPreferencesScheduleSynchronize(void) {
    static atomic_int pending;
    int expected = 0;
    if (!atomic_compare_exchange_strong(&pending, &expected, 1)) return;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.05 * NSEC_PER_SEC)),
                   MFPreferencesSynchronizeQueue(), ^{
        atomic_store(&pending, 0);
        CFPreferencesAppSynchronize(MFPreferencesDomainRef(nil));
    });
}

static void MFPreferencesChangedCallback(__unused CFNotificationCenterRef center, __unused void *observer,
                                         __unused CFStringRef name, __unused const void *object,
                                         __unused CFDictionaryRef userInfo) {
    dispatch_async(dispatch_get_main_queue(), ^{
        [NSNotificationCenter.defaultCenter postNotificationName:MFPreferencesDidChangeNotification
                                                          object:nil];
    });
}

void MFPreferencesStartObservingChanges(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), NULL,
                                        MFPreferencesChangedCallback,
                                        CFSTR(MF_PREFERENCES_CHANGED_NOTIFICATION), NULL,
                                        CFNotificationSuspensionBehaviorDeliverImmediately);
    });
}
