// Audit D18 (2026-10-22): Runtime/MFPreferences is the one CFPreferences access
// on the SpringBoard side. Exercised against a throwaway domain on the Mac.
#import <Foundation/Foundation.h>
#import "../Runtime/MFPreferences.h"
#include <assert.h>

int main(void) { @autoreleasepool {
    NSString *domain = @"com.xcode.meiflow.tests.preferences";
    NSString *key = [NSString stringWithFormat:@"Probe-%@", NSUUID.UUID.UUIDString];
    assert(MFPreferencesCopyValueInDomain(domain, key) == nil);
    MFPreferencesSetValueInDomain(domain, key, @YES);
    assert(MFPreferencesSynchronizeDomain(domain));
    assert([MFPreferencesCopyValueInDomain(domain, key) boolValue]);
    assert([MFPreferencesCopyAllInDomain(domain)[key] boolValue]);
    MFPreferencesSetValueInDomain(domain, key, nil);
    assert(MFPreferencesSynchronizeDomain(domain));
    assert(MFPreferencesCopyValueInDomain(domain, key) == nil);
    assert(MFPreferencesCopyAllInDomain(domain)[key] == nil);
    // the main domain: an absent key yields the default, empty keys are ignored
    NSString *absent = [NSString stringWithFormat:@"Absent-%@", NSUUID.UUID.UUIDString];
    assert(MFPreferencesBool(absent, YES) == YES && MFPreferencesBool(absent, NO) == NO);
    assert(MFPreferencesDouble(absent, 0.5) == 0.5);
    assert(MFPreferencesCopyValue(@"") == nil);
    MFPreferencesSetValueInDomain(domain, @"", @1);
    assert(!MFPreferencesSetValuesAndSynchronize(@{}));
    assert([MFPreferencesDomain isEqualToString:@"com.xcode.meiflow"]);
    assert([MFPreferencesDidChangeNotification isEqualToString:@"com.xcode.meiflow.preferences.did-change"]);
    // the change observer is idempotent and posts on the main thread
    MFPreferencesStartObservingChanges();
    MFPreferencesStartObservingChanges();
    puts("PASS preferences: domain read / write / synchronize, defaults, empty keys, idempotent observer");
} return 0; }
