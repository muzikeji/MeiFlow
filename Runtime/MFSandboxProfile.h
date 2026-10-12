#ifndef MF_SANDBOX_PROFILE_H
#define MF_SANDBOX_PROFILE_H

#import <Foundation/Foundation.h>
#include <dlfcn.h>

// Shared libSandy loader for every MeiFlow client that needs a mach-lookup
// exception (global IPC, platform QuickReply ports, Settings preview and
// diagnostics clients).
//
// Header-only on purpose: each translation unit keeps the exact link set it
// had before, and tests that substitute dlopen/dlsym before including a
// production .m keep working.
//
// This helper performs only the load + apply step. Callers keep their own
// applied / in-flight state and must call it outside any of their state locks:
// dyld and libSandy may run constructors or re-enter injected code.

typedef struct {
    BOOL libraryLoaded;
    BOOL symbolPresent;
    int result;
} MFSandboxProfileAttempt;

typedef int (*MFSandboxApplyProfileFunction)(const char *profileName);

// Candidate libsandy locations, most specific first:
//   1. <jbroot>/usr/lib when this image lives under <jbroot>/Library/PreferenceBundles/
//   2. two directories above this image (RootHide <jbroot>/usr/lib/TweakInject/x.dylib)
//   3. rootless /var/jb/usr/lib
//   4. /usr/lib
static inline NSArray<NSString *> *MFSandboxLibraryCandidatePaths(void) {
    NSMutableArray<NSString *> *paths = [NSMutableArray array];
    Dl_info info = {0};
    if (dladdr((const void *)&MFSandboxLibraryCandidatePaths, &info) != 0 &&
        info.dli_fname != NULL) {
        NSString *imagePath = [NSString stringWithUTF8String:info.dli_fname];
        NSRange preferences =
            [imagePath rangeOfString:@"/Library/PreferenceBundles/"];
        if (preferences.location != NSNotFound) {
            NSString *root = [imagePath substringToIndex:preferences.location];
            [paths addObject:
                [root stringByAppendingPathComponent:@"usr/lib/libsandy.dylib"]];
        }
        NSString *twoLevelsUp = [[imagePath stringByDeletingLastPathComponent]
            stringByDeletingLastPathComponent];
        [paths addObject:
            [twoLevelsUp stringByAppendingPathComponent:@"libsandy.dylib"]];
    }
    for (NSString *fallback in @[@"/var/jb/usr/lib/libsandy.dylib",
                                 @"/usr/lib/libsandy.dylib"]) {
        if (![paths containsObject:fallback]) [paths addObject:fallback];
    }
    return paths;
}

// Loads libsandy (dlopen of an already-loaded image only bumps its refcount)
// and applies `profileName`. Returns YES only when libSandy_applyProfile
// returned 0. `attempt` (optional) receives the loader facts for logging.
static inline BOOL MFSandboxApplyProfile(const char *profileName,
                                         MFSandboxProfileAttempt *attempt) {
    MFSandboxProfileAttempt local = {NO, NO, -1};
    void *handle = NULL;
    if (profileName != NULL && profileName[0] != '\0') {
        for (NSString *path in MFSandboxLibraryCandidatePaths()) {
            handle = dlopen(path.fileSystemRepresentation, RTLD_NOW | RTLD_LOCAL);
            if (handle != NULL) break;
        }
    }
    MFSandboxApplyProfileFunction apply = handle == NULL ? NULL :
        (MFSandboxApplyProfileFunction)dlsym(handle, "libSandy_applyProfile");
    local.libraryLoaded = handle != NULL;
    local.symbolPresent = apply != NULL;
    local.result = apply == NULL ? -1 : apply(profileName);
    if (attempt != NULL) *attempt = local;
    return apply != NULL && local.result == 0;
}

#endif
