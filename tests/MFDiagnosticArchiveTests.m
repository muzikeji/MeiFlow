#import "../Runtime/Diagnostics/MFDiagnosticArchive.h"
#include <assert.h>
int main(int argc,char **argv) {@autoreleasepool {
    assert(argc>=3);NSMutableArray *files=[NSMutableArray new];
    for(int i=2;i<argc;i++) [files addObject:[NSString stringWithUTF8String:argv[i]]];
    NSError *error=nil;BOOL ok=MFDiagnosticCreateArchive(files,[NSString stringWithUTF8String:argv[1]],&error);
    if(!ok) {fprintf(stderr,"%s\n",error.localizedDescription.UTF8String);return 1;}
}return 0;}
