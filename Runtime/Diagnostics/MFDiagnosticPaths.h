#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN
FOUNDATION_EXPORT NSString * const MFDiagnosticControlNotification;
FOUNDATION_EXPORT NSString * const MFDiagnosticPortName;
FOUNDATION_EXPORT NSString *MFDiagnosticRootDirectory(void);
FOUNDATION_EXPORT NSString *MFDiagnosticControlPath(void);
FOUNDATION_EXPORT NSString *MFDiagnosticInstalledPath(NSString *path);
FOUNDATION_EXPORT BOOL MFDiagnosticIdentifierIsValid(id value);
FOUNDATION_EXPORT NSDictionary * _Nullable MFDiagnosticReadJSON(NSString *path, NSUInteger limit);
FOUNDATION_EXPORT BOOL MFDiagnosticWriteJSON(NSDictionary *value, NSString *path, BOOL daemonOwned);
FOUNDATION_EXPORT void MFDiagnosticProtectPath(NSString *path, BOOL directory);
FOUNDATION_EXPORT NSDictionary * _Nullable MFDiagnosticFileIdentity(NSString *path, NSError **error);
NS_ASSUME_NONNULL_END
