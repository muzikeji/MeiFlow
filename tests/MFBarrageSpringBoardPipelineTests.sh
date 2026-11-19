#!/bin/sh
set -eu
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_TMP=$(mktemp -d /private/tmp/mf-barrage-pipeline.XXXXXX)
trap 'rm -rf "$MF_TMP"' EXIT HUP INT TERM
mkdir -p "$MF_TMP/BulletinBoard"
cat > "$MF_TMP/BulletinBoard/BBBulletin.h" <<'HEADER'
#import <Foundation/Foundation.h>
@interface BBBulletin : NSObject
@property (nonatomic, copy) NSString *sectionID;
@property (nonatomic, copy) NSString *bulletinID;
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *message;
@property (nonatomic, strong) NSDate *date;
@property (nonatomic, strong) NSDate *publicationDate;
@end
HEADER
cat > "$MF_TMP/BulletinBoard/BBServer.h" <<'HEADER'
#import <Foundation/Foundation.h>
@interface BBServer : NSObject
@end
HEADER
cc -fobjc-arc -fblocks -Wall -Wextra -Werror -framework Foundation \
 -I "$MF_TMP" -I "$MF_ROOT" \
 "$MF_ROOT/Barrage/MFBarrageSpringBoardPipeline.m" \
 "$MF_ROOT/Barrage/MFAppRegistry.m" \
 "$MF_ROOT/Barrage/MFBarrageComposer.m" \
 "$MF_ROOT/Barrage/MFBarrageCoalescer.m" \
 "$MF_ROOT/tests/MFBarrageSpringBoardPipelineTests.m" -o "$MF_TMP/test"
"$MF_TMP/test"
cc -fobjc-arc -fblocks -Wall -Wextra -Werror -framework Foundation -DMF_BARRAGE_RECENT_BULLETIN_SECONDS=1.0 \
 -I "$MF_TMP" -I "$MF_ROOT" \
 "$MF_ROOT/Barrage/MFBarrageSpringBoardPipeline.m" \
 "$MF_ROOT/Barrage/MFAppRegistry.m" \
 "$MF_ROOT/Barrage/MFBarrageComposer.m" \
 "$MF_ROOT/Barrage/MFBarrageCoalescer.m" \
 "$MF_ROOT/tests/MFBarrageSpringBoardPipelineTests.m" -o "$MF_TMP/expiry"
"$MF_TMP/expiry"
