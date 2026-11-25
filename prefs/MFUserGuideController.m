#import "MFUserGuideController.h"
#import "../Runtime/MFConstants.h"
#import "../Runtime/MFCandidateIdentity.h"

static CGFloat const MFUserGuideCardCornerRadius = 18.0;
static CGFloat const MFUserGuideCardPadding = 18.0;

// 1.0.3-002: the card is pure Auto Layout. Pages sit in a horizontal stack
// pinned to the pager's content guide and sized by its frame guide, every
// scroll view opts out of automatic safe-area insets, content is plain labels,
// and no layout pass rewrites the pager's offset. The first version laid pages
// out by frame, reset the offset on every layout pass and rendered through a
// lazily laid-out text view; on device the card stayed blank until the last page and then
// landed on half-page offsets (2026-10-21).
@interface MFUserGuideController () <UIScrollViewDelegate>
@property (nonatomic, strong) MFUserGuideModel *model;
@property (nonatomic, strong) UIView *card;
@property (nonatomic, strong) UIScrollView *pager;
@property (nonatomic, strong) UIPageControl *pageControl;
@property (nonatomic, strong) UIButton *closeButton;
@property (nonatomic, strong) UIButton *primaryButton;
@property (nonatomic, assign) NSUInteger currentPage;
@end

@implementation MFUserGuideController

+ (MFUserGuideModel *)loadedModel {
    NSString *path = [[NSBundle bundleForClass:self] pathForResource:@"UserGuide" ofType:@"plist"];
    if (path.length == 0) return nil;
    return [MFUserGuideModel modelWithDictionary:[NSDictionary dictionaryWithContentsOfFile:path]];
}

+ (void)presentFromViewController:(UIViewController *)host model:(MFUserGuideModel *)model {
    if (host == nil || model == nil || host.presentedViewController != nil) return;
    MFUserGuideController *controller = [[self alloc] init];
    controller.model = model;
    controller.modalPresentationStyle = UIModalPresentationOverFullScreen;
    controller.modalTransitionStyle = UIModalTransitionStyleCrossDissolve;
    [host presentViewController:controller animated:YES completion:nil];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor colorWithWhite:0 alpha:0.45];

    UIView *card = [[UIView alloc] init];
    card.translatesAutoresizingMaskIntoConstraints = NO;
    card.backgroundColor = UIColor.systemBackgroundColor;
    card.layer.cornerRadius = MFUserGuideCardCornerRadius;
    card.layer.cornerCurve = kCACornerCurveContinuous;
    card.clipsToBounds = YES;
    [self.view addSubview:card];
    self.card = card;

    UIScrollView *pager = [[UIScrollView alloc] init];
    pager.translatesAutoresizingMaskIntoConstraints = NO;
    pager.pagingEnabled = YES;
    pager.showsHorizontalScrollIndicator = NO;
    pager.showsVerticalScrollIndicator = NO;
    pager.alwaysBounceVertical = NO;
    pager.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    pager.delegate = self;
    [card addSubview:pager];
    self.pager = pager;

    UIStackView *pages = [[UIStackView alloc] init];
    pages.translatesAutoresizingMaskIntoConstraints = NO;
    pages.axis = UILayoutConstraintAxisHorizontal;
    pages.distribution = UIStackViewDistributionFillEqually;
    pages.alignment = UIStackViewAlignmentFill;
    [pager addSubview:pages];

    UIPageControl *dots = [[UIPageControl alloc] init];
    dots.translatesAutoresizingMaskIntoConstraints = NO;
    dots.numberOfPages = (NSInteger)self.model.pages.count;
    dots.currentPageIndicatorTintColor = UIColor.systemBlueColor;
    dots.pageIndicatorTintColor = UIColor.systemGray4Color;
    dots.hidesForSinglePage = YES;
    [dots addTarget:self action:@selector(pageControlChanged:) forControlEvents:UIControlEventValueChanged];
    [card addSubview:dots];
    self.pageControl = dots;

    UIButton *close = [self buttonWithTitle:@"关闭" primary:NO];
    [close addTarget:self action:@selector(closeTapped) forControlEvents:UIControlEventTouchUpInside];
    [card addSubview:close];
    self.closeButton = close;

    UIButton *primary = [self buttonWithTitle:[self.model primaryButtonTitleForPageAtIndex:0] primary:YES];
    [primary addTarget:self action:@selector(primaryTapped) forControlEvents:UIControlEventTouchUpInside];
    [card addSubview:primary];
    self.primaryButton = primary;

    NSMutableArray<NSLayoutConstraint *> *constraints = [NSMutableArray array];
    for (NSUInteger index = 0; index < self.model.pages.count; index++) {
        UIScrollView *page = [self pageViewForPage:self.model.pages[index] isLast:index + 1 == self.model.pages.count];
        [pages addArrangedSubview:page];
        [constraints addObject:[page.widthAnchor constraintEqualToAnchor:pager.frameLayoutGuide.widthAnchor]];
    }

    UILayoutGuide *safe = self.view.safeAreaLayoutGuide;
    NSLayoutConstraint *width = [card.widthAnchor constraintEqualToConstant:360];
    width.priority = UILayoutPriorityDefaultHigh;
    NSLayoutConstraint *height = [card.heightAnchor constraintEqualToConstant:560];
    height.priority = UILayoutPriorityDefaultHigh;
    [constraints addObjectsFromArray:@[
        [card.centerXAnchor constraintEqualToAnchor:self.view.centerXAnchor],
        [card.centerYAnchor constraintEqualToAnchor:self.view.centerYAnchor],
        width, height,
        [card.leadingAnchor constraintGreaterThanOrEqualToAnchor:safe.leadingAnchor constant:22],
        [card.trailingAnchor constraintLessThanOrEqualToAnchor:safe.trailingAnchor constant:-22],
        [card.topAnchor constraintGreaterThanOrEqualToAnchor:safe.topAnchor constant:24],
        [card.bottomAnchor constraintLessThanOrEqualToAnchor:safe.bottomAnchor constant:-24],
        [pager.topAnchor constraintEqualToAnchor:card.topAnchor],
        [pager.leadingAnchor constraintEqualToAnchor:card.leadingAnchor],
        [pager.trailingAnchor constraintEqualToAnchor:card.trailingAnchor],
        // The page strip fills the pager's content area; its height is the pager's frame.
        [pages.topAnchor constraintEqualToAnchor:pager.contentLayoutGuide.topAnchor],
        [pages.bottomAnchor constraintEqualToAnchor:pager.contentLayoutGuide.bottomAnchor],
        [pages.leadingAnchor constraintEqualToAnchor:pager.contentLayoutGuide.leadingAnchor],
        [pages.trailingAnchor constraintEqualToAnchor:pager.contentLayoutGuide.trailingAnchor],
        [pages.heightAnchor constraintEqualToAnchor:pager.frameLayoutGuide.heightAnchor],
        [dots.topAnchor constraintEqualToAnchor:pager.bottomAnchor constant:4],
        [dots.centerXAnchor constraintEqualToAnchor:card.centerXAnchor],
        [close.topAnchor constraintEqualToAnchor:dots.bottomAnchor constant:6],
        [close.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:MFUserGuideCardPadding],
        [close.bottomAnchor constraintEqualToAnchor:card.bottomAnchor constant:-MFUserGuideCardPadding],
        [close.heightAnchor constraintEqualToConstant:44],
        [primary.topAnchor constraintEqualToAnchor:close.topAnchor],
        [primary.bottomAnchor constraintEqualToAnchor:close.bottomAnchor],
        [primary.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-MFUserGuideCardPadding],
        [primary.leadingAnchor constraintEqualToAnchor:close.trailingAnchor constant:10],
        [primary.widthAnchor constraintEqualToAnchor:close.widthAnchor multiplier:1.6],
    ]];
    [NSLayoutConstraint activateConstraints:constraints];
}

- (void)viewWillTransitionToSize:(CGSize)size withTransitionCoordinator:(id<UIViewControllerTransitionCoordinator>)coordinator {
    [super viewWillTransitionToSize:size withTransitionCoordinator:coordinator];
    // Keep the current page under a width change (rotation): re-derive the
    // offset from the laid-out width once, inside the transition.
    NSUInteger page = self.currentPage;
    [coordinator animateAlongsideTransition:^(__unused id<UIViewControllerTransitionCoordinatorContext> context) {
        [self.view layoutIfNeeded];
        self.pager.contentOffset = CGPointMake(self.pager.bounds.size.width * page, 0);
    } completion:nil];
}

- (UIButton *)buttonWithTitle:(NSString *)title primary:(BOOL)primary {
    UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
    button.translatesAutoresizingMaskIntoConstraints = NO;
    [button setTitle:title forState:UIControlStateNormal];
    button.titleLabel.font = [UIFont systemFontOfSize:16 weight:UIFontWeightSemibold];
    button.layer.cornerRadius = 11;
    button.layer.cornerCurve = kCACornerCurveContinuous;
    button.backgroundColor = primary ? UIColor.systemBlueColor : UIColor.secondarySystemFillColor;
    [button setTitleColor:primary ? UIColor.whiteColor : UIColor.labelColor forState:UIControlStateNormal];
    return button;
}

- (UILabel *)labelWithText:(NSString *)text font:(UIFont *)font color:(UIColor *)color {
    UILabel *label = [[UILabel alloc] init];
    label.text = text;
    label.font = font;
    label.textColor = color;
    label.numberOfLines = 0;
    return label;
}

- (UILabel *)itemLabelWithText:(NSString *)text {
    UILabel *label = [[UILabel alloc] init];
    NSMutableParagraphStyle *style = [[NSMutableParagraphStyle alloc] init];
    style.firstLineHeadIndent = 0;
    style.headIndent = 14;
    style.lineSpacing = 2;
    label.attributedText = [[NSAttributedString alloc]
        initWithString:[NSString stringWithFormat:@"•  %@", text]
            attributes:@{ NSFontAttributeName: [UIFont systemFontOfSize:15],
                          NSForegroundColorAttributeName: UIColor.labelColor,
                          NSParagraphStyleAttributeName: style }];
    label.numberOfLines = 0;
    return label;
}

- (UIScrollView *)pageViewForPage:(MFUserGuidePage *)page isLast:(BOOL)isLast {
    UIScrollView *scroll = [[UIScrollView alloc] init];
    scroll.translatesAutoresizingMaskIntoConstraints = NO;
    scroll.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    scroll.alwaysBounceHorizontal = NO;
    scroll.showsHorizontalScrollIndicator = NO;

    UIStackView *column = [[UIStackView alloc] init];
    column.translatesAutoresizingMaskIntoConstraints = NO;
    column.axis = UILayoutConstraintAxisVertical;
    column.alignment = UIStackViewAlignmentFill;
    column.spacing = 7;
    [scroll addSubview:column];

    UILabel *title = [self labelWithText:page.title font:[UIFont systemFontOfSize:21 weight:UIFontWeightBold] color:UIColor.labelColor];
    UILabel *lead = [self labelWithText:page.lead font:[UIFont systemFontOfSize:14] color:UIColor.secondaryLabelColor];
    [column addArrangedSubview:title];
    [column addArrangedSubview:lead];
    [column setCustomSpacing:4 afterView:title];
    [column setCustomSpacing:12 afterView:lead];
    if (page.sections.count > 0) {
        for (NSDictionary *section in page.sections) {
            UILabel *header = [self labelWithText:section[@"title"] font:[UIFont systemFontOfSize:15 weight:UIFontWeightSemibold] color:UIColor.secondaryLabelColor];
            [column addArrangedSubview:header];
            [column setCustomSpacing:4 afterView:header];
            for (NSString *item in section[@"items"]) {
                [column addArrangedSubview:[self itemLabelWithText:item]];
            }
            [column setCustomSpacing:14 afterView:column.arrangedSubviews.lastObject];
        }
    } else {
        for (NSString *item in page.items) {
            [column addArrangedSubview:[self itemLabelWithText:item]];
        }
    }
    if (isLast) {
        UILabel *version = [self labelWithText:[NSString stringWithFormat:@"当前版本：%@", MFCandidatePackageVersion]
                                          font:[UIFont systemFontOfSize:13] color:UIColor.tertiaryLabelColor];
        [column addArrangedSubview:version];
        [column setCustomSpacing:16 afterView:column.arrangedSubviews[column.arrangedSubviews.count - 2]];
    }

    [NSLayoutConstraint activateConstraints:@[
        [column.topAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.topAnchor constant:MFUserGuideCardPadding],
        [column.bottomAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.bottomAnchor constant:-10],
        [column.leadingAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.leadingAnchor constant:MFUserGuideCardPadding],
        [column.trailingAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.trailingAnchor constant:-MFUserGuideCardPadding],
        // Vertical scrolling only: the column is exactly as wide as the page.
        [column.widthAnchor constraintEqualToAnchor:scroll.frameLayoutGuide.widthAnchor constant:-2 * MFUserGuideCardPadding],
    ]];
    return scroll;
}

- (void)syncControlsToPage:(NSUInteger)index {
    if (self.model.pages.count == 0) return;
    index = MIN(index, self.model.pages.count - 1);
    self.currentPage = index;
    self.pageControl.currentPage = (NSInteger)index;
    [self.primaryButton setTitle:[self.model primaryButtonTitleForPageAtIndex:index] forState:UIControlStateNormal];
}

- (void)showPage:(NSUInteger)index animated:(BOOL)animated {
    if (self.model.pages.count == 0) return;
    index = MIN(index, self.model.pages.count - 1);
    [self syncControlsToPage:index];
    CGFloat width = self.pager.bounds.size.width;
    if (width > 0) {
        [self.pager setContentOffset:CGPointMake(width * index, 0) animated:animated];
    }
}

- (NSUInteger)pageIndexForOffset:(UIScrollView *)scrollView {
    CGFloat width = scrollView.bounds.size.width;
    if (width <= 0) return self.currentPage;
    return (NSUInteger)MAX(0, (NSInteger)llround(scrollView.contentOffset.x / width));
}

- (void)pageControlChanged:(UIPageControl *)control {
    [self showPage:(NSUInteger)MAX(control.currentPage, 0) animated:YES];
}

- (void)scrollViewDidEndDecelerating:(UIScrollView *)scrollView {
    if (scrollView == self.pager) [self syncControlsToPage:[self pageIndexForOffset:scrollView]];
}

- (void)scrollViewDidEndScrollingAnimation:(UIScrollView *)scrollView {
    if (scrollView == self.pager) [self syncControlsToPage:[self pageIndexForOffset:scrollView]];
}

- (void)primaryTapped {
    if (self.currentPage + 1 < self.model.pages.count) {
        [self showPage:self.currentPage + 1 animated:YES];
    } else {
        [self closeTapped];
    }
}

- (void)closeTapped {
    // Seen means closed by the user, so an interrupted first open shows again.
    CFStringRef domain = CFSTR(MF_PREFERENCES_DOMAIN);
    CFPreferencesSetAppValue(CFSTR("UserGuideSeenVersion"), (__bridge CFNumberRef)@(self.model.version), domain);
    CFPreferencesAppSynchronize(domain);
    [self dismissViewControllerAnimated:YES completion:nil];
}

@end
