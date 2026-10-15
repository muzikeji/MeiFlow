#!/bin/sh
set -eu
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_TMP=$(mktemp -d /private/tmp/mf-native-layer-set.XXXXXX)
trap 'rm -rf "$MF_TMP"' EXIT HUP INT TERM
python3 - "$MF_ROOT" "$MF_TMP/test.m" <<'PY'
from pathlib import Path
import sys
r,out=map(Path,sys.argv[1:]);s=(r/'SmallWindow/Scene/MFSceneOwnerHandoffController.m').read_text()
a=s.index('static id MFSceneOwnerHandoffNativeLayerTarget(');b=s.index('static BOOL MFSceneOwnerHandoffEvidenceContainsContextV162(',a)
out.write_text(r'''#import <Foundation/Foundation.h>
#ifndef MFVerboseLog
#define MFVerboseLog(...) NSLog(__VA_ARGS__)
#endif
#include <assert.h>
static id MFSceneOwnerHandoffObjectGetter(id object,NSString *key,NSString **types){if(types)*types=@"@16@0:8";return object[key];}
static NSArray *MFSceneOwnerHandoffLayerHostCandidatesV157(id view){return view[@"hosts"] ?: @[];}
static NSDictionary *MFSceneOwnerHandoffIntegerGetterEvidenceV152(id object,NSString *key){id v=object[key];return @{@"available":@(v!=nil),@"types":object[@"badABI"]?@"Q16@0:8":@"I16@0:8",@"value":v?:@0};}
static BOOL MFSceneOwnerHandoffMatchLayerTargetV157(id target,id layer,NSString **types,BOOL *invoked,NSString **exception,NSString **reason){(void)types;(void)reason;*invoked=!target[@"badMatcher"];*exception=target[@"throws"]?@"test":@"";return [target[@"matches"] containsObject:layer[@"contextID"]];}
'''+s[a:b]+r'''
static NSMutableDictionary *source(NSArray<NSNumber*> *ids,NSArray<NSNumber*> *matched){
 NSMutableArray *hosts=[NSMutableArray new],*layers=[NSMutableArray new];
 for(NSNumber*n in ids){[hosts addObject:@{@"contextId":n}];[layers addObject:@{@"contextID":n}];}
 [layers addObject:@{@"contextID":@0}];
 id scene=@{@"layerManager":@{@"layers":layers}};
 return [@{@"scene":scene,@"presentationView":@{@"hosts":hosts},@"layerTarget":[@{@"matches":[NSSet setWithArray:matched]} mutableCopy]} mutableCopy];
}
static BOOL valid(NSMutableDictionary*p){uint32_t token=0;NSDictionary*d=nil;id target=MFSceneOwnerHandoffNativeLayerTarget(p,p[@"scene"],&token,&d);if(target){assert(target==p[@"layerTarget"]&&token>0&&[d[@"valid"]boolValue]);}return target!=nil;}
int main(void){@autoreleasepool{
 // The three context IDs are from the captured Tencent Video layer/host pairs.
 NSArray *ids=@[@3089817822U,@2752165175U,@2799940373U];
 NSMutableDictionary*p=source(ids,ids);assert(valid(p));
 NSDictionary*d=nil;uint32_t token=0;id target=MFSceneOwnerHandoffNativeLayerTarget(p,p[@"scene"],&token,&d);
 assert([d[@"matchedLayerCount"]unsignedIntegerValue]==3&&target==p[@"layerTarget"]);
 assert(valid(source(@[@7],@[@7]))); // Existing single-layer Apps still work.
 assert(!valid(source(ids,@[ids[0]]))); // Never drop the other App layers.
 assert(!valid(source(ids,@[@866740262U]))); // Stale cached context from capture.
 p=source(ids,ids);[p[@"scene"][@"layerManager"][@"layers"] addObject:@{@"contextID":@99}];
 p[@"layerTarget"][@"matches"]=[NSSet setWithArray:[ids arrayByAddingObject:@99]];assert(!valid(p));
 p=source(ids,ids);assert(MFSceneOwnerHandoffNativeLayerTarget(p,@{},NULL,NULL)==nil);
 p=source(ids,ids);[p removeObjectForKey:@"layerTarget"];assert(!valid(p));
 p=source(ids,ids);p[@"layerTarget"][@"badMatcher"]=@YES;assert(!valid(p));
 p=source(ids,ids);p[@"layerTarget"][@"throws"]=@YES;assert(!valid(p));
 p=source(ids,ids);[p[@"scene"][@"layerManager"][@"layers"] addObject:@{@"contextID":ids[0]}];assert(!valid(p));
 p=source(ids,ids);[p[@"scene"][@"layerManager"][@"layers"] addObject:@{@"contextID":@8,@"badABI":@YES}];assert(!valid(p));
 p=source(ids,ids);for(int i=0;i<17;i++)[p[@"scene"][@"layerManager"][@"layers"] addObject:@{@"contextID":@0}];assert(!valid(p));
 puts("PASS native Scene layer set: whole-App target, single-layer compatibility, stale/subset/extra/wrong-scene/ABI/duplicate/truncation rejection");
 // 356: iOS 17.1.1 presenters have no layerTarget; verify whole-Scene sets structurally.
 NSDictionary*w=nil;
 p=source(@[@7,@8],@[]);[p removeObjectForKey:@"layerTarget"];
 NSArray*ids2=MFSceneOwnerHandoffWholeSceneContextIDsV356(p,p[@"scene"],&w);
 assert([ids2 isEqual:(@[@7,@8])]&&[w[@"valid"]boolValue]); // contextID 0 layer ignored
 assert(MFSceneOwnerHandoffWholeSceneContextIDsV356(source(@[@7],@[]),source(@[@7],@[])[@"scene"],NULL)==nil); // single host uses the single path
 p=source(@[@7,@8],@[]);[p[@"scene"][@"layerManager"][@"layers"] addObject:@{@"contextID":@9}];
 assert(MFSceneOwnerHandoffWholeSceneContextIDsV356(p,p[@"scene"],&w)==nil&&![w[@"valid"]boolValue]); // unhosted Scene layer
 p=source(@[@7,@8],@[]);[p[@"presentationView"][@"hosts"] addObject:@{@"contextId":@10}];
 assert(MFSceneOwnerHandoffWholeSceneContextIDsV356(p,p[@"scene"],NULL)==nil); // foreign host
 p=source(@[@7,@8],@[]);[p[@"presentationView"][@"hosts"] addObject:@{@"contextId":@0}];
 assert(MFSceneOwnerHandoffWholeSceneContextIDsV356(p,p[@"scene"],NULL)==nil); // unnamed host
 p=source(@[@7,@8],@[]);assert(MFSceneOwnerHandoffWholeSceneContextIDsV356(p,@{},NULL)==nil); // wrong Scene
 p=source(@[@7,@8],@[]);[p[@"scene"][@"layerManager"][@"layers"] addObject:@{@"contextID":@8}];
 assert(MFSceneOwnerHandoffWholeSceneContextIDsV356(p,p[@"scene"],NULL)==nil); // duplicate Scene layer
 puts("PASS whole-Scene context set: exact host/Scene equality, single-host, unhosted, foreign, unnamed, wrong-scene and duplicate rejection");
}}
''')
PY
cc -fobjc-arc -fblocks -Wall -Wextra -Werror -framework Foundation "$MF_TMP/test.m" -o "$MF_TMP/test"
"$MF_TMP/test"
