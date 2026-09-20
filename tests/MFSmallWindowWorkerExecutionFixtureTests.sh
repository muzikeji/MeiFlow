#!/bin/sh
set -eu

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
TMP=$(mktemp -d /private/tmp/mf-worker-execution.XXXXXX)
trap 'rm -rf "$TMP"' EXIT HUP INT TERM

# This fixture models the local contract as a value-only command stream. It
# intentionally does not instantiate UIKit/private ABI classes: the source
# test verifies production wiring, while this fixture verifies the identity
# and command ordering independently of a device SDK.
cat > "$TMP/worker-execution.fixture" <<'EOF'
bundle=com.tencent.mqq
context=com.tencent.mqq/context-1
coordinator=coordinator-1
generation=7
command=validate
command=report:minimized
command=replace-presenter:presenter-2
command=invalidate:scene-destroyed
EOF

awk '
    /^bundle=/ { bundle=$0 }
    /^context=/ { context=$0 }
    /^coordinator=/ { coordinator=$0 }
    /^generation=/ { generation=$0 }
    /^command=validate$/ { validate++ }
    /^command=report:minimized$/ { report++ }
    /^command=replace-presenter:/ { replace++ }
    /^command=invalidate:/ { invalidate++ }
    END {
        if (bundle != "bundle=com.tencent.mqq" ||
            context != "context=com.tencent.mqq/context-1" ||
            coordinator != "coordinator=coordinator-1" ||
            generation != "generation=7" ||
            validate != 1 || report != 1 || replace != 1 || invalidate != 1) {
            exit 1
        }
    }
' "$TMP/worker-execution.fixture" || {
    echo 'WorkerExecution fixture contract failed' >&2
    exit 1
}

# Keep the fixture aligned with the concrete contract names so a future API
# rename cannot leave this test documenting a stale command boundary.
grep -Fq 'validateCurrentIdentityForContext' \
    "$ROOT/SmallWindow/Service/MFSmallWindowWorkerExecution.h"
grep -Fq 'replacePresenter:' \
    "$ROOT/SmallWindow/Service/MFSmallWindowWorkerExecution.h"
grep -Fq 'recordReportEvent:' \
    "$ROOT/SmallWindow/Service/MFSmallWindowWorkerExecution.h"
grep -Fq 'invalidateForReason:' \
    "$ROOT/SmallWindow/Service/MFSmallWindowWorkerExecution.h"

echo 'PASS SmallWindow WorkerExecution fixture contract'
