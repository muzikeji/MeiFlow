#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT NSSet<NSString *> *NBMonitoredSectionIdentifiers(void);
FOUNDATION_EXPORT NSString *NBDisplayNameForSectionIdentifier(NSString *sectionIdentifier);
FOUNDATION_EXPORT BOOL NBSectionIdentifierHasVerifiedCapture(NSString *sectionIdentifier);

NS_ASSUME_NONNULL_END
