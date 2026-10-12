#import "MFDiagnosticSessionStore.h"
#import "MFDiagnosticPaths.h"
#include <fcntl.h>
#include <unistd.h>
#include <sys/stat.h>
#include <errno.h>
#include <math.h>
#include <limits.h>

// stderr is a transport, not a severity. These errors are emitted by our
// native source; unknown diagnostics remain visible as warnings, never dropped.
static BOOL MFDiagnosticSourceLineIsError(NSString *line) {
    for (NSString *prefix in @[@"native-log-capability-unavailable:",
        @"native-stream-entry-error=", @"native-event-decode-unavailable ",
        @"native-event-exception ", @"native-json-encoding-error ",
        @"native-log-stream-create-failed:", @"native-stream-failed"]) {
        if ([line hasPrefix:prefix]) return YES;
    }
    return NO;
}

static BOOL MFDiagnosticUUID(id value) {
    return [value isKindOfClass:NSString.class] && [value length] == 36 &&
        [[NSUUID alloc] initWithUUIDString:value] != nil;
}
static NSString *MFDiagnosticStamp(NSDate *date, NSNumber *offset) {
    NSDateFormatter *formatter = [NSDateFormatter new];
    formatter.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
    formatter.timeZone = [NSTimeZone timeZoneForSecondsFromGMT:offset.integerValue];
    formatter.dateFormat = @"yyyy-MM-dd_HH-mm-ss-SSS";
    return [formatter stringFromDate:date];
}
@interface MFDiagnosticSessionStore ()
@property (nonatomic, copy) NSString *directory;
@property (nonatomic, strong, nullable) NSMutableDictionary *active;
@property (nonatomic, copy) NSString *lastError;
@property (nonatomic, assign) int descriptor;
@property (nonatomic, assign) NSTimeInterval nextCheckpoint;
@property (nonatomic, strong) NSMutableDictionary<NSString *,NSFileHandle *> *rawWriters;
@end

@implementation MFDiagnosticSessionStore
- (instancetype)initWithDirectory:(NSString *)directory {
    self = [super init];
    if (self) {
        _directory = [directory copy]; _descriptor = -1; _lastError = @"";
        NSError *error = nil;
        if (![NSFileManager.defaultManager createDirectoryAtPath:directory withIntermediateDirectories:YES
                attributes:@{NSFilePosixPermissions:@0700} error:&error])
            _lastError = error.localizedDescription ?: @"directory-create-failed";
        struct stat rootStat;
        if (lstat(directory.fileSystemRepresentation,&rootStat)!=0 || !S_ISDIR(rootStat.st_mode)) {
            _lastError=@"unsafe-report-directory"; return self;
        }
#if !defined(MF_DIAGNOSTIC_TESTING)
        if(geteuid()==0 && rootStat.st_uid!=0) { _lastError=@"report-directory-not-root-owned"; return self; }
#endif
        MFDiagnosticProtectPath(directory,YES);
        // Never resume an old capture automatically after the collector restarts.
        for (NSDictionary *report in [self reports]) {
            if ([report[@"state"] isEqual:@"recording"] || [report[@"state"] isEqual:@"stopping"]) {
                _active = [report mutableCopy];
                _active[@"state"] = @"interrupted";
                _active[@"reason"] = @"collector-restarted-end-time-is-recovery-time";
                if(!_active[@"endedAt"]) _active[@"endedAt"] = @(NSDate.date.timeIntervalSince1970);
                _active[@"complete"] = @NO;
                [self finalizeFileAndMetadata]; _active = nil;
            }
        }
    }
    return self;
}
- (void)dealloc { if (_descriptor >= 0) close(_descriptor); }
- (NSString *)pathForIdentifier:(NSString *)identifier {
    return [self.directory stringByAppendingPathComponent:identifier];
}
- (BOOL)persistMetadata {
    if (self.active == nil) return NO;
    NSString *path = [[self pathForIdentifier:self.active[@"id"]] stringByAppendingPathComponent:@"metadata.json"];
    NSError *error = nil;
    NSData *data = [NSJSONSerialization dataWithJSONObject:self.active options:NSJSONWritingPrettyPrinted error:&error];
    BOOL ok = data && [data writeToFile:path options:NSDataWritingAtomic error:&error];
    if (ok) MFDiagnosticProtectPath(path,NO);
    else self.lastError = error.localizedDescription ?: @"metadata-write-failed";
    return ok;
}
- (NSDictionary *)status {
    return @{@"ok":@(self.lastError.length == 0), @"error":self.lastError ?: @"",
        @"enabled":@([self.active[@"state"] isEqual:@"recording"]),
        @"stopping":@([self.active[@"state"] isEqual:@"stopping"]),
        @"session":self.active[@"id"] ?: @"", @"startedAt":self.active[@"startedAt"] ?: @0,
        @"expiresAt":@0, @"report":self.active ?: @{},
        @"sessionByteLimit":@0, @"durationLimit":@0};
}
- (NSArray<NSDictionary *> *)reports {
    NSMutableArray *result = [NSMutableArray new];
    for (NSString *name in [NSFileManager.defaultManager contentsOfDirectoryAtPath:self.directory error:NULL]) {
        if (!MFDiagnosticUUID(name)) continue;
        struct stat directoryStat;
        if(lstat([self pathForIdentifier:name].fileSystemRepresentation,&directoryStat)!=0 || !S_ISDIR(directoryStat.st_mode)) continue;
        NSString *path = [[self pathForIdentifier:name] stringByAppendingPathComponent:@"metadata.json"];
        NSDictionary *value=MFDiagnosticReadJSON(path,0);
        if ([value[@"id"] isEqual:name] && [value[@"startedAt"] isKindOfClass:NSNumber.class]) [result addObject:value];
    }
    return [result sortedArrayUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
        return [b[@"startedAt"] compare:a[@"startedAt"]];
    }];
}
- (NSDictionary *)reportForIdentifier:(NSString *)identifier {
    if(!MFDiagnosticUUID(identifier)) return nil;
    NSString *directory=[self pathForIdentifier:identifier]; struct stat st;
    if(lstat(directory.fileSystemRepresentation,&st)!=0 || !S_ISDIR(st.st_mode)) return nil;
    NSDictionary *report=MFDiagnosticReadJSON([directory stringByAppendingPathComponent:@"metadata.json"],0);
    return [report[@"id"] isEqual:identifier] ? report : nil;
}
- (BOOL)writeObject:(NSDictionary *)object {
    if (self.descriptor < 0) return NO;
    NSError *error = nil;
    NSMutableData *data = [[NSJSONSerialization dataWithJSONObject:object options:0 error:&error] mutableCopy];
    if (!data) { self.lastError = error.localizedDescription ?: @"json-encode-failed"; return NO; }
    [data appendBytes:"\n" length:1];
    const uint8_t *cursor = data.bytes;
    NSUInteger remaining = data.length;
    while (remaining) {
        ssize_t written = write(self.descriptor, cursor, remaining);
        if (written < 0 && errno == EINTR) continue;
        if (written <= 0) { self.lastError = @"log-write-failed"; return NO; }
        remaining -= (NSUInteger)written; cursor += written;
    }
    self.active[@"bytes"] = @([self.active[@"bytes"] unsignedIntegerValue] + data.length);
    return YES;
}
- (NSDictionary *)startAt:(NSDate *)date requestIdentifier:(NSString *)request identity:(NSDictionary *)identity {
    if (!MFDiagnosticUUID(request)) return @{@"ok":@NO, @"error":@"invalid-request-id"};
    if (self.active != nil) return [self status];
    for (NSDictionary *r in [self reports]) if ([r[@"request"] isEqual:request]) return [self status];
    if([self.lastError hasPrefix:@"unsafe-"] || [self.lastError isEqual:@"report-directory-not-root-owned"]) return [self status];
    self.lastError = @"";
    NSString *identifier = NSUUID.UUID.UUIDString;
    NSString *directory = [self pathForIdentifier:identifier];
    NSError *error = nil;
    if (![NSFileManager.defaultManager createDirectoryAtPath:directory withIntermediateDirectories:YES
        attributes:@{NSFilePosixPermissions:@0700} error:&error]) {
        self.lastError = error.localizedDescription ?: @"session-create-failed"; return [self status];
    }
    MFDiagnosticProtectPath(directory,YES);
    self.descriptor = open([directory stringByAppendingPathComponent:@"events.log"].fileSystemRepresentation,
        O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC, 0600);
    if (self.descriptor < 0) { self.lastError = @"session-open-failed"; return [self status]; }
    MFDiagnosticProtectPath([directory stringByAppendingPathComponent:@"events.log"],NO);
    self.active = [@{@"id":identifier, @"request":request, @"schema":@3, @"state":@"recording", @"complete":@NO,
        @"startedAt":@(date.timeIntervalSince1970), @"expiresAt":@0,
        @"timezone":NSTimeZone.localTimeZone.name, @"utcOffsetSeconds":@([NSTimeZone.localTimeZone secondsFromGMTForDate:date]),
        @"file":@"events.log", @"bytes":@0, @"events":@0, @"rejected":@0, @"participants":@{},
        @"identity":identity ?: @{}, @"systemEvents":@0, @"meiflowEvents":@0, @"unparsedLines":@0,
        @"sourceErrors":@0, @"sourceStderrLines":@0, @"sourceInfoLines":@0,
        @"sourceWarnings":@0, @"sourceDiagnosticClassificationRevision":@2,
        @"decodeErrors":@0, @"sequenceGaps":@0, @"outOfIntervalEvents":@0, @"source":@{@"state":@"starting"},
        @"limitations":@[@"The source record defines the active collector; file existence does not prove a source is running.",
          @"Includes emitted records received by this collector, not unlogged events or a complete system history.",
          @"System privacy redaction is preserved; secrets/personal content may still occur. Inspect before sharing.",
          @"No microphone/video/screenshot recording, privacy setting changes, or automatic upload.",
          @"Transport loss, permission errors, crash tails and records never emitted are not recoverable guarantees.",
          @"No product time, byte, report-count, or export quota. No automatic deletion. Disk/OS failures remain possible.",
          @"Raw stdout/stderr are preserved before indexing; index failures do not truncate raw evidence.",
          @"Complete means a clean collector session with verified stored bytes, not proof the OS emitted every event."]} mutableCopy];
    self.rawWriters=[NSMutableDictionary new];
    for(NSString *name in @[@"system.ndjson",@"system-stderr.log"]) {
        NSString *path=[directory stringByAppendingPathComponent:name];
        int fd=open(path.fileSystemRepresentation,O_WRONLY|O_CREAT|O_EXCL|O_NOFOLLOW|O_CLOEXEC,0600);
        if(fd<0) self.lastError=@"raw-log-open-failed";
        else {self.rawWriters[name]=[[NSFileHandle alloc] initWithFileDescriptor:fd closeOnDealloc:YES];MFDiagnosticProtectPath(path,NO);}
    }
    self.active[@"rawFiles"]=@[@"system.ndjson",@"system-stderr.log"];
    [self copyStateSnapshots:@"start"];
    self.nextCheckpoint = date.timeIntervalSince1970 + 1;
    if (self.lastError.length || ![self persistMetadata] || ![self writeObject:@{@"type":@"capture-start", @"metadata":self.active.copy}]) {
        [self stopAt:date sessionIdentifier:identifier reason:@"io-error"]; [self finishStopAt:date];
    }
    return [self status];
}
- (NSDictionary *)stopAt:(NSDate *)date sessionIdentifier:(NSString *)identifier reason:(NSString *)reason {
    if (self.active == nil || ![self.active[@"id"] isEqual:identifier]) return [self status];
    if ([self.active[@"state"] isEqual:@"recording"]) {
        self.active[@"state"] = @"stopping"; self.active[@"endedAt"] = @(date.timeIntervalSince1970);
        self.active[@"reason"] = reason ?: @"user-stopped"; [self persistMetadata];
    }
    return [self status];
}
- (void)finalizeFileAndMetadata {
    for(NSFileHandle *writer in self.rawWriters.allValues) {
        NSError *error=nil;
        if(![writer synchronizeAndReturnError:&error]) self.lastError=error.localizedDescription ?: @"raw-sync-failed";
        if(![writer closeAndReturnError:&error]) self.lastError=error.localizedDescription ?: @"raw-close-failed";
    }
    self.rawWriters=nil;
    if (self.descriptor >= 0) {
        if (fsync(self.descriptor) != 0) self.lastError = @"log-sync-failed";
        close(self.descriptor); self.descriptor = -1;
    }
    NSString *directory = [self pathForIdentifier:self.active[@"id"]];
    NSString *name = [NSString stringWithFormat:@"%@__%@_%@.log",
        MFDiagnosticStamp([NSDate dateWithTimeIntervalSince1970:[self.active[@"startedAt"] doubleValue]],self.active[@"utcOffsetSeconds"]),
        MFDiagnosticStamp([NSDate dateWithTimeIntervalSince1970:[self.active[@"endedAt"] doubleValue]],self.active[@"utcOffsetSeconds"]),
        [self.active[@"id"] substringToIndex:8]];
    NSError *error = nil;
    NSString *oldName = self.active[@"file"];
    if ([oldName isEqual:oldName.lastPathComponent] && [NSFileManager.defaultManager moveItemAtPath:
        [directory stringByAppendingPathComponent:oldName] toPath:[directory stringByAppendingPathComponent:name] error:&error]) {
        self.active[@"file"] = name;
    } else self.lastError = error.localizedDescription ?: @"log-rename-failed";
    if (self.lastError.length) { self.active[@"error"] = self.lastError; self.active[@"state"] = @"io-error"; }
    NSMutableArray *files=[NSMutableArray new];
    for(NSString *file in [NSFileManager.defaultManager contentsOfDirectoryAtPath:directory error:NULL]) {
        if([file isEqual:@"metadata.json"]) continue;
        NSError *identityError=nil;
        NSDictionary *identity=MFDiagnosticFileIdentity([directory stringByAppendingPathComponent:file],&identityError);
        if(identity) [files addObject:identity];
        else { self.active[@"integrityError"]=identityError.localizedDescription ?: @"file-hash-failed"; self.active[@"complete"]=@NO; }
    }
    self.active[@"files"]=[files sortedArrayUsingComparator:^NSComparisonResult(NSDictionary *a,NSDictionary *b){ return [a[@"name"] compare:b[@"name"]]; }];
    [self persistMetadata];
}
- (void)finishStopAt:(NSDate *)date {
    if (![self.active[@"state"] isEqual:@"stopping"]) return;
    [self copyStateSnapshots:@"end"];
    [self collectCrashReports];
    BOOL clean=[self.active[@"reason"] isEqual:@"user-stopped"] &&
        [self.active[@"source"][@"cleanExit"] boolValue] &&
        [self.active[@"systemEvents"] unsignedLongLongValue]>0 &&
        ![self.active[@"sourceErrors"] unsignedLongLongValue] &&
        ![self.active[@"decodeErrors"] unsignedLongLongValue] &&
        ![self.active[@"sourceLossRecords"] unsignedLongLongValue] &&
        ![self.active[@"sequenceGaps"] unsignedLongLongValue] && !self.lastError.length;
    self.active[@"complete"]=@(clean);
    self.active[@"state"] = clean ? @"finished" : @"partial";
    self.active[@"flushedAt"] = @(date.timeIntervalSince1970);
    [self writeObject:@{@"type":@"capture-stop", @"metadata":self.active.copy}];
    [self finalizeFileAndMetadata]; self.active = nil;
}
- (void)recordSourceState:(NSDictionary *)state {
    if(!self.active) return;
    NSMutableDictionary *source=[self.active[@"source"] mutableCopy] ?: [NSMutableDictionary new];
    [source addEntriesFromDictionary:state ?: @{}]; self.active[@"source"]=source;
    [self persistMetadata];
}
- (BOOL)deleteReport:(NSString *)identifier {
    if(!MFDiagnosticUUID(identifier) || [identifier isEqual:self.active[@"id"]]) return NO;
    for(NSDictionary *report in [self reports]) if([report[@"id"] isEqual:identifier]) {
        return [NSFileManager.defaultManager removeItemAtPath:[self pathForIdentifier:identifier] error:NULL];
    }
    return NO;
}
- (void)appendDeviceLine:(NSString *)line standardError:(BOOL)standardError receivedAt:(NSDate *)date {
    if(!self.active || ![line isKindOfClass:NSString.class]) return;
    NSData *raw=[line dataUsingEncoding:NSUTF8StringEncoding];
    NSDictionary *record=raw ? [NSJSONSerialization JSONObjectWithData:raw options:0 error:NULL] : nil;
    BOOL systemEvent=!standardError && [record isKindOfClass:NSDictionary.class] &&
        ([record[@"timestamp"] isKindOfClass:NSString.class] || record[@"nativeEntryType"] || record[@"eventMessage"]);
    if(systemEvent) {
        if([record[@"sourceLoss"] boolValue]) self.active[@"sourceLossRecords"]=@([self.active[@"sourceLossRecords"] unsignedLongLongValue]+1);
        if(record[@"decodeError"] || record[@"timestampUnavailable"] || record[@"decodeWarnings"])
            self.active[@"decodeErrors"]=@([self.active[@"decodeErrors"] unsignedLongLongValue]+1);
        uint64_t sequence=[record[@"collectorSequence"] unsignedLongLongValue];
        uint64_t previous=[self.active[@"lastCollectorSequence"] unsignedLongLongValue];
        if(sequence && previous && sequence!=previous+1)
            self.active[@"sequenceGaps"]=@([self.active[@"sequenceGaps"] unsignedLongLongValue]+1);
        if(sequence) self.active[@"lastCollectorSequence"]=@(sequence);
        static NSDateFormatter *formatter;
        static dispatch_once_t once;
        dispatch_once(&once,^{
            formatter=[NSDateFormatter new]; formatter.locale=[NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
            formatter.dateFormat=@"yyyy-MM-dd HH:mm:ss.SSSSSSZZZZZ";
        });
        NSDate *eventDate=[record[@"timestamp"] isKindOfClass:NSString.class] ? [formatter dateFromString:record[@"timestamp"]] : nil;
        double start=[self.active[@"startedAt"] doubleValue];
        double end=[self.active[@"endedAt"] doubleValue];
        if(eventDate && (eventDate.timeIntervalSince1970<start || (end>0 && eventDate.timeIntervalSince1970>end))) {
            self.active[@"outOfIntervalEvents"]=@([self.active[@"outOfIntervalEvents"] unsignedIntegerValue]+1);
        }
        if(!eventDate) self.active[@"unparsedTimestamps"]=@([self.active[@"unparsedTimestamps"] unsignedIntegerValue]+1);
        NSString *message=[record[@"eventMessage"] isKindOfClass:NSString.class] ? record[@"eventMessage"] : @"";
        NSString *image=[record[@"senderImagePath"] isKindOfClass:NSString.class] ? record[@"senderImagePath"] : @"";
        BOOL meiFlow=[message containsString:@"[MeiFlow]"] || [image.lastPathComponent hasPrefix:@"MeiFlow"];
        if(meiFlow) self.active[@"meiflowEvents"]=@([self.active[@"meiflowEvents"] unsignedIntegerValue]+1);
        self.active[@"systemEvents"]=@([self.active[@"systemEvents"] unsignedIntegerValue]+1);
        if(record[@"timestamp"]) {
            self.active[@"lastEventAt"]=record[@"timestamp"];
            if(!self.active[@"firstEventAt"]) self.active[@"firstEventAt"]=record[@"timestamp"];
        }
        NSString *process=[record[@"processImagePath"] isKindOfClass:NSString.class] ? [record[@"processImagePath"] lastPathComponent] : @"unknown";
        NSString *key=[NSString stringWithFormat:@"%@/%@",process,record[@"processID"] ?: @0];
        NSMutableDictionary *participants=[self.active[@"participants"] mutableCopy];
        NSMutableDictionary *participant=[participants[key] mutableCopy] ?: [NSMutableDictionary new];
        participant[@"events"]=@([participant[@"events"] unsignedLongLongValue]+1);
        participant[@"meiflowEvents"]=@([participant[@"meiflowEvents"] unsignedLongLongValue]+(meiFlow ? 1 : 0));
        if(image.length) participant[@"lastSenderImage"]=image;
        if(meiFlow && [record[@"senderImageUUID"] isKindOfClass:NSString.class] && [record[@"senderImageUUID"] length]) {
            NSString *uuid=record[@"senderImageUUID"];
            // Retain the legacy last-observed value; it is not the process's
            // sole module identity (Preferences loads both tweak and bundle).
            participant[@"meiflowImageUUID"]=uuid;
            NSMutableDictionary *images=[participant[@"meiflowImages"] mutableCopy] ?: [NSMutableDictionary new];
            NSString *imageKey=[NSString stringWithFormat:@"%@|%@",uuid,image];
            NSMutableDictionary *observed=[images[imageKey] mutableCopy] ?: [NSMutableDictionary new];
            observed[@"uuid"]=uuid; observed[@"path"]=image;
            observed[@"events"]=@([observed[@"events"] unsignedLongLongValue]+1);
            if(record[@"timestamp"]) {
                if(!observed[@"firstSeen"]) observed[@"firstSeen"]=record[@"timestamp"];
                observed[@"lastSeen"]=record[@"timestamp"];
            }
            images[imageKey]=observed; participant[@"meiflowImages"]=images;
        }
        participants[key]=participant; self.active[@"participants"]=participants;
        // Retain the complete original JSON object, including system fields.
        if(![self writeObject:@{@"type":@"system-event",@"receivedAt":@(date.timeIntervalSince1970),
            @"meiflow":@(meiFlow),@"record":record}]) [self stopAt:date sessionIdentifier:self.active[@"id"] reason:@"io-error"];
    } else {
        BOOL informational=standardError && [line hasPrefix:@"native-stream-started "];
        BOOL sourceError=standardError && MFDiagnosticSourceLineIsError(line);
        NSString *severity=standardError ? (sourceError ? @"error" : informational ? @"info" : @"warning") : @"unparsed";
        NSString *key=standardError ? (sourceError ? @"sourceErrors" : informational ? @"sourceInfoLines" : @"sourceWarnings") : @"unparsedLines";
        if(standardError) self.active[@"sourceStderrLines"]=@([self.active[@"sourceStderrLines"] unsignedLongLongValue]+1);
        self.active[key]=@([self.active[key] unsignedIntegerValue]+1);
        if(standardError && ([line containsString:@"error="] || [line containsString:@"decode-unavailable"] || [line containsString:@"exception"] || [line containsString:@"encoding-error"]))
            self.active[@"decodeErrors"]=@([self.active[@"decodeErrors"] unsignedLongLongValue]+1);
        if(standardError && line.length) self.active[@"lastSourceDiagnostic"]=line.length>2000 ? [line substringToIndex:2000] : line;
        if(sourceError && line.length) self.active[@"lastSourceError"]=line.length>2000 ? [line substringToIndex:2000] : line;
        if(![self writeObject:@{@"type":standardError ? @"source-stderr" : @"source-unparsed",
            @"receivedAt":@(date.timeIntervalSince1970), @"severity":severity, @"text":line}])
            [self stopAt:date sessionIdentifier:self.active[@"id"] reason:@"io-error"];
    }
    if(date.timeIntervalSince1970>=self.nextCheckpoint) {
        [self persistMetadata]; self.nextCheckpoint=date.timeIntervalSince1970+1;
    }
}
- (NSDictionary *)readReport:(NSString *)identifier offset:(NSUInteger)offset {
    return [self readReport:identifier file:@"" offset:offset];
}
- (NSDictionary *)readReport:(NSString *)identifier file:(NSString *)requestedFile offset:(NSUInteger)offset {
    if (!MFDiagnosticUUID(identifier)) return @{@"ok":@NO, @"error":@"invalid-report"};
    NSDictionary *report = [self reportForIdentifier:identifier];
    if (!report || [report[@"state"] isEqual:@"recording"] || [report[@"state"] isEqual:@"stopping"])
        return @{@"ok":@NO, @"error":@"stop-capture-before-export"};
    NSString *file = requestedFile.length ? requestedFile : report[@"file"];
    BOOL listed=[file isEqual:@"metadata.json"];
    for(NSDictionary *entry in report[@"files"]) if([entry[@"name"] isEqual:file]) listed=YES;
    if(!listed && ![file isEqual:report[@"file"]] && ![@[@"system.ndjson",@"system-stderr.log"] containsObject:file])
        return @{@"ok":@NO,@"error":@"invalid-file"};
    if (![file isKindOfClass:NSString.class] || ![file isEqual:file.lastPathComponent]) return @{@"ok":@NO, @"error":@"invalid-file"};
    int fd = open([[self pathForIdentifier:identifier] stringByAppendingPathComponent:file].fileSystemRepresentation, O_RDONLY | O_NOFOLLOW);
    struct stat st;
    if (fd < 0 || offset > LLONG_MAX || fstat(fd,&st)!=0 || !S_ISREG(st.st_mode) || st.st_size<0 || offset>(unsigned long long)st.st_size) {
        if(fd>=0) close(fd); return @{@"ok":@NO,@"error":@"read-failed"};
    }
    uint8_t bytes[32768]; ssize_t count;
    do {count=pread(fd,bytes,sizeof(bytes),(off_t)offset);} while(count<0 && errno==EINTR);
    close(fd);
    if (count < 0) return @{@"ok":@NO, @"error":@"read-failed"};
    return @{@"ok":@YES, @"file":file, @"data":[NSData dataWithBytes:bytes length:(NSUInteger)count],
        @"offset":@(offset), @"nextOffset":@(offset + (NSUInteger)count), @"totalBytes":@((unsigned long long)st.st_size),
        @"eof":@(offset+(NSUInteger)count==(unsigned long long)st.st_size)};
}
- (BOOL)appendDeviceData:(NSData *)data standardError:(BOOL)standardError {
    if(!self.active) return NO;
    NSString *name=standardError ? @"system-stderr.log" : @"system.ndjson";
    NSError *error=nil;
    BOOL ok=[self.rawWriters[name] writeData:data error:&error];
    if(!ok) {
        self.lastError=error.localizedDescription ?: @"raw-write-failed";
        [self stopAt:NSDate.date sessionIdentifier:self.active[@"id"] reason:@"io-error-partial"];
    } else {
        NSString *key=standardError ? @"rawStderrBytes" : @"rawSystemBytes";
        self.active[key]=@([self.active[key] unsignedLongLongValue]+data.length);
    }
    return ok;
}

// Only explicit project snapshots and crash-report roots are inspected. No App databases.
- (void)copyStateSnapshots:(NSString *)phase {
#if !defined(MF_DIAGNOSTIC_TESTING)
    NSMutableArray *results=[NSMutableArray new];
    for(NSString *base in @[@"com.xcode.meiflow.camera-state.plist",@"com.xcode.meiflow.production-report.plist",@"com.xcode.meiflow.production-history.plist"]) {
        NSString *source=[@"/var/mobile/Library/Preferences" stringByAppendingPathComponent:base];
        NSString *resolved=MFDiagnosticInstalledPath(source);
        if(![NSFileManager.defaultManager fileExistsAtPath:resolved]) resolved=source;
        NSString *name=[NSString stringWithFormat:@"%@-%@",phase,base];
        NSError *error=nil; struct stat st;
        BOOL exists=lstat(resolved.fileSystemRepresentation,&st)==0 && S_ISREG(st.st_mode);
        BOOL copied=exists && [NSFileManager.defaultManager copyItemAtPath:resolved toPath:[[self pathForIdentifier:self.active[@"id"]] stringByAppendingPathComponent:name] error:&error];
        if(copied) MFDiagnosticProtectPath([[self pathForIdentifier:self.active[@"id"]] stringByAppendingPathComponent:name],NO);
        [results addObject:@{@"name":base,@"copied":@(copied),@"error":error.localizedDescription ?: (exists ? @"" : @"not-present") }];
    }
    self.active[[phase stringByAppendingString:@"Snapshots"]]=results;
#else
    (void)phase;
#endif
}
- (void)collectCrashReports {
#if !defined(MF_DIAGNOSTIC_TESTING)
    NSMutableArray *observations=[NSMutableArray new]; NSMutableSet *visited=[NSMutableSet new];
    NSUInteger count=0;
    for(NSString *base in @[@"/var/mobile/Library/Logs/CrashReporter",@"/var/root/Library/Logs/CrashReporter"]) {
        for(NSString *root in @[base,MFDiagnosticInstalledPath(base)]) {
            if([visited containsObject:root]) continue; [visited addObject:root];
            NSError *error=nil; NSArray *names=[NSFileManager.defaultManager contentsOfDirectoryAtPath:root error:&error];
            [observations addObject:@{@"root":root,@"readable":@(names!=nil),@"error":error.localizedDescription ?: @""}];
            for(NSString *name in names) { @autoreleasepool {
                if(![@[@"ips",@"crash",@"panic",@"diag"] containsObject:name.pathExtension.lowercaseString]) continue;
                NSString *source=[root stringByAppendingPathComponent:name]; struct stat st;
                if(lstat(source.fileSystemRepresentation,&st)!=0 || !S_ISREG(st.st_mode) || st.st_mtime<[self.active[@"startedAt"] doubleValue]) continue;
                NSString *target=[[self pathForIdentifier:self.active[@"id"]] stringByAppendingPathComponent:[NSString stringWithFormat:@"crash-%lu-%@",(unsigned long)++count,name]];
                if([NSFileManager.defaultManager copyItemAtPath:source toPath:target error:&error]) MFDiagnosticProtectPath(target,NO);
                else [observations addObject:@{@"file":name,@"error":error.localizedDescription ?: @"copy-failed"}];
            } }
        }
    }
    self.active[@"crashReportScan"]=@{@"at":@(NSDate.date.timeIntervalSince1970),@"roots":observations,@"note":@"Recent top-level reports available at finalization only; delayed/unreadable reports may be absent."};
#endif
}
@end
