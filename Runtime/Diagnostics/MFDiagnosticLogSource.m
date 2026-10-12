#import "MFDiagnosticLogSource.h"
#import "MFDiagnosticPaths.h"
#include <spawn.h>
#include <sys/wait.h>
#include <sys/stat.h>
#include <fcntl.h>
#include <unistd.h>
#include <signal.h>
#include <errno.h>

@interface MFDiagnosticLogSource ()
@property (nonatomic, strong) dispatch_queue_t queue;
@property (nonatomic, readwrite) pid_t processIdentifier;
@property (nonatomic, strong, nullable) dispatch_source_t outputSource;
@property (nonatomic, strong, nullable) dispatch_source_t errorSource;
@property (nonatomic, strong, nullable) dispatch_source_t processSource;
@property (nonatomic, strong) NSMutableData *outputBuffer;
@property (nonatomic, strong) NSMutableData *errorBuffer;
@property (nonatomic, assign) BOOL stopping;
@property (nonatomic, assign) int outputFD;
@property (nonatomic, assign) int errorFD;
@end

@implementation MFDiagnosticLogSource
- (instancetype)initWithQueue:(dispatch_queue_t)queue {
    if ((self = [super init])) {
        _queue = queue; _outputFD = -1; _errorFD = -1;
        _outputBuffer = [NSMutableData new]; _errorBuffer = [NSMutableData new];
    }
    return self;
}
- (BOOL)startWithError:(NSError **)error {
    return [self startExecutable:MFDiagnosticInstalledPath(@"/usr/bin/meiflow-diagnostics")
        arguments:@[@"--stream"] error:error];
}
- (BOOL)startExecutable:(NSString *)path arguments:(NSArray<NSString *> *)arguments error:(NSError **)error {
    if (self.processIdentifier > 0) return NO;
    int out[2] = {-1,-1}, err[2] = {-1,-1};
    if (pipe(out) != 0 || pipe(err) != 0) {
        int saved = errno;
        for (int i=0; i<2; i++) { if (out[i]>=0) close(out[i]); if (err[i]>=0) close(err[i]); }
        if (error) *error = [NSError errorWithDomain:NSPOSIXErrorDomain code:saved userInfo:nil];
        return NO;
    }
    for (int i=0; i<2; i++) { fcntl(out[i],F_SETFD,FD_CLOEXEC); fcntl(err[i],F_SETFD,FD_CLOEXEC); }
    posix_spawn_file_actions_t actions; posix_spawn_file_actions_init(&actions);
    posix_spawn_file_actions_addopen(&actions,STDIN_FILENO,"/dev/null",O_RDONLY,0);
    posix_spawn_file_actions_adddup2(&actions,out[1],STDOUT_FILENO);
    posix_spawn_file_actions_adddup2(&actions,err[1],STDERR_FILENO);
    for (int i=0; i<2; i++) { posix_spawn_file_actions_addclose(&actions,out[i]); posix_spawn_file_actions_addclose(&actions,err[i]); }
    posix_spawnattr_t attr; posix_spawnattr_init(&attr);
    posix_spawnattr_setflags(&attr,POSIX_SPAWN_SETPGROUP | POSIX_SPAWN_SETSIGDEF | POSIX_SPAWN_SETSIGMASK);
    posix_spawnattr_setpgroup(&attr,0);
    sigset_t defaults,mask; sigemptyset(&mask); sigemptyset(&defaults);
    sigaddset(&defaults,SIGINT); sigaddset(&defaults,SIGTERM); sigaddset(&defaults,SIGPIPE);
    posix_spawnattr_setsigdefault(&attr,&defaults); posix_spawnattr_setsigmask(&attr,&mask);
    NSMutableArray<NSString *> *all = [NSMutableArray arrayWithObject:path]; [all addObjectsFromArray:arguments];
    char **argv = calloc(all.count+1,sizeof(char *));
    for (NSUInteger i=0;i<all.count;i++) argv[i]=strdup(all[i].UTF8String);
    // Do not inherit arbitrary DYLD variables or the SSH user's environment.
    char *env[] = {"PATH=/usr/bin:/bin:/usr/sbin:/sbin", "LANG=en_US.UTF-8", NULL};
    pid_t pid=0; int result=posix_spawn(&pid,path.fileSystemRepresentation,&actions,&attr,argv,env);
    for (NSUInteger i=0;i<all.count;i++) free(argv[i]); free(argv);
    posix_spawn_file_actions_destroy(&actions); posix_spawnattr_destroy(&attr);
    close(out[1]); close(err[1]);
    if (result) {
        close(out[0]); close(err[0]);
        if (error) *error=[NSError errorWithDomain:NSPOSIXErrorDomain code:result userInfo:nil];
        return NO;
    }
    self.processIdentifier=pid; self.outputFD=out[0]; self.errorFD=err[0];
    self.stopping=NO;
    fcntl(out[0],F_SETFL,O_NONBLOCK); fcntl(err[0],F_SETFL,O_NONBLOCK);
    __weak typeof(self) weakSelf=self;
    self.outputSource=dispatch_source_create(DISPATCH_SOURCE_TYPE_READ,(uintptr_t)out[0],0,self.queue);
    self.errorSource=dispatch_source_create(DISPATCH_SOURCE_TYPE_READ,(uintptr_t)err[0],0,self.queue);
    dispatch_source_set_event_handler(self.outputSource,^{ [weakSelf drain:NO final:NO]; });
    dispatch_source_set_event_handler(self.errorSource,^{ [weakSelf drain:YES final:NO]; });
    self.processSource=dispatch_source_create(DISPATCH_SOURCE_TYPE_PROC,(uintptr_t)pid,DISPATCH_PROC_EXIT,self.queue);
    dispatch_source_set_event_handler(self.processSource,^{
        typeof(self) strong=weakSelf; if (!strong || strong.processIdentifier!=pid) return;
        int status=0; pid_t waited;
        do { waited=waitpid(pid,&status,0); } while(waited<0 && errno==EINTR);
        [strong drain:NO final:YES]; [strong drain:YES final:YES];
        dispatch_source_cancel(strong.outputSource); dispatch_source_cancel(strong.errorSource);
        dispatch_source_cancel(strong.processSource);
        close(strong.outputFD); close(strong.errorFD); strong.outputFD=-1; strong.errorFD=-1;
        strong.processIdentifier=0;
        strong.outputSource=nil; strong.errorSource=nil; strong.processSource=nil;
        if(strong.exitHandler) strong.exitHandler(waited==pid ? status : -1);
    });
    dispatch_resume(self.outputSource); dispatch_resume(self.errorSource); dispatch_resume(self.processSource);
    return YES;
}
- (void)drain:(BOOL)standardError final:(BOOL)final {
    int fd=standardError ? self.errorFD : self.outputFD;
    if(fd<0) return;
    NSMutableData *buffer=standardError ? self.errorBuffer : self.outputBuffer;
    uint8_t bytes[32768]; NSUInteger reads=0;
    while(final || reads++<16) {
        ssize_t n=read(fd,bytes,sizeof(bytes));
        if(n<0 && errno==EINTR) continue;
        if(n<=0) break;
        // Persist byte-exact source output before any UTF-8 or line decoding.
        if(self.rawHandler) self.rawHandler([NSData dataWithBytes:bytes length:(NSUInteger)n],standardError);
        [buffer appendBytes:bytes length:(NSUInteger)n];
        const uint8_t *base=buffer.bytes; NSUInteger consumed=0;
        for(NSUInteger i=0;i<buffer.length;i++) if(base[i]=='\n') {
            NSData *line=[buffer subdataWithRange:NSMakeRange(consumed,i-consumed)];
            NSString *text=[[NSString alloc] initWithData:line encoding:NSUTF8StringEncoding];
            if(self.lineHandler) self.lineHandler(text ?: @"[collector:invalid-utf8-line]",standardError);
            consumed=i+1;
        }
        if(consumed) [buffer replaceBytesInRange:NSMakeRange(0,consumed) withBytes:NULL length:0];
        if(buffer.length>1024*1024) {
            [buffer setLength:0];
            if(self.lineHandler) self.lineHandler(@"[collector:index-line-too-large; complete bytes retained in raw stream]",YES);
        }
    }
    if(final && buffer.length) {
        NSString *text=[[NSString alloc] initWithData:buffer encoding:NSUTF8StringEncoding];
        if(self.lineHandler) self.lineHandler(text ?: @"[collector:invalid-utf8-tail]",standardError);
        [buffer setLength:0];
    }
}
- (void)stop {
    pid_t pid=self.processIdentifier;
    if(pid<=0 || self.stopping) return;
    self.stopping=YES; kill(pid,SIGINT);
    // Do not truncate a buffered tail with a fixed two-second SIGKILL deadline.
    // UI stays in "saving" until this exact child exits and both pipes drain.
}
@end
