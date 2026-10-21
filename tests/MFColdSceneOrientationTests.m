#import "SmallWindow/Scene/MFColdSceneOrientation.h"
#include <assert.h>
static NSInteger forcedOrientation;
@interface ColdTestResolver:NSObject
@property long long target;
- (instancetype)initWithTargetOrientation:(long long)target currentOrientation:(long long)current;
- (long long)interfaceOrientationForSupportedOrientations:(unsigned long long)mask preferredOrientation:(long long)preferred;
@end
@implementation ColdTestResolver
- (instancetype)initWithTargetOrientation:(long long)target currentOrientation:(long long)current {
    (void)current;self=[super init];if(self)self.target=target;return self;
}
- (long long)interfaceOrientationForSupportedOrientations:(unsigned long long)mask preferredOrientation:(long long)preferred {
    (void)preferred;if(forcedOrientation)return forcedOrientation;
    if(self.target>0&&(mask&(1ULL<<self.target)))return self.target;
    for(NSNumber *n in @[@1,@3,@4,@2])if(mask&(1ULL<<n.intValue))return n.longLongValue;
    return 0;
}
@end
// Isolate the private class lookup without redefining macOS's real BaseBoard class.
static Class MFTestResolverClass(NSString *name) {
    return [name isEqual:@"BSCanonicalOrientationMapResolver"] ? ColdTestResolver.class : Nil;
}
#define NSClassFromString MFTestResolverClass
#import "SmallWindow/Scene/MFColdSceneOrientation.m"
#undef NSClassFromString
@interface ColdSettings:NSObject
@property CGRect frame;
@property long long interfaceOrientation;
@property long long interfaceOrientationMode;
@property unsigned long long hostReferenceAngleMode;
@property double angleFromHostReferenceUprightDirection;
@property(strong) id interfaceOrientationMapResolver;
@property(getter=isForeground) BOOL foreground;
- (BOOL)isBackgrounded;
@end
@implementation ColdSettings
- (BOOL)isBackgrounded{return !self.foreground;}
@end
// 1.0.2-002 (iOS 16, 20A380): UIMutableApplicationSceneSettings carries the
// interface orientation, its mode and the map resolver, but not the host
// reference angle pair that iOS 17 added. The seed must accept that
// generation and must still refuse a settings object with only half the pair.
@interface ColdSettings16:NSObject
@property CGRect frame;
@property long long interfaceOrientation;
@property long long interfaceOrientationMode;
@property(strong) id interfaceOrientationMapResolver;
@property(getter=isForeground) BOOL foreground;
- (BOOL)isBackgrounded;
@end
@implementation ColdSettings16
- (BOOL)isBackgrounded{return !self.foreground;}
@end
@interface ColdSettingsHalfPair:ColdSettings16
@property unsigned long long hostReferenceAngleMode;
@end
@implementation ColdSettingsHalfPair
@end
int main(void){@autoreleasepool{
    struct { NSUInteger mask; NSInteger workspace,expected;double angle; } cases[]={
        {24,1,3,90},{16,1,4,-90},{2,3,1,0},{30,4,4,-90},{4,1,2,180}
    };
    for(NSUInteger i=0;i<sizeof(cases)/sizeof(cases[0]);i++){
        ColdSettings *settings=[ColdSettings new];NSDictionary *details=nil;
        assert(MFSeedColdSceneSettings(settings,cases[i].mask,cases[i].workspace,CGRectMake(0,0,393,852),&details));
        assert(settings.interfaceOrientation==cases[i].expected);
        assert(settings.frame.size.width==393&&settings.frame.size.height==852);
        assert(settings.angleFromHostReferenceUprightDirection==cases[i].angle);
        assert(settings.interfaceOrientationMode==1&&settings.hostReferenceAngleMode==2);
        assert(settings.foreground&&!settings.isBackgrounded&&settings.interfaceOrientationMapResolver!=nil);
        assert([details[@"orientation"] integerValue]==cases[i].expected);
    }
    {
        ColdSettings16 *settings16=[ColdSettings16 new];NSDictionary *details16=nil;
        assert(MFSeedColdSceneSettings(settings16,24,1,CGRectMake(0,0,393,852),&details16));
        assert(settings16.interfaceOrientation==3&&settings16.interfaceOrientationMode==1);
        assert(settings16.frame.size.width==393&&settings16.foreground&&settings16.interfaceOrientationMapResolver!=nil);
        assert([details16[@"hostReferenceAngleContract"] isEqual:@"ios16-interface-orientation-only"]);
        assert([details16[@"accepted"] boolValue]);
        ColdSettings *settings17=[ColdSettings new];NSDictionary *details17=nil;
        assert(MFSeedColdSceneSettings(settings17,24,1,CGRectMake(0,0,393,852),&details17));
        assert([details17[@"hostReferenceAngleContract"] isEqual:@"ios17-host-reference-angle"]);
        ColdSettingsHalfPair *half=[ColdSettingsHalfPair new];NSDictionary *detailsHalf=nil;
        assert(!MFSeedColdSceneSettings(half,24,1,CGRectMake(0,0,393,852),&detailsHalf));
        assert(!half.foreground);
    }
    ColdSettings *settings=[ColdSettings new];NSDictionary *details=nil;
    assert(!MFSeedColdSceneSettings(settings,0,1,CGRectMake(0,0,393,852),&details));
    assert(!settings.foreground);
    assert(!MFSeedColdSceneSettings(settings,24,1,CGRectZero,&details));
    forcedOrientation=1;
    assert(!MFSeedColdSceneSettings(settings,24,1,CGRectMake(0,0,393,852),&details));
    assert(!settings.foreground);
    puts("MFColdSceneOrientationTests passed: mask constraints, both landscape directions, natural frame, native resolver, iOS 16 settings without the host reference angle pair, half-pair refusal and invalid input refusal");
}return 0;}
