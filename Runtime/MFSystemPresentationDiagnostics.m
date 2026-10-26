#import "MFSystemPresentationDiagnostics.h"
#import "MFCandidateIdentity.h"
#import "MFPrivateABI.h"
#import <objc/runtime.h>

static NSArray *MFPresentationMethods(Class cls) {
    NSMutableArray *entries=[NSMutableArray new];unsigned count=0;
    Method *methods=class_copyMethodList(cls,&count);
    for(unsigned i=0;i<count&&entries.count<160;i++) {
        NSString *name=NSStringFromSelector(method_getName(methods[i]));
        const char *types=method_getTypeEncoding(methods[i]);
        [entries addObject:@{@"selector":name,@"types":types?[NSString stringWithUTF8String:types]:@""}];
    }
    free(methods);return entries;
}
@implementation MFSystemPresentationDiagnostics
+ (NSDictionary *)snapshot {
    unsigned count=0;Class *classes=objc_copyClassList(&count);NSMutableArray *entries=[NSMutableArray new];
    // The inventory's class list: the legacy display-layout / launch set plus
    // every class the hook contract table names (audit D17: generated from the
    // table, not maintained by hand).
    NSMutableSet *exact=[NSMutableSet setWithArray:@[@"SpringBoard",@"SBWorkspaceApplicationSceneTransitionContext",@"SBSceneManagerCoordinator",@"SBMainWorkspace",@"SBApplicationController",@"LSApplicationWorkspace",@"FBSystemService",
        @"FBSOpenApplicationService",@"FBSOpenApplicationOptions",@"SBSOpenApplicationService",@"SBApplicationSceneHandle",@"SBDeviceApplicationSceneEntity",@"SBApplicationSceneEntity",@"SBWorkspaceTransitionRequest"]];
    NSArray *contracts=MFPrivateABIHookContracts();
    for(NSDictionary *row in contracts){NSString *cls=row[@"class"];if([cls length])[exact addObject:cls];}
    for(unsigned i=0;i<count&&entries.count<100;i++) {
        Class cls=classes[i];NSString *name=NSStringFromClass(cls),*lower=name.lowercaseString;
        if(![lower containsString:@"displaylayout"]&&![lower containsString:@"launchinterface"]&&![exact containsObject:name])continue;
        NSMutableArray *ivars=[NSMutableArray new];unsigned n=0;Ivar *list=class_copyIvarList(cls,&n);
        for(unsigned j=0;j<n&&ivars.count<80;j++) {
            const char *ivname=ivar_getName(list[j]),*types=ivar_getTypeEncoding(list[j]);
            if(ivname)[ivars addObject:@{@"name":[NSString stringWithUTF8String:ivname],@"type":types?[NSString stringWithUTF8String:types]:@""}];
        }
        free(list);const char *path=class_getImageName(cls);
        [entries addObject:@{@"class":name,@"superclass":class_getSuperclass(cls)?NSStringFromClass(class_getSuperclass(cls)):@"",
            @"image":path?[NSString stringWithUTF8String:path]:@"",@"methods":MFPresentationMethods(cls),
            @"classMethods":MFPresentationMethods(object_getClass(cls)),@"ivars":ivars}];
    }
    free(classes);
    return @{@"candidateIdentity":MFMeiFlowCandidateIdentity(),@"createdAt":NSDate.date,
        @"classes":entries,@"classCount":@(entries.count),@"privateSelectorsInvoked":@NO,@"businessStateWritten":@NO,
        @"installedHooks":MFPrivateABIInstalledHooks(),@"hookContracts":contracts};
}
static NSString *const MFPresentationSnapshotPath=@"/var/mobile/Library/Preferences/com.xcode.meiflow.presentation-abi.plist";
+ (void)writeSnapshot {
    NSDictionary *data=[self snapshot];
    BOOL written=[data writeToFile:MFPresentationSnapshotPath atomically:YES];
    NSLog(@"[MeiFlow] presentation-abi-inventory classes=%@ written=%d privateSelectorsInvoked=0 businessStateWritten=0",data[@"classCount"],written);
}
+ (void)removeSnapshot {
    if(![NSFileManager.defaultManager fileExistsAtPath:MFPresentationSnapshotPath])return;
    NSError *error=nil;BOOL removed=[NSFileManager.defaultManager removeItemAtPath:MFPresentationSnapshotPath error:&error];
    NSLog(@"[MeiFlow] presentation-abi-inventory event=removed removed=%d error=%ld",removed,(long)error.code);
}
@end
