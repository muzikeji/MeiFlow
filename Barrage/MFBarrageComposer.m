#import "MFBarrageComposer.h"

static NSString *MFBarrageSanitized(NSString *value) {
    if (![value isKindOfClass:NSString.class]) return @"";
    NSString *flat = [[value stringByReplacingOccurrencesOfString:@"\r" withString:@" "]
        stringByReplacingOccurrencesOfString:@"\n" withString:@" "];
    return [flat stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
}

static NSString *MFBarrageTruncated(NSString *text, NSUInteger maximumCharacters) {
    NSUInteger length = text.length;
    if (length <= maximumCharacters) return text;
    NSUInteger end = 0;
    for (NSUInteger count = 0; count < maximumCharacters && end < length; count++) {
        end = NSMaxRange([text rangeOfComposedCharacterSequenceAtIndex:end]);
    }
    return end == length ? text : [[text substringToIndex:end] stringByAppendingString:@"…"];
}

MFBarrageDisplayFormat MFBarrageDisplayFormatFromPreference(id value) {
    NSString *name = [value isKindOfClass:NSString.class] ? value : @"";
    if ([name isEqualToString:@"full"] || [name isEqualToString:@"app-sender-message"]) return MFBarrageDisplayFormatFull;
    if ([name isEqualToString:@"sender-message"]) return MFBarrageDisplayFormatSenderMessage;
    if ([name isEqualToString:@"message-only"]) return MFBarrageDisplayFormatMessageOnly;
    if ([name isEqualToString:@"sender-only"]) return MFBarrageDisplayFormatSenderOnly;
    if ([name isEqualToString:@"app-only"]) return MFBarrageDisplayFormatAppOnly;
    return MFBarrageDisplayFormatFollowSystem;
}

NSString *MFBarrageDisplayFormatName(MFBarrageDisplayFormat format) {
    switch (format) {
        case MFBarrageDisplayFormatFollowSystem: return @"follow-system";
        case MFBarrageDisplayFormatFull: return @"full";
        case MFBarrageDisplayFormatSenderMessage: return @"sender-message";
        case MFBarrageDisplayFormatMessageOnly: return @"message-only";
        case MFBarrageDisplayFormatSenderOnly: return @"sender-only";
        case MFBarrageDisplayFormatAppOnly: return @"app-only";
    }
    return @"follow-system";
}

NSUInteger MFBarrageClampedMaximumCharacters(id value) {
    NSInteger configured = [value respondsToSelector:@selector(integerValue)] ? [value integerValue] : 0;
    if (configured <= 0) return 80;
    return (NSUInteger)MIN(MAX(configured, 20), 160);
}

NSString *MFBarragePrivateLine(NSString *appDisplayName) {
    NSString *app = MFBarrageSanitized(appDisplayName);
    return [NSString stringWithFormat:@"%@ · 新消息", app.length > 0 ? app : @"新消息"];
}

NSString *MFBarragePrivateLineWithCount(NSString *appDisplayName, NSUInteger count) {
    if (count <= 1) return MFBarragePrivateLine(appDisplayName);
    NSString *app = MFBarrageSanitized(appDisplayName);
    return [NSString stringWithFormat:@"%@ · %lu 条新消息", app.length > 0 ? app : @"新消息", (unsigned long)count];
}

static MFBarrageDisplayFormat MFBarrageResolvedFormat(MFBarrageDisplayFormat format, BOOL previewAllowed) {
    if (format != MFBarrageDisplayFormatFollowSystem) return format;
    return previewAllowed ? MFBarrageDisplayFormatFull : MFBarrageDisplayFormatAppOnly;
}

NSString *MFBarrageComposeSummaryLine(NSString *appDisplayName, NSString *sender, NSUInteger count,
                                      MFBarrageDisplayFormat format, BOOL previewAllowed,
                                      NSUInteger maximumCharacters) {
    NSString *app = MFBarrageSanitized(appDisplayName);
    NSString *who = MFBarrageSanitized(sender);
    format = MFBarrageResolvedFormat(format, previewAllowed);
    NSString *line = nil;
    if (who.length == 0 || format == MFBarrageDisplayFormatAppOnly) {
        line = MFBarragePrivateLineWithCount(app, MAX(count, (NSUInteger)2));
    } else if (format == MFBarrageDisplayFormatSenderMessage || format == MFBarrageDisplayFormatMessageOnly) {
        line = [NSString stringWithFormat:@"%@ · %lu 条新消息", who, (unsigned long)MAX(count, (NSUInteger)2)];
    } else {
        line = [NSString stringWithFormat:@"%@ · %@ · %lu 条新消息", app, who, (unsigned long)MAX(count, (NSUInteger)2)];
    }
    return MFBarrageTruncated(line, maximumCharacters > 0 ? maximumCharacters : 80);
}

NSString *MFBarrageComposeLine(NSString *appDisplayName, NSString *title, NSString *message,
                               MFBarrageDisplayFormat format, BOOL previewAllowed,
                               NSUInteger maximumCharacters) {
    NSString *app = MFBarrageSanitized(appDisplayName);
    NSString *sender = MFBarrageSanitized(title);
    NSString *body = MFBarrageSanitized(message);
    if (sender.length == 0) sender = app;
    format = MFBarrageResolvedFormat(format, previewAllowed);
    NSString *line = nil;
    switch (format) {
        case MFBarrageDisplayFormatAppOnly:
            line = MFBarragePrivateLine(app);
            break;
        case MFBarrageDisplayFormatSenderOnly:
            line = [NSString stringWithFormat:@"%@ · %@", app, sender];
            break;
        case MFBarrageDisplayFormatMessageOnly:
            line = body.length > 0 ? body : sender;
            break;
        case MFBarrageDisplayFormatSenderMessage:
            line = body.length > 0 ? [NSString stringWithFormat:@"%@：%@", sender, body] : sender;
            break;
        case MFBarrageDisplayFormatFull:
        case MFBarrageDisplayFormatFollowSystem:
            line = body.length > 0 ? [NSString stringWithFormat:@"%@ · %@：%@", app, sender, body]
                                   : [NSString stringWithFormat:@"%@ · %@", app, sender];
            break;
    }
    return MFBarrageTruncated(line ?: @"", maximumCharacters > 0 ? maximumCharacters : 80);
}
