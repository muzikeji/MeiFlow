#import "MFQuickSessionDockView.h"
#import "../../Runtime/MFVerboseLogging.h"

#import "MFQuickSessionDockInteractionPolicy.h"
#import "MFSmallWindowAccessoryLayout.h"

#import <QuartzCore/QuartzCore.h>

NSUInteger const MFQuickSessionDockVisibleSlotCount = 5;
CGFloat const MFQuickSessionDockAvatarDiameterRatio = 0.8;
CGFloat const MFQuickSessionDockSelectedRingWidth = 2.0;
NSTimeInterval const MFQuickSessionDockPinMinimumPressDuration = 3.0;
static CGFloat const MFQuickSessionDockBlacklistMinimumTranslation = 18.0;
static CGFloat const MFQuickSessionDockBlacklistDirectionRatio = 1.25;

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
@property (nonatomic, assign, readwrite, getter=isPinned) BOOL pinned;
@property (nonatomic, assign, readwrite) BOOL hasUnread;
@property (nonatomic, assign, readwrite) BOOL activationAvailable;
@property (nonatomic, assign, readwrite) BOOL preferenceActionsAvailable;
@end

@implementation MFQuickSessionDockItem

- (nullable instancetype)initWithOpaqueSessionHandle:
        (NSString *)opaqueSessionHandle
                                             avatarImage:
        (UIImage *)avatarImage
                                                selected:
        (BOOL)selected
                                                  pinned:
        (BOOL)pinned
                                               hasUnread:
        (BOOL)hasUnread {
    return [self initWithOpaqueSessionHandle:opaqueSessionHandle
                                 avatarImage:avatarImage
                                    selected:selected
                                      pinned:pinned
                                   hasUnread:hasUnread
                         activationAvailable:YES
                  preferenceActionsAvailable:YES];
}

- (nullable instancetype)initWithOpaqueSessionHandle:
        (NSString *)opaqueSessionHandle
                                             avatarImage:
        (UIImage *)avatarImage
                                                selected:
        (BOOL)selected
                                                  pinned:
        (BOOL)pinned
                                               hasUnread:
        (BOOL)hasUnread
                                     activationAvailable:
        (BOOL)activationAvailable
                              preferenceActionsAvailable:
        (BOOL)preferenceActionsAvailable {
    if (opaqueSessionHandle.length == 0) {
        return nil;
    }
    self = [super init];
    if (self != nil) {
        _opaqueSessionHandle = [opaqueSessionHandle copy];
        _avatarImage = avatarImage;
        _selected = selected;
        _pinned = pinned;
        _hasUnread = hasUnread;
        _activationAvailable = activationAvailable;
        _preferenceActionsAvailable = preferenceActionsAvailable;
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
@property (nonatomic, assign, readwrite) BOOL interactionEnabled;
@end

@implementation MFQuickSessionDockSnapshot

- (instancetype)initWithRevision:(uint64_t)revision
                            items:(NSArray<MFQuickSessionDockItem *> *)items
       pendingOpaqueSessionHandle:
            (NSString *)pendingOpaqueSessionHandle
                 interactionEnabled:(BOOL)interactionEnabled {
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
        _interactionEnabled = interactionEnabled;
    }
    return self;
}

// Source compatibility for callers that predate the rebind gate. Existing
// snapshots remain interactive unless the coordinator explicitly opts out.
- (instancetype)initWithRevision:(uint64_t)revision
                            items:(NSArray<MFQuickSessionDockItem *> *)items
       pendingOpaqueSessionHandle:(NSString *)pendingOpaqueSessionHandle {
    return [self initWithRevision:revision
                             items:items
        pendingOpaqueSessionHandle:pendingOpaqueSessionHandle
                 interactionEnabled:YES];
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
@property (nonatomic, strong) UIView *pinnedRingView;
@property (nonatomic, strong) UIView *unreadRingView;
@property (nonatomic, strong) CAGradientLayer *pinnedGradientLayer;
@property (nonatomic, strong) CAShapeLayer *pinnedMaskLayer;
@property (nonatomic, strong) UILongPressGestureRecognizer *pinGesture;
@property (nonatomic, strong) UIPanGestureRecognizer *blacklistGesture;

- (instancetype)initWithOpaqueSessionHandle:(NSString *)opaqueSessionHandle;
- (void)applyAvatarImage:(UIImage *)avatarImage
                selected:(BOOL)selected
                  pinned:(BOOL)pinned
               hasUnread:(BOOL)hasUnread;
- (void)layoutAvatarWithDiameter:(CGFloat)avatarDiameter;

@end

@implementation MFQuickSessionAvatarControl

- (instancetype)initWithOpaqueSessionHandle:(NSString *)opaqueSessionHandle {
    self = [super initWithFrame:CGRectZero];
    if (self != nil) {
        _opaqueSessionHandle = [opaqueSessionHandle copy];
        self.backgroundColor = UIColor.clearColor;
        self.accessibilityLabel = @"快捷会话";
        self.accessibilityHint = @"轻点进入，长按固定，下滑可隐藏";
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

        _pinnedRingView = [UIView new];
        _pinnedRingView.backgroundColor = UIColor.clearColor;
        _pinnedRingView.userInteractionEnabled = NO;
        _pinnedGradientLayer = [CAGradientLayer layer];
        _pinnedGradientLayer.startPoint = CGPointMake(0.0, 0.5);
        _pinnedGradientLayer.endPoint = CGPointMake(1.0, 0.5);
        _pinnedGradientLayer.colors = @[
            (__bridge id)UIColor.systemRedColor.CGColor,
            (__bridge id)UIColor.systemOrangeColor.CGColor,
            (__bridge id)UIColor.systemYellowColor.CGColor,
            (__bridge id)UIColor.systemGreenColor.CGColor,
            (__bridge id)UIColor.systemTealColor.CGColor,
            (__bridge id)UIColor.systemBlueColor.CGColor,
            (__bridge id)UIColor.systemPurpleColor.CGColor
        ];
        _pinnedMaskLayer = [CAShapeLayer layer];
        _pinnedMaskLayer.fillColor = UIColor.clearColor.CGColor;
        _pinnedMaskLayer.strokeColor = UIColor.whiteColor.CGColor;
        _pinnedMaskLayer.lineWidth = MFQuickSessionDockSelectedRingWidth;
        _pinnedGradientLayer.mask = _pinnedMaskLayer;
        [_pinnedRingView.layer addSublayer:_pinnedGradientLayer];
        [self addSubview:_pinnedRingView];

        _unreadRingView = [UIView new];
        _unreadRingView.backgroundColor = UIColor.clearColor;
        _unreadRingView.userInteractionEnabled = NO;
        _unreadRingView.layer.borderWidth =
            MFQuickSessionDockSelectedRingWidth;
        _unreadRingView.layer.borderColor = UIColor.systemGreenColor.CGColor;
        [self addSubview:_unreadRingView];
    }
    return self;
}

- (void)applyAvatarImage:(UIImage *)avatarImage
                selected:(BOOL)selected
                  pinned:(BOOL)pinned
               hasUnread:(BOOL)hasUnread {
    self.avatarImageView.image = avatarImage;
    // Pin is a durable visual state and does not participate in unread-ring
    // presentation. A pinned avatar always shows only its rainbow ring. The
    // conversation on screen is blue at once: its selection arrives as a
    // delta, its unread state only clears with the next full inventory.
    self.unreadRingView.hidden = !hasUnread || pinned || selected;
    self.selectionRingView.hidden = !selected || pinned;
    self.pinnedRingView.hidden = !pinned;
    self.accessibilityValue = hasUnread ? @"有新消息" : nil;
    self.accessibilityTraits = UIAccessibilityTraitButton |
        (selected ? UIAccessibilityTraitSelected : 0);
}

- (void)layoutAvatarWithDiameter:(CGFloat)avatarDiameter {
    // A vertical slot is narrower than it is tall. Center on the control's
    // actual cross/main axes independently; reusing the vertical pitch for x
    // placed the 32pt avatar at x~=22 inside a 40pt rail and clipped its right
    // half at the scroll view boundary.
    CGFloat horizontalInset =
        (CGRectGetWidth(self.bounds) - avatarDiameter) * 0.5;
    CGFloat verticalInset =
        (CGRectGetHeight(self.bounds) - avatarDiameter) * 0.5;
    CGRect avatarFrame = CGRectMake(horizontalInset, verticalInset,
                                    avatarDiameter, avatarDiameter);
    self.avatarImageView.frame = avatarFrame;
    self.selectionRingView.frame = avatarFrame;
    self.pinnedRingView.frame = avatarFrame;
    self.unreadRingView.frame = avatarFrame;
    CGFloat radius = avatarDiameter * 0.5;
    self.avatarImageView.layer.cornerRadius = radius;
    self.selectionRingView.layer.cornerRadius = radius;
    self.pinnedRingView.layer.cornerRadius = radius;
    self.unreadRingView.layer.cornerRadius = radius;
    self.pinnedGradientLayer.frame = self.pinnedRingView.bounds;
    self.pinnedMaskLayer.frame = self.pinnedRingView.bounds;
    CGFloat ringInset = MFQuickSessionDockSelectedRingWidth * 0.5;
    self.pinnedMaskLayer.path = [UIBezierPath
        bezierPathWithOvalInRect:CGRectInset(
            self.pinnedRingView.bounds,
            ringInset,
            ringInset
        )].CGPath;
}

@end

@interface MFQuickSessionDockView ()
    <UIScrollViewDelegate, UIGestureRecognizerDelegate>

@property (nonatomic, strong) UIScrollView *scrollView;
@property (nonatomic, copy) NSArray<MFQuickSessionDockItem *> *displayItems;
// Current operation authority is independent of the delayed slot layout.
@property (nonatomic, copy) NSDictionary<NSString *, MFQuickSessionDockItem *>
    *interactionItemsByHandle;
@property (nonatomic, copy) NSArray<MFQuickSessionAvatarControl *> *controls;
@property (nonatomic, copy, nullable) NSString *locallyPendingHandle;
@property (nonatomic, assign) uint64_t latestAppliedRevision;
@property (nonatomic, assign) BOOL hasAppliedSnapshot;
@property (nonatomic, copy, nullable) MFQuickSessionDockSnapshot
    *deferredSnapshot;
@property (nonatomic, assign) BOOL hasDeferredSnapshot;
@property (nonatomic, assign) BOOL deferredSnapshotAnimated;
@property (nonatomic, assign) BOOL interactionEnabled;
@property (nonatomic, copy) NSString *lastGeometryEvidenceSignature;

- (MFQuickSessionAvatarControl *)newControlForItem:
        (MFQuickSessionDockItem *)item;
- (void)reconcileControlsAnimated:(BOOL)animated;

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
        _interactionItemsByHandle = @{};
        _controls = @[];
        _interactionEnabled = YES;
        _layoutAxis = MFQuickSessionDockLayoutAxisHorizontal;
        _lastGeometryEvidenceSignature = @"";
    }
    return self;
}

- (NSUInteger)renderableItemCount {
    return self.displayItems.count;
}

- (BOOL)hasRenderableItems {
    return self.interactionItemsByHandle.count > 0;
}

- (BOOL)selectionRequestPending {
    return self.locallyPendingHandle.length > 0;
}

- (BOOL)pointInside:(CGPoint)point withEvent:(UIEvent *)event {
    if (![super pointInside:point withEvent:event] ||
        self.displayItems.count == 0) {
        return NO;
    }
    BOOL vertical = self.layoutAxis == MFQuickSessionDockLayoutAxisVertical;
    CGFloat extent = vertical ? CGRectGetHeight(self.bounds) : CGRectGetWidth(self.bounds);
    NSUInteger slots = vertical ? MFSmallWindowDockVerticalSlotCount(extent) : MFQuickSessionDockVisibleSlotCount;
    if (self.displayItems.count >= slots) return YES;
    CGFloat pitch = extent / slots;
    CGFloat leadingInset = vertical ? 0.0 : (extent-pitch*self.displayItems.count)*0.5;
    CGRect occupiedSlots = vertical
        ? CGRectMake(0.0, leadingInset, CGRectGetWidth(self.bounds),
            pitch * (CGFloat)self.displayItems.count)
        : CGRectMake(leadingInset, 0.0,
            pitch * (CGFloat)self.displayItems.count,
            CGRectGetHeight(self.bounds));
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
    // Revoke stale operation authority immediately. Scrolling may defer
    // layout, never availability, selection, pending state, or capabilities.
    self.hasAppliedSnapshot = snapshot != nil;
    self.latestAppliedRevision = snapshot == nil ? 0 : snapshot.revision;
    NSMutableArray<MFQuickSessionDockItem *> *renderable = [NSMutableArray array];
    NSMutableDictionary<NSString *, MFQuickSessionDockItem *> *current =
        [NSMutableDictionary dictionary];
    for (MFQuickSessionDockItem *item in snapshot.items ?: @[]) {
        if (item.avatarImage == nil || item.opaqueSessionHandle.length == 0 ||
            current[item.opaqueSessionHandle] != nil) continue;
        current[item.opaqueSessionHandle] = item;
        [renderable addObject:item];
    }
    self.interactionItemsByHandle = [current copy];
    self.locallyPendingHandle = snapshot.pendingOpaqueSessionHandle;
    self.interactionEnabled = snapshot.interactionEnabled;
    [self updateControlEnabledStates];

    BOOL scrolling = self.scrollView.isDragging ||
        self.scrollView.isDecelerating ||
        self.scrollView.panGestureRecognizer.state == UIGestureRecognizerStateBegan ||
        self.scrollView.panGestureRecognizer.state == UIGestureRecognizerStateChanged;
    if (scrolling) {
        self.deferredSnapshot = [snapshot copy];
        self.hasDeferredSnapshot = YES;
        self.deferredSnapshotAnimated = self.deferredSnapshotAnimated || animated;
        return;
    }
    self.deferredSnapshot = nil;
    self.hasDeferredSnapshot = NO;
    self.deferredSnapshotAnimated = NO;
    self.displayItems = [renderable copy];
    [self reconcileControlsAnimated:animated];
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

- (MFQuickSessionAvatarControl *)newControlForItem:
        (MFQuickSessionDockItem *)item {
    MFQuickSessionAvatarControl *control =
        [[MFQuickSessionAvatarControl alloc]
            initWithOpaqueSessionHandle:item.opaqueSessionHandle];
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
    UIPanGestureRecognizer *blacklistGesture =
        [[UIPanGestureRecognizer alloc]
            initWithTarget:self action:@selector(handleBlacklistGesture:)];
    blacklistGesture.delegate = self;
    blacklistGesture.maximumNumberOfTouches = 1;
    blacklistGesture.cancelsTouchesInView = YES;
    [control addGestureRecognizer:blacklistGesture];
    control.blacklistGesture = blacklistGesture;
    [self.scrollView.panGestureRecognizer
        requireGestureRecognizerToFail:blacklistGesture];
    [control applyAvatarImage:item.avatarImage
                     selected:item.isSelected
                       pinned:item.isPinned
                    hasUnread:item.hasUnread];
    return control;
}

- (void)reconcileControlsAnimated:(BOOL)animated {
    // Selection ACKs publish a new snapshot even when the ordered handle list
    // is unchanged. Reconcile by opaque handle so those state-only snapshots
    // never remove/re-add an existing control (which caused the Dock flash).
    NSArray<MFQuickSessionDockItem *> *items = self.displayItems ?: @[];
    NSMutableDictionary<NSString *, MFQuickSessionAvatarControl *> *available =
        [NSMutableDictionary dictionaryWithCapacity:self.controls.count];
    for (MFQuickSessionAvatarControl *control in self.controls) {
        if (control.opaqueSessionHandle.length > 0) {
            available[control.opaqueSessionHandle] = control;
        }
    }

    NSMutableArray<MFQuickSessionAvatarControl *> *nextControls =
        [NSMutableArray arrayWithCapacity:items.count];
    NSMutableSet<NSString *> *retainedHandles = [NSMutableSet set];
    NSMutableArray<MFQuickSessionAvatarControl *> *newControls =
        [NSMutableArray array];
    BOOL orderChanged = self.controls.count != items.count;
    for (NSUInteger index = 0; index < items.count; index += 1) {
        MFQuickSessionDockItem *item = items[index];
        MFQuickSessionAvatarControl *control = available[item.opaqueSessionHandle];
        if (control == nil) {
            control = [self newControlForItem:item];
            // Attach a new slot hidden only when the caller explicitly asks
            // for an insertion animation. Existing controls never change
            // alpha during a state-only snapshot.
            control.alpha = animated ? 0.0 : 1.0;
            [self.scrollView addSubview:control];
            [newControls addObject:control];
            orderChanged = YES;
        } else if (index >= self.controls.count ||
                   self.controls[index] != control) {
            orderChanged = YES;
            if (!animated) {
                // A non-animated replacement (for example, after a process
                // generation reset) must not inherit an interrupted fade.
                control.alpha = 1.0;
            }
        }
        if (available[item.opaqueSessionHandle] == control &&
            ![newControls containsObject:control]) {
            // A prior insertion animation may still be running when an ACK
            // snapshot arrives. Reused controls are always made visible;
            // this does not detach or recreate their layers.
            control.alpha = 1.0;
        }
        [control applyAvatarImage:item.avatarImage
                         selected:item.isSelected
                           pinned:item.isPinned
                        hasUnread:item.hasUnread];
        if (!animated) {
            // A non-animated authoritative snapshot also settles any prior
            // insertion fade that may have been interrupted by a transition.
            control.alpha = 1.0;
        }
        [nextControls addObject:control];
        [retainedHandles addObject:item.opaqueSessionHandle];
    }

    // Only sessions absent from the new projection are removed. Existing
    // controls stay mounted, preserving their layer, image, and gestures.
    for (MFQuickSessionAvatarControl *control in self.controls) {
        if (control.opaqueSessionHandle.length == 0 ||
            ![retainedHandles containsObject:control.opaqueSessionHandle]) {
            [control removeFromSuperview];
        }
    }
    self.controls = [nextControls copy];
    [self updateControlEnabledStates];
    [self setNeedsLayout];
    [self layoutIfNeeded];

    // A state-only snapshot must be completely in-place. For a genuine list
    // change, keep existing controls at full opacity and reveal only new ones.
    if (animated && orderChanged && newControls.count > 0) {
        [UIView animateWithDuration:0.18 animations:^{
            for (MFQuickSessionAvatarControl *control in newControls) {
                control.alpha = 1.0;
            }
        }];
    }
}

- (void)layoutSubviews {
    [super layoutSubviews];
    self.scrollView.frame = self.bounds;
    BOOL vertical = self.layoutAxis == MFQuickSessionDockLayoutAxisVertical;
    CGFloat extent = vertical ? CGRectGetHeight(self.bounds) :
        CGRectGetWidth(self.bounds);
    NSUInteger slots = vertical ? MFSmallWindowDockVerticalSlotCount(extent) : MFQuickSessionDockVisibleSlotCount;
    CGFloat pitch = extent / slots;
    CGFloat avatarDiameter = vertical && self.verticalAvatarDiameter > 0.0
        ? MIN(self.verticalAvatarDiameter,MIN(CGRectGetWidth(self.bounds),pitch))
        : MIN(CGRectGetWidth(self.bounds), pitch) * MFQuickSessionDockAvatarDiameterRatio;
    NSUInteger count = self.displayItems.count;
    CGFloat leadingInset = vertical || count >= slots ? 0.0 : (extent-pitch*count)*0.5;
    CGFloat contentExtent = MAX(extent,pitch*count);
    self.scrollView.contentSize = vertical
        ? CGSizeMake(CGRectGetWidth(self.bounds), contentExtent)
        : CGSizeMake(contentExtent, CGRectGetHeight(self.bounds));
    self.scrollView.scrollEnabled = count > slots;
    self.scrollView.alwaysBounceHorizontal = !vertical && count > slots;
    self.scrollView.alwaysBounceVertical = vertical && count > slots;
    for (NSUInteger index = 0; index < self.controls.count; index += 1) {
        MFQuickSessionAvatarControl *control = self.controls[index];
        control.frame = vertical
            ? CGRectMake(0.0, leadingInset + pitch * (CGFloat)index,
                CGRectGetWidth(self.bounds), pitch)
            : CGRectMake(leadingInset + pitch * (CGFloat)index,
                0.0, pitch, pitch);
        [control layoutAvatarWithDiameter:avatarDiameter];
    }
    CGFloat maximumOffset = MAX(0.0, contentExtent - extent);
    CGFloat activeOffset = vertical ? self.scrollView.contentOffset.y :
        self.scrollView.contentOffset.x;
    if (activeOffset > maximumOffset) {
        self.scrollView.contentOffset = vertical
            ? CGPointMake(0.0, maximumOffset)
            : CGPointMake(maximumOffset, 0.0);
    } else if (activeOffset < 0.0 && !self.scrollView.isDragging) {
        self.scrollView.contentOffset = CGPointZero;
    }

    MFQuickSessionAvatarControl *firstControl = self.controls.firstObject;
    CGRect firstAvatarFrame = firstControl == nil ? CGRectNull :
        firstControl.avatarImageView.frame;
    CGRect frameInWindow = self.window == nil ? CGRectNull :
        [self convertRect:self.bounds toView:self.window];
    // Scrolling changes contentOffset continuously and is not a geometry
    // contract change.  Keep one evidence record per axis/bounds/content/control
    // layout so a normal avatar swipe never writes dozens of SpringBoard logs.
    NSString *geometrySignature = [NSString stringWithFormat:
        @"%d|%@|%@|%@|%@|%@|%lu",
        vertical,
        NSStringFromCGRect(self.bounds),
        NSStringFromCGAffineTransform(self.transform),
        NSStringFromCGSize(self.scrollView.contentSize),
        firstControl == nil ? @"" : NSStringFromCGRect(firstControl.frame),
        NSStringFromCGRect(firstAvatarFrame),
        (unsigned long)self.controls.count];
    if (![self.lastGeometryEvidenceSignature isEqualToString:
            geometrySignature]) {
        self.lastGeometryEvidenceSignature = geometrySignature;
        MFVerboseLog(@"[MeiFlow] quick-session-dock event=geometry-v129 axis=%@ dockFrame=%@ dockBounds=%@ dockTransform=%@ frameInWindow=%@ scrollFrame=%@ scrollBounds=%@ contentSize=%@ contentOffsetDiagnosticOnly=%@ count=%lu visibleSlots=%lu firstControlFrame=%@ firstControlBounds=%@ firstAvatarFrame=%@ dockClips=%d scrollClips=%d identityLogged=0 avatarBytesLogged=0 businessMutation=0",
              vertical ? @"vertical" : @"horizontal",
              NSStringFromCGRect(self.frame),
              NSStringFromCGRect(self.bounds),
              NSStringFromCGAffineTransform(self.transform),
              NSStringFromCGRect(frameInWindow),
              NSStringFromCGRect(self.scrollView.frame),
              NSStringFromCGRect(self.scrollView.bounds),
              NSStringFromCGSize(self.scrollView.contentSize),
              NSStringFromCGPoint(self.scrollView.contentOffset),
              (unsigned long)self.controls.count,
              (unsigned long)slots,
              firstControl == nil ? @"" :
                  NSStringFromCGRect(firstControl.frame),
              firstControl == nil ? @"" :
                  NSStringFromCGRect(firstControl.bounds),
              NSStringFromCGRect(firstAvatarFrame),
              self.clipsToBounds,
              self.scrollView.clipsToBounds);
    }
}

- (void)setLayoutAxis:(MFQuickSessionDockLayoutAxis)layoutAxis {
    if (_layoutAxis == layoutAxis) {
        return;
    }
    _layoutAxis = layoutAxis;
    self.scrollView.contentOffset = CGPointZero;
    [self updateControlEnabledStates];
    [self setNeedsLayout];
}

- (nullable MFQuickSessionDockItem *)itemForHandle:(NSString *)handle {
    return handle.length == 0 ? nil : self.interactionItemsByHandle[handle];
}

- (void)updateControlEnabledStates {
    for (NSUInteger index = 0; index < self.controls.count; index += 1) {
        MFQuickSessionAvatarControl *control = self.controls[index];
        MFQuickSessionDockItem *item = [self itemForHandle:control.opaqueSessionHandle];
        control.hidden = item == nil;
        MFQuickSessionDockInteractionDecision decision =
            MFQuickSessionDockInteractionDecisionMake(
                self.interactionEnabled,
                self.selectionRequestPending,
                item.activationAvailable,
                item.preferenceActionsAvailable);
        control.enabled = decision.activationEnabled;
        control.pinGesture.enabled = decision.preferenceActionsEnabled;
        control.blacklistGesture.enabled =
            decision.preferenceActionsEnabled;
        control.alpha = 1.0;
        control.accessibilityTraits = UIAccessibilityTraitButton |
            (item.isSelected ? UIAccessibilityTraitSelected : 0) |
            (decision.activationEnabled ? 0 :
                UIAccessibilityTraitNotEnabled);
        control.accessibilityHint = decision.activationEnabled ?
            (decision.preferenceActionsEnabled ?
                (self.layoutAxis == MFQuickSessionDockLayoutAxisVertical ?
                    @"轻点进入，上下滑动浏览，长按固定，左划可隐藏" :
                    @"轻点进入，长按固定，下滑可隐藏") : @"轻点进入") :
            @"当前仅显示，暂不可进入";
    }
}

- (void)handleBlacklistGesture:(UIPanGestureRecognizer *)gesture {
    if (gesture.state != UIGestureRecognizerStateEnded ||
        self.selectionRequestPending || !self.interactionEnabled ||
        self.blacklistRequestHandler == nil) {
        return;
    }
    CGPoint translation = [gesture translationInView:self];
    BOOL vertical = self.layoutAxis == MFQuickSessionDockLayoutAxisVertical;
    CGFloat outward = vertical ? -translation.x : translation.y;
    CGFloat along = vertical ? translation.y : translation.x;
    if (outward < MFQuickSessionDockBlacklistMinimumTranslation ||
        outward <= fabs(along) *
            MFQuickSessionDockBlacklistDirectionRatio) {
        return;
    }
    MFQuickSessionAvatarControl *control =
        [gesture.view isKindOfClass:MFQuickSessionAvatarControl.class]
            ? (MFQuickSessionAvatarControl *)gesture.view : nil;
    MFQuickSessionDockItem *item = control == nil ? nil :
        [self itemForHandle:control.opaqueSessionHandle];
    if (item != nil && item.preferenceActionsAvailable) {
        self.blacklistRequestHandler(item.opaqueSessionHandle);
    }
}

- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)gestureRecognizer {
    MFQuickSessionAvatarControl *control =
        [gestureRecognizer.view
            isKindOfClass:MFQuickSessionAvatarControl.class]
            ? (MFQuickSessionAvatarControl *)gestureRecognizer.view : nil;
    if (control == nil ||
        gestureRecognizer != control.blacklistGesture) {
        return YES;
    }
    if (self.selectionRequestPending || !self.interactionEnabled ||
        self.blacklistRequestHandler == nil ||
        ![self itemForHandle:control.opaqueSessionHandle]
            .preferenceActionsAvailable) {
        return NO;
    }
    CGPoint velocity = [(UIPanGestureRecognizer *)gestureRecognizer
        velocityInView:self];
    BOOL vertical = self.layoutAxis == MFQuickSessionDockLayoutAxisVertical;
    CGFloat outward = vertical ? -velocity.x : velocity.y;
    CGFloat along = vertical ? velocity.y : velocity.x;
    return outward > 0.0 &&
        outward > fabs(along) *
            MFQuickSessionDockBlacklistDirectionRatio;
}

- (void)handleAvatarTap:(MFQuickSessionAvatarControl *)control {
    if (self.selectionRequestPending) {
        return;
    }
    if (!self.interactionEnabled) {
        return;
    }
    MFQuickSessionDockItem *item =
        [self itemForHandle:control.opaqueSessionHandle];
    if (item == nil || item.isSelected ||
        !item.activationAvailable ||
        self.selectionRequestHandler == nil) {
        return;
    }
    self.locallyPendingHandle = item.opaqueSessionHandle;
    [self updateControlEnabledStates];
    uint64_t revision = self.latestAppliedRevision;
    BOOL accepted = self.selectionRequestHandler(item.opaqueSessionHandle);
    if (!accepted && self.latestAppliedRevision == revision &&
        [self.locallyPendingHandle isEqualToString:item.opaqueSessionHandle]) {
        self.locallyPendingHandle = nil;
        [self updateControlEnabledStates];
    }
}

- (void)handlePinGesture:(UILongPressGestureRecognizer *)gesture {
    if (gesture.state != UIGestureRecognizerStateBegan ||
        self.selectionRequestPending || !self.interactionEnabled ||
        self.pinRequestHandler == nil) {
        return;
    }
    MFQuickSessionAvatarControl *control =
        [gesture.view isKindOfClass:MFQuickSessionAvatarControl.class]
            ? (MFQuickSessionAvatarControl *)gesture.view : nil;
    NSUInteger originalIndex = control == nil ? NSNotFound :
        [self.controls indexOfObjectIdenticalTo:control];
    if (originalIndex == NSNotFound ||
        originalIndex >= self.displayItems.count ||
        ![self itemForHandle:control.opaqueSessionHandle].preferenceActionsAvailable) {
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
    if (!currentItem.isPinned) {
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
            control.pinGesture.enabled = !self.selectionRequestPending &&
                self.interactionEnabled &&
                [self itemForHandle:control.opaqueSessionHandle]
                    .preferenceActionsAvailable;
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
    if (self.layoutAxis == MFQuickSessionDockLayoutAxisVertical) {
        CGFloat pitch = MFSmallWindowVerticalSlotPitch(CGRectGetWidth(self.bounds),CGRectGetHeight(self.bounds));
        CGFloat maximumOffset = MAX(0.0,pitch*self.displayItems.count-CGRectGetHeight(self.bounds));
        CGFloat clamped = MIN(MAX(targetContentOffset->y, 0.0),
            maximumOffset);
        targetContentOffset->y = pitch > 0.0
            ? MIN(round(clamped / pitch) * pitch, maximumOffset) : 0.0;
        targetContentOffset->x = 0.0;
    } else {
        targetContentOffset->x = MFQuickSessionDockSnappedContentOffsetX(
            targetContentOffset->x,
            CGRectGetWidth(self.bounds),
            self.displayItems.count);
        targetContentOffset->y = 0.0;
    }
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
