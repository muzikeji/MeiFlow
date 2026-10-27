#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_MAKEFILE="$MF_PROJECT_DIR/Makefile"
MF_CATALOG="$MF_PROJECT_DIR/SmallWindow/Interaction/MFSmallWindowAppCatalog.m"
MF_PROVIDER="$MF_PROJECT_DIR/SmallWindow/Interaction/MFSmallWindowQuickItemProvider.m"
MF_PANEL="$MF_PROJECT_DIR/SmallWindow/Interaction/MFSmallWindowMorePanelController.m"
MF_LAUNCHER="$MF_PROJECT_DIR/SmallWindow/Interaction/MFSmallWindowLauncherController.m"
MF_SERVICE=$(mktemp /private/tmp/mf-small-window-more-panel.XXXXXX)
trap 'rm -f "$MF_SERVICE"' EXIT HUP INT TERM
# The service text with its controllers (the Switcher occlusion lives in
# MFSmallWindowSwitcherOcclusionController since 2026-10-27).
sh "$MF_TEST_DIR/materialize_service_text.sh" > "$MF_SERVICE"

fail() {
    echo "MFSmallWindow More-panel source test failed: $1" >&2
    exit 1
}

contains() {
    file=$1
    needle=$2
    label=$3
    grep -Fq "$needle" "$file" || fail "$label"
}

excludes() {
    file=$1
    needle=$2
    label=$3
    if grep -Fq "$needle" "$file"; then
        fail "$label"
    fi
}

count_at_least() {
    file=$1
    needle=$2
    minimum=$3
    label=$4
    count=$(grep -Fc "$needle" "$file" || true)
    [ "$count" -ge "$minimum" ] || fail "$label"
}

method_excludes() {
    file=$1
    selector=$2
    forbidden=$3
    label=$4
    awk -v selector="$selector" -v forbidden="$forbidden" '
        /^[-+] \(/ {
            if (inside) exit
            if (index($0, selector) > 0) {
                inside = 1
                found = 1
            }
        }
        inside && index($0, forbidden) > 0 { bad = 1 }
        END { if (!found || bad) exit 1 }
    ' "$file" || fail "$label"
}

# The production package must link the typed model, dynamic provider and the
# standalone scrollable panel.  The old single-row hard-coded picker is not a
# valid substitute.
contains "$MF_MAKEFILE" "SmallWindow/Interaction/MFSmallWindowQuickItem.m" \
    "typed quick-item model is not linked"
contains "$MF_MAKEFILE" "SmallWindow/Interaction/MFSmallWindowQuickItemProvider.m" \
    "dynamic App/function provider is not linked"
contains "$MF_MAKEFILE" "SmallWindow/Interaction/MFSmallWindowMorePanelController.m" \
    "More panel is not linked"

# App and Function are typed sources but share one ordered, centrally bounded
# persisted fan list.
contains "$MF_CATALOG" 'MFSmallWindowQuickItemAppPrefix = @"app:"' \
    "App typed prefix is missing"
contains "$MF_CATALOG" 'MFSmallWindowQuickItemFunctionPrefix = @"function:"' \
    "Function typed prefix is missing"
contains "$MF_CATALOG" "MFSmallWindowMaximumQuickItemCount = 5" \
    "five-item catalog limit is not enforced"
contains "$MF_CATALOG" '@"quickItemIdentifiers": identifiers' \
    "mixed ordered identifiers are not persisted"

# Every More open performs read-only dynamic LS discovery off the main thread,
# then the SpringBoard icon model is the final main-thread visibility gate.
contains "$MF_PROVIDER" '@"LSApplicationWorkspace"' \
    "LaunchServices workspace discovery is missing"
contains "$MF_PROVIDER" '@"allApplications"' \
    "allApplications discovery is missing"
contains "$MF_PROVIDER" "dispatch_async(self.discoveryQueue" \
    "App metadata discovery must not block the SpringBoard main thread"
contains "$MF_PROVIDER" '@"applicationIconForBundleIdentifier:"' \
    "SpringBoard visible-icon admission gate is missing"
contains "$MF_PROVIDER" "generation != self.discoveryGeneration" \
    "stale App discovery generations are not rejected"
contains "$MF_PROVIDER" 'finalDetails[@"usedPreviousSnapshot"] = @YES' \
    "a transient discovery failure must preserve the previous snapshot"
excludes "$MF_PROVIDER" "IconState.plist" \
    "production discovery must not parse private IconState storage"
excludes "$MF_PROVIDER" "visibleIconIdentifiers" \
    "App Library-only Apps must not be lost through a page-only list"

# The final Flyme surface has an Added shelf, Apps/Functions tabs, virtualized
# grouped content, A-Z/# rail, manage badges, long-press reorder, and outside
# tap dismissal.
contains "$MF_PANEL" "UICollectionViewDataSource" \
    "More content is not virtualized"
contains "$MF_PANEL" '@"已添加"' \
    "Added shelf is missing"
contains "$MF_PANEL" '@"应用"' \
    "Applications tab is missing"
contains "$MF_PANEL" '@"功能"' \
    "Functions tab is missing"
contains "$MF_PANEL" 'arrayWithObject:@"★"' \
    "right-side Added index is missing"
contains "$MF_PANEL" "character <= 'Z'" \
    "A-Z right index is missing"
contains "$MF_PANEL" 'addObject:@"#"' \
    "non-letter App index is missing"
contains "$MF_PANEL" "beginInteractiveMovementForItemAtIndexPath" \
    "Added items cannot be drag-reordered"
contains "$MF_PANEL" "if (!self.managing || indexPath == nil ||" \
    "long-pressing More-panel whitespace must reject a nil index path"
contains "$MF_PANEL" "replaceQuickItemIdentifiers:self.quickItemIdentifiers" \
    "drag order is not persisted"
contains "$MF_PANEL" "UIColor.systemRedColor" \
    "manage remove badge is missing"
contains "$MF_PANEL" "UIColor.systemGreenColor" \
    "manage add badge is missing"
contains "$MF_PANEL" "UIControlEventTouchUpInside" \
    "outside tap dismissal is missing"
contains "$MF_PANEL" "reloadApplicationsWithCompletion" \
    "Apps are not refreshed on each panel open"

# Compact portrait layout: the panel is approximately two-thirds of the old
# surface, all shelves use four columns, and Added reserves the A-Z rail once
# regardless of the active tab.  Collection-level tab insets must not collapse
# Added back to three columns.
contains "$MF_PANEL" "MFMorePortraitPanelScale = 2.0 / 3.0" \
    "portrait More panel is not reduced to the requested two-thirds scale"
contains "$MF_PANEL" "MFMoreGridColumnCount = 4" \
    "More panel does not enforce a four-column grid"
count_at_least "$MF_PANEL" "MFMoreGridColumnCount" 3 \
    "four-column token is not consumed by spacing and width calculation"
contains "$MF_PANEL" "MFMoreGridMinimumCellWidth = 44.0" \
    "compact grid violates the minimum touch target"
count_at_least "$MF_PANEL" "MFMoreGridMinimumCellWidth" 2 \
    "minimum cell touch width token is declared but not consumed"
contains "$MF_PANEL" "UIScrollViewContentInsetAdjustmentNever" \
    "system safe-area adjustment can still change the four-column width"
contains "$MF_PANEL" "section == MFMoreAddedSection ||" \
    "Added shelf does not own tab-independent index-rail spacing"
contains "$MF_PANEL" "MFMorePanelCollectionBottomInset = 6.0" \
    "compact collection bottom inset is missing"
contains "$MF_PANEL" "0.0, 0.0, MFMorePanelCollectionBottomInset, 0.0" \
    "tab-dependent collection inset can still collapse Added to three columns"
excludes "$MF_PANEL" "? 30.0 : 0.0" \
    "Applications tab still double-reserves the index rail"

# The compact visual scale is independent from the 44pt interaction geometry.
# Typography and icons use the user-approved smaller hierarchy while cells,
# buttons and the continuous index rail keep their existing hit targets.
contains "$MF_PANEL" "MFMorePanelTitleFontSize = 16.0" \
    "More title does not use the approved compact font"
contains "$MF_PANEL" "systemFontOfSize:MFMorePanelTitleFontSize" \
    "More title font token is declared but not consumed"
contains "$MF_PANEL" "MFMorePanelNavigationFontSize = 13.0" \
    "More navigation labels do not use the approved compact font"
count_at_least "$MF_PANEL" "MFMorePanelNavigationFontSize" 4 \
    "More navigation font token is not consumed by Manage and both tabs"
contains "$MF_PANEL" "MFMorePanelAddedHeaderFontSize = 13.0" \
    "Added header does not use the approved compact font"
contains "$MF_PANEL" "MFMorePanelAddedHeaderFontSize weight:UIFontWeightSemibold" \
    "Added header does not reapply its compact font after reuse"
contains "$MF_PANEL" "MFMorePanelGroupHeaderFontSize = 12.0" \
    "App letter headers do not use the approved compact font"
contains "$MF_PANEL" "MFMorePanelGroupHeaderFontSize weight:UIFontWeightSemibold" \
    "App letter headers do not reapply their compact font after reuse"
contains "$MF_PANEL" "MFMorePanelItemNameFontSize = 9.0" \
    "More item names do not use the approved compact font"
contains "$MF_PANEL" "systemFontOfSize:MFMorePanelItemNameFontSize" \
    "More item-name font token is declared but not consumed"
contains "$MF_PANEL" "MFMorePanelIconMaximumSize = 30.0" \
    "App and Function icons do not share the approved compact cap"
contains "$MF_PANEL" "MIN(MFMorePanelIconMaximumSize" \
    "compact icon cap is declared but not used by cell layout"
contains "$MF_PANEL" "MFMorePanelFunctionSymbolSize = 17.0" \
    "Function glyphs do not use the approved compact size"
count_at_least "$MF_PANEL" "MFMorePanelFunctionSymbolSize" 2 \
    "Function-symbol size token is not consumed"

# Compact spacing removes only excess visual whitespace.  Interactive cells,
# Manage and both tab buttons remain at least 44pt tall.
contains "$MF_PANEL" "MFMorePanelCollectionTop = 44.0" \
    "title-to-Added spacing was not compacted coherently"
count_at_least "$MF_PANEL" "MFMorePanelCollectionTop" 3 \
    "compact collection top token is not consumed by frame origin and height"
contains "$MF_PANEL" "MFMorePanelAddedHeaderHeight = 18.0" \
    "Added header spacing was not compacted coherently"
count_at_least "$MF_PANEL" "MFMorePanelAddedHeaderHeight" 2 \
    "Added header height token is declared but not consumed"
contains "$MF_PANEL" "MFMorePanelTabsHeaderHeight = 44.0" \
    "tab header no longer preserves its 44pt touch height"
count_at_least "$MF_PANEL" "MFMorePanelTabsHeaderHeight" 2 \
    "tab-header height token is declared but not consumed"
contains "$MF_PANEL" "MFMorePanelGroupHeaderHeight = 22.0" \
    "App-letter group spacing was not compacted coherently"
count_at_least "$MF_PANEL" "MFMorePanelGroupHeaderHeight" 2 \
    "group-header height token is declared but not consumed"
contains "$MF_PANEL" "MFMorePanelGridItemHeight = 56.0" \
    "grid rows were not compacted around the 30pt icons"
count_at_least "$MF_PANEL" "MFMorePanelGridItemHeight" 2 \
    "grid-item height token is declared but not consumed"
contains "$MF_PANEL" "MFMorePanelGridLineSpacing = 3.0" \
    "grid line spacing remains visually loose"
count_at_least "$MF_PANEL" "MFMorePanelGridLineSpacing" 2 \
    "grid-line spacing token is declared but not consumed"
contains "$MF_PANEL" "MFMorePanelAddedSectionTopInset = 4.0" \
    "Added section top inset was not balanced against its compact header"
count_at_least "$MF_PANEL" "MFMorePanelAddedSectionTopInset" 2 \
    "Added-section top inset token is declared but not consumed"
contains "$MF_PANEL" "MFMorePanelContentSectionTopInset = 0.0" \
    "content section top inset remains visually loose"
count_at_least "$MF_PANEL" "MFMorePanelContentSectionTopInset" 2 \
    "content-section top inset token is declared but not consumed"
contains "$MF_PANEL" "MFMorePanelAddedSectionBottomInset = 0.0" \
    "Added-to-tabs spacing remains visually loose"
count_at_least "$MF_PANEL" "MFMorePanelAddedSectionBottomInset" 2 \
    "Added-section bottom inset token is declared but not consumed"
contains "$MF_PANEL" "MFMorePanelContentSectionBottomInset = 5.0" \
    "App-group spacing was not compacted coherently"
count_at_least "$MF_PANEL" "MFMorePanelContentSectionBottomInset" 2 \
    "content-section bottom inset token is declared but not consumed"
count_at_least "$MF_PANEL" "MFMorePanelCollectionBottomInset" 2 \
    "collection bottom inset token is declared but not consumed"
contains "$MF_PANEL" "CGRectMake(14.0, 6.0" \
    "More title is not left-aligned with the Added header"
contains "$MF_PANEL" "self.titleLabel.frame = CGRectMake(14.0, 6.0" \
    "Added header no longer shares the More title's left edge"
contains "$MF_PANEL" "panelWidth-120.0,32.0" \
    "compact title frame height was not applied"
contains "$MF_PANEL" "UIControlContentHorizontalAlignmentRight" \
    "Manage text is not visually aligned to the panel's outer edge"
contains "$MF_PANEL" "CGRectMake(panelWidth-84.0,0.0" \
    "Manage right inset is not balanced with its visible top inset"
contains "$MF_PANEL" "70.0,44.0" \
    "Manage button no longer preserves its 44pt touch height"
contains "$MF_PANEL" "MFMorePanelTabTouchExtent = 44.0" \
    "tab touch targets no longer preserve their 44pt extent"
count_at_least "$MF_PANEL" "MFMorePanelTabTouchExtent" 5 \
    "tab touch extent is declared but not consumed by both buttons"
contains "$MF_PANEL" "width / 3.0" \
    "Applications tab is no longer centered at one third of the panel"
contains "$MF_PANEL" "width * 2.0 / 3.0" \
    "Functions tab is no longer centered at two thirds of the panel"
contains "$MF_PANEL" "applicationsCenterX - MFMorePanelTabTouchExtent * 0.5" \
    "Applications tab hit target is not centered on its visual label"
contains "$MF_PANEL" "functionsCenterX - MFMorePanelTabTouchExtent * 0.5" \
    "Functions tab hit target is not centered on its visual label"
contains "$MF_PANEL" "applicationsCenterX - 12.0" \
    "Applications underline no longer follows its tab center"
contains "$MF_PANEL" "functionsCenterX - 12.0" \
    "Functions underline no longer follows its tab center"
excludes "$MF_PANEL" "CGRectMake(12.0, 0.0, 72.0, 44.0)" \
    "Applications tab still uses the old left-biased frame"
excludes "$MF_PANEL" "CGRectMake(88.0, 0.0, 72.0, 44.0)" \
    "Functions tab still uses the old left-biased frame"
contains "$MF_PANEL" 'self.managing ? @"完成" : @"管理"' \
    "Manage and Done no longer share the approved navigation style"
contains "$MF_PANEL" "CGRectGetWidth(self.bounds) - 8.0" \
    "30pt icon cap is no longer bounded by the compact cell"
contains "$MF_PANEL" "iconSize + 7.0" \
    "icon-to-name spacing no longer follows the balanced compact rhythm"
contains "$MF_PANEL" "CGRectGetWidth(self.bounds) - 4.0,MAX(18.0,CGRectGetHeight(self.bounds)-iconSize-8.0)" \
    "compact item names no longer preserve their readable label frame"

# The A-Z rail occupies exactly the middle 20%-80% of the black panel.  Its
# 35pt-wide control remains continuous, while all 28 visual labels shrink from
# actual UIFont line-height evidence, retain a small vertical gap, and render
# in a right-aligned 22pt visual lane inside the approved 35pt touch control.
contains "$MF_PANEL" "MFMoreIndexRailTopFraction = 0.20" \
    "index rail no longer starts at 20 percent of the panel"
contains "$MF_PANEL" "MFMoreIndexRailBottomFraction = 0.80" \
    "index rail no longer ends at 80 percent of the panel"
contains "$MF_PANEL" "MFMoreIndexRailWidth = 35.0" \
    "index touch rail does not use the approved compact width"
count_at_least "$MF_PANEL" "MFMoreIndexRailWidth" 4 \
    "35pt rail token is not consumed by section reservation and rail frame"
contains "$MF_PANEL" "MFMoreIndexLabelVisualWidth = 22.0" \
    "index letters did not move halfway closer to the right edge"
count_at_least "$MF_PANEL" "MFMoreIndexLabelVisualWidth" 3 \
    "index visual-width token is not consumed by right alignment and width"
contains "$MF_PANEL" "CGRectGetWidth(self.indexRail.bounds) -" \
    "index letters are no longer right-aligned inside the 35pt touch rail"
contains "$MF_PANEL" "panelHeight * MFMoreIndexRailTopFraction" \
    "index rail origin is not derived from panel height"
contains "$MF_PANEL" "MFMoreIndexRailBottomFraction - MFMoreIndexRailTopFraction" \
    "index rail height is not derived from the 20%-80% range"
contains "$MF_PANEL" "font.lineHeight > availableLineHeight" \
    "index labels are not dynamically fitted by actual UIFont metrics"
contains "$MF_PANEL" "height / self.indexLabels.count" \
    "index slot height is not derived from the complete live index count"
contains "$MF_PANEL" "slot * index + gap * 0.5" \
    "index label gaps are not centered inside their slots"
contains "$MF_PANEL" "MFMoreIndexLabelVisualGap = 0.5" \
    "index labels no longer retain the approved slight visual gap"
contains "$MF_PANEL" "gap = MIN(MFMoreIndexLabelVisualGap, slot * 0.12)" \
    "index label gap is not bounded by the live slot height"
contains "$MF_PANEL" "MAX(0.0, slot - gap)" \
    "index labels do not retain a positive vertical gap"
contains "$MF_PANEL" "label.font = MFMoreIndexLabelFont(slot, selected);" \
    "index highlight can override the fitted rail font"
excludes "$MF_PANEL" "panelWidth - MFMoreIndexRailWidth, 62.0" \
    "index rail still uses the old fixed top offset"
excludes "$MF_PANEL" "systemFontOfSize:selected ? 10.5 : 9.5" \
    "index selection still restores the old oversized fixed fonts"

# App selections retain the existing Scene Router; Function selections have a
# separate typed executor and therefore cannot pollute SessionRegistry with a
# fake bundle identifier.
contains "$MF_LAUNCHER" "MFSmallWindowBundleIdentifierFromQuickItemIdentifier" \
    "typed App selection parsing is missing"
contains "$MF_LAUNCHER" "MFSmallWindowFunctionIdentifierFromQuickItemIdentifier" \
    "typed Function selection parsing is missing"
contains "$MF_PROJECT_DIR/Runtime/MFSmallWindowFunctionCatalog.m" 'URL:@"weixin://scanqrcode/"' \
    "verified WeChat Scan URL entry is missing"
contains "$MF_LAUNCHER" "MFSmallWindowFunctionSpecForIdentifier(functionIdentifier)" \
    "functions must resolve through the shared function catalog"
contains "$MF_LAUNCHER" "expectFunctionOpenForTarget:spec.targetBundleIdentifier" \
    "functions must open their App in a small window, not fullscreen"
method_excludes "$MF_LAUNCHER" "commitFunctionIdentifier:" \
    "self.launchHandler" \
    "Function execution must not enter the App Scene Router"
contains "$MF_LAUNCHER" "anchorSideValid = self.appPanelAnchorSideValid" \
    "More App selections lose their originating corner"

# AppSwitcher is only a visual/input occlusion.  It must cover the launcher
# panel/fan without changing the unified catalog or small-window state.
contains "$MF_SERVICE" "setSystemSwitcherVisuallyOccluded:occluded" \
    "Switcher occlusion is not forwarded to the launcher"

echo "MFSmallWindowMorePanelSourceTests passed"

contains "$MF_LAUNCHER" 'NSMakeRange(0,MIN((NSUInteger)5,quickItems.count))' \
    "portrait fan must keep its five-item projection when the shared catalog grows"
