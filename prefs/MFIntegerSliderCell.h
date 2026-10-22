#import <Preferences/PSSliderTableCell.h>

// A settings slider that moves in whole numbers. Two lines: the specifier's
// title and the whole-number value share the first line (the stock slider cell
// draws no title, and its showValue label has a fixed width and printed
// decimals, so "16.4583" was cut off, 427), the slider has the second. Use it
// with cellClass = MFIntegerSliderCell, showValue = NO and height =
// MFIntegerSliderRowHeight.
@interface MFIntegerSliderCell : PSSliderTableCell
@end

// The row height the cell reports; the plist rows carry the same number.
FOUNDATION_EXPORT const CGFloat MFIntegerSliderRowHeight;

// The text shown for `value`: the nearest whole number.
FOUNDATION_EXPORT NSString *MFIntegerSliderValueText(double value);
