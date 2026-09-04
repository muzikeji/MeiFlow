#import "../QuickReply/MFQQNotificationServiceProtobufProbe.h"

#import <Foundation/Foundation.h>

static void MFAssert(BOOL condition, NSString *message) {
    if (!condition) {
        fprintf(stderr,
                "MFQQNotificationServiceProtobufProbe test failed: %s\n",
                message.UTF8String);
        exit(1);
    }
}

static void MFAppendVarint(NSMutableData *data, uint64_t value) {
    do {
        uint8_t byte = (uint8_t)(value & 0x7f);
        value >>= 7;
        if (value != 0) {
            byte |= 0x80;
        }
        [data appendBytes:&byte length:1];
    } while (value != 0);
}

static void MFAppendVarintField(NSMutableData *data,
                                uint32_t fieldNumber,
                                uint64_t value) {
    MFAppendVarint(data, ((uint64_t)fieldNumber << 3));
    MFAppendVarint(data, value);
}

static void MFAppendDataField(NSMutableData *data,
                              uint32_t fieldNumber,
                              NSData *value) {
    MFAppendVarint(data, ((uint64_t)fieldNumber << 3) | 2);
    MFAppendVarint(data, value.length);
    [data appendData:value];
}

static NSString *MFOrdinaryAcme(uint64_t conversationUin,
                                uint64_t senderUin) {
    NSMutableData *content = [NSMutableData data];
    MFAppendVarintField(content, 1, conversationUin);
    MFAppendDataField(content, 2,
                      [@"PRIVATE-CONTENT" dataUsingEncoding:
                          NSUTF8StringEncoding]);

    NSMutableData *message = [NSMutableData data];
    MFAppendVarintField(message, 1, 528);
    MFAppendDataField(message, 7, content);
    MFAppendVarintField(message, 8, senderUin);
    NSString *base64 = [message base64EncodedStringWithOptions:0];
    return [NSString stringWithFormat:@"%@|57392", base64];
}

static MFQQNotificationServiceProtobufCandidate *MFCandidate(
    MFQQNotificationServiceAcmeProbeResult *result,
    NSString *path
) {
    for (MFQQNotificationServiceProtobufCandidate *candidate in
            result.candidates) {
        if ([candidate.path isEqualToString:path]) {
            return candidate;
        }
    }
    return nil;
}

static NSString *MFRow(NSArray<NSString *> *rows, NSString *needle) {
    for (NSString *row in rows) {
        if ([row containsString:needle]) {
            return row;
        }
    }
    return nil;
}

static void MFAssertRowsContainNoPrivateValues(NSArray<NSString *> *rows) {
    for (NSString *row in rows) {
        MFAssert([row rangeOfCharacterFromSet:
                     NSCharacterSet.newlineCharacterSet].location == NSNotFound,
                 @"every diagnostic row must remain on one line");
        MFAssert([row lengthOfBytesUsingEncoding:NSUTF8StringEncoding] < 512,
                 @"every diagnostic row must stay below the log limit");
        for (NSString *privateValue in @[
                @"9876543210", @"1234567890", @"Group Alpha",
                @"Alice", @"PRIVATE-CONTENT"
            ]) {
            MFAssert([row rangeOfString:privateValue].location == NSNotFound,
                     @"diagnostic rows must never contain raw identity or content");
        }
    }
}

static void MFTestOrdinaryAcmeDecodesOnlyTwoObservedCandidates(void) {
    NSString *acme = MFOrdinaryAcme(9876543210ULL, 1234567890ULL);
    MFQQNotificationServiceAcmeProbeResult *result =
        MFQQNotificationServiceInspectAcme(acme);

    MFAssert(result.acmeIsString && result.componentCount == 2,
             @"ordinary acme must be recognized as an exact two-part string");
    MFAssert(result.ordinaryMessageFormat && result.routeMatchesOrdinaryMessage,
             @"the binary-observed 57392 route must admit the ordinary format");
    MFAssert(result.base64Decoded && result.protobufValid &&
                 !result.traversalTruncated,
             @"the bounded protobuf fixture must decode completely");
    MFAssert(result.candidates.count == 2,
             @"only the two statically typed uint64 fields may become candidates");

    MFQQNotificationServiceProtobufCandidate *conversation =
        MFCandidate(result, @"msgBody.content.field1");
    MFQQNotificationServiceProtobufCandidate *sender =
        MFCandidate(result, @"msgBody.field8");
    MFAssert(conversation.value == 9876543210ULL &&
                 conversation.occurrenceCount == 1 &&
                 conversation.consistent,
             @"nested Content.field1 must retain its process-local candidate");
    MFAssert(sender.value == 1234567890ULL &&
                 sender.occurrenceCount == 1 && sender.consistent,
             @"MsgBody.field8 must retain its process-local candidate");

    NSArray<NSString *> *rows =
        MFQQNotificationServiceProtobufLogRows(result);
    MFAssert(MFRow(rows, @"scope=acme ") != nil,
             @"an overall acme shape row is required");
    MFAssert(MFRow(rows, @"path=msgBody.content.field1 ") != nil &&
                 MFRow(rows, @"path=msgBody.field8 ") != nil,
             @"each fixed candidate path needs a value-free shape row");
    MFAssertRowsContainNoPrivateValues(rows);
    MFAssert([conversation.description rangeOfString:@"9876543210"].location ==
                 NSNotFound,
             @"candidate descriptions must also remain value-free");
}

static void MFTestAVAndMalformedFormatsFailClosed(void) {
    MFQQNotificationServiceAcmeProbeResult *av =
        MFQQNotificationServiceInspectAcme(@"1234567890|1|21|0");
    MFAssert(av.componentCount == 4 && !av.ordinaryMessageFormat &&
                 av.candidates.count == 0,
             @"the AV four-part format must never enter ordinary protobuf parsing");

    MFQQNotificationServiceAcmeProbeResult *malformed =
        MFQQNotificationServiceInspectAcme(@"not-base64|57392");
    MFAssert(malformed.ordinaryMessageFormat && !malformed.base64Decoded &&
                 !malformed.protobufValid && malformed.candidates.count == 0,
             @"invalid Base64 must fail closed without candidate production");
    MFAssertRowsContainNoPrivateValues(
        MFQQNotificationServiceProtobufLogRows(malformed));

    NSMutableData *oversizedField = [NSMutableData data];
    MFAppendVarint(oversizedField, ((1ULL << 32) + 1) << 3);
    MFAppendVarint(oversizedField, 1);
    NSString *oversizedAcme = [NSString stringWithFormat:@"%@|57392",
        [oversizedField base64EncodedStringWithOptions:0]];
    MFQQNotificationServiceAcmeProbeResult *oversized =
        MFQQNotificationServiceInspectAcme(oversizedAcme);
    MFAssert(!oversized.protobufValid && oversized.candidates.count == 0,
             @"field numbers must be bounded before narrowing to uint32_t");
}

static void MFTestThreePartFormatProducesDiagnosticOnlyCandidates(void) {
    MFQQNotificationServiceAcmeProbeResult *result =
        MFQQNotificationServiceInspectAcme(
            @"9876543210|1756900000000|1");

    MFAssert(result.componentCount == 3 && !result.ordinaryMessageFormat &&
                 result.candidates.count == 0,
             @"a three-part format must not masquerade as the protobuf contract");
    MFAssert(result.diagnosticComponentCandidates.count == 3,
             @"each numeric three-part component must remain diagnostic-only");
    MFQQNotificationServiceProtobufCandidate *first = nil;
    for (MFQQNotificationServiceProtobufCandidate *candidate in
            result.diagnosticComponentCandidates) {
        if ([candidate.path isEqualToString:@"acme.component[0]"]) {
            first = candidate;
            break;
        }
    }
    MFAssert(first.value == 9876543210ULL,
             @"the first diagnostic component must remain process-local");

    NSArray<NSString *> *shapeRows =
        MFQQNotificationServiceProtobufLogRows(result);
    NSString *firstShape =
        MFRow(shapeRows, @"scope=acme-component index=0 ");
    NSString *typeShape =
        MFRow(shapeRows, @"scope=acme-component index=2 ");
    MFAssert([firstShape containsString:@"length=10"] &&
                 [firstShape containsString:@"digitOnly=1"] &&
                 [firstShape containsString:@"numericCategory=large"],
             @"the possible identity component may expose only its shape");
    MFAssert([typeShape containsString:@"numericCategory=one"],
             @"the possible type component may expose only a coarse category");

    MFAssertRowsContainNoPrivateValues(shapeRows);
}

static void MFTestThreePartProducerAdmissionUsesTimestampAndShape(void) {
    MFQQNotificationServiceAcmeProbeResult *valid =
        MFQQNotificationServiceInspectAcme(
            @"9876543210|1756900000|12345");
    NSString *reason = nil;
    uint64_t peerUIN =
        MFQQNotificationServiceValidatedThreePartPeerUIN(
            valid, 1756900010, &reason);
    MFAssert(peerUIN == 9876543210ULL &&
                 [reason isEqualToString:@"admitted"],
             @"the exact three-part shape and near timestamp must be admitted");

    MFQQNotificationServiceAcmeProbeResult *stale =
        MFQQNotificationServiceInspectAcme(
            @"9876543210|1750000000|12345");
    MFAssert(MFQQNotificationServiceValidatedThreePartPeerUIN(
                 stale, 1756900010, &reason) == 0 &&
                 [reason isEqualToString:@"timestamp-out-of-range"],
             @"stale timestamps must fail closed");

    MFQQNotificationServiceAcmeProbeResult *wrongTypeShape =
        MFQQNotificationServiceInspectAcme(
            @"9876543210|1756900000|1234");
    MFAssert(MFQQNotificationServiceValidatedThreePartPeerUIN(
                 wrongTypeShape, 1756900010, &reason) == 0 &&
                 [reason isEqualToString:@"type-shape-invalid"],
             @"non-five-digit type/route components must fail closed");

    MFQQNotificationServiceAcmeProbeResult *leadingZero =
        MFQQNotificationServiceInspectAcme(
            @"0987654321|1756900000|12345");
    MFAssert(MFQQNotificationServiceValidatedThreePartPeerUIN(
                 leadingZero, 1756900010, &reason) == 0,
             @"noncanonical identity components must fail closed");
}

int main(void) {
    @autoreleasepool {
        MFTestOrdinaryAcmeDecodesOnlyTwoObservedCandidates();
        MFTestAVAndMalformedFormatsFailClosed();
        MFTestThreePartFormatProducesDiagnosticOnlyCandidates();
        MFTestThreePartProducerAdmissionUsesTimestampAndShape();
        puts("MFQQNotificationServiceProtobufProbe tests passed");
    }
    return 0;
}
