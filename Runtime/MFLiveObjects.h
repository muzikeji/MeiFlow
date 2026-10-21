#pragma once
#import <Foundation/Foundation.h>

// Per-class live-instance counters for the SpringBoard objects that live for
// one small window (B25), plus weak references to the system objects MeiFlow
// obtains per window. An instrumented class bumps its counter in
// allocWithZone: and dealloc through MF_LIVE_OBJECTS_TRACK; the root report
// and the after-close log read the counts, so an instance that outlives its
// window shows up by class name. Diagnostic only: no behavior depends on these
// numbers.
//
// The implementation is MFLiveObjects.m, linked once into the main dylib
// (audit D21: the header used to carry weak definitions into 20 translation
// units). Counting follows the DiagnosticsVerboseLogging preference: while it
// is off, allocations and system objects are not recorded and the tables stay
// empty; a dealloc always decrements, so a count never outlives its object.
// An offline test that compiles an instrumented class links MFLiveObjects.m
// too; one that asserts on the counts compiles it with
// -DMF_LIVE_OBJECTS_TESTING=1, which records regardless of the preference.
NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT void MFLiveObjectAdjust(Class cls, NSInteger delta);
// Class name -> live count; classes at zero are omitted. Property-list safe.
FOUNDATION_EXPORT NSDictionary<NSString *, NSNumber *> *MFLiveObjectCounts(void);
// "ClassA=2 ClassB=1" sorted by name, or "none".
FOUNDATION_EXPORT NSString *MFLiveObjectsSummary(void);

// Weak reference to a system object obtained for one window (scene view
// controller and its views, placeholder content, presenter and host view,
// suspend snapshot, replica and still views). A reference that is still
// non-nil after the window closed names the object the system (or a MeiFlow
// owner without dealloc counting) keeps alive. Dead entries are pruned on
// every read; the table holds at most 512 entries.
FOUNDATION_EXPORT void MFLiveSystemObjectTrack(id _Nullable object, NSString *role);
// "role:Class" -> number of tracked objects still alive. Property-list safe.
FOUNDATION_EXPORT NSDictionary<NSString *, NSNumber *> *MFLiveSystemObjectCounts(void);
// One line per alive tracked view: "role:Class window=W chain=A>B>C"; other
// objects: "role:Class". Capped at 64 lines.
FOUNDATION_EXPORT NSArray<NSString *> *MFLiveSystemObjectDetails(void);
// "role:Class=2 role:Class=1" sorted, or "none".
FOUNDATION_EXPORT NSString *MFLiveSystemObjectsSummary(void);

#define MF_LIVE_OBJECTS_TRACK(ClassName) \
    + (instancetype)allocWithZone:(struct _NSZone *)zone { \
        MFLiveObjectAdjust(self, 1); \
        return [super allocWithZone:zone]; \
    } \
    - (void)dealloc { \
        MFLiveObjectAdjust([self class], -1); \
    }

NS_ASSUME_NONNULL_END
