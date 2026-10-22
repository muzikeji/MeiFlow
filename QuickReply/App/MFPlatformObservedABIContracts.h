#import <Foundation/Foundation.h>
#import "../Shared/MFQuickReplyPlatform.h"

// Receiver-free observed ABI metadata for passive diagnostics. This catalog
// does not resolve capabilities, read native values, or issue native calls.
FOUNDATION_EXPORT NSArray<NSDictionary<NSString *, id> *> *
MFPlatformABI189ExpectedContracts(MFQuickReplyPlatform platform);
