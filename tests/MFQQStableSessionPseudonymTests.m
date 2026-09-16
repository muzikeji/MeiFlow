#import "../QuickReply/MFQQStableSessionPseudonym.h"

#include <sys/stat.h>
#include <unistd.h>

static void MFAssert(BOOL condition, NSString *message) {
    if (condition) {
        return;
    }
    fprintf(stderr, "MFQQStableSessionPseudonym test failed: %s\n",
            message.UTF8String);
    exit(1);
}

static NSURL *MFTemporaryDirectory(void) {
    char templatePath[] = "/private/tmp/mf-qq-pseudonym.XXXXXX";
    char *path = mkdtemp(templatePath);
    MFAssert(path != NULL, @"temporary directory creation failed");
    return [NSURL fileURLWithPath:[NSString stringWithUTF8String:path]
                     isDirectory:YES];
}

static NSString *MFHex(NSData *data) {
    const unsigned char *bytes = data.bytes;
    NSMutableString *result = [NSMutableString
        stringWithCapacity:data.length * 2];
    for (NSUInteger index = 0; index < data.length; index += 1) {
        [result appendFormat:@"%02x", bytes[index]];
    }
    return result;
}

static mode_t MFMode(NSURL *url) {
    struct stat status = {0};
    MFAssert(lstat(url.path.fileSystemRepresentation, &status) == 0,
             @"expected path is absent");
    return status.st_mode;
}

static void MFTestGoldenPseudonym(void) {
    unsigned char keyBytes[32] = {0};
    for (NSUInteger index = 0; index < sizeof(keyBytes); index += 1) {
        keyBytes[index] = (unsigned char)index;
    }
    NSData *key = [NSData dataWithBytes:keyBytes length:sizeof(keyBytes)];
    NSData *c2c = MFQQStableSessionPseudonym(
        key, 1, @"uid-12345678", 123456789012345LL);
    NSData *group = MFQQStableSessionPseudonym(
        key, 2, @"uid-12345678", 123456789012345LL);
    NSData *shortGroup = MFQQStableSessionPseudonym(key, 2, @"1234567", 1234567);
    MFAssert(shortGroup.length == 32 && [shortGroup isEqualToData:
        MFQQStableSessionPseudonym(key, 2, @"1234567", 1234567)],
        @"native seven-character group UID must have a stable pseudonym");
    MFAssert(c2c.length == 32 && group.length == 32,
             @"HMAC output must be exactly 32 bytes");
    MFAssert([[MFHex(c2c) lowercaseString] isEqualToString:
        @"42c3af53a63f4443878cb6ced4d7329be6bf75c56a3b59c5d0a2309f388e3971"],
        @"C2C golden vector changed");
    MFAssert([[MFHex(group) lowercaseString] isEqualToString:
        @"44ba634538f1ed86d720a644b0a6b2f0f83f345def2d87e545a17bfe7a737a02"],
        @"group golden vector changed");
    MFAssert(![c2c isEqualToData:group],
             @"chat type must be domain-separated");
    MFAssert(MFQQStableSessionPseudonym(
        [NSData data], 1, @"uid-12345678", 123456789012345LL) == nil,
        @"wrong key length must fail closed");
    MFAssert(MFQQStableSessionPseudonym(
        key, 3, @"uid-12345678", 123456789012345LL) == nil,
        @"unsupported chat type must fail closed");
}

static void MFTestCreateReloadAndPartialRotation(void) {
    NSURL *root = MFTemporaryDirectory();
    NSURL *directory = [root URLByAppendingPathComponent:@"keys"
                                             isDirectory:YES];
    NSError *error = nil;
    MFQQPseudonymKeyMaterial *first =
        [MFQQPseudonymKeyMaterial loadOrCreateInDirectoryURL:directory
                                                       error:&error];
    MFAssert(first != nil && error == nil, @"initial key creation failed");
    MFAssert(first.key.length == 32 &&
             [[NSUUID alloc] initWithUUIDString:first.keyID] != nil,
             @"created key material has invalid shape");
    MFAssert(S_ISDIR(MFMode(directory)) &&
             (MFMode(directory) & 0777) == 0700,
             @"key directory permissions are not 0700");
    NSURL *materialURL = [directory
        URLByAppendingPathComponent:@"qq-pseudonym-material-v1.bin"];
    MFAssert(S_ISREG(MFMode(materialURL)) &&
             (MFMode(materialURL) & 0777) == 0600,
             @"material file permissions are not 0600");
    NSDictionary *materialAttributes = [[NSFileManager defaultManager]
        attributesOfItemAtPath:materialURL.path error:nil];
    MFAssert([materialAttributes[NSFileSize] unsignedLongLongValue] == 76,
             @"key and key ID are not stored in one exact atomic record");

    MFQQPseudonymKeyMaterial *second =
        [MFQQPseudonymKeyMaterial loadOrCreateInDirectoryURL:directory
                                                       error:&error];
    MFAssert([first.key isEqualToData:second.key] &&
             [first.keyID isEqualToString:second.keyID],
             @"same-directory reload did not preserve key material");

    NSData *invalidMaterial = [@"invalid" dataUsingEncoding:
        NSUTF8StringEncoding];
    MFAssert([invalidMaterial writeToURL:materialURL
                                options:NSDataWritingAtomic
                                  error:&error],
             @"invalid-material setup failed");
    [[NSFileManager defaultManager]
        setAttributes:@{NSFilePosixPermissions: @0600}
         ofItemAtPath:materialURL.path error:nil];
    MFQQPseudonymKeyMaterial *rotated =
        [MFQQPseudonymKeyMaterial loadOrCreateInDirectoryURL:directory
                                                       error:&error];
    MFAssert(rotated != nil && error == nil,
             @"invalid atomic material was not rotated");
    MFAssert(![rotated.key isEqualToData:first.key] &&
             ![rotated.keyID isEqualToString:first.keyID],
             @"partial key pair reused old material");
    [[NSFileManager defaultManager] removeItemAtURL:root error:nil];
}

static void MFTestUnsafeFilesystemFailsClosed(void) {
    NSURL *wideRoot = MFTemporaryDirectory();
    NSURL *wideDirectory = [wideRoot URLByAppendingPathComponent:@"keys"
                                                      isDirectory:YES];
    [[NSFileManager defaultManager] createDirectoryAtURL:wideDirectory
                              withIntermediateDirectories:NO
                                               attributes:@{
        NSFilePosixPermissions: @0755
    } error:nil];
    MFAssert([MFQQPseudonymKeyMaterial
        loadOrCreateInDirectoryURL:wideDirectory error:nil] == nil,
        @"wide-permission directory was accepted");
    [[NSFileManager defaultManager] removeItemAtURL:wideRoot error:nil];

    NSURL *linkRoot = MFTemporaryDirectory();
    NSURL *linkDirectory = [linkRoot URLByAppendingPathComponent:@"keys"
                                                      isDirectory:YES];
    [[NSFileManager defaultManager] createDirectoryAtURL:linkDirectory
                              withIntermediateDirectories:NO
                                               attributes:@{
        NSFilePosixPermissions: @0700
    } error:nil];
    NSURL *materialURL = [linkDirectory
        URLByAppendingPathComponent:@"qq-pseudonym-material-v1.bin"];
    MFAssert(symlink("/dev/null",
                     materialURL.path.fileSystemRepresentation) == 0,
             @"symlink setup failed");
    MFAssert([MFQQPseudonymKeyMaterial
        loadOrCreateInDirectoryURL:linkDirectory error:nil] == nil,
        @"symlink key file was accepted");
    [[NSFileManager defaultManager] removeItemAtURL:linkRoot error:nil];
}

int main(void) {
    @autoreleasepool {
        MFTestGoldenPseudonym();
        MFTestCreateReloadAndPartialRotation();
        MFTestUnsafeFilesystemFailsClosed();
        puts("MFQQStableSessionPseudonym tests passed");
    }
    return 0;
}
