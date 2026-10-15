#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

// What a barrage shows of a notification. SpringBoard composes the final
// single line with these rules; only that line (and the App-name-only line
// for a captured screen) leaves SpringBoard.
typedef NS_ENUM(NSUInteger, MFBarrageDisplayFormat) {
    // The App's "Show Previews": the full line when previews are allowed,
    // otherwise the App name only.
    MFBarrageDisplayFormatFollowSystem = 0,
    MFBarrageDisplayFormatFull,          // App · sender：message
    MFBarrageDisplayFormatSenderMessage, // sender：message
    MFBarrageDisplayFormatMessageOnly,   // message
    MFBarrageDisplayFormatSenderOnly,    // App · sender
    MFBarrageDisplayFormatAppOnly        // App · 新消息
};

// "follow-system" (also nil/unknown), "full" (also the legacy
// "app-sender-message"), "sender-message", "message-only", "sender-only",
// "app-only".
FOUNDATION_EXPORT MFBarrageDisplayFormat MFBarrageDisplayFormatFromPreference(id _Nullable value);
FOUNDATION_EXPORT NSString *MFBarrageDisplayFormatName(MFBarrageDisplayFormat format);
// 20…160, 80 when unset or invalid.
FOUNDATION_EXPORT NSUInteger MFBarrageClampedMaximumCharacters(id _Nullable value);
// The line that names only the App: "微信 · 新消息".
FOUNDATION_EXPORT NSString *MFBarragePrivateLine(NSString *appDisplayName);
// "微信 · 3 条新消息"; one or fewer is MFBarragePrivateLine.
FOUNDATION_EXPORT NSString *MFBarragePrivateLineWithCount(NSString *appDisplayName, NSUInteger count);
// The summary of `count` coalesced notifications from one sender (or from the
// App when `sender` is empty): "微信 · 张三 · 3 条新消息" for the formats that
// show the App, "张三 · 3 条新消息" for the ones that do not, "微信 · 3 条新消息"
// when the sender is hidden.
FOUNDATION_EXPORT NSString *MFBarrageComposeSummaryLine(NSString *appDisplayName,
                                                        NSString * _Nullable sender,
                                                        NSUInteger count,
                                                        MFBarrageDisplayFormat format,
                                                        BOOL previewAllowed,
                                                        NSUInteger maximumCharacters);
// Newlines become spaces, the result is trimmed and truncated to
// `maximumCharacters` composed characters with an ellipsis. A missing message
// falls back to the sender, a missing sender to the App name.
FOUNDATION_EXPORT NSString *MFBarrageComposeLine(NSString *appDisplayName,
                                                 NSString * _Nullable title,
                                                 NSString * _Nullable message,
                                                 MFBarrageDisplayFormat format,
                                                 BOOL previewAllowed,
                                                 NSUInteger maximumCharacters);

NS_ASSUME_NONNULL_END
