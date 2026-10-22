#import "MFRootListController.h"
#import <UIKit/UIKit.h>
@class PSSpecifier;
@interface MFRootListController (MFDiagnosticSettings)
- (void)refreshDiagnosticCaptureState;
- (id)diagnosticCaptureValue:(PSSpecifier *)specifier;
- (id)diagnosticCaptureStatus:(PSSpecifier *)specifier;
- (void)setDiagnosticCaptureValue:(id)value specifier:(PSSpecifier *)specifier;
- (void)showDiagnosticReports;
- (void)performDiagnosticCommand:(NSDictionary *)command;
- (void)remindDiagnosticUsageIfNeeded;
@end
@interface MFDiagnosticReportsController : UITableViewController
@end
