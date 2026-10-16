#import "MFIntegerSliderCell.h"

#import <Preferences/PSSpecifier.h>

NSString *MFIntegerSliderValueText(double value) {
    return [NSString stringWithFormat:@"%ld", (long)lround(value)];
}

@interface MFIntegerSliderCell ()
@property (nonatomic, strong) UILabel *integerValueLabel;
@property (nonatomic, weak) UISlider *observedSlider;
@end

@implementation MFIntegerSliderCell

- (instancetype)initWithStyle:(UITableViewCellStyle)style
              reuseIdentifier:(NSString *)reuseIdentifier
                    specifier:(PSSpecifier *)specifier {
    self = [super initWithStyle:style reuseIdentifier:reuseIdentifier specifier:specifier];
    if (self != nil) {
        UILabel *label = [UILabel new];
        label.font = [UIFont monospacedDigitSystemFontOfSize:17.0 weight:UIFontWeightRegular];
        label.textColor = UIColor.secondaryLabelColor;
        label.textAlignment = NSTextAlignmentRight;
        [self.contentView addSubview:label];
        self.integerValueLabel = label;
        [self observeSliderIfNeeded];
        [self updateValueLabel];
    }
    return self;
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
    [self observeSliderIfNeeded];
    [self updateValueLabel];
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
    UILabel *label = self.integerValueLabel;
    if (slider == nil || label == nil) {
        return;
    }
    // Wide enough for the largest whole number this slider can show.
    double maximum = [[self.specifier propertyForKey:@"max"] respondsToSelector:@selector(doubleValue)] ?
        [[self.specifier propertyForKey:@"max"] doubleValue] : 100.0;
    NSString *widest = [MFIntegerSliderValueText(maximum) stringByReplacingOccurrencesOfString:@"1"
                                                                                  withString:@"8"];
    CGFloat width = ceil([widest sizeWithAttributes:@{NSFontAttributeName: label.font}].width) + 2.0;
    CGFloat spacing = 12.0;
    CGRect content = self.contentView.bounds;
    CGFloat right = CGRectGetMaxX(content) - self.contentView.layoutMargins.right;
    CGRect sliderFrame = slider.frame;
    CGFloat sliderRight = MIN(CGRectGetMaxX(sliderFrame), right - width - spacing);
    sliderFrame.size.width = MAX(44.0, sliderRight - CGRectGetMinX(sliderFrame));
    slider.frame = sliderFrame;
    label.frame = CGRectMake(right - width, CGRectGetMidY(sliderFrame) - 12.0, width, 24.0);
}

@end
