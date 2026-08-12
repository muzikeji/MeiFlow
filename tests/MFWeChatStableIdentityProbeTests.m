#import <Foundation/Foundation.h>

// Import the implementation into this focused test translation unit so the
// pure HMAC and bucket helpers can be exercised without adding a production
// test seam or relaxing the exact-WeChat runtime gate.
#import "../QuickReply/MFWeChatStableIdentityProbe.m"

static void MFAssert(BOOL condition, NSString *message) {
    if (!condition) {
        NSLog(@"MFWeChatStableIdentityProbeTests failed: %@", message);
        exit(1);
    }
}

static NSData *MFRepeatedByte(uint8_t byte) {
    NSMutableData *data = [NSMutableData
        dataWithLength:MFWeChatStableIdentityDiagnosticKeyLength];
    memset(data.mutableBytes, byte, data.length);
    return [data copy];
}

static void MFTestHMACTokenContract(void) {
    NSData *leftKey = MFRepeatedByte(0x11);
    NSData *rightKey = MFRepeatedByte(0x22);
    NSString *leftA = MFWeChatStableIdentityDiagnosticHMACToken(
        @"synthetic-contact-a",
        leftKey
    );
    NSString *leftARepeat = MFWeChatStableIdentityDiagnosticHMACToken(
        @"synthetic-contact-a",
        leftKey
    );
    NSString *leftB = MFWeChatStableIdentityDiagnosticHMACToken(
        @"synthetic-contact-b",
        leftKey
    );
    NSString *rightA = MFWeChatStableIdentityDiagnosticHMACToken(
        @"synthetic-contact-a",
        rightKey
    );

    NSCharacterSet *nonHex = [[NSCharacterSet
        characterSetWithCharactersInString:@"0123456789abcdef"]
        invertedSet];
    MFAssert(leftA.length == CC_SHA256_DIGEST_LENGTH * 2,
        @"HMAC token must expose the complete SHA-256 digest");
    MFAssert([leftA rangeOfCharacterFromSet:nonHex].location == NSNotFound,
        @"HMAC token must be lowercase hexadecimal only");
    MFAssert([leftA isEqualToString:leftARepeat],
        @"same persistent key and identifier must produce a stable token");
    MFAssert(![leftA isEqualToString:leftB],
        @"different identifiers must not collapse under one key");
    MFAssert(![leftA isEqualToString:rightA],
        @"different device-local keys must produce different tokens");
    MFAssert([leftA rangeOfString:@"synthetic-contact"].location == NSNotFound,
        @"token must not contain the raw identifier");
    MFAssert(MFWeChatStableIdentityDiagnosticHMACToken(@"x",
        [NSData data]) == nil,
        @"wrong key length must fail closed");
}

static void MFTestLengthBuckets(void) {
    MFAssert(MFWeChatStableIdentityLengthBucketForLength(0) ==
            MFWeChatStableIdentityLengthBucketEmpty,
        @"empty bucket");
    MFAssert(MFWeChatStableIdentityLengthBucketForLength(1) ==
            MFWeChatStableIdentityLengthBucket1To16 &&
        MFWeChatStableIdentityLengthBucketForLength(16) ==
            MFWeChatStableIdentityLengthBucket1To16,
        @"1-to-16 bucket boundaries");
    MFAssert(MFWeChatStableIdentityLengthBucketForLength(17) ==
            MFWeChatStableIdentityLengthBucket17To32 &&
        MFWeChatStableIdentityLengthBucketForLength(32) ==
            MFWeChatStableIdentityLengthBucket17To32,
        @"17-to-32 bucket boundaries");
    MFAssert(MFWeChatStableIdentityLengthBucketForLength(33) ==
            MFWeChatStableIdentityLengthBucket33To64 &&
        MFWeChatStableIdentityLengthBucketForLength(64) ==
            MFWeChatStableIdentityLengthBucket33To64,
        @"33-to-64 bucket boundaries");
    MFAssert(MFWeChatStableIdentityLengthBucketForLength(65) ==
            MFWeChatStableIdentityLengthBucket65To128 &&
        MFWeChatStableIdentityLengthBucketForLength(128) ==
            MFWeChatStableIdentityLengthBucket65To128,
        @"65-to-128 bucket boundaries");
    MFAssert(MFWeChatStableIdentityLengthBucketForLength(129) ==
            MFWeChatStableIdentityLengthBucket129OrMore,
        @"129-or-more bucket boundary");
}

static void MFAssertUnsupportedResult(
    MFWeChatStableIdentityProbeResult *result,
    MFWeChatStableIdentityProbeReason reason,
    NSString *label
) {
    MFAssert(result != nil, [label stringByAppendingString:@": result"]);
    MFAssert(!result.contractMatched &&
        !result.privateInvocationPerformed &&
        !result.identifierAccepted &&
        !result.resultWasNil &&
        result.diagnosticHMACToken == nil &&
        !result.diagnosticKeyAvailable &&
        result.lengthBucket == MFWeChatStableIdentityLengthBucketUnknown &&
        result.reason == reason,
        [label stringByAppendingString:@": fail-closed state"]);
    MFAssert([result.resultClassName isEqualToString:@"unavailable"] &&
        [result.diagnosticKeySource isEqualToString:@"unavailable"],
        [label stringByAppendingString:@": bounded metadata"]);
}

static void MFTestRuntimeAdmissionFailsClosed(void) {
    NSObject *syntheticObject = [NSObject new];
    MFWeChatStableIdentityProbeResult *hostMismatch =
        MFWeChatProbeStableIdentity(syntheticObject);
    MFAssertUnsupportedResult(
        hostMismatch,
        MFWeChatStableIdentityProbeReasonHostMismatch,
        @"non-WeChat host"
    );

    __block MFWeChatStableIdentityProbeResult *backgroundResult = nil;
    dispatch_semaphore_t completed = dispatch_semaphore_create(0);
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        backgroundResult = MFWeChatProbeStableIdentity(syntheticObject);
        dispatch_semaphore_signal(completed);
    });
    MFAssert(dispatch_semaphore_wait(
        completed,
        dispatch_time(DISPATCH_TIME_NOW, (int64_t)(5 * NSEC_PER_SEC))
    ) == 0, @"off-main probe must complete");
    MFAssertUnsupportedResult(
        backgroundResult,
        MFWeChatStableIdentityProbeReasonWrongExecutionContext,
        @"off-main call"
    );
}

int main(void) {
    @autoreleasepool {
        MFTestHMACTokenContract();
        MFTestLengthBuckets();
        MFTestRuntimeAdmissionFailsClosed();
        NSLog(@"MFWeChatStableIdentityProbeTests passed");
    }
    return 0;
}
