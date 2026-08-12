#import "MFQuickSessionDockView.h"

#import <QuartzCore/QuartzCore.h>

NSUInteger const MFQuickSessionDockVisibleSlotCount = 5;
CGFloat const MFQuickSessionDockAvatarDiameterRatio = 0.8;
CGFloat const MFQuickSessionDockSelectedRingWidth = 2.0;
NSTimeInterval const MFQuickSessionDockPinMinimumPressDuration = 3.0;

CGFloat MFQuickSessionDockSlotPitch(CGFloat dockWidth) {
    return dockWidth > 0.0
        ? dockWidth / (CGFloat)MFQuickSessionDockVisibleSlotCount
        : 0.0;
}

CGFloat MFQuickSessionDockAvatarDiameter(CGFloat dockWidth) {
    return MFQuickSessionDockSlotPitch(dockWidth) *
        MFQuickSessionDockAvatarDiameterRatio;
}

CGFloat MFQuickSessionDockBelowShellExtent(CGFloat dockWidth) {
    CGFloat pitch = MFQuickSessionDockSlotPitch(dockWidth);
    CGFloat avatarInset =
        (pitch - MFQuickSessionDockAvatarDiameter(dockWidth)) * 0.5;
    return MAX(0.0, pitch - avatarInset);
}

CGFloat MFQuickSessionDockLeadingInset(
    CGFloat dockWidth,
    NSUInteger renderableItemCount
) {
    CGFloat pitch = MFQuickSessionDockSlotPitch(dockWidth);
    if (pitch <= 0.0 || renderableItemCount == 0 ||
        renderableItemCount >= MFQuickSessionDockVisibleSlotCount) {
        return 0.0;
    }
    return (dockWidth - pitch * (CGFloat)renderableItemCount) * 0.5;
}

CGFloat MFQuickSessionDockSnappedContentOffsetX(
    CGFloat proposedOffsetX,
    CGFloat dockWidth,
    NSUInteger renderableItemCount
) {
    CGFloat pitch = MFQuickSessionDockSlotPitch(dockWidth);
    if (pitch <= 0.0 ||
        renderableItemCount <= MFQuickSessionDockVisibleSlotCount) {
        return 0.0;
    }
    CGFloat maximumOffset = pitch *
        (CGFloat)(renderableItemCount - MFQuickSessionDockVisibleSlotCount);
    CGFloat clamped = MIN(MAX(proposedOffsetX, 0.0), maximumOffset);
    CGFloat snapped = round(clamped / pitch) * pitch;
    return MIN(MAX(snapped, 0.0), maximumOffset);
}

@interface MFQuickSessionDockItem ()
@property (nonatomic, copy, readwrite) NSString *opaqueSessionHandle;
@property (nonatomic, strong, readwrite, nullable) UIImage *avatarImage;
@property (nonatomic, assign, readwrite, getter=isSelected) BOOL selected;
@end

@implementation MFQuickSessionDockItem

- (nullable instancetype)initWithOpaqueSessionHandle:
        (NSString *)opaqueSessionHandle
                                             avatarImage:
        (UIImage *)avatarImage
                                                selected:
        (BOOL)selected {
    if (opaqueSessionHandle.length == 0) {
        return nil;
    }
    self = [super init];
    if (self != nil) {
        _opaqueSessionHandle = [opaqueSessionHandle copy];
        _avatarImage = avatarImage;
        _selected = selected;
    }
    return self;
}

- (id)copyWithZone:(NSZone *)zone {
    (void)zone;
    return self;
}

@end

@interface MFQuickSessionDockSnapshot ()
@property (nonatomic, assign, readwrite) uint64_t revision;
@property (nonatomic, copy, readwrite) NSArray<MFQuickSessionDockItem *> *items;
@property (nonatomic, copy, readwrite, nullable) NSString
    *pendingOpaqueSessionHandle;
@end

@implementation MFQuickSessionDockSnapshot

- (instancetype)initWithRevision:(uint64_t)revision
                            items:(NSArray<MFQuickSessionDockItem *> *)items
       pendingOpaqueSessionHandle:
            (NSString *)pendingOpaqueSessionHandle {
    self = [super init];
    if (self != nil) {
        _revision = revision;
        NSMutableArray<MFQuickSessionDockItem *> *values =
            [NSMutableArray arrayWithCapacity:items.count];
        for (id value in items ?: @[]) {
            if ([value isKindOfClass:MFQuickSessionDockItem.class]) {
                [values addObject:[value copy]];
            }
        }
        _items = [values copy];
        _pendingOpaqueSessionHandle =
            pendingOpaqueSessionHandle.length > 0
                ? [pendingOpaqueSessionHandle copy] : nil;
    }
    return self;
}

- (id)copyWithZone:(NSZone *)zone {
    (void)zone;
    return self;
}

@end

@interface MFQuickSessionDockScrollView : UIScrollView
@end

@implementation MFQuickSessionDockScrollView

- (BOOL)touchesShouldCancelInContentView:(UIView *)view {
    (void)view;
    // Every visible slot is a UIControl. UIKit's default is conservative for
    // controls, but this Dock must begin a horizontal scroll from any avatar.
    return YES;
}

@end

@interface MFQuickSessionAvatarControl : UIControl

@property (nonatomic, copy) NSString *opaqueSessionHandle;
@property (nonatomic, strong) UIImageView *avatarImageView;
@property (nonatomic, strong) UIView *selectionRingView;
@property (nonatomic, strong) UILongPressGestureRecognizer *pinGesture;

- (instancetype)initWithOpaqueSessionHandle:(NSString *)opaqueSessionHandle;
- (void)applyAvatarImage:(UIImage *)avatarImage selected:(BOOL)selected;
- (void)layoutForPitch:(CGFloat)pitch avatarDiameter:(CGFloat)avatarDiameter;

@end

@implementation MFQuickSessionAvatarControl

- (instancetype)initWithOpaqueSessionHandle:(NSString *)opaqueSessionHandle {
    self = [super initWithFrame:CGRectZero];
    if (self != nil) {
        _opaqueSessionHandle = [opaqueSessionHandle copy];
        self.backgroundColor = UIColor.clearColor;
        self.accessibilityLabel = @"快捷会话";
        self.accessibilityTraits = UIAccessibilityTraitButton;

        _avatarImageView = [UIImageView new];
        _avatarImageView.contentMode = UIViewContentModeScaleAspectFill;
        _avatarImageView.clipsToBounds = YES;
        _avatarImageView.userInteractionEnabled = NO;
        [self addSubview:_avatarImageView];

        _selectionRingView = [UIView new];
        _selectionRingView.backgroundColor = UIColor.clearColor;
        _selectionRingView.userInteractionEnabled = NO;
        _selectionRingView.layer.borderWidth =
            MFQuickSessionDockSelectedRingWidth;
        _selectionRingView.layer.borderColor = UIColor.systemBlueColor.CGColor;
        [self addSubview:_selectionRingView];
    }
    return self;
}

- (void)applyAvatarImage:(UIImage *)avatarImage selected:(BOOL)selected {
    self.avatarImageView.image = avatarImage;
    self.selectionRingView.hidden = !selected;
    self.accessibilityTraits = UIAccessibilityTraitButton |
        (selected ? UIAccessibilityTraitSelected : 0);
}

- (void)layoutForPitch:(CGFloat)pitch avatarDiameter:(CGFloat)avatarDiameter {
    self.bounds = CGRectMake(0.0, 0.0, pitch, pitch);
    CGFloat inset = (pitch - avatarDiameter) * 0.5;
    CGRect avatarFrame = CGRectMake(inset, inset,
                                    avatarDiameter, avatarDiameter);
    self.avatarImageView.frame = avatarFrame;
    self.selectionRingView.frame = avatarFrame;
    CGFloat radius = avatarDiameter * 0.5;
    self.avatarImageView.layer.cornerRadius = radius;
    self.selectionRingView.layer.cornerRadius = radius;
}

@end

@interface MFQuickSessionDockView () <UIScrollViewDelegate>

@property (nonatomic, strong) UIScrollView *scrollView;
@property (nonatomic, copy) NSArray<MFQuickSessionDockItem *> *displayItems;
@property (nonatomic, copy) NSArray<MFQuickSessionAvatarControl *> *controls;
@property (nonatomic, copy, nullable) NSString *locallyPendingHandle;
@property (nonatomic, assign) uint64_t latestAppliedRevision;
@property (nonatomic, assign) BOOL hasAppliedSnapshot;
@property (nonatomic, copy, nullable) MFQuickSessionDockSnapshot
    *deferredSnapshot;
@property (nonatomic, assign) BOOL hasDeferredSnapshot;
@property (nonatomic, assign) BOOL deferredSnapshotAnimated;

@end

@implementation MFQuickSessionDockView

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self != nil) {
        self.backgroundColor = UIColor.clearColor;
        self.clipsToBounds = YES;
        self.accessibilityIdentifier =
            @"com.xcode.meiflow.quick-session-dock";

        _scrollView = [[MFQuickSessionDockScrollView alloc]
            initWithFrame:self.bounds];
        _scrollView.backgroundColor = UIColor.clearColor;
        _scrollView.delegate = self;
        _scrollView.pagingEnabled = NO;
        _scrollView.showsHorizontalScrollIndicator = NO;
        _scrollView.showsVerticalScrollIndicator = NO;
        _scrollView.alwaysBounceVertical = NO;
        _scrollView.directionalLockEnabled = YES;
        _scrollView.decelerationRate = UIScrollViewDecelerationRateFast;
        _scrollView.delaysContentTouches = NO;
        _scrollView.canCancelContentTouches = YES;
        _scrollView.contentInsetAdjustmentBehavior =
            UIScrollViewContentInsetAdjustmentNever;
        [self addSubview:_scrollView];

        _displayItems = @[];
        _controls = @[];
    }
    return self;
}

- (NSUInteger)renderableItemCount {
    return self.displayItems.count;
}

- (BOOL)hasRenderableItems {
    return self.renderableItemCount > 0;
}

- (BOOL)selectionRequestPending {
    return self.locallyPendingHandle.length > 0;
}

- (BOOL)pointInside:(CGPoint)point withEvent:(UIEvent *)event {
    if (![super pointInside:point withEvent:event] ||
        self.displayItems.count == 0) {
        return NO;
    }
    if (self.displayItems.count >= MFQuickSessionDockVisibleSlotCount) {
        return YES;
    }
    CGFloat dockWidth = CGRectGetWidth(self.bounds);
    CGFloat pitch = MFQuickSessionDockSlotPitch(dockWidth);
    CGFloat leadingInset = MFQuickSessionDockLeadingInset(
        dockWidth,
        self.displayItems.count
    );
    CGRect occupiedSlots = CGRectMake(
        leadingInset,
        0.0,
        pitch * (CGFloat)self.displayItems.count,
        CGRectGetHeight(self.bounds)
    );
    return CGRectContainsPoint(occupiedSlots, point);
}

- (void)applySnapshot:(MFQuickSessionDockSnapshot *)snapshot
             animated:(BOOL)animated {
    if (![NSThread isMainThread]) {
        MFQuickSessionDockSnapshot *snapshotCopy = [snapshot copy];
        dispatch_async(dispatch_get_main_queue(), ^{
            [self applySnapshot:snapshotCopy animated:animated];
        });
        return;
    }
    if (snapshot != nil && self.hasAppliedSnapshot &&
        snapshot.revision < self.latestAppliedRevision) {
        return;
    }
    BOOL scrolling = self.scrollView.isDragging ||
        self.scrollView.isDecelerating ||
        self.scrollView.panGestureRecognizer.state ==
            UIGestureRecognizerStateBegan ||
        self.scrollView.panGestureRecognizer.state ==
            UIGestureRecognizerStateChanged;
    if (scrolling) {
        if (snapshot != nil && self.hasDeferredSnapshot &&
            self.deferredSnapshot != nil &&
            snapshot.revision < self.deferredSnapshot.revision) {
            return;
        }
        self.deferredSnapshot = [snapshot copy];
        self.hasDeferredSnapshot = YES;
        self.deferredSnapshotAnimated =
            self.deferredSnapshotAnimated || animated;
        return;
    }
    self.hasAppliedSnapshot = snapshot != nil;
    self.latestAppliedRevision = snapshot == nil ? 0 : snapshot.revision;
    NSMutableArray<MFQuickSessionDockItem *> *renderable =
        [NSMutableArray array];
    NSMutableSet<NSString *> *seenHandles = [NSMutableSet set];
    for (MFQuickSessionDockItem *item in snapshot.items ?: @[]) {
        if (item.avatarImage == nil || item.opaqueSessionHandle.length == 0 ||
            [seenHandles containsObject:item.opaqueSessionHandle]) {
            continue;
        }
        [seenHandles addObject:item.opaqueSessionHandle];
        [renderable addObject:item];
    }
    self.displayItems = [renderable copy];
    self.locallyPendingHandle = snapshot.pendingOpaqueSessionHandle;
    [self rebuildControlsAnimated:animated];
}

- (void)applyDeferredSnapshotIfReady {
    if (!self.hasDeferredSnapshot || self.scrollView.isDragging ||
        self.scrollView.isDecelerating) {
        return;
    }
    MFQuickSessionDockSnapshot *snapshot = self.deferredSnapshot;
    BOOL animated = self.deferredSnapshotAnimated;
    self.deferredSnapshot = nil;
    self.hasDeferredSnapshot = NO;
    self.deferredSnapshotAnimated = NO;
    [self applySnapshot:snapshot animated:animated];
}

- (void)rebuildControlsAnimated:(BOOL)animated {
    for (MFQuickSessionAvatarControl *control in self.controls) {
        [control removeFromSuperview];
    }
    NSMutableArray<MFQuickSessionAvatarControl *> *controls =
        [NSMutableArray arrayWithCapacity:self.displayItems.count];
    for (MFQuickSessionDockItem *item in self.displayItems) {
        MFQuickSessionAvatarControl *control =
            [[MFQuickSessionAvatarControl alloc]
                initWithOpaqueSessionHandle:item.opaqueSessionHandle];
        [control applyAvatarImage:item.avatarImage selected:item.isSelected];
        [control addTarget:self
                    action:@selector(handleAvatarTap:)
          forControlEvents:UIControlEventTouchUpInside];
        UILongPressGestureRecognizer *pinGesture =
            [[UILongPressGestureRecognizer alloc]
                initWithTarget:self action:@selector(handlePinGesture:)];
        pinGesture.minimumPressDuration =
            MFQuickSessionDockPinMinimumPressDuration;
        pinGesture.cancelsTouchesInView = YES;
        [control addGestureRecognizer:pinGesture];
        control.pinGesture = pinGesture;
        control.alpha = animated ? 0.0 : 1.0;
        [self.scrollView addSubview:control];
        [controls addObject:control];
    }
    self.controls = [controls copy];
    [self updateControlEnabledStates];
    [self setNeedsLayout];
    [self layoutIfNeeded];
    if (animated) {
        [UIView animateWithDuration:0.18 animations:^{
            for (MFQuickSessionAvatarControl *control in self.controls) {
                control.alpha = 1.0;
            }
        }];
    }
}

- (void)layoutSubviews {
    [super layoutSubviews];
    self.scrollView.frame = self.bounds;
    CGFloat dockWidth = CGRectGetWidth(self.bounds);
    CGFloat pitch = MFQuickSessionDockSlotPitch(dockWidth);
    CGFloat avatarDiameter = MFQuickSessionDockAvatarDiameter(dockWidth);
    NSUInteger count = self.displayItems.count;
    CGFloat leadingInset = MFQuickSessionDockLeadingInset(dockWidth, count);
    CGFloat contentWidth = count > MFQuickSessionDockVisibleSlotCount
        ? pitch * (CGFloat)count : dockWidth;
    self.scrollView.contentSize = CGSizeMake(contentWidth,
                                              CGRectGetHeight(self.bounds));
    self.scrollView.scrollEnabled = count > MFQuickSessionDockVisibleSlotCount;
    self.scrollView.alwaysBounceHorizontal =
        count > MFQuickSessionDockVisibleSlotCount;
    for (NSUInteger index = 0; index < self.controls.count; index += 1) {
        MFQuickSessionAvatarControl *control = self.controls[index];
        [control layoutForPitch:pitch avatarDiameter:avatarDiameter];
        control.frame = CGRectMake(leadingInset + pitch * (CGFloat)index,
                                   0.0, pitch, pitch);
    }
    CGFloat maximumOffset = MAX(0.0, contentWidth - dockWidth);
    if (self.scrollView.contentOffset.x > maximumOffset) {
        self.scrollView.contentOffset = CGPointMake(maximumOffset, 0.0);
    } else if (self.scrollView.contentOffset.x < 0.0 &&
               !self.scrollView.isDragging) {
        self.scrollView.contentOffset = CGPointZero;
    }
}

- (nullable MFQuickSessionDockItem *)itemForHandle:(NSString *)handle {
    for (MFQuickSessionDockItem *item in self.displayItems) {
        if ([item.opaqueSessionHandle isEqualToString:handle]) {
            return item;
        }
    }
    return nil;
}

- (void)updateControlEnabledStates {
    BOOL pending = self.selectionRequestPending;
    for (NSUInteger index = 0; index < self.controls.count; index += 1) {
        MFQuickSessionAvatarControl *control = self.controls[index];
        MFQuickSessionDockItem *item = index < self.displayItems.count
            ? self.displayItems[index] : nil;
        BOOL enabled = !pending;
        control.enabled = enabled;
        control.pinGesture.enabled = enabled;
        control.accessibilityTraits = UIAccessibilityTraitButton |
            (item.isSelected ? UIAccessibilityTraitSelected : 0) |
            (enabled ? 0 : UIAccessibilityTraitNotEnabled);
    }
}

- (void)handleAvatarTap:(MFQuickSessionAvatarControl *)control {
    if (self.selectionRequestPending) {
        return;
    }
    MFQuickSessionDockItem *item =
        [self itemForHandle:control.opaqueSessionHandle];
    if (item == nil || item.isSelected ||
        self.selectionRequestHandler == nil) {
        return;
    }
    self.locallyPendingHandle = item.opaqueSessionHandle;
    [self updateControlEnabledStates];
    self.selectionRequestHandler(item.opaqueSessionHandle);
}

- (void)handlePinGesture:(UILongPressGestureRecognizer *)gesture {
    if (gesture.state != UIGestureRecognizerStateBegan ||
        self.selectionRequestPending || self.pinRequestHandler == nil) {
        return;
    }
    MFQuickSessionAvatarControl *control =
        [gesture.view isKindOfClass:MFQuickSessionAvatarControl.class]
            ? (MFQuickSessionAvatarControl *)gesture.view : nil;
    NSUInteger originalIndex = control == nil ? NSNotFound :
        [self.controls indexOfObjectIdenticalTo:control];
    if (originalIndex == NSNotFound ||
        originalIndex >= self.displayItems.count) {
        return;
    }
    NSString *handle = [control.opaqueSessionHandle copy];
    if (!self.pinRequestHandler(handle)) {
        return;
    }
    // The Coordinator is allowed to synchronously publish the accepted pin.
    // Re-resolve after the callback so an in-callback snapshot cannot leave us
    // indexing stale controls or undoing the authoritative order.
    MFQuickSessionDockItem *currentItem = [self itemForHandle:handle];
    MFQuickSessionAvatarControl *currentControl = nil;
    for (MFQuickSessionAvatarControl *candidate in self.controls) {
        if ([candidate.opaqueSessionHandle isEqualToString:handle]) {
            currentControl = candidate;
            break;
        }
    }
    NSUInteger index = currentControl == nil ? NSNotFound :
        [self.controls indexOfObjectIdenticalTo:currentControl];
    if (currentItem == nil || index == NSNotFound ||
        index >= self.displayItems.count) {
        return;
    }
    if (index == 0) {
        [self.scrollView setContentOffset:CGPointZero animated:YES];
        return;
    }
    NSMutableArray<MFQuickSessionDockItem *> *items =
        [self.displayItems mutableCopy];
    [items removeObjectAtIndex:index];
    [items insertObject:currentItem atIndex:0];
    self.displayItems = [items copy];

    NSMutableArray<MFQuickSessionAvatarControl *> *controls =
        [self.controls mutableCopy];
    [controls removeObjectAtIndex:index];
    [controls insertObject:currentControl atIndex:0];
    self.controls = [controls copy];
    [self setNeedsLayout];
    [UIView animateWithDuration:0.24
                     animations:^{
        [self layoutIfNeeded];
        self.scrollView.contentOffset = CGPointZero;
    }];
}

- (void)cancelPendingPinGestures {
    for (MFQuickSessionAvatarControl *control in self.controls) {
        if (control.pinGesture.state == UIGestureRecognizerStatePossible) {
            control.pinGesture.enabled = NO;
            control.pinGesture.enabled = !self.selectionRequestPending;
        }
    }
}

- (void)scrollViewWillBeginDragging:(UIScrollView *)scrollView {
    (void)scrollView;
    [self cancelPendingPinGestures];
}

- (void)scrollViewWillEndDragging:(UIScrollView *)scrollView
                     withVelocity:(CGPoint)velocity
              targetContentOffset:(inout CGPoint *)targetContentOffset {
    (void)scrollView;
    (void)velocity;
    targetContentOffset->x = MFQuickSessionDockSnappedContentOffsetX(
        targetContentOffset->x,
        CGRectGetWidth(self.bounds),
        self.displayItems.count
    );
    targetContentOffset->y = 0.0;
}

- (void)scrollViewDidEndDragging:(UIScrollView *)scrollView
                  willDecelerate:(BOOL)decelerate {
    (void)scrollView;
    if (!decelerate) {
        [self applyDeferredSnapshotIfReady];
    }
}

- (void)scrollViewDidEndDecelerating:(UIScrollView *)scrollView {
    (void)scrollView;
    [self applyDeferredSnapshotIfReady];
}

@end
