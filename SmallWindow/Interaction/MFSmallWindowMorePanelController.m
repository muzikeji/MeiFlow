#import "MFSmallWindowMorePanelGeometry.h"
#import "MFSmallWindowMorePanelController.h"
#import "MFSmallWindowLandscapeWorkspaceGeometry.h"

#import <QuartzCore/QuartzCore.h>
#include <float.h>
#include <stdlib.h>

#import "MFSmallWindowAppCatalog.h"
#import "MFSmallWindowFunctionAppearance.h"
#import "MFSmallWindowEnvironment.h"
#import "MFSmallWindowQuickItem.h"
#import "MFSmallWindowQuickItemProvider.h"

static NSString * const MFMoreCellReuseIdentifier = @"MFMoreItemCell";
static NSString * const MFMoreHeaderReuseIdentifier = @"MFMoreHeader";
static NSString * const MFMoreTabsReuseIdentifier = @"MFMoreTabs";
#define MFMoreHeaderKind UICollectionElementKindSectionHeader
static NSInteger const MFMoreAddedSection = 0;
static NSInteger const MFMoreTabsSection = 1;
static NSInteger const MFMoreFirstContentSection = 2;
static NSUInteger const MFMoreGridColumnCount = 4;
static CGFloat const MFMoreGridInteritemSpacing = 4.0;
static CGFloat const MFMoreGridMinimumCellWidth = 44.0;
static CGFloat const MFMorePortraitPanelScale = 2.0 / 3.0;
static CGFloat const MFMorePortraitMinimumPanelWidth = 240.0;
static CGFloat const MFMorePortraitMinimumPanelHeight = 360.0;
static CGFloat const MFMoreIndexRailWidth = 35.0;
static CGFloat const MFMoreIndexLabelVisualWidth = 22.0;
static CGFloat const MFMorePanelTitleFontSize = 16.0;
static CGFloat const MFMorePanelNavigationFontSize = 13.0;
static CGFloat const MFMorePanelAddedHeaderFontSize = 13.0;
static CGFloat const MFMorePanelGroupHeaderFontSize = 12.0;
static CGFloat const MFMorePanelDetailFontSize = 11.0;
static CGFloat const MFMorePanelItemNameFontSize = 9.0;
static CGFloat const MFMorePanelIconMaximumSize = 30.0;
static CGFloat const MFMorePanelFunctionSymbolSize = 17.0;
static CGFloat const MFMorePanelCollectionTop = 44.0;
static CGFloat const MFMorePanelAddedHeaderHeight = 18.0;
static CGFloat const MFMorePanelTabsHeaderHeight = 44.0;
static CGFloat const MFMorePanelTabTouchExtent = 44.0;
static CGFloat const MFMorePanelGroupHeaderHeight = 22.0;
static CGFloat const MFMorePanelGridItemHeight = 56.0;
static CGFloat const MFMorePanelGridLineSpacing = 3.0;
static CGFloat const MFMorePanelAddedSectionTopInset = 4.0;
static CGFloat const MFMorePanelContentSectionTopInset = 0.0;
static CGFloat const MFMorePanelAddedSectionBottomInset = 0.0;
static CGFloat const MFMorePanelContentSectionBottomInset = 5.0;
static CGFloat const MFMorePanelCollectionBottomInset = 6.0;
static CGFloat const MFMoreIndexRailTopFraction = 0.20;
static CGFloat const MFMoreIndexRailBottomFraction = 0.80;
static CGFloat const MFMoreIndexLabelVisualGap = 0.5;
static CGFloat const MFMoreIndexLabelMinimumFontSize = 3.5;
static CGFloat const MFMoreIndexLabelNormalMaximumFontSize = 8.5;
static CGFloat const MFMoreIndexLabelSelectedMaximumFontSize = 9.5;
static CGFloat const MFMoreIndexLabelFontStep = 0.25;

static UIFont *MFMoreIndexLabelFont(CGFloat slotHeight, BOOL selected) {
    UIFontWeight weight = selected ? UIFontWeightBold : UIFontWeightSemibold;
    CGFloat pointSize = selected ?
        MFMoreIndexLabelSelectedMaximumFontSize :
        MFMoreIndexLabelNormalMaximumFontSize;
    CGFloat availableLineHeight = MAX(1.0,
        slotHeight - MFMoreIndexLabelVisualGap);
    UIFont *font = [UIFont systemFontOfSize:pointSize weight:weight];
    while (pointSize > MFMoreIndexLabelMinimumFontSize &&
           font.lineHeight > availableLineHeight) {
        pointSize = MAX(MFMoreIndexLabelMinimumFontSize,
                        pointSize - MFMoreIndexLabelFontStep);
        font = [UIFont systemFontOfSize:pointSize weight:weight];
    }
    return font;
}

@interface MFSmallWindowMoreFlowLayout : UICollectionViewFlowLayout
@property (nonatomic, assign) NSInteger pinnedSection;
@end

@implementation MFSmallWindowMoreFlowLayout

- (NSArray<UICollectionViewLayoutAttributes *> *)layoutAttributesForElementsInRect:
        (CGRect)rect {
    NSArray<UICollectionViewLayoutAttributes *> *base =
        [super layoutAttributesForElementsInRect:rect];
    NSMutableArray<UICollectionViewLayoutAttributes *> *attributes =
        [NSMutableArray arrayWithCapacity:base.count + 1];
    BOOL containsPinned = NO;
    for (UICollectionViewLayoutAttributes *candidate in base) {
        UICollectionViewLayoutAttributes *copy = [candidate copy];
        if ([copy.representedElementKind isEqualToString:MFMoreHeaderKind] &&
            copy.indexPath.section == self.pinnedSection) {
            containsPinned = YES;
        }
        [attributes addObject:copy];
    }
    NSIndexPath *pinnedPath = [NSIndexPath indexPathForItem:0
                                                  inSection:self.pinnedSection];
    UICollectionViewLayoutAttributes *pinned =
        [[super layoutAttributesForSupplementaryViewOfKind:MFMoreHeaderKind
                                               atIndexPath:pinnedPath] copy];
    if (pinned != nil) {
        CGFloat naturalY = pinned.frame.origin.y;
        CGFloat targetY = MAX(naturalY,
            self.collectionView.contentOffset.y +
            self.collectionView.adjustedContentInset.top);
        CGFloat maximumY = MAX(naturalY,
            self.collectionViewContentSize.height -
            CGRectGetHeight(pinned.frame));
        CGRect frame = pinned.frame;
        frame.origin.y = MIN(targetY, maximumY);
        pinned.frame = frame;
        pinned.zIndex = 2048;
        if (containsPinned) {
            for (NSUInteger index = 0; index < attributes.count; index += 1) {
                UICollectionViewLayoutAttributes *candidate = attributes[index];
                if ([candidate.representedElementKind
                        isEqualToString:MFMoreHeaderKind] &&
                    candidate.indexPath.section == self.pinnedSection) {
                    attributes[index] = pinned;
                    break;
                }
            }
        } else if (CGRectIntersectsRect(rect, pinned.frame)) {
            [attributes addObject:pinned];
        }
    }
    return attributes;
}

- (UICollectionViewLayoutAttributes *)
        layoutAttributesForSupplementaryViewOfKind:(NSString *)elementKind
                                       atIndexPath:(NSIndexPath *)indexPath {
    UICollectionViewLayoutAttributes *attributes =
        [[super layoutAttributesForSupplementaryViewOfKind:elementKind
                                               atIndexPath:indexPath] copy];
    if (attributes == nil ||
        ![elementKind isEqualToString:MFMoreHeaderKind] ||
        indexPath.section != self.pinnedSection) {
        return attributes;
    }
    CGFloat naturalY = attributes.frame.origin.y;
    CGFloat targetY = MAX(naturalY,
        self.collectionView.contentOffset.y +
        self.collectionView.adjustedContentInset.top);
    CGFloat maximumY = MAX(naturalY,
        self.collectionViewContentSize.height -
        CGRectGetHeight(attributes.frame));
    CGRect frame = attributes.frame;
    frame.origin.y = MIN(targetY, maximumY);
    attributes.frame = frame;
    attributes.zIndex = 2048;
    return attributes;
}

- (BOOL)shouldInvalidateLayoutForBoundsChange:(CGRect)newBounds {
    (void)newBounds;
    return YES;
}

@end

@interface MFSmallWindowMoreItemCell : UICollectionViewCell
@property (nonatomic, strong) UIImageView *iconView;
@property (nonatomic, strong) UILabel *nameLabel;
@property (nonatomic, strong) UIView *badgeView;
@property (nonatomic, strong) UIImageView *badgeImageView;
@end

@implementation MFSmallWindowMoreItemCell

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self != nil) {
        _iconView = [UIImageView new];
        _iconView.contentMode = UIViewContentModeScaleAspectFill;
        _iconView.clipsToBounds = YES;
        _iconView.layer.cornerRadius = 12.0;
        _iconView.layer.cornerCurve = kCACornerCurveContinuous;
        [self.contentView addSubview:_iconView];

        _nameLabel = [UILabel new];
        _nameLabel.font = [UIFont systemFontOfSize:MFMorePanelItemNameFontSize
                                            weight:UIFontWeightMedium];
        _nameLabel.textAlignment = NSTextAlignmentCenter;
        _nameLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        [self.contentView addSubview:_nameLabel];

        _badgeView = [UIView new];
        _badgeView.layer.cornerRadius = 9.0;
        _badgeView.layer.borderColor = UIColor.whiteColor.CGColor;
        _badgeView.layer.borderWidth = 1.5;
        _badgeView.userInteractionEnabled = NO;
        [self.contentView addSubview:_badgeView];

        _badgeImageView = [UIImageView new];
        _badgeImageView.tintColor = UIColor.whiteColor;
        _badgeImageView.contentMode = UIViewContentModeScaleAspectFit;
        [_badgeView addSubview:_badgeImageView];
        self.isAccessibilityElement = YES;
    }
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat iconSize = MIN(MFMorePanelIconMaximumSize,
                           CGRectGetWidth(self.bounds) - 8.0);
    self.iconView.frame = CGRectMake(
        (CGRectGetWidth(self.bounds) - iconSize) * 0.5,
        3.0,
        iconSize,
        iconSize);
    self.iconView.layer.cornerRadius = MIN(10.0, iconSize * 0.25);
    self.nameLabel.numberOfLines = CGRectGetHeight(self.bounds) > MFMorePanelGridItemHeight ? 2 : 1;
    self.nameLabel.frame = CGRectMake(2.0, iconSize + 7.0,
        CGRectGetWidth(self.bounds) - 4.0,MAX(18.0,CGRectGetHeight(self.bounds)-iconSize-8.0));
    CGFloat badgeSize = 18.0;
    CGFloat badgeX = MIN(CGRectGetMaxX(self.iconView.frame) - 13.0,
        CGRectGetWidth(self.bounds) - badgeSize);
    self.badgeView.frame = CGRectMake(
        MAX(0.0, badgeX),
        CGRectGetMinY(self.iconView.frame) - 3.0,
        badgeSize,
        badgeSize);
    self.badgeImageView.frame = CGRectInset(self.badgeView.bounds, 4.0, 4.0);
}

- (void)prepareForReuse {
    [super prepareForReuse];
    self.iconView.image = nil;
    self.iconView.tintColor = nil;
    self.iconView.backgroundColor = UIColor.clearColor;
    self.badgeView.hidden = YES;
    self.accessibilityHint = nil;
}

@end

@interface MFSmallWindowMoreHeaderView : UICollectionReusableView
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UILabel *detailLabel;
@end

@implementation MFSmallWindowMoreHeaderView

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self != nil) {
        _titleLabel = [UILabel new];
        _titleLabel.font = [UIFont systemFontOfSize:MFMorePanelAddedHeaderFontSize
                                             weight:UIFontWeightSemibold];
        [self addSubview:_titleLabel];
        _detailLabel = [UILabel new];
        _detailLabel.font = [UIFont systemFontOfSize:MFMorePanelDetailFontSize
                                              weight:UIFontWeightRegular];
        _detailLabel.textColor = UIColor.secondaryLabelColor;
        _detailLabel.textAlignment = NSTextAlignmentRight;
        [self addSubview:_detailLabel];
    }
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    self.titleLabel.frame = CGRectMake(14.0, 0.0,
        CGRectGetWidth(self.bounds) * 0.46, CGRectGetHeight(self.bounds));
    self.detailLabel.frame = CGRectMake(
        CGRectGetWidth(self.bounds) * 0.40, 0.0,
        CGRectGetWidth(self.bounds) * 0.54 - 14.0,
        CGRectGetHeight(self.bounds));
}

@end

@interface MFSmallWindowMoreTabsHeaderView : UICollectionReusableView
@property (nonatomic, strong) UIButton *applicationsButton;
@property (nonatomic, strong) UIButton *functionsButton;
@property (nonatomic, strong) UIView *applicationsUnderline;
@property (nonatomic, strong) UIView *functionsUnderline;
@end

@implementation MFSmallWindowMoreTabsHeaderView

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self != nil) {
        self.backgroundColor = UIColor.systemBackgroundColor;
        _applicationsButton = [UIButton buttonWithType:UIButtonTypeSystem];
        [_applicationsButton setTitle:@"应用" forState:UIControlStateNormal];
        _applicationsButton.tag = MFSmallWindowMorePanelTabApplications;
        _applicationsButton.titleLabel.font = [UIFont systemFontOfSize:
            MFMorePanelNavigationFontSize
                                                               weight:UIFontWeightSemibold];
        [self addSubview:_applicationsButton];
        _functionsButton = [UIButton buttonWithType:UIButtonTypeSystem];
        [_functionsButton setTitle:@"功能" forState:UIControlStateNormal];
        _functionsButton.tag = MFSmallWindowMorePanelTabFunctions;
        _functionsButton.titleLabel.font = [UIFont systemFontOfSize:
            MFMorePanelNavigationFontSize
                                                            weight:UIFontWeightSemibold];
        [self addSubview:_functionsButton];
        _applicationsUnderline = [UIView new];
        _applicationsUnderline.layer.cornerRadius = 1.5;
        [self addSubview:_applicationsUnderline];
        _functionsUnderline = [UIView new];
        _functionsUnderline.layer.cornerRadius = 1.5;
        [self addSubview:_functionsUnderline];
    }
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = CGRectGetWidth(self.bounds);
    CGFloat applicationsCenterX = width / 3.0;
    CGFloat functionsCenterX = width * 2.0 / 3.0;
    self.applicationsButton.frame = CGRectMake(
        applicationsCenterX - MFMorePanelTabTouchExtent * 0.5,
        0.0,
        MFMorePanelTabTouchExtent,
        MFMorePanelTabTouchExtent
    );
    self.functionsButton.frame = CGRectMake(
        functionsCenterX - MFMorePanelTabTouchExtent * 0.5,
        0.0,
        MFMorePanelTabTouchExtent,
        MFMorePanelTabTouchExtent
    );
    self.applicationsUnderline.frame = CGRectMake(
        applicationsCenterX - 12.0, 40.0, 24.0, 3.0
    );
    self.functionsUnderline.frame = CGRectMake(
        functionsCenterX - 12.0, 40.0, 24.0, 3.0
    );
}

@end

@interface MFSmallWindowMorePanelController ()
    <UICollectionViewDataSource, UICollectionViewDelegateFlowLayout,
     UIGestureRecognizerDelegate>

@property (nonatomic, weak) UIView *hostView;
@property (nonatomic, strong, readwrite) UIControl *backdropView;
@property (nonatomic, strong) UIView *panelView;
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UIButton *manageButton;
@property (nonatomic, strong) UICollectionView *collectionView;
@property (nonatomic, strong) UIControl *indexRail;
@property (nonatomic, copy) NSArray<UILabel *> *indexLabels;
@property (nonatomic, copy) NSArray<NSString *> *indexIdentifiers;
@property (nonatomic, strong) NSCache<NSString *, UIImage *> *iconCache;
@property (nonatomic, copy) NSArray<NSString *> *quickItemIdentifiers;
@property (nonatomic, copy) NSArray<MFSmallWindowQuickItem *> *addedItems;
@property (nonatomic, copy) NSArray<NSDictionary<NSString *, id> *> *groups;
@property (nonatomic, assign, readwrite, getter=isVisible) BOOL visible;
@property (nonatomic, assign) BOOL dismissing;
@property (nonatomic, assign, readwrite, getter=isManaging) BOOL managing;
@property (nonatomic, assign, readwrite) MFSmallWindowMorePanelTab activeTab;
@property (nonatomic, assign) BOOL loadingApplications;
@property (nonatomic, assign) BOOL pendingDataRebuild;
@property (nonatomic, assign) NSUInteger visibilityGeneration;
@property (nonatomic, assign) BOOL movementActive;
@property (nonatomic, copy) NSString *highlightedIndexIdentifier;
@property (nonatomic, assign) BOOL landscape;
@property (nonatomic, assign) CGSize portraitCanvasSize;
@property (nonatomic, assign) CGFloat panelPresentationScale;
@property (nonatomic, assign) BOOL preferredLeftSide;
@property (nonatomic, assign) UIEdgeInsets safeInsets;

@end

@implementation MFSmallWindowMorePanelController

- (instancetype)initWithHostView:(UIView *)hostView {
    self = [super init];
    if (self != nil) {
        _hostView = hostView;
        // The existing phone portrait design is 240x480; a portrait layout
        // refines this reference for the actual available viewport.
        _portraitCanvasSize = CGSizeMake(240.0,480.0);
        _panelPresentationScale = 1.0;
        _quickItemIdentifiers = @[];
        _addedItems = @[];
        _groups = @[];
        _activeTab = MFSmallWindowMorePanelTabApplications;
        _indexIdentifiers = [self buildIndexIdentifiers];
        _iconCache = [NSCache new];
        _iconCache.countLimit = 72;
        [self buildViews];
    }
    return self;
}

- (NSArray<NSString *> *)buildIndexIdentifiers {
    NSMutableArray<NSString *> *identifiers =
        [NSMutableArray arrayWithObject:@"★"];
    for (unichar character = 'A'; character <= 'Z'; character += 1) {
        [identifiers addObject:[NSString stringWithCharacters:&character
                                                       length:1]];
    }
    [identifiers addObject:@"#"];
    return [identifiers copy];
}

- (void)buildViews {
    UIControl *backdrop = [[UIControl alloc] initWithFrame:self.hostView.bounds];
    backdrop.autoresizingMask = UIViewAutoresizingFlexibleWidth |
        UIViewAutoresizingFlexibleHeight;
    backdrop.backgroundColor = [UIColor.blackColor colorWithAlphaComponent:0.22];
    backdrop.hidden = YES;
    backdrop.alpha = 0.0;
    [backdrop addTarget:self
                 action:@selector(backdropTapped:)
       forControlEvents:UIControlEventTouchUpInside];

    UIView *panel = [UIView new];
    panel.backgroundColor = UIColor.systemBackgroundColor;
    panel.layer.cornerRadius = 24.0;
    panel.layer.cornerCurve = kCACornerCurveContinuous;
    panel.layer.shadowColor = UIColor.blackColor.CGColor;
    panel.layer.shadowOpacity = 0.20;
    panel.layer.shadowRadius = 22.0;
    panel.layer.shadowOffset = CGSizeMake(0.0, 9.0);
    panel.clipsToBounds = NO;
    [backdrop addSubview:panel];

    UILabel *title = [UILabel new];
    title.text = @"更多应用";
    title.textColor = UIColor.labelColor;
    title.font = [UIFont systemFontOfSize:MFMorePanelTitleFontSize
                                  weight:UIFontWeightSemibold];
    [panel addSubview:title];

    UIButton *manage = [UIButton buttonWithType:UIButtonTypeSystem];
    [manage setTitle:@"管理" forState:UIControlStateNormal];
    manage.titleLabel.font = [UIFont systemFontOfSize:
        MFMorePanelNavigationFontSize
                                               weight:UIFontWeightMedium];
    manage.contentHorizontalAlignment =
        UIControlContentHorizontalAlignmentRight;
    manage.accessibilityLabel = @"管理底角快捷项";
    [manage addTarget:self
               action:@selector(manageTapped:)
     forControlEvents:UIControlEventTouchUpInside];
    [panel addSubview:manage];

    MFSmallWindowMoreFlowLayout *layout =
        [MFSmallWindowMoreFlowLayout new];
    layout.pinnedSection = MFMoreTabsSection;
    layout.minimumInteritemSpacing = MFMoreGridInteritemSpacing;
    layout.minimumLineSpacing = MFMorePanelGridLineSpacing;
    UICollectionView *collection = [[UICollectionView alloc]
        initWithFrame:CGRectZero collectionViewLayout:layout];
    collection.backgroundColor = UIColor.clearColor;
    collection.alwaysBounceVertical = YES;
    collection.showsVerticalScrollIndicator = NO;
    collection.contentInsetAdjustmentBehavior =
        UIScrollViewContentInsetAdjustmentNever;
    collection.dataSource = self;
    collection.delegate = self;
    [collection registerClass:MFSmallWindowMoreItemCell.class
   forCellWithReuseIdentifier:MFMoreCellReuseIdentifier];
    [collection registerClass:MFSmallWindowMoreHeaderView.class
   forSupplementaryViewOfKind:MFMoreHeaderKind
          withReuseIdentifier:MFMoreHeaderReuseIdentifier];
    [collection registerClass:MFSmallWindowMoreTabsHeaderView.class
   forSupplementaryViewOfKind:MFMoreHeaderKind
          withReuseIdentifier:MFMoreTabsReuseIdentifier];
    [panel addSubview:collection];

    UIControl *rail = [UIControl new];
    rail.accessibilityLabel = @"应用字母索引";
    rail.accessibilityHint = @"点按或上下滑动，跳转到已添加或对应字母分组";
    UITapGestureRecognizer *railTap = [[UITapGestureRecognizer alloc]
        initWithTarget:self action:@selector(indexRailGesture:)];
    [rail addGestureRecognizer:railTap];
    UIPanGestureRecognizer *railPan = [[UIPanGestureRecognizer alloc]
        initWithTarget:self action:@selector(indexRailGesture:)];
    railPan.maximumNumberOfTouches = 1;
    [rail addGestureRecognizer:railPan];
    [panel addSubview:rail];

    NSMutableArray<UILabel *> *indexLabels = [NSMutableArray array];
    for (NSString *identifier in self.indexIdentifiers) {
        UILabel *label = [UILabel new];
        label.text = identifier;
        label.font = [UIFont systemFontOfSize:
            MFMoreIndexLabelNormalMaximumFontSize
                                        weight:UIFontWeightSemibold];
        label.textAlignment = NSTextAlignmentCenter;
        label.textColor = UIColor.secondaryLabelColor;
        [rail addSubview:label];
        [indexLabels addObject:label];
    }

    UILongPressGestureRecognizer *reorder = [[UILongPressGestureRecognizer alloc]
        initWithTarget:self action:@selector(handleReorderGesture:)];
    reorder.minimumPressDuration = 0.32;
    reorder.delegate = self;
    [collection addGestureRecognizer:reorder];

    self.backdropView = backdrop;
    self.panelView = panel;
    self.titleLabel = title;
    self.manageButton = manage;
    self.collectionView = collection;
    self.indexRail = rail;
    self.indexLabels = [indexLabels copy];
    [self.hostView addSubview:backdrop];
}

- (void)emitEvent:(NSString *)event details:(NSDictionary *)details {
    if (event.length == 0) {
        return;
    }
    if (self.eventHandler != nil) {
        self.eventHandler(event, details ?: @{});
    }
}

- (void)layoutInBounds:(CGRect)bounds
             safeInsets:(UIEdgeInsets)safeInsets
              landscape:(BOOL)landscape
       preferredLeftSide:(BOOL)preferredLeftSide {
    self.landscape = landscape;
    self.preferredLeftSide = preferredLeftSide;
    self.safeInsets = safeInsets;
    self.backdropView.frame = bounds;
    self.backdropView.backgroundColor = landscape ? UIColor.clearColor :
        [UIColor.blackColor colorWithAlphaComponent:0.22];
    CGFloat horizontalInset = landscape ? 12.0 : 16.0;
    CGFloat availableWidth = CGRectGetWidth(bounds) - safeInsets.left -
        safeInsets.right - 2.0 * horizontalInset;
    CGFloat availableHeight = CGRectGetHeight(bounds) - safeInsets.top -
        safeInsets.bottom - (landscape ? 16.0 : 30.0);
    CGFloat originalPanelWidth = MIN(430.0, availableWidth);
    CGFloat originalPanelHeight = MIN(720.0, availableHeight);
    CGFloat panelWidth = originalPanelWidth;
    CGFloat panelHeight = originalPanelHeight;
    if (!landscape) {
        panelWidth = MIN(availableWidth,
            MAX(MFMorePortraitMinimumPanelWidth,
                floor(originalPanelWidth * MFMorePortraitPanelScale)));
        panelHeight = MIN(availableHeight,
            MAX(MFMorePortraitMinimumPanelHeight,
                floor(originalPanelHeight * MFMorePortraitPanelScale)));
    }
    CGFloat panelX = (CGRectGetWidth(bounds) - panelWidth) * 0.5;
    if (landscape) {
        panelX = preferredLeftSide ? safeInsets.left + horizontalInset :
            CGRectGetWidth(bounds) - safeInsets.right - horizontalInset -
                panelWidth;
    }
    CGFloat panelY = landscape ?
        safeInsets.top + MAX(8.0, (availableHeight - panelHeight) * 0.5) :
        safeInsets.top + 15.0 +
            MAX(0.0, (originalPanelHeight - panelHeight) * 0.5);
    CGFloat presentationScale = 1.0;
    CGFloat visualWidth = panelWidth, visualHeight = panelHeight;
    if (landscape) {
        MFSmallWindowLandscapeWorkspaceGeometry geometry =
            MFSmallWindowCalculateLandscapeWorkspaceGeometry(
                (MFSmallWindowGeometryRect){bounds.origin.x,bounds.origin.y,bounds.size.width,bounds.size.height},
                (MFSmallWindowGeometrySize){393.0,852.0});
        if (!geometry.valid) { [self dismissAnimated:NO]; return; }
        panelWidth = self.portraitCanvasSize.width;
        panelHeight = self.portraitCanvasSize.height;
        MFSmallWindowGeometryRect available = {CGRectGetMinX(bounds)+safeInsets.left+12.0,
            CGRectGetMinY(bounds)+safeInsets.top+8.0, availableWidth, availableHeight};
        double scale = MIN(1.0,MIN(available.width/panelWidth,available.height/panelHeight));
        double preferredX = preferredLeftSide ? geometry.shellSlotFrame.x :
            CGRectGetMaxX(bounds)-(geometry.shellSlotFrame.x-CGRectGetMinX(bounds))-panelWidth*scale;
        MFSmallWindowMorePanelGeometry fitted = MFSmallWindowFitMorePanelCanvas(
            (MFSmallWindowGeometrySize){panelWidth,panelHeight},available,preferredX);
        if(!fitted.valid){[self dismissAnimated:NO];return;}
        presentationScale=fitted.scale;
        panelX=fitted.frame.x;panelY=fitted.frame.y;
        visualWidth=fitted.frame.width;visualHeight=fitted.frame.height;
    } else {
        self.portraitCanvasSize=CGSizeMake(panelWidth,panelHeight);
    }
    self.panelPresentationScale=presentationScale;
    self.panelView.transform=CGAffineTransformIdentity;
    self.panelView.bounds=CGRectMake(0,0,panelWidth,panelHeight);
    self.panelView.center=CGPointMake(panelX+visualWidth*.5,panelY+visualHeight*.5);
    self.panelView.transform=CGAffineTransformMakeScale(presentationScale,presentationScale);
    self.panelView.backgroundColor = landscape
        ? [UIColor colorWithWhite:0.08 alpha:0.96]
        : UIColor.systemBackgroundColor;
    self.titleLabel.textColor = landscape ? UIColor.whiteColor :
        UIColor.labelColor;
    self.titleLabel.font = [UIFont systemFontOfSize:MFMorePanelTitleFontSize weight:UIFontWeightSemibold];
    self.titleLabel.frame = CGRectMake(14.0, 6.0,
        panelWidth-120.0,32.0);
    self.manageButton.frame = CGRectMake(panelWidth-84.0,0.0,70.0,44.0);
    self.collectionView.frame = CGRectMake(0.0, MFMorePanelCollectionTop,
                                           panelWidth,
                                           panelHeight - MFMorePanelCollectionTop);
    CGFloat indexRailY = panelHeight * MFMoreIndexRailTopFraction;
    CGFloat indexRailHeight = panelHeight *
        (MFMoreIndexRailBottomFraction - MFMoreIndexRailTopFraction);
    self.indexRail.frame = CGRectMake(
        panelWidth - MFMoreIndexRailWidth, indexRailY,
        MFMoreIndexRailWidth, indexRailHeight);
    [self layoutIndexLabels];
    [self.collectionView.collectionViewLayout invalidateLayout];
}

- (void)layoutIndexLabels {
    CGFloat height = CGRectGetHeight(self.indexRail.bounds);
    CGFloat slot = self.indexLabels.count == 0 ? 0.0 :
        height / self.indexLabels.count;
    CGFloat gap = MIN(MFMoreIndexLabelVisualGap, slot * 0.12);
    [self.indexLabels enumerateObjectsUsingBlock:^(
        UILabel *label, NSUInteger index, __unused BOOL *stop
    ) {
        BOOL selected = index < self.indexIdentifiers.count &&
            [self.indexIdentifiers[index]
                isEqualToString:self.highlightedIndexIdentifier];
        label.font = MFMoreIndexLabelFont(slot, selected);
        label.frame = CGRectMake(
            CGRectGetWidth(self.indexRail.bounds) -
                MFMoreIndexLabelVisualWidth,
            slot * index + gap * 0.5,
            MFMoreIndexLabelVisualWidth, MAX(0.0, slot - gap));
    }];
}

- (BOOL)isAcceptingInput {
    return self.visible && !self.dismissing;
}

- (void)showAnimated:(BOOL)animated {
    if (self.visible && !self.dismissing) {
        return;
    }
    self.dismissing = NO;
    MFSmallWindowAppCatalog *catalog =
        MFSmallWindowAppCatalog.sharedCatalog;
    [catalog reload];
    self.quickItemIdentifiers = catalog.quickItemIdentifiers;
    self.activeTab = MFSmallWindowMorePanelTabApplications;
    self.managing = NO;
    self.loadingApplications = YES;
    self.pendingDataRebuild = NO;
    self.highlightedIndexIdentifier = @"★";
    [self.manageButton setTitle:@"管理" forState:UIControlStateNormal];
    [self rebuildData];
    self.visibilityGeneration += 1;
    NSUInteger generation = self.visibilityGeneration;
    self.visible = YES;
    self.backdropView.userInteractionEnabled = YES;
    self.backdropView.hidden = NO;
    self.backdropView.alpha = 0.0;
    [self.hostView bringSubviewToFront:self.backdropView];
    if (self.visibilityHandler != nil) {
        self.visibilityHandler(YES);
    }
    void (^changes)(void) = ^{
        self.backdropView.alpha = 1.0;
    };
    if (animated) {
        [UIView animateWithDuration:0.18
                              delay:0.0
                            options:UIViewAnimationOptionBeginFromCurrentState |
                                UIViewAnimationOptionCurveEaseOut
                         animations:changes completion:nil];
    } else {
        changes();
    }
    __weak typeof(self) weakSelf = self;
    [MFSmallWindowQuickItemProvider.sharedProvider
        reloadApplicationsWithCompletion:^(
            NSArray<MFSmallWindowQuickItem *> *applicationItems,
            NSDictionary<NSString *,id> *details
        ) {
            typeof(self) self = weakSelf;
            if (self == nil || !self.visible ||
                self.visibilityGeneration != generation) {
                return;
            }
            self.loadingApplications = NO;
            if (self.movementActive) {
                self.pendingDataRebuild = YES;
            } else {
                [self rebuildData];
            }
            [self emitEvent:@"flyme-more-apps-discovery-completed"
                    details:@{
                @"applicationCount": @(applicationItems.count),
                @"details": details ?: @{}
            }];
        }];
}

- (void)dismissAnimated:(BOOL)animated {
    if (!self.visible || (self.dismissing && animated)) {
        return;
    }
    // Retiring pixels may remain visible, but no longer own selections or edits.
    // A new show increments the generation and supersedes this completion.
    self.dismissing = YES;
    self.backdropView.userInteractionEnabled = NO;
    self.visibilityGeneration += 1;
    NSUInteger generation = self.visibilityGeneration;
    self.managing = NO;
    self.movementActive = NO;
    self.pendingDataRebuild = NO;
    [self.collectionView cancelInteractiveMovement];
    void (^changes)(void) = ^{
        self.backdropView.alpha = 0.0;
    };
    void (^completion)(BOOL) = ^(__unused BOOL finished) {
        if (generation != self.visibilityGeneration) {
            return;
        }
        self.backdropView.hidden = YES;
        self.visible = NO;
        self.dismissing = NO;
        if (self.visibilityHandler != nil) {
            self.visibilityHandler(NO);
        }
    };
    if (animated) {
        [UIView animateWithDuration:0.16
                              delay:0.0
                            options:UIViewAnimationOptionBeginFromCurrentState |
                                UIViewAnimationOptionCurveEaseOut
                         animations:changes completion:completion];
    } else {
        changes();
        completion(YES);
    }
}

- (void)backdropTapped:(__unused UIControl *)sender {
    [self dismissAnimated:YES];
}

- (void)manageTapped:(__unused UIButton *)sender {
    if (!self.isAcceptingInput || self.movementActive) {
        return;
    }
    self.managing = !self.managing;
    [self.manageButton setTitle:self.managing ? @"完成" : @"管理"
                       forState:UIControlStateNormal];
    [self.collectionView reloadData];
    [self emitEvent:@"flyme-more-manage-mode"
            details:@{
        @"enabled": @(self.managing),
        @"tab": self.activeTab == MFSmallWindowMorePanelTabApplications
            ? @"applications" : @"functions"
    }];
}

- (void)tabTapped:(UIButton *)sender {
    if (!self.isAcceptingInput || self.movementActive) {
        return;
    }
    MFSmallWindowMorePanelTab tab =
        sender.tag == MFSmallWindowMorePanelTabFunctions
            ? MFSmallWindowMorePanelTabFunctions
            : MFSmallWindowMorePanelTabApplications;
    if (tab == self.activeTab) {
        return;
    }
    self.activeTab = tab;
    self.collectionView.contentOffset = CGPointZero;
    self.highlightedIndexIdentifier = @"★";
    [self rebuildData];
    [self emitEvent:@"flyme-more-tab-changed"
            details:@{@"tab": tab == MFSmallWindowMorePanelTabApplications
                ? @"applications" : @"functions"}];
}

- (void)rebuildData {
    MFSmallWindowQuickItemProvider *provider =
        MFSmallWindowQuickItemProvider.sharedProvider;
    NSMutableArray<MFSmallWindowQuickItem *> *added =
        [NSMutableArray array];
    NSMutableSet<NSString *> *addedIdentifiers = [NSMutableSet set];
    for (NSString *identifier in self.quickItemIdentifiers) {
        MFSmallWindowQuickItem *item = [provider itemForIdentifier:identifier];
        if (item != nil) {
            [added addObject:item];
            [addedIdentifiers addObject:identifier];
        }
    }
    self.addedItems = [added copy];
    NSArray<MFSmallWindowQuickItem *> *source =
        self.activeTab == MFSmallWindowMorePanelTabApplications
            ? provider.applicationItems : provider.functionItems;
    NSMutableDictionary<NSString *, NSMutableArray<MFSmallWindowQuickItem *> *>
        *byGroup = [NSMutableDictionary dictionary];
    for (MFSmallWindowQuickItem *item in source) {
        if ([addedIdentifiers containsObject:item.identifier]) {
            continue;
        }
        NSString *group = item.sectionIdentifier.length > 0
            ? item.sectionIdentifier : @"#";
        if (byGroup[group] == nil) {
            byGroup[group] = [NSMutableArray array];
        }
        [byGroup[group] addObject:item];
    }
    NSArray<NSString *> *titles = [byGroup.allKeys sortedArrayUsingComparator:
        ^NSComparisonResult(NSString *first, NSString *second) {
            if ([first isEqualToString:@"#"]) {
                return [second isEqualToString:@"#"]
                    ? NSOrderedSame : NSOrderedDescending;
            }
            if ([second isEqualToString:@"#"]) {
                return NSOrderedAscending;
            }
            return [first localizedStandardCompare:second];
        }];
    NSMutableArray<NSDictionary<NSString *, id> *> *groups =
        [NSMutableArray array];
    for (NSString *title in titles) {
        [groups addObject:@{
            @"title": title,
            @"items": [byGroup[title] copy]
        }];
    }
    if (groups.count == 0) {
        NSString *title = self.activeTab ==
                MFSmallWindowMorePanelTabApplications &&
                self.loadingApplications
            ? @"正在加载应用…" : (self.activeTab ==
                MFSmallWindowMorePanelTabApplications
                ? @"没有可显示的应用" : @"暂无更多功能");
        [groups addObject:@{@"title": title, @"items": @[]}];
    }
    self.groups = [groups copy];
    self.indexRail.hidden = self.activeTab !=
        MFSmallWindowMorePanelTabApplications;
    // Keep the collection width stable across tabs. The A-Z rail is reserved
    // once by section insets below; a second collection-level right inset
    // used to make the Added shelf collapse from four columns to three only
    // while the Applications tab was active.
    self.collectionView.contentInset = UIEdgeInsetsMake(
        0.0, 0.0, MFMorePanelCollectionBottomInset, 0.0);
    [self.collectionView reloadData];
    [self updateIndexRailAppearance];
}

- (MFSmallWindowQuickItem *)itemAtIndexPath:(NSIndexPath *)indexPath {
    if (indexPath.section == MFMoreAddedSection) {
        return indexPath.item >= 0 &&
            (NSUInteger)indexPath.item < self.addedItems.count
            ? self.addedItems[(NSUInteger)indexPath.item] : nil;
    }
    NSInteger groupIndex = indexPath.section - MFMoreFirstContentSection;
    if (groupIndex < 0 || groupIndex >= (NSInteger)self.groups.count) {
        return nil;
    }
    NSArray *items = self.groups[groupIndex][@"items"];
    return indexPath.item >= 0 && (NSUInteger)indexPath.item < items.count
        ? items[(NSUInteger)indexPath.item] : nil;
}

- (NSInteger)numberOfSectionsInCollectionView:
        (__unused UICollectionView *)collectionView {
    return MFMoreFirstContentSection + self.groups.count;
}

- (NSInteger)collectionView:(__unused UICollectionView *)collectionView
     numberOfItemsInSection:(NSInteger)section {
    if (section == MFMoreAddedSection) {
        return self.addedItems.count;
    }
    if (section == MFMoreTabsSection) {
        return 0;
    }
    NSInteger groupIndex = section - MFMoreFirstContentSection;
    return groupIndex >= 0 && groupIndex < (NSInteger)self.groups.count
        ? [self.groups[groupIndex][@"items"] count] : 0;
}

- (UICollectionViewCell *)collectionView:(UICollectionView *)collectionView
                  cellForItemAtIndexPath:(NSIndexPath *)indexPath {
    MFSmallWindowMoreItemCell *cell = [collectionView
        dequeueReusableCellWithReuseIdentifier:MFMoreCellReuseIdentifier
                                  forIndexPath:indexPath];
    MFSmallWindowQuickItem *item = [self itemAtIndexPath:indexPath];
    cell.nameLabel.text = item.displayName ?: @"";
    cell.nameLabel.textColor = self.landscape ? UIColor.whiteColor :
        UIColor.labelColor;
    UIImage *icon = [self.iconCache objectForKey:item.identifier];
    cell.iconView.backgroundColor = UIColor.clearColor;
    if (icon == nil && item.kind == MFSmallWindowQuickItemKindApplication) {
        icon = MFApplicationIconImage(item.bundleIdentifier ?: @"");
        if (icon != nil) {
            [self.iconCache setObject:icon forKey:item.identifier];
        }
    }
    if (icon == nil && item.kind == MFSmallWindowQuickItemKindFunction) {
        UIImageSymbolConfiguration *configuration =
            [UIImageSymbolConfiguration configurationWithPointSize:
                MFMorePanelFunctionSymbolSize
                                                            weight:
                UIImageSymbolWeightSemibold];
        icon = [[UIImage systemImageNamed:
            item.systemImageName ?: @"sparkles"]
            imageWithConfiguration:configuration];
        cell.iconView.backgroundColor = MFSmallWindowFunctionTintColor(item.functionIdentifier);
        cell.iconView.tintColor = UIColor.whiteColor;
        cell.iconView.contentMode = UIViewContentModeScaleAspectFit;
    } else {
        cell.iconView.tintColor = nil;
        cell.iconView.contentMode = UIViewContentModeScaleAspectFill;
    }
    if (icon == nil) {
        icon = [UIImage systemImageNamed:@"app.fill"];
        cell.iconView.tintColor = UIColor.systemGrayColor;
        cell.iconView.contentMode = UIViewContentModeScaleAspectFit;
    }
    cell.iconView.image = icon;
    BOOL added = indexPath.section == MFMoreAddedSection;
    cell.badgeView.hidden = !self.managing;
    cell.badgeView.backgroundColor = added
        ? UIColor.systemRedColor : UIColor.systemGreenColor;
    cell.badgeImageView.image = [UIImage systemImageNamed:
        added ? @"minus" : @"plus"];
    cell.accessibilityLabel = item.displayName;
    cell.accessibilityHint = self.managing
        ? (added ? @"双击从已添加移除；长按并拖动可排序"
                 : @"双击添加到底角快捷项")
        : (item.kind == MFSmallWindowQuickItemKindApplication
            ? @"双击打开小窗" : @"双击执行功能");
    return cell;
}

- (UICollectionReusableView *)collectionView:(UICollectionView *)collectionView
            viewForSupplementaryElementOfKind:(NSString *)kind
                                  atIndexPath:(NSIndexPath *)indexPath {
    if (indexPath.section == MFMoreTabsSection) {
        MFSmallWindowMoreTabsHeaderView *header = [collectionView
            dequeueReusableSupplementaryViewOfKind:kind
                               withReuseIdentifier:MFMoreTabsReuseIdentifier
                                      forIndexPath:indexPath];
        [header.applicationsButton removeTarget:nil action:NULL
                               forControlEvents:UIControlEventAllEvents];
        [header.functionsButton removeTarget:nil action:NULL
                            forControlEvents:UIControlEventAllEvents];
        [header.applicationsButton addTarget:self
                                      action:@selector(tabTapped:)
                            forControlEvents:UIControlEventTouchUpInside];
        [header.functionsButton addTarget:self
                                   action:@selector(tabTapped:)
                         forControlEvents:UIControlEventTouchUpInside];
        BOOL applications = self.activeTab ==
            MFSmallWindowMorePanelTabApplications;
        UIColor *activeColor = UIColor.systemBlueColor;
        UIColor *inactiveColor = self.landscape
            ? UIColor.systemGray3Color : UIColor.secondaryLabelColor;
        [header.applicationsButton setTitleColor:
            applications ? activeColor : inactiveColor
                                         forState:UIControlStateNormal];
        [header.functionsButton setTitleColor:
            applications ? inactiveColor : activeColor
                                      forState:UIControlStateNormal];
        header.applicationsUnderline.backgroundColor = activeColor;
        header.functionsUnderline.backgroundColor = activeColor;
        header.applicationsUnderline.hidden = !applications;
        header.functionsUnderline.hidden = applications;
        header.backgroundColor = self.landscape
            ? [UIColor colorWithWhite:0.08 alpha:0.98]
            : UIColor.systemBackgroundColor;
        return header;
    }
    MFSmallWindowMoreHeaderView *header = [collectionView
        dequeueReusableSupplementaryViewOfKind:kind
                           withReuseIdentifier:MFMoreHeaderReuseIdentifier
                                  forIndexPath:indexPath];
    header.titleLabel.textColor = self.landscape ? UIColor.whiteColor :
        UIColor.labelColor;
    if (indexPath.section == MFMoreAddedSection) {
        header.titleLabel.font = [UIFont systemFontOfSize:
            MFMorePanelAddedHeaderFontSize weight:UIFontWeightSemibold];
        header.titleLabel.text = @"已添加";
        header.detailLabel.text = self.managing
            ? @"长按拖动图标以排序" : @"";
    } else {
        header.titleLabel.font = [UIFont systemFontOfSize:
            MFMorePanelGroupHeaderFontSize weight:UIFontWeightSemibold];
        NSInteger groupIndex = indexPath.section - MFMoreFirstContentSection;
        header.titleLabel.text = groupIndex >= 0 &&
            groupIndex < (NSInteger)self.groups.count
                ? self.groups[groupIndex][@"title"] : @"";
        header.detailLabel.text = @"";
    }
    return header;
}

- (CGSize)collectionView:(UICollectionView *)collectionView
                   layout:(__unused UICollectionViewLayout *)layout
   sizeForItemAtIndexPath:(NSIndexPath *)indexPath {
    UIEdgeInsets sectionInsets = [self collectionView:collectionView
        layout:layout insetForSectionAtIndex:indexPath.section];
    CGFloat usableWidth = CGRectGetWidth(collectionView.bounds) -
        collectionView.adjustedContentInset.left -
        collectionView.adjustedContentInset.right -
        sectionInsets.left - sectionInsets.right;
    NSUInteger columns = MFMoreGridColumnCount;
    CGFloat totalSpacing = MFMoreGridInteritemSpacing * (columns-1);
    CGFloat itemWidth = floor((usableWidth-totalSpacing)/columns);
    return CGSizeMake(MAX(MFMoreGridMinimumCellWidth, itemWidth),
                      MFMorePanelGridItemHeight);
}

- (UIEdgeInsets)collectionView:(__unused UICollectionView *)collectionView
                        layout:(__unused UICollectionViewLayout *)layout
        insetForSectionAtIndex:(NSInteger)section {
    if (section == MFMoreTabsSection) {
        return UIEdgeInsetsZero;
    }
    BOOL reservesIndexRail = section == MFMoreAddedSection ||
        (section >= MFMoreFirstContentSection &&
         self.activeTab == MFSmallWindowMorePanelTabApplications);
    CGFloat right = reservesIndexRail ? MFMoreIndexRailWidth : 8.0;
    BOOL addedSection = section == MFMoreAddedSection;
    CGFloat top = addedSection ? MFMorePanelAddedSectionTopInset :
        MFMorePanelContentSectionTopInset;
    CGFloat bottom = addedSection ? MFMorePanelAddedSectionBottomInset :
        MFMorePanelContentSectionBottomInset;
    return UIEdgeInsetsMake(top, 8.0,
                            bottom, right);
}

- (CGSize)collectionView:(__unused UICollectionView *)collectionView
                   layout:(__unused UICollectionViewLayout *)layout
 referenceSizeForHeaderInSection:(NSInteger)section {
    if (section == MFMoreAddedSection) {
        return CGSizeMake(1.0, MFMorePanelAddedHeaderHeight);
    }
    if (section == MFMoreTabsSection) {
        return CGSizeMake(1.0, MFMorePanelTabsHeaderHeight);
    }
    return CGSizeMake(1.0, MFMorePanelGroupHeaderHeight);
}

- (void)collectionView:(__unused UICollectionView *)collectionView
        didSelectItemAtIndexPath:(NSIndexPath *)indexPath {
    if (!self.isAcceptingInput || self.movementActive) {
        return;
    }
    MFSmallWindowQuickItem *item = [self itemAtIndexPath:indexPath];
    if (item == nil) {
        return;
    }
    if (!self.managing) {
        if (self.selectionHandler != nil) {
            self.selectionHandler(item.identifier);
        }
        return;
    }
    BOOL added = indexPath.section == MFMoreAddedSection;
    NSError *error = nil;
    BOOL updated = [MFSmallWindowAppCatalog.sharedCatalog
        setQuickItemIdentifier:item.identifier enabled:!added error:&error];
    if (!updated) {
        UINotificationFeedbackGenerator *feedback =
            [UINotificationFeedbackGenerator new];
        [feedback notificationOccurred:UINotificationFeedbackTypeWarning];
    } else {
        UIImpactFeedbackGenerator *feedback = [[UIImpactFeedbackGenerator alloc]
            initWithStyle:UIImpactFeedbackStyleLight];
        [feedback impactOccurred];
    }
    [MFSmallWindowAppCatalog.sharedCatalog reload];
    self.quickItemIdentifiers =
        MFSmallWindowAppCatalog.sharedCatalog.quickItemIdentifiers;
    [self rebuildData];
    [self emitEvent:@"flyme-quick-item-toggled"
            details:@{
        @"identifier": item.identifier,
        @"kind": item.kind == MFSmallWindowQuickItemKindApplication
            ? @"application" : @"function",
        @"enabled": @(!added),
        @"updated": @(updated),
        @"error": error.localizedDescription ?: @"",
        @"count": @(self.quickItemIdentifiers.count)
    }];
}

- (BOOL)collectionView:(__unused UICollectionView *)collectionView
        canMoveItemAtIndexPath:(NSIndexPath *)indexPath {
    return self.isAcceptingInput && self.managing && indexPath.section == MFMoreAddedSection;
}

- (void)collectionView:(__unused UICollectionView *)collectionView
        moveItemAtIndexPath:(NSIndexPath *)sourceIndexPath
                toIndexPath:(NSIndexPath *)destinationIndexPath {
    if (!self.isAcceptingInput || !self.managing ||
        sourceIndexPath.section != MFMoreAddedSection ||
        destinationIndexPath.section != MFMoreAddedSection ||
        sourceIndexPath.item < 0 ||
        (NSUInteger)sourceIndexPath.item >= self.quickItemIdentifiers.count) {
        return;
    }
    NSMutableArray<NSString *> *ordered =
        [self.quickItemIdentifiers mutableCopy];
    NSString *identifier = ordered[(NSUInteger)sourceIndexPath.item];
    [ordered removeObjectAtIndex:(NSUInteger)sourceIndexPath.item];
    NSUInteger destination = MIN((NSUInteger)destinationIndexPath.item,
                                 ordered.count);
    [ordered insertObject:identifier atIndex:destination];
    self.quickItemIdentifiers = [ordered copy];
    [self rebuildDataWithoutReload];
}

- (NSIndexPath *)collectionView:(__unused UICollectionView *)collectionView
        targetIndexPathForMoveFromItemAtIndexPath:(__unused NSIndexPath *)originalIndexPath
                    toProposedIndexPath:(NSIndexPath *)proposedIndexPath {
    if (proposedIndexPath.section != MFMoreAddedSection) {
        return [NSIndexPath indexPathForItem:
            MAX((NSInteger)self.quickItemIdentifiers.count - 1, 0)
                                   inSection:MFMoreAddedSection];
    }
    return proposedIndexPath;
}

- (void)rebuildDataWithoutReload {
    MFSmallWindowQuickItemProvider *provider =
        MFSmallWindowQuickItemProvider.sharedProvider;
    NSMutableArray *items = [NSMutableArray array];
    for (NSString *identifier in self.quickItemIdentifiers) {
        MFSmallWindowQuickItem *item = [provider itemForIdentifier:identifier];
        if (item != nil) {
            [items addObject:item];
        }
    }
    self.addedItems = [items copy];
}

- (void)handleReorderGesture:(UILongPressGestureRecognizer *)gesture {
    if (!self.isAcceptingInput) return;
    CGPoint location = [gesture locationInView:self.collectionView];
    if (gesture.state == UIGestureRecognizerStateBegan) {
        NSIndexPath *indexPath = [self.collectionView indexPathForItemAtPoint:
            location];
        if (!self.managing || indexPath == nil ||
            indexPath.section != MFMoreAddedSection ||
            ![self.collectionView beginInteractiveMovementForItemAtIndexPath:
                indexPath]) {
            return;
        }
        self.movementActive = YES;
        UIImpactFeedbackGenerator *feedback = [[UIImpactFeedbackGenerator alloc]
            initWithStyle:UIImpactFeedbackStyleMedium];
        [feedback impactOccurred];
        return;
    }
    if (!self.movementActive) {
        return;
    }
    if (gesture.state == UIGestureRecognizerStateChanged) {
        [self.collectionView updateInteractiveMovementTargetPosition:location];
        return;
    }
    BOOL completed = gesture.state == UIGestureRecognizerStateEnded;
    if (completed) {
        [self.collectionView endInteractiveMovement];
        NSError *error = nil;
        BOOL stored = [MFSmallWindowAppCatalog.sharedCatalog
            replaceQuickItemIdentifiers:self.quickItemIdentifiers error:&error];
        if (!stored) {
            [MFSmallWindowAppCatalog.sharedCatalog reload];
            self.quickItemIdentifiers =
                MFSmallWindowAppCatalog.sharedCatalog.quickItemIdentifiers;
            [self rebuildData];
        }
        [self emitEvent:@"flyme-quick-items-reordered"
                details:@{
            @"stored": @(stored),
            @"order": self.quickItemIdentifiers,
            @"error": error.localizedDescription ?: @""
        }];
    } else {
        [self.collectionView cancelInteractiveMovement];
        [MFSmallWindowAppCatalog.sharedCatalog reload];
        self.quickItemIdentifiers =
            MFSmallWindowAppCatalog.sharedCatalog.quickItemIdentifiers;
        [self rebuildData];
    }
    self.movementActive = NO;
    if (self.pendingDataRebuild) {
        self.pendingDataRebuild = NO;
        [self rebuildData];
    }
}

- (void)indexRailGesture:(UIGestureRecognizer *)gesture {
    if (!self.isAcceptingInput || self.movementActive ||
        self.activeTab != MFSmallWindowMorePanelTabApplications ||
        self.indexIdentifiers.count == 0) {
        return;
    }
    if (gesture.state != UIGestureRecognizerStateBegan &&
        gesture.state != UIGestureRecognizerStateChanged &&
        gesture.state != UIGestureRecognizerStateEnded &&
        gesture.state != UIGestureRecognizerStateRecognized) {
        return;
    }
    CGPoint location = [gesture locationInView:self.indexRail];
    CGFloat height = MAX(CGRectGetHeight(self.indexRail.bounds), 1.0);
    NSInteger index = (NSInteger)floor(
        location.y / height * self.indexIdentifiers.count);
    index = MAX(0, MIN(index, (NSInteger)self.indexIdentifiers.count - 1));
    NSString *identifier = self.indexIdentifiers[index];
    if (![identifier isEqualToString:self.highlightedIndexIdentifier]) {
        self.highlightedIndexIdentifier = identifier;
        UISelectionFeedbackGenerator *feedback =
            [UISelectionFeedbackGenerator new];
        [feedback selectionChanged];
        [self updateIndexRailAppearance];
    }
    [self scrollToIndexIdentifier:identifier];
}

- (void)scrollToIndexIdentifier:(NSString *)identifier {
    NSInteger section = MFMoreAddedSection;
    if (![identifier isEqualToString:@"★"]) {
        section = NSNotFound;
        for (NSUInteger index = 0; index < self.groups.count; index += 1) {
            NSString *title = self.groups[index][@"title"];
            if ([title isEqualToString:identifier]) {
                section = MFMoreFirstContentSection + index;
                break;
            }
        }
        if (section == NSNotFound) {
            for (NSUInteger index = 0; index < self.groups.count; index += 1) {
                NSString *title = self.groups[index][@"title"];
                if (![title isEqualToString:@"#"] &&
                    [title compare:identifier] != NSOrderedAscending) {
                    section = MFMoreFirstContentSection + index;
                    break;
                }
            }
        }
        if (section == NSNotFound && self.groups.count > 0) {
            section = MFMoreFirstContentSection + self.groups.count - 1;
        }
    }
    NSIndexPath *path = [NSIndexPath indexPathForItem:0 inSection:section];
    UICollectionViewLayoutAttributes *attributes =
        [self.collectionView.collectionViewLayout
            layoutAttributesForSupplementaryViewOfKind:MFMoreHeaderKind
                                             atIndexPath:path];
    if (attributes == nil) {
        return;
    }
    CGFloat top = self.collectionView.adjustedContentInset.top;
    CGFloat maximumY = MAX(-top,
        self.collectionView.contentSize.height -
            CGRectGetHeight(self.collectionView.bounds) +
            self.collectionView.adjustedContentInset.bottom);
    // Content headers land just below the pinned tabs bar, not under it.
    CGFloat pinnedHeight = section >= MFMoreFirstContentSection ?
        [self pinnedTabsHeaderHeight] : 0.0;
    CGFloat targetY = (CGFloat)MFSmallWindowMoreIndexScrollTargetY(
        attributes.frame.origin.y - top, pinnedHeight, -top, maximumY);
    [self.collectionView setContentOffset:CGPointMake(0.0, targetY)
                                 animated:NO];
}

- (CGFloat)pinnedTabsHeaderHeight {
    UICollectionViewLayoutAttributes *pinned =
        [self.collectionView.collectionViewLayout
            layoutAttributesForSupplementaryViewOfKind:MFMoreHeaderKind
                                             atIndexPath:[NSIndexPath indexPathForItem:0
                                                                             inSection:MFMoreTabsSection]];
    return pinned == nil ? 0.0 : CGRectGetHeight(pinned.frame);
}

- (void)scrollViewDidScroll:(UIScrollView *)scrollView {
    if (scrollView != self.collectionView ||
        self.activeTab != MFSmallWindowMorePanelTabApplications) {
        return;
    }
    // The section under the first point below the pinned tabs bar; items
    // hidden behind the bar no longer decide the highlighted letter.
    NSString *highlight = @"★";
    NSUInteger count = self.groups.count;
    if (count > 0) {
        double *headerYs = calloc(count, sizeof(double));
        UICollectionViewLayout *layout = self.collectionView.collectionViewLayout;
        for (NSUInteger index = 0; index < count; index += 1) {
            UICollectionViewLayoutAttributes *header =
                [layout layoutAttributesForSupplementaryViewOfKind:MFMoreHeaderKind
                    atIndexPath:[NSIndexPath indexPathForItem:0
                                                    inSection:MFMoreFirstContentSection + index]];
            headerYs[index] = header == nil ? (index == 0 ? DBL_MAX : headerYs[index - 1]) :
                header.frame.origin.y;
        }
        double probeY = scrollView.contentOffset.y + scrollView.adjustedContentInset.top +
            [self pinnedTabsHeaderHeight];
        long found = MFSmallWindowMoreIndexSectionAtProbe(headerYs, (long)count, probeY);
        free(headerYs);
        if (found >= 0) {
            NSString *title = self.groups[(NSUInteger)found][@"title"];
            if ([self.indexIdentifiers containsObject:title]) {
                highlight = title;
            }
        }
    }
    if (![highlight isEqualToString:self.highlightedIndexIdentifier]) {
        self.highlightedIndexIdentifier = highlight;
        [self updateIndexRailAppearance];
    }
}

- (void)updateIndexRailAppearance {
    CGFloat slot = self.indexLabels.count == 0 ? 0.0 :
        CGRectGetHeight(self.indexRail.bounds) / self.indexLabels.count;
    [self.indexLabels enumerateObjectsUsingBlock:^(
        UILabel *label, NSUInteger index, __unused BOOL *stop
    ) {
        BOOL selected = index < self.indexIdentifiers.count &&
            [self.indexIdentifiers[index]
                isEqualToString:self.highlightedIndexIdentifier];
        label.textColor = selected ? UIColor.systemBlueColor :
            (self.landscape ? UIColor.systemGray3Color :
                UIColor.secondaryLabelColor);
        label.font = MFMoreIndexLabelFont(slot, selected);
    }];
}

- (NSDictionary<NSString *,id> *)diagnosticSnapshot {
    return @{
        @"visible": @(self.visible),
        @"managing": @(self.managing),
        @"activeTab": self.activeTab == MFSmallWindowMorePanelTabApplications
            ? @"applications" : @"functions",
        @"quickItemIdentifiers": self.quickItemIdentifiers ?: @[],
        @"addedCount": @(self.addedItems.count),
        @"applicationCount": @(
            MFSmallWindowQuickItemProvider.sharedProvider.applicationItems.count),
        @"functionCount": @(
            MFSmallWindowQuickItemProvider.sharedProvider.functionItems.count),
        @"groupCount": @(self.groups.count),
        @"loadingApplications": @(self.loadingApplications),
        @"discovery": MFSmallWindowQuickItemProvider.sharedProvider
            .lastDiscoveryDetails ?: @{},
        @"maximumQuickItems": @(MFSmallWindowMaximumQuickItemCount),
        @"portraitCanvasSize": NSStringFromCGSize(self.portraitCanvasSize),
        @"panelPresentationScale": @(self.panelPresentationScale),
        @"gridColumnCount": @(MFMoreGridColumnCount),
        @"portraitPanelScale": @(MFMorePortraitPanelScale),
        @"addedLayoutIndependentOfTab": @YES,
        @"outsideTapDismisses": @YES,
        @"appsAndFunctionsShareOneOrder": @YES,
        @"rightIndex": self.indexIdentifiers ?: @[]
    };
}

@end
