#import "MFDiagnosticArchive.h"
#include <fcntl.h>
#include <unistd.h>
#include <sys/stat.h>
#include <errno.h>
#include <zlib.h>

static void MFZip16(NSMutableData *data,uint16_t value) { value=CFSwapInt16HostToLittle(value); [data appendBytes:&value length:2]; }
static void MFZip32(NSMutableData *data,uint32_t value) { value=CFSwapInt32HostToLittle(value); [data appendBytes:&value length:4]; }
static void MFZip64(NSMutableData *data,uint64_t value) { value=CFSwapInt64HostToLittle(value); [data appendBytes:&value length:8]; }
static BOOL MFZipWrite(int fd,const void *bytes,size_t length) {
    size_t offset=0;
    while(offset<length) { ssize_t count=write(fd,(const uint8_t *)bytes+offset,length-offset);
        if(count<0 && errno==EINTR) continue; if(count<=0) return NO; offset+=(size_t)count; }
    return YES;
}
BOOL MFDiagnosticCreateArchive(NSArray<NSString *> *files,NSString *destination,NSError **error) {
    if(files.count==0) return NO;
    int output=open(destination.fileSystemRepresentation,O_WRONLY|O_CREAT|O_EXCL|O_NOFOLLOW|O_CLOEXEC,0600);
    if(output<0) { if(error) *error=[NSError errorWithDomain:NSPOSIXErrorDomain code:errno userInfo:nil]; return NO; }
    NSMutableData *central=[NSMutableData new]; BOOL ok=YES;
    uint64_t cursor=0; NSMutableSet *names=[NSMutableSet new];
    for(NSString *file in files) {
        NSString *name=file.lastPathComponent;
        NSData *encoded=[name dataUsingEncoding:NSUTF8StringEncoding];
        if(!encoded.length || encoded.length>UINT16_MAX || [name isEqual:@".."] || [name isEqual:@"."] || [names containsObject:name]) {ok=NO;break;}
        [names addObject:name];
        int input=open(file.fileSystemRepresentation,O_RDONLY|O_NOFOLLOW|O_CLOEXEC);
        struct stat st;
        if(input<0 || fstat(input,&st)!=0 || !S_ISREG(st.st_mode) || st.st_size<0) {
            if(input>=0) close(input); ok=NO;break;
        }
        uint64_t localOffset=cursor;
        NSMutableData *header=[NSMutableData new];
        MFZip32(header,0x04034b50); MFZip16(header,45); MFZip16(header,0x0808); MFZip16(header,8);
        MFZip16(header,0); MFZip16(header,33); MFZip32(header,0); MFZip32(header,UINT32_MAX); MFZip32(header,UINT32_MAX);
        MFZip16(header,(uint16_t)encoded.length); MFZip16(header,20); [header appendData:encoded];
        MFZip16(header,1); MFZip16(header,16); MFZip64(header,(uint64_t)st.st_size); MFZip64(header,0);
        ok=MFZipWrite(output,header.bytes,header.length); cursor+=header.length;
        z_stream stream={0}; BOOL initialized=deflateInit2(&stream,Z_DEFAULT_COMPRESSION,Z_DEFLATED,-MAX_WBITS,8,Z_DEFAULT_STRATEGY)==Z_OK;
        uint32_t crc=(uint32_t)crc32(0,NULL,0); uint64_t uncompressed=0,compressed=0;
        uint8_t inBytes[32768],outBytes[32768];
        if(!initialized) ok=NO;
        while(ok) {
            ssize_t count; do {count=read(input,inBytes,sizeof(inBytes));} while(count<0 && errno==EINTR);
            if(count<0) {ok=NO;break;}
            crc=(uint32_t)crc32(crc,inBytes,(uInt)count); uncompressed+=(uint64_t)count;
            stream.next_in=inBytes; stream.avail_in=(uInt)count;
            int result=Z_OK;
            do {
                stream.next_out=outBytes; stream.avail_out=sizeof(outBytes);
                result=deflate(&stream,count==0 ? Z_FINISH : Z_NO_FLUSH);
                if(result!=Z_OK && result!=Z_STREAM_END) {ok=NO;break;}
                size_t produced=sizeof(outBytes)-stream.avail_out;
                if(!MFZipWrite(output,outBytes,produced)) {ok=NO;break;}
                compressed+=produced; cursor+=produced;
            } while(stream.avail_in || (count==0 && result!=Z_STREAM_END) || stream.avail_out==0);
            if(count==0) break;
        }
        if(initialized) deflateEnd(&stream);
        struct stat after;
        if(fstat(input,&after)!=0 || after.st_size!=st.st_size || uncompressed!=(uint64_t)st.st_size) ok=NO;
        close(input);
        if(!ok) break;
        NSMutableData *descriptor=[NSMutableData new];
        MFZip32(descriptor,0x08074b50); MFZip32(descriptor,crc); MFZip64(descriptor,compressed); MFZip64(descriptor,uncompressed);
        ok=MFZipWrite(output,descriptor.bytes,descriptor.length); cursor+=descriptor.length;
        MFZip32(central,0x02014b50); MFZip16(central,45); MFZip16(central,45); MFZip16(central,0x0808);
        MFZip16(central,8); MFZip16(central,0); MFZip16(central,33); MFZip32(central,crc);
        MFZip32(central,UINT32_MAX); MFZip32(central,UINT32_MAX); MFZip16(central,(uint16_t)encoded.length);
        MFZip16(central,28); MFZip16(central,0); MFZip16(central,0); MFZip16(central,0); MFZip32(central,0);
        MFZip32(central,UINT32_MAX); [central appendData:encoded];
        MFZip16(central,1); MFZip16(central,24); MFZip64(central,uncompressed); MFZip64(central,compressed); MFZip64(central,localOffset);
    }
    if(ok) {
        uint64_t start=cursor;
        ok=MFZipWrite(output,central.bytes,central.length);
        NSMutableData *end=[NSMutableData new];
        MFZip32(end,0x06064b50); MFZip64(end,44); MFZip16(end,45); MFZip16(end,45);
        MFZip32(end,0); MFZip32(end,0); MFZip64(end,files.count); MFZip64(end,files.count);
        MFZip64(end,central.length); MFZip64(end,start);
        MFZip32(end,0x07064b50); MFZip32(end,0); MFZip64(end,start+central.length); MFZip32(end,1);
        MFZip32(end,0x06054b50); MFZip16(end,0); MFZip16(end,0);
        MFZip16(end,UINT16_MAX); MFZip16(end,UINT16_MAX);
        MFZip32(end,UINT32_MAX); MFZip32(end,UINT32_MAX); MFZip16(end,0);
        ok=ok && MFZipWrite(output,end.bytes,end.length) && fsync(output)==0;
    }
    close(output);
    if(!ok) {
        unlink(destination.fileSystemRepresentation);
        if(error) *error=[NSError errorWithDomain:@"MeiFlowDiagnostics" code:3 userInfo:@{NSLocalizedDescriptionKey:@"日志归档失败，原始报告未删除。"}];
    }
    return ok;
}
