// The main dylib's one verbose-logging state (2026-11-25 audit D23): the cached
// value, its reload and its single Darwin observer live here; every other
// unit built with MF_VERBOSE_LOGGING_SHARED_UNIT calls MFVerboseLoggingEnabled().
#define MF_VERBOSE_LOGGING_IMPLEMENTATION 1
#import "MFVerboseLogging.h"

BOOL MFVerboseLoggingEnabled(void) {
    return MFVerboseLoggingEnabledStorage();
}
