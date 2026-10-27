#import "../Runtime/MFFactoryReset.m"
#include <assert.h>
static void MFTestWrite(NSString *base,NSString *relative,id value) {
 NSString *p=[base stringByAppendingPathComponent:relative];
 [NSFileManager.defaultManager createDirectoryAtPath:p.stringByDeletingLastPathComponent withIntermediateDirectories:YES attributes:nil error:nil];
 assert([value writeToFile:p atomically:YES]);
}
int main(void){@autoreleasepool{
 assert(MFResetReloadChildSucceeded(42,42,0));
 assert(!MFResetReloadChildSucceeded(42,42,1<<8));
 assert(!MFResetReloadChildSucceeded(-1,42,0));
 assert(!MFResetReloadChildSucceeded(42,42,9));
 NSString *root=[NSTemporaryDirectory() stringByAppendingPathComponent:NSUUID.UUID.UUIDString];
 NSString *app=@"Containers/Data/Application/A";
 NSString *container=[root stringByAppendingPathComponent:app];
 MFTestWrite(container,@".com.apple.mobile_container_manager.metadata.plist",@{@"MCMMetadataIdentifier":@"com.tencent.xin"});
 MFTestWrite(container,@"Documents/native-chats.plist",@{@"keep":@YES});
 MFTestWrite(container,@"Library/Application Support/MeiFlowQuickReplyIdentity/material.plist",@{@"old":@YES});
 MFTestWrite(root,@"Library/Preferences/com.xcode.meiflow.production-report.plist",@{@"old":@YES});
 MFTestWrite(root,@"Library/Preferences/com.xcode.meiflowish.plist",@{@"keep":@YES});
 MFTestWrite(root,@"MeiFlow-0.8.7-launch-contrast-report.plist",@{@"old":@YES});
 MFTestWrite(root,@"Containers/Shared/AppGroup/G/meiflow-wechat-notification-identity-v1.bin",[@"old" dataUsingEncoding:NSUTF8StringEncoding]);
 MFTestWrite(root,@"Containers/Shared/AppGroup/G/native.bin",[@"keep" dataUsingEncoding:NSUTF8StringEncoding]);
 NSString *domain=[@"com.xcode.meiflow.reset-test." stringByAppendingString:NSUUID.UUID.UUIDString];
 CFPreferencesSetAppValue(CFSTR("OldSetting"),kCFBooleanTrue,(__bridge CFStringRef)domain);CFPreferencesAppSynchronize((__bridge CFStringRef)domain);
 NSDictionary *result=MFResetPersistentData(root,(__bridge CFStringRef)domain);
 assert([result[@"completed"] boolValue]);assert([result[@"clientReceipts"] unsignedIntegerValue]==1);
 NSFileManager *fm=NSFileManager.defaultManager;
 assert([fm fileExistsAtPath:[container stringByAppendingPathComponent:@"Documents/native-chats.plist"]]);
 assert([fm fileExistsAtPath:[root stringByAppendingPathComponent:@"Containers/Shared/AppGroup/G/native.bin"]]);
 assert([fm fileExistsAtPath:[root stringByAppendingPathComponent:@"Library/Preferences/com.xcode.meiflowish.plist"]]);
 assert(![fm fileExistsAtPath:[container stringByAppendingPathComponent:@"Library/Application Support/MeiFlowQuickReplyIdentity"]]);
 assert(![fm fileExistsAtPath:[root stringByAppendingPathComponent:@"Containers/Shared/AppGroup/G/meiflow-wechat-notification-identity-v1.bin"]]);
 assert(![fm fileExistsAtPath:[root stringByAppendingPathComponent:@"MeiFlow-0.8.7-launch-contrast-report.plist"]]);
 assert([fm fileExistsAtPath:[container stringByAppendingPathComponent:MFResetReceipt]]);
 assert(CFPreferencesCopyAppValue(CFSTR("OldSetting"),(__bridge CFStringRef)domain)==NULL);
 assert([MFResetPersistentData(root,(__bridge CFStringRef)domain)[@"completed"] boolValue]);
 assert(MFFactoryResetOwnsPreferenceName(@"com.xcode.meiflow.launcher-orb.png") && MFFactoryResetOwnsPreferenceName(@"com.xcode.meiflow.launcher-orb.gif") && !MFFactoryResetOwnsPreferenceName(@"com.xcode.meiflowish.plist") && "reset owns the custom orb image, not foreign preference files");
 [fm removeItemAtPath:root error:nil];
 puts("MFFactoryResetTests passed: actual reset, owned data removed, native data preserved, reset receipt and idempotence");
}}
