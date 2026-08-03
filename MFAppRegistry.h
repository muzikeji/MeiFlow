#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT NSSet<NSString *> *MFMonitoredSectionIdentifiers(void);
FOUNDATION_EXPORT NSString *MFDisplayNameForSectionIdentifier(NSString *sectionIdentifier);
FOUNDATION_EXPORT BOOL MFSectionIdentifierHasVerifiedCapture(NSString *sectionIdentifier);

NS_ASSUME_NONNULL_END
