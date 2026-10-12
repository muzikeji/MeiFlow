#import "MFDiagnosticPaths.h"
#import "../MFConstants.h"
#include <fcntl.h>
#include <sys/stat.h>
#include <unistd.h>
#include <errno.h>
#import <CommonCrypto/CommonDigest.h>
#if __has_include(<roothide.h>) && !defined(MF_DIAGNOSTIC_TESTING)
#import <roothide.h>
#endif

NSString * const MFDiagnosticControlNotification = @"com.xcode.meiflow.diagnostics.control";
NSString * const MFDiagnosticPortName = MF_NS(MF_PORT_DIAGNOSTICS);
NSString *MFDiagnosticInstalledPath(NSString *path) {
#if __has_include(<roothide.h>) && !defined(MF_DIAGNOSTIC_TESTING)
    return jbroot(path);
#else
    return path;
#endif
}
NSString *MFDiagnosticRootDirectory(void) {
    return MFDiagnosticInstalledPath(@"/var/mobile/Library/Logs/MeiFlowDiagnostics");
}
NSString *MFDiagnosticControlPath(void) {
    return MFDiagnosticInstalledPath(@"/var/mobile/Library/Preferences/com.xcode.meiflow.diagnostics-control.json");
}
BOOL MFDiagnosticIdentifierIsValid(id value) {
    return [value isKindOfClass:NSString.class] && [value length] == 36 &&
        [[NSUUID alloc] initWithUUIDString:value] != nil;
}
NSDictionary *MFDiagnosticReadJSON(NSString *path, NSUInteger limit) {
    int fd = open(path.fileSystemRepresentation, O_RDONLY | O_NOFOLLOW | O_CLOEXEC);
    if (fd < 0) return nil;
    struct stat st;
    if (fstat(fd, &st) != 0 || !S_ISREG(st.st_mode) || st.st_size <= 0 ||
        (limit && (unsigned long long)st.st_size > limit)) { close(fd); return nil; }
    NSMutableData *data = [NSMutableData dataWithLength:(NSUInteger)st.st_size];
    size_t offset = 0;
    while (offset < data.length) {
        ssize_t count = read(fd, (uint8_t *)data.mutableBytes + offset, data.length - offset);
        if (count < 0 && errno == EINTR) continue;
        if (count <= 0) { close(fd); return nil; }
        offset += (size_t)count;
    }
    close(fd);
    id result = [NSJSONSerialization JSONObjectWithData:data options:0 error:NULL];
    return [result isKindOfClass:NSDictionary.class] ? result : nil;
}
void MFDiagnosticProtectPath(NSString *path, BOOL directory) {
#if !defined(MF_DIAGNOSTIC_TESTING)
    if (geteuid() == 0) {
        // Root owns reports; mobile can read, but cannot replace report directories
        // with symlinks that would redirect privileged writes.
        chown(path.fileSystemRepresentation, 0, 501);
        chmod(path.fileSystemRepresentation, directory ? 0750 : 0640);
        return;
    }
#endif
    chmod(path.fileSystemRepresentation, directory ? 0700 : 0600);
}
BOOL MFDiagnosticWriteJSON(NSDictionary *value, NSString *path, BOOL daemonOwned) {
    NSData *data = [NSJSONSerialization dataWithJSONObject:value options:NSJSONWritingPrettyPrinted error:NULL];
    if (!data || ![data writeToFile:path options:NSDataWritingAtomic error:NULL]) return NO;
    if (daemonOwned) MFDiagnosticProtectPath(path, NO);
    else chmod(path.fileSystemRepresentation, 0600);
    return YES;
}

NSDictionary *MFDiagnosticFileIdentity(NSString *path, NSError **error) {
    int fd=open(path.fileSystemRepresentation,O_RDONLY|O_NOFOLLOW|O_CLOEXEC);
    struct stat before,after;
    if(fd<0 || fstat(fd,&before)!=0 || !S_ISREG(before.st_mode)) {
        if(error) *error=[NSError errorWithDomain:NSPOSIXErrorDomain code:fd<0 ? errno : EINVAL userInfo:nil];
        if(fd>=0) close(fd); return nil;
    }
    CC_SHA256_CTX hash; CC_SHA256_Init(&hash);
    uint8_t bytes[65536]; uint64_t total=0; int failure=0;
    for(;;) {
        ssize_t n=read(fd,bytes,sizeof(bytes));
        if(n<0 && errno==EINTR) continue;
        if(n<0) {failure=errno;break;} if(!n) break;
        total+=(uint64_t)n; CC_SHA256_Update(&hash,bytes,(CC_LONG)n);
    }
    if(fstat(fd,&after)!=0 || before.st_size!=after.st_size || total!=(uint64_t)after.st_size) failure=EIO;
    close(fd);
    if(failure) {if(error) *error=[NSError errorWithDomain:NSPOSIXErrorDomain code:failure userInfo:nil];return nil;}
    unsigned char digest[CC_SHA256_DIGEST_LENGTH]; CC_SHA256_Final(digest,&hash);
    NSMutableString *hex=[NSMutableString new];
    for(NSUInteger i=0;i<sizeof(digest);i++) [hex appendFormat:@"%02x",digest[i]];
    return @{@"name":path.lastPathComponent,@"bytes":@(total),@"sha256":hex};
}
