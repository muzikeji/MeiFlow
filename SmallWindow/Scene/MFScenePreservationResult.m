#import "MFScenePreservationResult.h"

@implementation MFScenePreservationResult
+ (instancetype)resultWithDisposition:(MFScenePreservationDisposition)disposition
                               scene:(id)scene handle:(id)handle clientProcess:(id)clientProcess {
    MFScenePreservationResult *result = [self new];
    result->_scene = scene;
    result->_sceneHandle = handle;
    result->_clientProcess = clientProcess;
    result->_disposition = scene != nil && handle != nil && clientProcess != nil ?
        disposition : MFScenePreservationDispositionFailed;
    return result;
}
- (BOOL)backgroundCommitted {
    return self.disposition == MFScenePreservationDispositionBackgrounded &&
        self.scene != nil && self.sceneHandle != nil && self.clientProcess != nil;
}
- (BOOL)matchesScene:(id)scene sceneHandle:(id)handle clientProcess:(id)clientProcess {
    return scene != nil && handle != nil && clientProcess != nil &&
        self.scene == scene && self.sceneHandle == handle && self.clientProcess == clientProcess;
}
- (NSDictionary<NSString *, id> *)diagnosticSnapshot {
    return @{
        @"resultContract": @"exact-session-preservation-v330",
        @"disposition": self.disposition == MFScenePreservationDispositionBackgrounded ? @"backgrounded" :
            (self.disposition == MFScenePreservationDispositionWorkspaceRetained ? @"workspace-retained" : @"failed"),
        @"backgroundCommitted": @(self.backgroundCommitted),
        @"sceneToken": self.scene == nil ? @"" : [NSString stringWithFormat:@"%p", self.scene],
        @"handleToken": self.sceneHandle == nil ? @"" : [NSString stringWithFormat:@"%p", self.sceneHandle],
        @"clientProcessToken": self.clientProcess == nil ? @"" : [NSString stringWithFormat:@"%p", self.clientProcess]
    };
}
@end
