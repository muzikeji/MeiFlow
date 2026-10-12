#import "MFRootListController.h"
#import <UIKit/UIKit.h>
@class PSSpecifier;
@interface MFRootListController (MFDiagnosticSettings)
- (void)refreshDiagnosticCaptureState;
- (id)diagnosticCaptureValue:(PSSpecifier *)specifier;
- (id)diagnosticCaptureStatus:(PSSpecifier *)specifier;
- (void)setDiagnosticCaptureValue:(id)value specifier:(PSSpecifier *)specifier;
- (void)showDiagnosticReports;
@end
@interface MFDiagnosticReportsController : UITableViewController
@end
