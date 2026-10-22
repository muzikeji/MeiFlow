#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

// The one CFPreferences access on the SpringBoard side (audit D18,
// 2026-10-22). Reads do not synchronize by themselves: callers that need the
// latest value from cfprefsd call MFPreferencesSynchronize first, as the
// small-window wrappers, the barrage cache and the App client flags did
// before. Writes go to the domain at once and are flushed either in the
// caller's batch or by the coalesced off-main synchronize. The change notice
// from the settings page (com.xcode.meiflow/preferences.changed) is observed
// once and re-posted as MFPreferencesDidChangeNotification on the main thread.
// Sandboxed Apps cannot read the domain and keep reading SpringBoard's App
// client flags; the settings App and the diagnostics service are separate
// processes with their own readers.
FOUNDATION_EXPORT NSString * const MFPreferencesDomain;
FOUNDATION_EXPORT NSNotificationName const MFPreferencesDidChangeNotification;

FOUNDATION_EXPORT void MFPreferencesStartObservingChanges(void);   // idempotent; one Darwin observer
FOUNDATION_EXPORT BOOL MFPreferencesSynchronizeDomain(NSString * _Nullable domain);
FOUNDATION_EXPORT void MFPreferencesSynchronize(void);
FOUNDATION_EXPORT id _Nullable MFPreferencesCopyValueInDomain(NSString * _Nullable domain, NSString *key);
FOUNDATION_EXPORT id _Nullable MFPreferencesCopyValue(NSString *key);
FOUNDATION_EXPORT NSDictionary<NSString *, id> *MFPreferencesCopyAllInDomain(NSString * _Nullable domain);
FOUNDATION_EXPORT BOOL MFPreferencesBool(NSString *key, BOOL defaultValue);
FOUNDATION_EXPORT double MFPreferencesDouble(NSString *key, double defaultValue);
FOUNDATION_EXPORT void MFPreferencesSetValueInDomain(NSString * _Nullable domain, NSString *key, id _Nullable value);
FOUNDATION_EXPORT void MFPreferencesSetValue(NSString *key, id _Nullable value);
// Writes several keys and synchronizes at once (a placement and its migration marker).
FOUNDATION_EXPORT BOOL MFPreferencesSetValuesAndSynchronize(NSDictionary<NSString *, id> *values);
// A synchronize is a round trip to cfprefsd and a plist write (10-20 ms on
// SpringBoard's main thread). Writes coalesce into one synchronize shortly
// after, off the main thread; the in-process value is current at once.
FOUNDATION_EXPORT void MFPreferencesScheduleSynchronize(void);

NS_ASSUME_NONNULL_END
