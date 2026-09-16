#define main MFExistingOwnerTestsMain
#import "MFSceneOwnerHandoffControllerTests.m"
#undef main
@interface MFSceneOwnerHandoffController (PreparationScopeTests)
- (MFSceneOwnerHandoffController *)preparationWorkerForScene:(id)scene create:(BOOL)create;
@end
int main(void){@autoreleasepool{
 MFSceneOwnerHandoffController *root=[MFSceneOwnerHandoffController sharedController];
 assert([root respondsToSelector:@selector(preparationWorkerForScene:create:)]&&"native preparation must be scoped by exact Scene rather than singleton resources");
 id a=[NSObject new],b=[NSObject new];
 MFSceneOwnerHandoffController *wa=[root preparationWorkerForScene:a create:YES];
 MFSceneOwnerHandoffController *wb=[root preparationWorkerForScene:b create:YES];
 assert(wa&&wb&&wa!=wb&&wa!=root&&wb!=root);
 assert([root preparationWorkerForScene:a create:YES]==wa);
 id retained=[NSObject new];[wa setValue:retained forKey:@"retainedLayerTargetV153"];
 assert([wb valueForKey:@"retainedLayerTargetV153"]==nil);
 assert([wa valueForKey:@"shadowStates"]==[root valueForKey:@"shadowStates"]);
 assert([wb valueForKey:@"shadowStates"]==[root valueForKey:@"shadowStates"]);
 assert([root preparationWorkerForScene:[NSObject new] create:NO]==nil);
 assert([wa valueForKey:@"retainedLayerTargetV153"]==retained);
 puts("MFScenePreparationIsolationTests passed: actual controller scopes, exact Scene reuse, shared read-only owner facts and independent resources");
}}
