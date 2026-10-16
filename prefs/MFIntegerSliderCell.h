#import <Preferences/PSSliderTableCell.h>

// A settings slider that moves in whole numbers and shows its value in a label
// wide enough for the largest one. The stock value label (showValue) has a
// fixed width and printed decimals, so "16.4583" was cut off (427). Use it
// with cellClass = MFIntegerSliderCell and showValue = NO.
@interface MFIntegerSliderCell : PSSliderTableCell
@end

// The text shown for `value`: the nearest whole number.
FOUNDATION_EXPORT NSString *MFIntegerSliderValueText(double value);
