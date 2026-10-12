#import "../Runtime/Diagnostics/MFDiagnosticLogSource.h"
#include <assert.h>
#include <unistd.h>
#include <signal.h>
#include <sys/wait.h>
static void Tail(int s) {(void)s;write(1,"STOP-TAIL",9);_exit(0);}
int main(int argc,char **argv) { @autoreleasepool {
    if(argc==2) {
        if(strcmp(argv[1],"--wait")==0) {signal(SIGINT,Tail);write(1,"BEGIN\n",6);for(;;) pause();}
        uint8_t bytes[4096];memset(bytes,'x',sizeof(bytes));
        for(NSUInteger i=0;i<512;i++) assert(write(1,bytes,sizeof(bytes))==sizeof(bytes));
        const uint8_t end[]={0xff,0xfe,'\n','T','A','I','L'};write(1,end,sizeof(end));write(2,"stderr-tail",11);return 0;
    }
    NSString *path=[NSString stringWithUTF8String:argv[0]];
    for(NSUInteger mode=0;mode<2;mode++) {
        dispatch_queue_t queue=dispatch_queue_create("test.diagnostic.source",DISPATCH_QUEUE_SERIAL);
        dispatch_semaphore_t ended=dispatch_semaphore_create(0);
        MFDiagnosticLogSource *source=[[MFDiagnosticLogSource alloc] initWithQueue:queue];
        NSMutableData *raw=[NSMutableData new],*errors=[NSMutableData new];__block int exitStatus=-1;
        source.rawHandler=^(NSData *d,BOOL e){[(e?errors:raw) appendData:d];};
        source.lineHandler=^(__unused NSString *l,__unused BOOL e){};
        source.exitHandler=^(int status){exitStatus=status;dispatch_semaphore_signal(ended);};
        dispatch_sync(queue,^{assert([source startExecutable:path arguments:@[mode ? @"--wait" : @"--emit"] error:NULL]);});
        if(mode) dispatch_after(dispatch_time(DISPATCH_TIME_NOW,NSEC_PER_SEC/2),queue,^{[source stop];});
        assert(dispatch_semaphore_wait(ended,dispatch_time(DISPATCH_TIME_NOW,10*NSEC_PER_SEC))==0);
        assert(WIFEXITED(exitStatus) && WEXITSTATUS(exitStatus)==0);
        if(!mode) {assert(raw.length==2097152+7);assert(errors.length==11);assert(((const uint8_t *)raw.bytes)[2097152]==0xff);}
        else assert([[[NSString alloc] initWithData:raw encoding:NSUTF8StringEncoding] isEqual:@"BEGIN\nSTOP-TAIL"]);
        assert(source.processIdentifier==0);
    }
    puts("PASS source: >1MiB line and invalid UTF8 raw preservation, both pipes, graceful stop tail, exact child reap");
} return 0;}
