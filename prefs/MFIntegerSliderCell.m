#import "MFIntegerSliderCell.h"

#import <Preferences/PSSpecifier.h>

NSString *MFIntegerSliderValueText(double value) {
    return [NSString stringWithFormat:@"%ld", (long)lround(value)];
}

// Two lines (2026-10-22, user feedback on the height row): the title and the
// value share the first line like a title/value row, the slider has the second
// line to itself, and both lines start and end on the cell's layout margins,
// so they line up with the text of the rows around them. The stock slider
// cell shows no title at all, which left a bare number next to a slider.
const CGFloat MFIntegerSliderRowHeight = 76.0;
static const CGFloat MFIntegerSliderTitleTop = 11.0;
static const CGFloat MFIntegerSliderTitleHeight = 22.0;
static const CGFloat MFIntegerSliderTrackTop = 39.0;
static const CGFloat MFIntegerSliderTrackHeight = 31.0;
static const CGFloat MFIntegerSliderTitleValueGap = 8.0;

@interface MFIntegerSliderCell ()
@property (nonatomic, strong) UILabel *integerTitleLabel;
@property (nonatomic, strong) UILabel *integerValueLabel;
@property (nonatomic, weak) UISlider *observedSlider;
@end

@implementation MFIntegerSliderCell

- (instancetype)initWithStyle:(UITableViewCellStyle)style
              reuseIdentifier:(NSString *)reuseIdentifier
                    specifier:(PSSpecifier *)specifier {
    self = [super initWithStyle:style reuseIdentifier:reuseIdentifier specifier:specifier];
    if (self != nil) {
        UILabel *title = [UILabel new];
        title.font = [UIFont preferredFontForTextStyle:UIFontTextStyleBody];
        title.adjustsFontForContentSizeCategory = YES;
        title.textColor = UIColor.labelColor;
        title.textAlignment = NSTextAlignmentNatural;
        title.lineBreakMode = NSLineBreakByTruncatingTail;
        [self.contentView addSubview:title];
        self.integerTitleLabel = title;

        UILabel *value = [UILabel new];
        value.font = [UIFont monospacedDigitSystemFontOfSize:title.font.pointSize weight:UIFontWeightRegular];
        value.textColor = UIColor.secondaryLabelColor;
        value.textAlignment = NSTextAlignmentRight;
        [self.contentView addSubview:value];
        self.integerValueLabel = value;

        [self refreshTitleWithSpecifier:specifier];
        [self observeSliderIfNeeded];
        [self updateValueLabel];
    }
    return self;
}

// The row is two lines tall whichever way the list controller asks.
- (CGFloat)preferredHeightForWidth:(CGFloat)width {
    (void)width;
    return MFIntegerSliderRowHeight;
}

- (CGFloat)preferredHeightForWidth:(CGFloat)width inTableView:(UITableView *)tableView {
    (void)width; (void)tableView;
    return MFIntegerSliderRowHeight;
}

- (UISlider *)slider {
    return [self.control isKindOfClass:UISlider.class] ? (UISlider *)self.control : nil;
}

- (void)observeSliderIfNeeded {
    UISlider *slider = [self slider];
    if (slider == nil || slider == self.observedSlider) {
        return;
    }
    [self.observedSlider removeTarget:self action:@selector(sliderMoved:)
                     forControlEvents:UIControlEventValueChanged];
    [slider addTarget:self action:@selector(sliderMoved:) forControlEvents:UIControlEventValueChanged];
    self.observedSlider = slider;
}

// Snap while dragging so the label and the saved value agree.
- (void)sliderMoved:(UISlider *)slider {
    float rounded = roundf(slider.value);
    if (slider.value != rounded) {
        slider.value = rounded;
    }
    [self updateValueLabel];
}

- (void)controlChanged:(UIControl *)control {
    UISlider *slider = [control isKindOfClass:UISlider.class] ? (UISlider *)control : nil;
    if (slider != nil) {
        slider.value = roundf(slider.value);
    }
    [self updateValueLabel];
    [super controlChanged:control];
}

- (void)setValue:(id)value {
    [super setValue:value];
    [self observeSliderIfNeeded];
    [self updateValueLabel];
}

- (void)refreshCellContentsWithSpecifier:(PSSpecifier *)specifier {
    [super refreshCellContentsWithSpecifier:specifier];
    [self refreshTitleWithSpecifier:specifier];
    [self observeSliderIfNeeded];
    [self updateValueLabel];
}

// The title is ours; whatever title the stock cell may draw stays empty so the
// row never shows it twice.
- (void)refreshTitleWithSpecifier:(PSSpecifier *)specifier {
    self.integerTitleLabel.text = specifier.name ?: @"";
    self.textLabel.text = nil;
    [self setNeedsLayout];
}

- (void)updateValueLabel {
    UISlider *slider = [self slider];
    double value = slider != nil ? slider.value :
        ([self.value respondsToSelector:@selector(doubleValue)] ? [self.value doubleValue] : 0.0);
    self.integerValueLabel.text = MFIntegerSliderValueText(value);
    [self setNeedsLayout];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    [self observeSliderIfNeeded];
    UISlider *slider = [self slider];
    UILabel *title = self.integerTitleLabel;
    UILabel *value = self.integerValueLabel;
    if (title == nil || value == nil) {
        return;
    }
    UIEdgeInsets margins = self.contentView.layoutMargins;
    CGRect content = self.contentView.bounds;
    CGFloat left = CGRectGetMinX(content) + margins.left;
    CGFloat right = CGRectGetMaxX(content) - margins.right;
    CGFloat lineHeight = MAX(MFIntegerSliderTitleHeight, ceil(title.font.lineHeight));

    // Wide enough for the largest whole number this slider can show.
    double maximum = [[self.specifier propertyForKey:@"max"] respondsToSelector:@selector(doubleValue)] ?
        [[self.specifier propertyForKey:@"max"] doubleValue] : 100.0;
    NSString *widest = [MFIntegerSliderValueText(maximum) stringByReplacingOccurrencesOfString:@"1"
                                                                                  withString:@"8"];
    value.font = [UIFont monospacedDigitSystemFontOfSize:title.font.pointSize weight:UIFontWeightRegular];
    CGFloat valueWidth = ceil([widest sizeWithAttributes:@{NSFontAttributeName: value.font}].width) + 2.0;

    value.frame = CGRectMake(right - valueWidth, MFIntegerSliderTitleTop, valueWidth, lineHeight);
    title.frame = CGRectMake(left, MFIntegerSliderTitleTop,
                             MAX(0.0, right - left - valueWidth - MFIntegerSliderTitleValueGap), lineHeight);
    if (slider != nil) {
        slider.frame = CGRectMake(left, MFIntegerSliderTrackTop, MAX(44.0, right - left), MFIntegerSliderTrackHeight);
    }
}

@end
