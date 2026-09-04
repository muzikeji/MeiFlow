#import "MFQQNotificationServiceProtobufProbe.h"

#import <stdint.h>

static NSUInteger const MFQQNotificationServiceMaximumAcmeLength = 131072;
static NSUInteger const MFQQNotificationServiceMaximumAcmeComponents = 8;
static NSUInteger const MFQQNotificationServiceMaximumProtobufBytes = 65536;
static NSUInteger const MFQQNotificationServiceMaximumFieldCount = 128;

@interface MFQQNotificationServiceProtobufCandidate ()

@property (nonatomic, copy, readwrite) NSString *path;
@property (nonatomic, assign, readwrite) uint64_t value;
@property (nonatomic, assign, readwrite) NSUInteger occurrenceCount;
@property (nonatomic, assign, readwrite) BOOL consistent;
@property (nonatomic, assign, readwrite) NSUInteger encodedByteCount;
@property (nonatomic, assign, readwrite) NSUInteger decimalDigitCount;
@property (nonatomic, copy, readwrite) NSString *numericCategory;
@property (nonatomic, assign, readwrite) BOOL diagnosticOnly;

- (instancetype)initWithPath:(NSString *)path
                        value:(uint64_t)value
              occurrenceCount:(NSUInteger)occurrenceCount
                   consistent:(BOOL)consistent
             encodedByteCount:(NSUInteger)encodedByteCount
               diagnosticOnly:(BOOL)diagnosticOnly;

@end

@implementation MFQQNotificationServiceProtobufCandidate

- (instancetype)initWithPath:(NSString *)path
                        value:(uint64_t)value
              occurrenceCount:(NSUInteger)occurrenceCount
                   consistent:(BOOL)consistent
             encodedByteCount:(NSUInteger)encodedByteCount
               diagnosticOnly:(BOOL)diagnosticOnly {
    self = [super init];
    if (self == nil) {
        return nil;
    }
    _path = [path copy];
    _value = value;
    _occurrenceCount = occurrenceCount;
    _consistent = consistent;
    _encodedByteCount = encodedByteCount;
    _diagnosticOnly = diagnosticOnly;
    NSUInteger digits = 1;
    for (uint64_t remaining = value; remaining >= 10; remaining /= 10) {
        digits += 1;
    }
    _decimalDigitCount = digits;
    if (value == 0) {
        _numericCategory = @"zero";
    } else if (value == 1) {
        _numericCategory = @"one";
    } else if (value <= 9) {
        _numericCategory = @"small2To9";
    } else if (value <= 99) {
        _numericCategory = @"small10To99";
    } else {
        _numericCategory = @"large";
    }
    return self;
}

- (NSString *)description {
    return [NSString stringWithFormat:
        @"path=%@ occurrences=%lu consistent=%d encodedBytes=%lu decimalDigits=%lu numericCategory=%@ diagnosticOnly=%d rawValueLogged=0",
        self.path,
        (unsigned long)self.occurrenceCount,
        self.consistent,
        (unsigned long)self.encodedByteCount,
        (unsigned long)self.decimalDigitCount,
        self.numericCategory,
        self.diagnosticOnly];
}

@end

@interface MFQQNotificationServiceAcmeProbeResult ()

@property (nonatomic, assign, readwrite) BOOL acmePresent;
@property (nonatomic, assign, readwrite) BOOL acmeIsString;
@property (nonatomic, assign, readwrite) NSUInteger acmeLength;
@property (nonatomic, assign, readwrite) NSUInteger componentCount;
@property (nonatomic, assign, readwrite) BOOL ordinaryMessageFormat;
@property (nonatomic, assign, readwrite) NSUInteger encodedComponentLength;
@property (nonatomic, assign, readwrite) NSUInteger routeComponentLength;
@property (nonatomic, assign, readwrite) BOOL routeDigitOnly;
@property (nonatomic, assign, readwrite) BOOL routeMatchesOrdinaryMessage;
@property (nonatomic, assign, readwrite) BOOL base64Decoded;
@property (nonatomic, assign, readwrite) NSUInteger protobufByteCount;
@property (nonatomic, assign, readwrite) BOOL protobufValid;
@property (nonatomic, assign, readwrite) NSUInteger fieldCount;
@property (nonatomic, assign, readwrite) BOOL traversalTruncated;
@property (nonatomic, copy, readwrite)
    NSArray<MFQQNotificationServiceProtobufCandidate *> *candidates;
@property (nonatomic, copy, readwrite)
    NSArray<MFQQNotificationServiceProtobufCandidate *> *
        diagnosticComponentCandidates;
@property (nonatomic, copy) NSArray<NSString *> *componentShapeRows;

- (instancetype)initPrivate;

@end

@implementation MFQQNotificationServiceAcmeProbeResult

- (instancetype)initPrivate {
    self = [super init];
    if (self != nil) {
        _candidates = @[];
        _diagnosticComponentCandidates = @[];
        _componentShapeRows = @[];
    }
    return self;
}

- (NSString *)description {
    return [MFQQNotificationServiceProtobufLogRows(self)
        componentsJoinedByString:@" "];
}

@end

typedef struct {
    BOOL present;
    uint64_t value;
    NSUInteger occurrenceCount;
    BOOL consistent;
    NSUInteger encodedByteCount;
} MFQQNotificationServiceCandidateState;

static BOOL MFQQNotificationServiceReadVarint(
    const uint8_t *bytes,
    NSUInteger length,
    NSUInteger *offset,
    uint64_t *value,
    NSUInteger *encodedByteCount
) {
    if (bytes == NULL || offset == NULL || value == NULL ||
        encodedByteCount == NULL || *offset > length) {
        return NO;
    }
    uint64_t decoded = 0;
    NSUInteger start = *offset;
    for (NSUInteger index = 0; index < 10; index += 1) {
        if (*offset >= length) {
            return NO;
        }
        uint8_t byte = bytes[*offset];
        *offset += 1;
        if (index == 9 && (byte & 0xfe) != 0) {
            return NO;
        }
        decoded |= ((uint64_t)(byte & 0x7f)) << (index * 7);
        if ((byte & 0x80) == 0) {
            *value = decoded;
            *encodedByteCount = *offset - start;
            return YES;
        }
    }
    return NO;
}

static BOOL MFQQNotificationServiceSkipField(
    const uint8_t *bytes,
    NSUInteger length,
    NSUInteger wireType,
    NSUInteger *offset
) {
    if (wireType == 0) {
        uint64_t ignoredValue = 0;
        NSUInteger ignoredLength = 0;
        return MFQQNotificationServiceReadVarint(
            bytes, length, offset, &ignoredValue, &ignoredLength);
    }
    if (wireType == 1) {
        if (*offset > length || length - *offset < 8) {
            return NO;
        }
        *offset += 8;
        return YES;
    }
    if (wireType == 2) {
        uint64_t fieldLength = 0;
        NSUInteger lengthBytes = 0;
        if (!MFQQNotificationServiceReadVarint(
                bytes, length, offset, &fieldLength, &lengthBytes) ||
            fieldLength > NSUIntegerMax || *offset > length ||
            (NSUInteger)fieldLength > length - *offset) {
            return NO;
        }
        *offset += (NSUInteger)fieldLength;
        return YES;
    }
    if (wireType == 5) {
        if (*offset > length || length - *offset < 4) {
            return NO;
        }
        *offset += 4;
        return YES;
    }
    return NO;
}

static void MFQQNotificationServiceRecordCandidate(
    MFQQNotificationServiceCandidateState *state,
    uint64_t value,
    NSUInteger encodedByteCount
) {
    if (!state->present) {
        state->present = YES;
        state->value = value;
        state->occurrenceCount = 1;
        state->consistent = YES;
        state->encodedByteCount = encodedByteCount;
        return;
    }
    state->occurrenceCount += 1;
    if (state->value != value ||
        state->encodedByteCount != encodedByteCount) {
        state->consistent = NO;
    }
}

static BOOL MFQQNotificationServiceReadLengthDelimitedRange(
    const uint8_t *bytes,
    NSUInteger length,
    NSUInteger *offset,
    const uint8_t **fieldBytes,
    NSUInteger *fieldLength
) {
    uint64_t decodedLength = 0;
    NSUInteger lengthBytes = 0;
    if (!MFQQNotificationServiceReadVarint(
            bytes, length, offset, &decodedLength, &lengthBytes) ||
        decodedLength > NSUIntegerMax || *offset > length ||
        (NSUInteger)decodedLength > length - *offset) {
        return NO;
    }
    *fieldBytes = bytes + *offset;
    *fieldLength = (NSUInteger)decodedLength;
    *offset += *fieldLength;
    return YES;
}

static BOOL MFQQNotificationServiceParseContent(
    const uint8_t *bytes,
    NSUInteger length,
    NSUInteger *fieldCount,
    BOOL *traversalTruncated,
    MFQQNotificationServiceCandidateState *contentField1
) {
    NSUInteger offset = 0;
    while (offset < length) {
        if (*fieldCount >= MFQQNotificationServiceMaximumFieldCount) {
            *traversalTruncated = YES;
            return NO;
        }
        *fieldCount += 1;
        uint64_t tag = 0;
        NSUInteger tagLength = 0;
        if (!MFQQNotificationServiceReadVarint(
                bytes, length, &offset, &tag, &tagLength)) {
            return NO;
        }
        uint64_t fieldNumber = tag >> 3;
        NSUInteger wireType = (NSUInteger)(tag & 7);
        if (fieldNumber == 0 || fieldNumber > 0x1fffffff) {
            return NO;
        }
        if (fieldNumber == 1) {
            if (wireType != 0) {
                return NO;
            }
            uint64_t value = 0;
            NSUInteger encodedByteCount = 0;
            if (!MFQQNotificationServiceReadVarint(
                    bytes, length, &offset, &value,
                    &encodedByteCount)) {
                return NO;
            }
            MFQQNotificationServiceRecordCandidate(
                contentField1, value, encodedByteCount);
            continue;
        }
        if (!MFQQNotificationServiceSkipField(
                bytes, length, wireType, &offset)) {
            return NO;
        }
    }
    return YES;
}

static BOOL MFQQNotificationServiceParseMsgBody(
    NSData *data,
    NSUInteger *fieldCount,
    BOOL *traversalTruncated,
    MFQQNotificationServiceCandidateState *msgBodyField8,
    MFQQNotificationServiceCandidateState *contentField1
) {
    const uint8_t *bytes = data.bytes;
    NSUInteger length = data.length;
    NSUInteger offset = 0;
    while (offset < length) {
        if (*fieldCount >= MFQQNotificationServiceMaximumFieldCount) {
            *traversalTruncated = YES;
            return NO;
        }
        *fieldCount += 1;
        uint64_t tag = 0;
        NSUInteger tagLength = 0;
        if (!MFQQNotificationServiceReadVarint(
                bytes, length, &offset, &tag, &tagLength)) {
            return NO;
        }
        uint64_t fieldNumber = tag >> 3;
        NSUInteger wireType = (NSUInteger)(tag & 7);
        if (fieldNumber == 0 || fieldNumber > 0x1fffffff) {
            return NO;
        }
        if (fieldNumber == 8) {
            if (wireType != 0) {
                return NO;
            }
            uint64_t value = 0;
            NSUInteger encodedByteCount = 0;
            if (!MFQQNotificationServiceReadVarint(
                    bytes, length, &offset, &value,
                    &encodedByteCount)) {
                return NO;
            }
            MFQQNotificationServiceRecordCandidate(
                msgBodyField8, value, encodedByteCount);
            continue;
        }
        if (fieldNumber == 7) {
            if (wireType != 2) {
                return NO;
            }
            const uint8_t *contentBytes = NULL;
            NSUInteger contentLength = 0;
            if (!MFQQNotificationServiceReadLengthDelimitedRange(
                    bytes, length, &offset, &contentBytes,
                    &contentLength) ||
                !MFQQNotificationServiceParseContent(
                    contentBytes, contentLength, fieldCount,
                    traversalTruncated, contentField1)) {
                return NO;
            }
            continue;
        }
        if (!MFQQNotificationServiceSkipField(
                bytes, length, wireType, &offset)) {
            return NO;
        }
    }
    return YES;
}

static BOOL MFQQNotificationServiceStringIsASCIIUnsignedInteger(
    NSString *value
) {
    if (![value isKindOfClass:NSString.class] || value.length == 0) {
        return NO;
    }
    for (NSUInteger index = 0; index < value.length; index += 1) {
        unichar character = [value characterAtIndex:index];
        if (character < '0' || character > '9') {
            return NO;
        }
    }
    return YES;
}

static BOOL MFQQNotificationServiceParseCanonicalDecimal(
    NSString *value,
    uint64_t *result
) {
    if (!MFQQNotificationServiceStringIsASCIIUnsignedInteger(value) ||
        value.length > 20 ||
        (value.length > 1 && [value characterAtIndex:0] == '0')) {
        return NO;
    }
    uint64_t parsed = 0;
    for (NSUInteger index = 0; index < value.length; index += 1) {
        uint64_t digit = [value characterAtIndex:index] - '0';
        if (parsed > (UINT64_MAX - digit) / 10) {
            return NO;
        }
        parsed = parsed * 10 + digit;
    }
    if (result != NULL) {
        *result = parsed;
    }
    return YES;
}

MFQQNotificationServiceAcmeProbeResult *
MFQQNotificationServiceInspectAcme(id acme) {
    MFQQNotificationServiceAcmeProbeResult *result =
        [[MFQQNotificationServiceAcmeProbeResult alloc] initPrivate];
    result.acmePresent = acme != nil;
    result.acmeIsString = [acme isKindOfClass:NSString.class];
    if (!result.acmeIsString) {
        return result;
    }

    NSString *string = acme;
    result.acmeLength = string.length;
    if (string.length == 0 ||
        string.length > MFQQNotificationServiceMaximumAcmeLength) {
        result.traversalTruncated =
            string.length > MFQQNotificationServiceMaximumAcmeLength;
        return result;
    }
    NSUInteger separatorCount = 0;
    for (NSUInteger index = 0; index < string.length; index += 1) {
        if ([string characterAtIndex:index] != '|') {
            continue;
        }
        separatorCount += 1;
        if (separatorCount >=
                MFQQNotificationServiceMaximumAcmeComponents) {
            result.componentCount = separatorCount + 1;
            result.traversalTruncated = YES;
            return result;
        }
    }
    NSArray<NSString *> *components =
        [string componentsSeparatedByString:@"|"];
    result.componentCount = components.count;
    result.routeMatchesOrdinaryMessage = [string hasSuffix:@"57392"];

    NSMutableArray<NSString *> *componentShapeRows =
        [NSMutableArray arrayWithCapacity:components.count];
    NSMutableArray<MFQQNotificationServiceProtobufCandidate *> *
        diagnosticCandidates = [NSMutableArray array];
    for (NSUInteger index = 0; index < components.count; index += 1) {
        NSString *component = components[index];
        BOOL digitOnly =
            MFQQNotificationServiceStringIsASCIIUnsignedInteger(component);
        uint64_t numericValue = 0;
        BOOL canonicalNumeric =
            MFQQNotificationServiceParseCanonicalDecimal(
                component, &numericValue);
        NSString *numericCategory = @"nonnumeric";
        if (digitOnly && !canonicalNumeric) {
            numericCategory = @"invalidDecimal";
        } else if (canonicalNumeric) {
            MFQQNotificationServiceProtobufCandidate *candidate =
                [[MFQQNotificationServiceProtobufCandidate alloc]
                    initWithPath:[NSString stringWithFormat:
                        @"acme.component[%lu]", (unsigned long)index]
                           value:numericValue
                 occurrenceCount:1
                      consistent:YES
                encodedByteCount:0
                  diagnosticOnly:YES];
            numericCategory = candidate.numericCategory;
            if (components.count == 3) {
                [diagnosticCandidates addObject:candidate];
            }
        }
        [componentShapeRows addObject:[NSString stringWithFormat:
            @"scope=acme-component index=%lu length=%lu digitOnly=%d numericCategory=%@ rawValueLogged=0",
            (unsigned long)index,
            (unsigned long)component.length,
            digitOnly,
            numericCategory]];
    }
    result.componentShapeRows = [componentShapeRows copy];
    if (components.count == 3) {
        result.diagnosticComponentCandidates =
            [diagnosticCandidates copy];
    }
    if (components.count != 2) {
        return result;
    }

    NSString *encoded = components[0];
    NSString *route = components[1];
    result.encodedComponentLength = encoded.length;
    result.routeComponentLength = route.length;
    result.routeDigitOnly =
        MFQQNotificationServiceStringIsASCIIUnsignedInteger(route);
    result.ordinaryMessageFormat =
        result.routeMatchesOrdinaryMessage && encoded.length > 0 &&
        encoded.length <= MFQQNotificationServiceMaximumAcmeLength;
    if (!result.ordinaryMessageFormat) {
        return result;
    }

    NSData *message = [[NSData alloc]
        initWithBase64EncodedString:encoded options:0];
    result.base64Decoded = message != nil && message.length > 0 &&
        message.length <= MFQQNotificationServiceMaximumProtobufBytes;
    result.protobufByteCount = message.length;
    if (!result.base64Decoded) {
        result.traversalTruncated =
            message.length > MFQQNotificationServiceMaximumProtobufBytes;
        return result;
    }

    MFQQNotificationServiceCandidateState msgBodyField8 = {0};
    MFQQNotificationServiceCandidateState contentField1 = {0};
    NSUInteger fieldCount = 0;
    BOOL traversalTruncated = NO;
    result.protobufValid = MFQQNotificationServiceParseMsgBody(
        message, &fieldCount, &traversalTruncated,
        &msgBodyField8, &contentField1);
    result.fieldCount = fieldCount;
    result.traversalTruncated = traversalTruncated;
    if (!result.protobufValid) {
        return result;
    }

    NSMutableArray<MFQQNotificationServiceProtobufCandidate *> *candidates =
        [NSMutableArray arrayWithCapacity:2];
    if (contentField1.present) {
        [candidates addObject:[[MFQQNotificationServiceProtobufCandidate alloc]
            initWithPath:@"msgBody.content.field1"
                   value:contentField1.value
         occurrenceCount:contentField1.occurrenceCount
              consistent:contentField1.consistent
        encodedByteCount:contentField1.encodedByteCount
          diagnosticOnly:NO]];
    }
    if (msgBodyField8.present) {
        [candidates addObject:[[MFQQNotificationServiceProtobufCandidate alloc]
            initWithPath:@"msgBody.field8"
                   value:msgBodyField8.value
         occurrenceCount:msgBodyField8.occurrenceCount
              consistent:msgBodyField8.consistent
        encodedByteCount:msgBodyField8.encodedByteCount
          diagnosticOnly:NO]];
    }
    result.candidates = [candidates copy];
    return result;
}

NSArray<NSString *> *MFQQNotificationServiceProtobufLogRows(
    MFQQNotificationServiceAcmeProbeResult *result
) {
    if (![result isKindOfClass:
            MFQQNotificationServiceAcmeProbeResult.class]) {
        return @[@"scope=acme resultValid=0 rawValueLogged=0"];
    }
    NSMutableArray<NSString *> *rows = [NSMutableArray arrayWithObject:
        [NSString stringWithFormat:
            @"scope=acme present=%d string=%d length=%lu components=%lu ordinaryMessageFormat=%d encodedLength=%lu routeLength=%lu routeDigitOnly=%d routeMatchesOrdinaryMessage=%d base64Decoded=%d protobufBytes=%lu protobufValid=%d fieldCount=%lu traversalTruncated=%d rawValueLogged=0",
            result.acmePresent,
            result.acmeIsString,
            (unsigned long)result.acmeLength,
            (unsigned long)result.componentCount,
            result.ordinaryMessageFormat,
            (unsigned long)result.encodedComponentLength,
            (unsigned long)result.routeComponentLength,
            result.routeDigitOnly,
            result.routeMatchesOrdinaryMessage,
            result.base64Decoded,
            (unsigned long)result.protobufByteCount,
            result.protobufValid,
            (unsigned long)result.fieldCount,
            result.traversalTruncated]];
    [rows addObjectsFromArray:result.componentShapeRows];
    for (MFQQNotificationServiceProtobufCandidate *candidate in
            result.candidates) {
        [rows addObject:[NSString stringWithFormat:
            @"scope=protobuf-candidate %@",
            candidate.description]];
    }
    return [rows copy];
}

static MFQQNotificationServiceProtobufCandidate *
MFQQNotificationServiceCandidateAtPath(
    NSArray<MFQQNotificationServiceProtobufCandidate *> *candidates,
    NSString *path
) {
    for (MFQQNotificationServiceProtobufCandidate *candidate in candidates) {
        if ([candidate.path isEqualToString:path]) {
            return candidate;
        }
    }
    return nil;
}

static void MFQQNotificationServiceSetAdmissionReason(
    NSString **reasonCode,
    NSString *reason
) {
    if (reasonCode != NULL) {
        *reasonCode = reason;
    }
}

uint64_t MFQQNotificationServiceValidatedThreePartPeerUIN(
    MFQQNotificationServiceAcmeProbeResult *result,
    uint64_t referenceUnixTime,
    NSString **reasonCode
) {
    MFQQNotificationServiceSetAdmissionReason(
        reasonCode, @"three-part-shape-invalid");
    if (![result isKindOfClass:
            MFQQNotificationServiceAcmeProbeResult.class] ||
        result.componentCount != 3 || result.traversalTruncated ||
        result.diagnosticComponentCandidates.count != 3 ||
        referenceUnixTime == 0) {
        return 0;
    }

    MFQQNotificationServiceProtobufCandidate *identity =
        MFQQNotificationServiceCandidateAtPath(
            result.diagnosticComponentCandidates,
            @"acme.component[0]");
    MFQQNotificationServiceProtobufCandidate *timestamp =
        MFQQNotificationServiceCandidateAtPath(
            result.diagnosticComponentCandidates,
            @"acme.component[1]");
    MFQQNotificationServiceProtobufCandidate *type =
        MFQQNotificationServiceCandidateAtPath(
            result.diagnosticComponentCandidates,
            @"acme.component[2]");
    if (identity == nil || !identity.diagnosticOnly ||
        !identity.consistent || identity.occurrenceCount != 1 ||
        identity.value == 0 || identity.value > INT64_MAX ||
        identity.decimalDigitCount < 5 ||
        identity.decimalDigitCount > 19) {
        MFQQNotificationServiceSetAdmissionReason(
            reasonCode, @"identity-shape-invalid");
        return 0;
    }
    if (timestamp == nil || !timestamp.diagnosticOnly ||
        !timestamp.consistent || timestamp.occurrenceCount != 1) {
        MFQQNotificationServiceSetAdmissionReason(
            reasonCode, @"timestamp-shape-invalid");
        return 0;
    }
    uint64_t timestampDelta = timestamp.value > referenceUnixTime ?
        timestamp.value - referenceUnixTime :
        referenceUnixTime - timestamp.value;
    if (timestampDelta > 24 * 60 * 60) {
        MFQQNotificationServiceSetAdmissionReason(
            reasonCode, @"timestamp-out-of-range");
        return 0;
    }
    if (type == nil || !type.diagnosticOnly || !type.consistent ||
        type.occurrenceCount != 1 || type.decimalDigitCount != 5) {
        MFQQNotificationServiceSetAdmissionReason(
            reasonCode, @"type-shape-invalid");
        return 0;
    }
    MFQQNotificationServiceSetAdmissionReason(reasonCode, @"admitted");
    return identity.value;
}
