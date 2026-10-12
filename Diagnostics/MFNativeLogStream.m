#import "MFNativeLogStream.h"
#import <objc/runtime.h>
#import <objc/message.h>
#include <dlfcn.h>
#include <unistd.h>
#include <signal.h>
#include <errno.h>

// Streaming ABI: LLVM debugserver ActivityStreamSPI.h. Entry storage is opaque:
// the framework's event factory owns decoding, not a copied private struct layout.
// https://github.com/llvm-mirror/lldb/blob/master/tools/debugserver/source/MacOSX/DarwinLog/ActivityStreamSPI.h
typedef void *MFActivityStream;
typedef bool (^MFActivityEntryBlock)(void *,int);
typedef void (^MFActivityStateBlock)(MFActivityStream,uint32_t);
typedef MFActivityStream (*MFActivityCreate)(pid_t,uint32_t,MFActivityEntryBlock);
typedef void (*MFActivityAction)(MFActivityStream);
typedef void (*MFActivitySetHandler)(MFActivityStream,MFActivityStateBlock);

@interface NSObject (MFDiagnosticActivitySPI)
+ (id)eventWithEntry:(void *)entry;
- (instancetype)initWithEntry:(void *)entry;
@end

static BOOL MFEntryMethodAvailable(Class cls,SEL selector,BOOL factory) {
    Method m=factory ? class_getClassMethod(cls,selector) : class_getInstanceMethod(cls,selector);
    if(!m || method_getNumberOfArguments(m)!=3) return NO;
    char result[16]={0},argument[128]={0};
    method_getReturnType(m,result,sizeof(result)); method_getArgumentType(m,2,argument,sizeof(argument));
    return result[0]=='@' && strchr(argument,'^')!=NULL;
}
static id MFLogJSONValue(id value) {
    if(!value || value==NSNull.null) return NSNull.null;
    if([value isKindOfClass:NSString.class] || [value isKindOfClass:NSNumber.class]) return value;
    if([value isKindOfClass:NSDate.class]) return @([value timeIntervalSince1970]);
    if([value isKindOfClass:NSData.class]) return [value base64EncodedStringWithOptions:0];
    if([value isKindOfClass:NSUUID.class]) return [value UUIDString];
    if([value isKindOfClass:NSArray.class]) { NSMutableArray *a=[NSMutableArray new]; for(id x in value) [a addObject:MFLogJSONValue(x)]; return a; }
    if([value isKindOfClass:NSDictionary.class]) {
        NSMutableDictionary *d=[NSMutableDictionary new];
        for(id key in value) if([key isKindOfClass:NSString.class]) d[key]=MFLogJSONValue(value[key]);
        return d;
    }
    return [value description] ?: @"";
}
static BOOL MFStreamWrite(int fd,NSData *data) {
    NSUInteger offset=0;
    while(offset<data.length) {
        ssize_t count=write(fd,(const uint8_t *)data.bytes+offset,data.length-offset);
        if(count<0 && errno==EINTR) continue;
        if(count<=0) return NO;
        offset+=(NSUInteger)count;
    }
    return YES;
}
int MFRunNativeLogStream(void) {
    @autoreleasepool {
        void *library=dlopen("/System/Library/PrivateFrameworks/LoggingSupport.framework/LoggingSupport",RTLD_NOW|RTLD_LOCAL);
        MFActivityCreate create=library ? (MFActivityCreate)dlsym(library,"os_activity_stream_for_pid") : NULL;
        MFActivityAction resume=library ? (MFActivityAction)dlsym(library,"os_activity_stream_resume") : NULL;
        MFActivityAction cancel=library ? (MFActivityAction)dlsym(library,"os_activity_stream_cancel") : NULL;
        MFActivitySetHandler setHandler=library ? (MFActivitySetHandler)dlsym(library,"os_activity_stream_set_event_handler") : NULL;
        Class base=NSClassFromString(@"OSActivityEvent"), logClass=NSClassFromString(@"OSActivityLogMessageEvent");
        SEL factory=NULL;
        for(NSString *name in @[@"activityEventFromStreamEntry:",@"eventWithEntry:"]) {
            SEL selector=NSSelectorFromString(name);
            if(MFEntryMethodAvailable(base,selector,YES)) {factory=selector;break;}
        }
        if(!create || !resume || !cancel || !setHandler || (!factory && !MFEntryMethodAvailable(logClass,@selector(initWithEntry:),NO))) {
            fprintf(stderr,"native-log-capability-unavailable: LoggingSupport stream/event decoder ABI is missing\n"); return 78;
        }
        NSObject *writer=[NSObject new];
        NSDateFormatter *formatter=[NSDateFormatter new]; formatter.locale=[NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
        formatter.timeZone=[NSTimeZone timeZoneForSecondsFromGMT:0]; formatter.dateFormat=@"yyyy-MM-dd HH:mm:ss.SSSSSSZZZZZ";
        __block uint64_t sequence=0;
        // DEBUG=0x20, INFO=0x100, pid=-1: LLVM debugserver SPI; no feature predicate.
        pid_t target=-1;
#if defined(MF_DIAGNOSTIC_NATIVE_SELFTEST)
        target=getpid(); // Development smoke test reads only its own process.
#endif
        MFActivityStream stream=create(target,0x20u|0x100u,^bool(void *entry,int error) {
            @autoreleasepool { @synchronized(writer) {
                if(!entry && !error) return true;
                if(error || !entry) { fprintf(stderr,"native-stream-entry-error=%d null=%d\n",error,entry==NULL); return true; }
                uint32_t kind=0; memcpy(&kind,entry,sizeof(kind));
                NSMutableDictionary *record=[@{@"collectorSequence":@(++sequence),@"nativeEntryType":@(kind)} mutableCopy];
                @try {
                    Class cls=(kind==0x400 || kind==0x480) ? logClass : base;
                    id (*call)(id,SEL,void *)=(void *)objc_msgSend;
                    id event=factory ? call(base,factory,entry) :
                        (MFEntryMethodAvailable(cls,@selector(initWithEntry:),NO) ? [[cls alloc] initWithEntry:entry] : nil);
                    if(!event) {
                        record[@"decodeError"]=@"event-decoder-unavailable";
                        fprintf(stderr,"native-event-decode-unavailable type=%u sequence=%llu\n",kind,(unsigned long long)sequence);
                    } else {
                        record[@"decoderClass"]=NSStringFromClass([event class]);
                        if([record[@"decoderClass"] containsString:@"Loss"]) record[@"sourceLoss"]=@YES;
                        NSMutableOrderedSet *keys=[NSMutableOrderedSet orderedSetWithArray:@[@"eventMessage",@"processImagePath",@"senderImagePath",@"process",@"sender",
                            @"subsystem",@"category",@"processID",@"threadID",@"activityIdentifier",@"parentActivityIdentifier",
                            @"messageType",@"processImageUUID",@"senderImageUUID",@"traceID",@"machTimestamp",@"dictionaryRepresentation"]];
                        for(Class c=object_getClass(event);c && c!=NSObject.class;c=class_getSuperclass(c)) {
                            unsigned int count=0;objc_property_t *properties=class_copyPropertyList(c,&count);
                            for(unsigned int i=0;i<count;i++) [keys addObject:[NSString stringWithUTF8String:property_getName(properties[i])]];
                            free(properties);
                        }
                        for(NSString *key in keys) {
                            if([key isEqual:@"timestamp"]) continue;
                            if([event respondsToSelector:NSSelectorFromString(key)]) {
                                @try { id value=[event valueForKey:key]; if(value) record[key]=MFLogJSONValue(value); }
                                @catch(NSException *exception) {
                                    record[[key stringByAppendingString:@"ReadError"]]=exception.name;
                                    NSMutableArray *warnings=[record[@"decodeWarnings"] mutableCopy] ?: [NSMutableArray new];
                                    [warnings addObject:key];record[@"decodeWarnings"]=warnings;
                                }
                            }
                        }
                        NSDate *date=[event respondsToSelector:@selector(timestamp)] ? [event valueForKey:@"timestamp"] : nil;
                        if([date isKindOfClass:NSDate.class]) record[@"timestamp"]=[formatter stringFromDate:date];
                        else record[@"timestampUnavailable"]=@YES;
                    }
                } @catch(NSException *exception) {
                    record[@"decodeError"]=exception.name;
                    fprintf(stderr,"native-event-exception sequence=%llu\n",(unsigned long long)sequence);
                }
                record[@"receivedAt"]=@(NSDate.date.timeIntervalSince1970);
                NSMutableData *data=[[NSJSONSerialization dataWithJSONObject:record options:0 error:NULL] mutableCopy];
                if(!data) {fprintf(stderr,"native-json-encoding-error sequence=%llu\n",(unsigned long long)sequence);return true;}
                [data appendBytes:"\n" length:1];
                if(!MFStreamWrite(STDOUT_FILENO,data)) _exit(74);
                return true;
            } }
        });
        if(!stream) { fprintf(stderr,"native-log-stream-create-failed: check logging entitlements and launchd identity\n"); return 77; }
        setHandler(stream,^(MFActivityStream unused,uint32_t event) {
            (void)unused;
            if(event==1) fprintf(stderr,"native-stream-started all-processes=%d info=1 debug=1\n",target==-1);
            if(event==2) { @synchronized(writer) { fflush(stderr); _exit(0); } }
            if(event==3) { fprintf(stderr,"native-stream-failed\n"); _exit(77); }
        });
        signal(SIGINT,SIG_IGN); signal(SIGTERM,SIG_IGN);
        NSMutableArray *signals=[NSMutableArray new];
        for(NSNumber *number in @[@(SIGINT),@(SIGTERM)]) {
            dispatch_source_t source=dispatch_source_create(DISPATCH_SOURCE_TYPE_SIGNAL,number.intValue,0,dispatch_get_main_queue());
            dispatch_source_set_event_handler(source,^{ cancel(stream); });
            [signals addObject:source]; dispatch_resume(source);
        }
        resume(stream);
#if defined(MF_DIAGNOSTIC_NATIVE_SELFTEST)
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,NSEC_PER_SEC),dispatch_get_main_queue(),^{NSLog(@"[MeiFlow] diagnostic-native-selftest-marker");});
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,3*NSEC_PER_SEC),dispatch_get_main_queue(),^{cancel(stream);});
#else
        // An orphan source must not keep logging after its owner has died.
        pid_t parent=getppid();
        dispatch_source_t ownerWatch=dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER,0,0,dispatch_get_main_queue());
        dispatch_source_set_timer(ownerWatch,dispatch_time(DISPATCH_TIME_NOW,NSEC_PER_SEC),NSEC_PER_SEC,0);
        dispatch_source_set_event_handler(ownerWatch,^{if(getppid()!=parent) cancel(stream);});
        dispatch_resume(ownerWatch);
#endif
        [[NSRunLoop mainRunLoop] run];
        (void)signals;
    }
    return 0;
}
