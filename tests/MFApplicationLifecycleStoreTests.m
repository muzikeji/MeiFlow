#import "../SmallWindow/Scene/MFApplicationLifecycleStore.h"

#import <Foundation/Foundation.h>
#include <assert.h>
#include <stdio.h>

static MFApplicationLifecycleRecord *MFRecord(NSString *bundleIdentifier) {
    MFApplicationLifecycleRecord *record =
        [[MFApplicationLifecycleRecord alloc]
            initWithBundleIdentifier:bundleIdentifier];
    record.sceneIdentifier = [@"sceneID:" stringByAppendingString:bundleIdentifier];
    record.sceneHandle = [NSObject new];
    return record;
}

int main(void) {
    @autoreleasepool {
        MFApplicationLifecycleStore *store =
            [[MFApplicationLifecycleStore alloc] initWithCapacity:2];
        [store setRecord:MFRecord(@"app.a")];
        [store setRecord:MFRecord(@"app.b")];
        assert([store recordForBundleIdentifier:@"app.a"] != nil);

        [store setRecord:MFRecord(@"app.c")];
        assert([store recordForBundleIdentifier:@"app.b"] == nil);
        assert([store recordForBundleIdentifier:@"app.a"] != nil);
        assert([store recordForBundleIdentifier:@"app.c"] != nil);
        assert(store.diagnosticSnapshot.count == 2);

        [store removeRecordForBundleIdentifier:@"app.a"];
        assert([store recordForBundleIdentifier:@"app.a"] == nil);
        assert(store.diagnosticSnapshot.count == 1);
    }
    puts("MFApplicationLifecycleStoreTests passed");
    return 0;
}
