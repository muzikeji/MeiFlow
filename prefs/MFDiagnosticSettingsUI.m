#import "MFDiagnosticSettings.h"
#import "MFDiagnosticClient.h"
#import "../Runtime/MFConstants.h"
#import <Preferences/PSSpecifier.h>
#import <objc/runtime.h>
#include <notify.h>

static void MFDiagnosticAlert(UIViewController *owner,NSString *message) {
    if(!owner.viewIfLoaded.window || owner.presentedViewController) return;
    UIAlertController *alert=[UIAlertController alertControllerWithTitle:@"诊断日志" message:message preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"知道了" style:UIAlertActionStyleDefault handler:nil]];
    [owner presentViewController:alert animated:YES completion:nil];
}
// Reminder line (audit B5): not a quota. Capture never stops by itself; past
// either bound the status row says so and the page offers a one-tap stop once
// per session.
static const NSTimeInterval MFDiagnosticReminderSeconds=2*60*60;
static const unsigned long long MFDiagnosticReminderBytes=1024ull*1024*1024;
static BOOL MFDiagnosticUsageExceeded(NSDictionary *status,NSString **summary) {
    double started=[status[@"startedAt"] doubleValue];
    NSTimeInterval elapsed=started>0 ? MAX(0,NSDate.date.timeIntervalSince1970-started) : 0;
    unsigned long long bytes=[status[@"report"][@"bytes"] unsignedLongLongValue];
    if(summary) *summary=[NSString stringWithFormat:@"已采集 %.1f 小时、%.0f MB",elapsed/3600.0,bytes/1048576.0];
    return elapsed>MFDiagnosticReminderSeconds || bytes>MFDiagnosticReminderBytes;
}
@interface MFDiagnosticUIState : NSObject
@property (nonatomic, copy) NSDictionary *status;
@property (nonatomic, copy) NSString *remindedSession;
@property (nonatomic, assign) BOOL busy,refreshing;
@property (nonatomic, assign) NSUInteger generation;
@property (nonatomic, assign) int token;
@end
@implementation MFDiagnosticUIState
- (instancetype)init { if((self=[super init])) {_status=@{};_token=-1;} return self; }
- (void)dealloc {if(_token>=0) notify_cancel(_token);}
@end
static const void *MFDiagnosticStateKey=&MFDiagnosticStateKey;
static MFDiagnosticUIState *MFState(MFRootListController *owner) {
    MFDiagnosticUIState *state=objc_getAssociatedObject(owner,MFDiagnosticStateKey);
    if(!state) {
        state=[MFDiagnosticUIState new];objc_setAssociatedObject(owner,MFDiagnosticStateKey,state,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        __weak MFRootListController *weakOwner=owner; int token=-1;
        notify_register_dispatch(MF_NOTIFY_DIAGNOSTICS_CHANGED,&token,dispatch_get_main_queue(),^(__unused int t){
            if(weakOwner.viewIfLoaded.window) [weakOwner refreshDiagnosticCaptureState];
        });state.token=token;
    }
    return state;
}
static NSString *MFStatusText(NSDictionary *status) {
    if(!status.count) return @"正在连接诊断服务…";
    if(![status[@"ok"] boolValue]) return status[@"error"] ?: @"诊断服务未连接";
    if([status[@"stopping"] boolValue]) return @"正在停止日志源并归档，请勿重新加载服务";
    if([status[@"enabled"] boolValue]) {
        if(![status[@"streamReady"] boolValue]) return status[@"sourceError"] && [status[@"sourceError"] length] ? status[@"sourceError"] : @"等待系统日志源，请确认收到日志后再操作";
        NSDictionary *r=status[@"report"];
        NSString *usage=nil; BOOL exceeded=MFDiagnosticUsageExceeded(status,&usage);
        return [NSString stringWithFormat:@"采集中：系统 %@ 条，MeiFlow %@ 条；完成操作后请关闭开关%@",r[@"systemEvents"] ?: @0,r[@"meiflowEvents"] ?: @0,
            exceeded ? [NSString stringWithFormat:@"（%@，已超过 2 小时或 1 GB 提醒线）",usage] : @""];
    }
    return [status[@"sourceError"] length] ? status[@"sourceError"] : @"未采集；已保存的报告不会自动删除";
}
@implementation MFRootListController (MFDiagnosticSettings)
- (void)refreshDiagnosticCaptureState {
    MFDiagnosticUIState *state=MFState(self);if(state.busy || state.refreshing) return;
    state.refreshing=YES;NSUInteger generation=state.generation;__weak typeof(self) weakSelf=self;
    [MFDiagnosticClient request:@{@"op":@"status"} completion:^(NSDictionary *response){
        state.refreshing=NO;
        if(state.generation!=generation || state.busy) return;
        state.status=response;[weakSelf reloadSpecifiers];[weakSelf remindDiagnosticUsageIfNeeded];
    }];
}
- (void)performDiagnosticCommand:(NSDictionary *)command {
    MFDiagnosticUIState *state=MFState(self);__weak typeof(self) weakSelf=self;
    [MFDiagnosticClient request:command completion:^(NSDictionary *result){
        NSString *failure=![result[@"ok"] boolValue] ? result[@"error"] : nil;
        [MFDiagnosticClient request:@{@"op":@"status"} completion:^(NSDictionary *actual){
            state.busy=NO;state.status=actual;[weakSelf reloadSpecifiers];
            if(failure) MFDiagnosticAlert(weakSelf,[NSString stringWithFormat:@"%@\n当前状态：%@",failure,MFStatusText(actual)]);
            else if(![actual[@"ok"] boolValue]) MFDiagnosticAlert(weakSelf,MFStatusText(actual));
        }];
    }];
}
- (void)remindDiagnosticUsageIfNeeded {
    MFDiagnosticUIState *state=MFState(self);NSDictionary *status=state.status;NSString *session=status[@"session"];
    NSString *usage=nil;
    if(state.busy || ![status[@"ok"] boolValue] || ![status[@"enabled"] boolValue] || [status[@"stopping"] boolValue] ||
        !MFDiagnosticUsageExceeded(status,&usage) || !session.length || [state.remindedSession isEqualToString:session]) return;
    if(!self.viewIfLoaded.window || self.presentedViewController) return;
    state.remindedSession=session;__weak typeof(self) weakSelf=self;
    UIAlertController *alert=[UIAlertController alertControllerWithTitle:@"诊断日志已超过提醒线"
        message:[NSString stringWithFormat:@"%@。采集不会自动停止，报告越大导出越慢；如果要排查的操作已经完成，现在就停止。",usage]
        preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"继续采集" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"停止采集" style:UIAlertActionStyleDestructive handler:^(__unused UIAlertAction *a){
        typeof(self) strong=weakSelf;if(!strong) return;
        MFDiagnosticUIState *current=MFState(strong);if(current.busy) return;
        current.busy=YES;current.generation++;
        [strong performDiagnosticCommand:@{@"op":@"stop",@"session":session}];
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}
- (id)diagnosticCaptureValue:(__unused PSSpecifier *)specifier {return @([MFState(self).status[@"enabled"] boolValue]);}
- (id)diagnosticCaptureStatus:(__unused PSSpecifier *)specifier {return MFStatusText(MFState(self).status);}
- (void)setDiagnosticCaptureValue:(id)value specifier:(__unused PSSpecifier *)specifier {
    MFDiagnosticUIState *state=MFState(self);if(state.busy) {[self reloadSpecifiers];return;}
    BOOL enabled=[value boolValue];
    if([state.status[@"stopping"] boolValue]) {MFDiagnosticAlert(self,@"上一份日志正在归档，请等待完成。");[self reloadSpecifiers];return;}
    state.busy=YES;state.generation++;__weak typeof(self) weakSelf=self;
    void (^send)(void)=^{
        NSDictionary *command=enabled ? @{@"op":@"start"} : @{@"op":@"stop",@"session":state.status[@"session"] ?: @""};
        [weakSelf performDiagnosticCommand:command];
    };
    if(!enabled) {send();return;}
    UIAlertController *alert=[UIAlertController alertControllerWithTitle:@"开始采集设备与魅流诊断日志？"
        message:@"不按功能或进程筛选，不设采集和导出配额。日志可能包含隐私，仅在你开启的时段采集，不录屏、不录音、不自动上传。请看到“采集中”和事件计数后开始操作，完成后关闭开关。"
        preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:^(__unused UIAlertAction *a){state.busy=NO;[weakSelf reloadSpecifiers];}]];
    [alert addAction:[UIAlertAction actionWithTitle:@"开始采集" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a){send();}]];
    [self presentViewController:alert animated:YES completion:nil];
}
- (void)showDiagnosticReports {[self.navigationController pushViewController:[[MFDiagnosticReportsController alloc] initWithStyle:UITableViewStyleInsetGrouped] animated:YES];}
@end

@interface MFDiagnosticReportDetail : UIViewController
@property (nonatomic, copy) NSDictionary *report;
@end
@implementation MFDiagnosticReportDetail
- (void)viewDidLoad {
    [super viewDidLoad];self.title=@"报告信息";
    UITextView *view=[UITextView new];view.editable=NO;view.alwaysBounceVertical=YES;
    view.font=[UIFont monospacedSystemFontOfSize:12 weight:UIFontWeightRegular];
    NSData *json=[NSJSONSerialization dataWithJSONObject:self.report options:NSJSONWritingPrettyPrinted|NSJSONWritingSortedKeys error:NULL];
    view.text=[[NSString alloc] initWithData:json encoding:NSUTF8StringEncoding];self.view=view;
}
@end
@interface MFDiagnosticReportsController ()
@property (nonatomic, copy) NSArray<NSDictionary *> *reports;
@property (nonatomic, copy) NSString *loadError;
@property (nonatomic, assign) BOOL loading,exporting;
@property (nonatomic, assign) int token;
@end
@implementation MFDiagnosticReportsController
- (void)viewDidLoad {
    [super viewDidLoad];self.title=@"诊断日志报告";self.reports=@[];self.token=-1;
    self.navigationItem.rightBarButtonItem=[[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemRefresh target:self action:@selector(refreshReports)];
    __weak typeof(self) weakSelf=self;int token=-1;
    notify_register_dispatch(MF_NOTIFY_DIAGNOSTICS_CHANGED,&token,dispatch_get_main_queue(),^(__unused int t){if(weakSelf.viewIfLoaded.window) [weakSelf refreshReports];});self.token=token;
}
- (void)viewWillAppear:(BOOL)animated {[super viewWillAppear:animated];[self refreshReports];}
- (void)dealloc {if(_token>=0) notify_cancel(_token);}
- (void)refreshReports {
    if(self.loading) return;self.loading=YES;__weak typeof(self) weakSelf=self;
    [MFDiagnosticClient request:@{@"op":@"reports"} completion:^(NSDictionary *response){
        typeof(self) owner=weakSelf;if(!owner) return;owner.loading=NO;
        owner.loadError=[response[@"ok"] boolValue] ? @"" : response[@"error"] ?: @"读取失败";
        if([response[@"reports"] isKindOfClass:NSArray.class]) owner.reports=response[@"reports"];
        [owner.tableView reloadData];
    }];
}
- (NSInteger)tableView:(__unused UITableView *)tableView numberOfRowsInSection:(__unused NSInteger)section {return self.reports.count;}
- (NSString *)tableView:(__unused UITableView *)tableView titleForFooterInSection:(__unused NSInteger)section {
    if(self.loadError.length) return self.loadError;
    if(self.exporting) return @"正在逐文件校验并打包，原始报告保留。大日志导出期间请保持设置页在前台。";
    return @"报告按开始—结束时间排列。部分采集也可导出，缺失来源和失败会保留在元数据中。未观察到某模块日志不等于它未加载。只有手动确认删除才会移除证据。";
}
- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell=[tableView dequeueReusableCellWithIdentifier:@"report"];
    if(!cell) cell=[[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"report"];
    NSDictionary *r=self.reports[indexPath.row];NSDateFormatter *f=[NSDateFormatter new];f.dateFormat=@"yyyy-MM-dd HH:mm:ss";
    f.timeZone=[NSTimeZone timeZoneForSecondsFromGMT:[r[@"utcOffsetSeconds"] integerValue]];
    NSString *a=[f stringFromDate:[NSDate dateWithTimeIntervalSince1970:[r[@"startedAt"] doubleValue]]];
    NSString *b=r[@"endedAt"] ? [f stringFromDate:[NSDate dateWithTimeIntervalSince1970:[r[@"endedAt"] doubleValue]]] : @"采集中";
    cell.textLabel.text=[NSString stringWithFormat:@"%@ → %@",a,b];cell.textLabel.numberOfLines=2;
    NSDictionary *names=@{@"recording":@"采集中",@"stopping":@"归档中",@"finished":@"已正常停止",@"partial":@"部分采集",@"interrupted":@"中断恢复",@"io-error":@"写入异常"};
    cell.detailTextLabel.text=[NSString stringWithFormat:@"%@ · 系统 %@ 条 / MeiFlow %@ 条",names[r[@"state"]] ?: r[@"state"],r[@"systemEvents"] ?: @0,r[@"meiflowEvents"] ?: @0];
    cell.detailTextLabel.numberOfLines=0;cell.accessoryType=UITableViewCellAccessoryDisclosureIndicator;return cell;
}
- (void)shareReport:(NSDictionary *)report {
    if(self.exporting) return;self.exporting=YES;[self.tableView reloadData];__weak typeof(self) weakSelf=self;
    [MFDiagnosticClient exportReport:report completion:^(NSURL *url,NSError *error){
        typeof(self) owner=weakSelf;owner.exporting=NO;[owner.tableView reloadData];
        if(!owner.viewIfLoaded.window) {if(url) [NSFileManager.defaultManager removeItemAtURL:url.URLByDeletingLastPathComponent error:NULL];return;}
        if(!url) {MFDiagnosticAlert(owner,error.localizedDescription ?: @"导出失败");return;}
        UIActivityViewController *share=[[UIActivityViewController alloc] initWithActivityItems:@[url] applicationActivities:nil];
        share.popoverPresentationController.sourceView=owner.view;share.popoverPresentationController.sourceRect=CGRectMake(CGRectGetMidX(owner.view.bounds),CGRectGetMidY(owner.view.bounds),1,1);
        share.completionWithItemsHandler=^(__unused UIActivityType type,__unused BOOL done,__unused NSArray *items,__unused NSError *e){[NSFileManager.defaultManager removeItemAtURL:url.URLByDeletingLastPathComponent error:NULL];};
        [owner presentViewController:share animated:YES completion:nil];
    }];
}
- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];if(self.exporting) return;
    NSDictionary *r=self.reports[indexPath.row];
    UIAlertController *menu=[UIAlertController alertControllerWithTitle:@"诊断报告" message:r[@"file"] preferredStyle:UIAlertControllerStyleActionSheet];
    [menu addAction:[UIAlertAction actionWithTitle:@"查看来源与完整性信息" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a){MFDiagnosticReportDetail *detail=[MFDiagnosticReportDetail new];detail.report=r;[self.navigationController pushViewController:detail animated:YES];}]];
    BOOL closed=![@[@"recording",@"stopping"] containsObject:r[@"state"]];
    if(closed) {
        [menu addAction:[UIAlertAction actionWithTitle:@"分享完整归档" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a){[self shareReport:r];}]];
        [menu addAction:[UIAlertAction actionWithTitle:@"删除这份报告" style:UIAlertActionStyleDestructive handler:^(__unused UIAlertAction *a){
            UIAlertController *confirm=[UIAlertController alertControllerWithTitle:@"删除报告？" message:@"原始日志将被删除，无法撤销。请先保存所需归档。" preferredStyle:UIAlertControllerStyleAlert];
            [confirm addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
            [confirm addAction:[UIAlertAction actionWithTitle:@"删除" style:UIAlertActionStyleDestructive handler:^(__unused UIAlertAction *b){
                [MFDiagnosticClient request:@{@"op":@"delete",@"session":r[@"id"]} completion:^(NSDictionary *response){if(![response[@"ok"] boolValue]) MFDiagnosticAlert(self,response[@"error"]);[self refreshReports];}];
            }]];[self presentViewController:confirm animated:YES completion:nil];
        }]];
    }
    [menu addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    menu.popoverPresentationController.sourceView=tableView;menu.popoverPresentationController.sourceRect=[tableView rectForRowAtIndexPath:indexPath];
    [self presentViewController:menu animated:YES completion:nil];
}
@end
