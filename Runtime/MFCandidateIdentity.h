#import <Foundation/Foundation.h>
#import <dlfcn.h>
#import <mach-o/loader.h>
#import <uuid/uuid.h>
#if __has_include("MFBuildIdentity.generated.h")
#import "MFBuildIdentity.generated.h"
#else
#define MFCandidatePackageVersion @"unpackaged-worktree"
#define MFCandidateSourceSHA @"not-generated"
#define MFCandidateGitHead @"not-generated"
#define MFCandidateDirty YES
#endif
static inline NSDictionary *MFMeiFlowCandidateIdentity(void) {
    static NSDictionary *identity;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSString *uuid = @"";
        Dl_info info={0};
        if(dladdr((const void *)&MFMeiFlowCandidateIdentity,&info) && info.dli_fbase){
            const struct mach_header_64 *header=info.dli_fbase;
            if(header->magic==MH_MAGIC_64){
                const uint8_t *cursor=(const uint8_t *)(header+1),*end=cursor+header->sizeofcmds;
                for(uint32_t i=0;i<header->ncmds && cursor+sizeof(struct load_command)<=end;i++){
                    const struct load_command *command=(const void *)cursor;
                    if(command->cmdsize<sizeof(*command)||cursor+command->cmdsize>end)break;
                    if(command->cmd==LC_UUID&&command->cmdsize>=sizeof(struct uuid_command)){
                        char value[37];uuid_unparse_upper(((const struct uuid_command *)command)->uuid,value);
                        uuid=[NSString stringWithUTF8String:value];break;
                    }
                    cursor+=command->cmdsize;
                }
            }
        }
        identity=@{@"packageVersion":MFCandidatePackageVersion,@"sourceSHA256":MFCandidateSourceSHA,
                   @"gitHead":MFCandidateGitHead,@"dirty":@(MFCandidateDirty),@"loadedImageUUID":uuid};
    });
    return identity;
}
