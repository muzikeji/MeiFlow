#import "../QuickReply/Shared/MFNotificationIdentityMaterial.h"

#import <Foundation/Foundation.h>

#include <string.h>

static void MFAssert(BOOL condition, NSString *message) {
    if (!condition) {
        fprintf(stderr,
                "MFQQNotificationIdentityMaterial test failed: %s\n",
                message.UTF8String);
        exit(1);
    }
}

static NSData *MFKey(uint8_t firstByte) {
    NSMutableData *key = [NSMutableData dataWithLength:32];
    uint8_t *bytes = key.mutableBytes;
    for (NSUInteger index = 0; index < key.length; index += 1) {
        bytes[index] = (uint8_t)(firstByte + index);
    }
    return key;
}

static NSURL *MFTemporaryDirectory(void) {
    NSURL *URL = [NSURL fileURLWithPath:[NSTemporaryDirectory()
        stringByAppendingPathComponent:NSUUID.UUID.UUIDString]
                                 isDirectory:YES];
    NSError *error = nil;
    BOOL created = [NSFileManager.defaultManager
        createDirectoryAtURL:URL
  withIntermediateDirectories:NO
                   attributes:@{NSFilePosixPermissions: @0700}
                        error:&error];
    MFAssert(created && error == nil, @"temporary directory creation failed");
    return URL;
}

static NSString *MFHex(NSData *data) {
    const uint8_t *bytes = data.bytes;
    NSMutableString *hex = [NSMutableString string];
    for (NSUInteger index = 0; index < data.length; index += 1) {
        [hex appendFormat:@"%02x", bytes[index]];
    }
    return hex;
}

static void MFTestNotificationPseudonymGoldenVector(void) {
    NSData *pseudonym = MFQQNotificationPeerUINPseudonym(
        MFKey(0), 1234567890ULL);
    MFAssert([MFHex(pseudonym) isEqualToString:
        @"3f124e9b64f00a41b9bb6926fbb117a9dd72dbff60ff554885c16969ee6c8456"],
        @"notification pseudonym changed its independent golden domain");
    MFAssert(MFQQNotificationPeerUINPseudonym(MFKey(0), 0) == nil,
             @"zero UIN must fail closed");
    MFAssert(MFQQNotificationPeerUINPseudonym([NSData data], 1) == nil,
             @"wrong key length must fail closed");
}

static void MFTestMirrorAndReadOnlyReload(void) {
    NSURL *directoryURL = MFTemporaryDirectory();
    NSData *key = MFKey(0x20);
    NSString *keyID = @"11111111-2222-3333-4444-555555555555";
    NSError *error = nil;

    MFAssert(MFMirrorNotificationIdentityMaterial(
                 MFQuickReplyPlatformQQ,
                 key, keyID, directoryURL, &error) && error == nil,
             @"main-writer mirror failed");
    MFNotificationIdentityKeyMaterial *loaded =
        MFLoadNotificationIdentityMaterialReadOnly(MFQuickReplyPlatformQQ, directoryURL, &error);
    MFAssert(loaded != nil && [loaded.key isEqualToData:key] &&
                 [loaded.keyID isEqualToString:keyID] && error == nil,
             @"extension-style read-only reload changed key material");

    NSArray<NSString *> *contents = [NSFileManager.defaultManager
        contentsOfDirectoryAtPath:directoryURL.path error:nil];
    MFAssert(contents.count == 1 &&
                 [contents.firstObject isEqualToString:
                    MFNotificationIdentityMaterialFileName(MFQuickReplyPlatformQQ)],
             @"mirror must create exactly one versioned material file");

    [NSFileManager.defaultManager removeItemAtURL:directoryURL error:nil];
}

static void MFTestMainWriterCanAtomicallyRefreshStaleMaterial(void) {
    NSURL *directoryURL = MFTemporaryDirectory();
    NSData *firstKey = MFKey(0x10);
    NSData *secondKey = MFKey(0x40);
    NSString *firstID = @"aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee";
    NSString *secondID = @"01234567-89ab-cdef-0123-456789abcdef";

    MFAssert(MFMirrorNotificationIdentityMaterial(
                 MFQuickReplyPlatformQQ,
                 firstKey, firstID, directoryURL, nil),
             @"initial mirror failed");
    MFAssert(MFMirrorNotificationIdentityMaterial(
                 MFQuickReplyPlatformQQ,
                 secondKey, secondID, directoryURL, nil),
             @"atomic refresh failed");
    MFNotificationIdentityKeyMaterial *loaded =
        MFLoadNotificationIdentityMaterialReadOnly(MFQuickReplyPlatformQQ, directoryURL, nil);
    MFAssert([loaded.key isEqualToData:secondKey] &&
                 [loaded.keyID isEqualToString:secondID],
             @"read-only load did not observe the refreshed material");

    [NSFileManager.defaultManager removeItemAtURL:directoryURL error:nil];
}

static void MFTestReadOnlyAndUnsafePathsFailClosed(void) {
    NSURL *directoryURL = MFTemporaryDirectory();
    NSURL *materialURL = [directoryURL URLByAppendingPathComponent:
        MFNotificationIdentityMaterialFileName(MFQuickReplyPlatformQQ)];
    NSError *error = nil;
    MFAssert(MFLoadNotificationIdentityMaterialReadOnly(
                 MFQuickReplyPlatformQQ,
                 directoryURL, &error) == nil,
             @"read-only load must not create missing material");
    MFAssert(![NSFileManager.defaultManager
                 fileExistsAtPath:materialURL.path],
             @"read-only load created a material file");

    NSURL *targetURL = [directoryURL URLByAppendingPathComponent:@"target"];
    [MFKey(0x30) writeToURL:targetURL atomically:YES];
    BOOL linked = [NSFileManager.defaultManager
        createSymbolicLinkAtURL:materialURL
          withDestinationURL:targetURL
                         error:nil];
    MFAssert(linked, @"test symlink creation failed");
    MFAssert(MFLoadNotificationIdentityMaterialReadOnly(
                 MFQuickReplyPlatformQQ,
                 directoryURL, nil) == nil,
             @"read-only loader followed an unsafe symlink");
    MFAssert(!MFMirrorNotificationIdentityMaterial(
                 MFQuickReplyPlatformQQ,
                 MFKey(0x60),
                 @"aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee",
                 directoryURL,
                 nil),
             @"main writer replaced an unsafe symlink");

    [NSFileManager.defaultManager removeItemAtURL:directoryURL error:nil];
}

static void MFTestCandidateStringContainsNoRawUIN(void) {
    NSData *pseudonym = MFQQNotificationPeerUINPseudonym(
        MFKey(0), 1234567890ULL);
    NSString *candidate = MFNotificationPseudonymCandidateString(
        MFQuickReplyPlatformQQ,
        @"11111111-2222-3333-4444-555555555555", pseudonym);
    MFAssert([candidate hasPrefix:@"qqp1:"] && candidate.length < 128,
             @"candidate string schema is invalid");
    MFAssert([candidate rangeOfString:@"1234567890"].location == NSNotFound,
             @"candidate string leaked the raw UIN");
    MFAssert(MFNotificationPseudonymCandidateString(
                 MFQuickReplyPlatformQQ,
                 @"not-a-uuid", pseudonym) == nil,
             @"invalid key IDs must fail closed");
}

int main(void) {
    @autoreleasepool {
        MFTestNotificationPseudonymGoldenVector();
        MFTestMirrorAndReadOnlyReload();
        MFTestMainWriterCanAtomicallyRefreshStaleMaterial();
        MFTestReadOnlyAndUnsafePathsFailClosed();
        MFTestCandidateStringContainsNoRawUIN();
        puts("MFQQNotificationIdentityMaterial tests passed");
    }
    return 0;
}
