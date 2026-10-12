#import <Foundation/Foundation.h>
NS_ASSUME_NONNULL_BEGIN
/// Streaming ZIP64 writer, no product file-size quota. Regular local files only.
FOUNDATION_EXPORT BOOL MFDiagnosticCreateArchive(NSArray<NSString *> *files, NSString *destination, NSError **error);
NS_ASSUME_NONNULL_END
