#ifndef MF_CONSTANTS_H
#define MF_CONSTANTS_H

// Single source for identifiers that cross process, package or settings
// boundaries. Values are C string literals so they work both as NSString
// (MF_NS(...)) and CFString (CFSTR(...)) at file scope.
//
// Changing any value here is a protocol / installation change: the libSandy
// profiles in layout/Library/libSandy and MeiFlow.plist filters must match.

#define MF_NS(literal) @literal

// Supported conversation platforms (QuickReply / Dock / notification routing).
#define MF_BUNDLE_ID_WECHAT "com.tencent.xin"
#define MF_BUNDLE_ID_QQ "com.tencent.mqq"
#define MF_BUNDLE_ID_DOUYIN "com.ss.iphone.ugc.Aweme"
// Barrage-only notification source; it has no conversation Dock.
#define MF_BUNDLE_ID_DOUYIN_LITE "com.ss.iphone.ugc.aweme.lite"

// Settings.
#define MF_PREFERENCES_DOMAIN "com.xcode.meiflow"
#define MF_PREFERENCES_CHANGED_NOTIFICATION "com.xcode.meiflow/preferences.changed"

// Mach services (CFMessagePort names) and the libSandy profile that grants each.
#define MF_PORT_GLOBAL_IPC "com.xcode.meiflow.ipc"
#define MF_SANDBOX_PROFILE_GLOBAL "MeiFlow"
#define MF_PORT_QUICK_REPLY_WECHAT "com.xcode.meiflow.quickreply.wechat.v2.ipc"
#define MF_SANDBOX_PROFILE_QUICK_REPLY_WECHAT "MeiFlowQuickReplyWeChatV2"
#define MF_PORT_QUICK_REPLY_QQ "com.xcode.meiflow.quickreply.qq.ipc"
#define MF_SANDBOX_PROFILE_QUICK_REPLY_QQ "MeiFlowQuickReplyQQ"
#define MF_PORT_QUICK_REPLY_DOUYIN "com.xcode.meiflow.quickreply.douyin.ipc"
#define MF_SANDBOX_PROFILE_QUICK_REPLY_DOUYIN "MeiFlowQuickReplyDouyin"
#define MF_PORT_DIAGNOSTICS "com.xcode.meiflow.diagnostics.ipc"

// notify(3) state, not a message: SpringBoard stores a nonzero value while the
// published camera scope can grant any App, mediaserverd reads it per check.
#define MF_NOTIFY_CAMERA_SCOPE_HINT "com.xcode.meiflow.camera-scope"

// Settings -> SpringBoard: run the landscape horizontal-position reset; the
// result comes back in the preferences with the status notification.
#define MF_NOTIFY_LANDSCAPE_HORIZONTAL_RESET_REQUEST "com.xcode.meiflow.landscape-horizontal-reset.request"
#define MF_NOTIFY_LANDSCAPE_HORIZONTAL_RESET_STATUS "com.xcode.meiflow.landscape-horizontal-reset.status-changed"

// System Darwin notification SpringBoard posts on lock / unlock; observed by the
// small-window service, the launcher and the keyboard carrier (audit R28).
#define MF_NOTIFY_SPRINGBOARD_LOCKSTATE "com.apple.springboard.lockstate"
// Settings saved or cleared the custom landscape launcher orb image.
#define MF_NOTIFY_LAUNCHER_ORB_IMAGE_CHANGED "com.xcode.meiflow.launcher-orb-image.changed"
#define MF_SANDBOX_PROFILE_DIAGNOSTICS "MeiFlowDiagnostics"

// Darwin names with a sender and a receiver in different targets (2026-11-25
// audit D26): Settings -> SpringBoard reset request; the diagnostics service's
// state change (-> Settings) and its identity request (-> every injected process).
#define MF_NOTIFY_FACTORY_RESET_REQUEST "com.xcode.meiflow.factory-reset.request"
#define MF_NOTIFY_DIAGNOSTICS_CHANGED "com.xcode.meiflow.diagnostics.changed"
#define MF_NOTIFY_DIAGNOSTICS_IDENTITY_REQUEST "com.xcode.meiflow.diagnostics.identity-request"

// Files under /var/mobile/Library/Preferences that a second unit names besides
// the writer (2026-11-25 audit D26): the diagnostics snapshot collects the
// three state files, the factory reset removes the two launcher images.
#define MF_PREFERENCES_DIRECTORY "/var/mobile/Library/Preferences/"
#define MF_FILE_PRODUCTION_REPORT "com.xcode.meiflow.production-report.plist"
#define MF_FILE_PRODUCTION_HISTORY "com.xcode.meiflow.production-history.plist"
#define MF_FILE_CAMERA_STATE "com.xcode.meiflow.camera-state.plist"
#define MF_FILE_LAUNCHER_ORB_STATIC "com.xcode.meiflow.launcher-orb.png"
#define MF_FILE_LAUNCHER_ORB_ANIMATED "com.xcode.meiflow.launcher-orb.gif"

// In-process NSNotification names posted by the global IPC core. The Scene and
// Keyboard bridges re-export them under their own symbols; both must use the
// same value.
#define MF_NOTIFICATION_FOREGROUND_STATE_CHANGED "com.xcode.meiflow.foreground-state.changed"
#define MF_NOTIFICATION_CONTENT_LAYOUT_CHANGED "com.xcode.meiflow.content-layout.changed"
#define MF_NOTIFICATION_KEYBOARD_STATE_CHANGED "com.xcode.meiflow.keyboard-state.changed"
#define MF_NOTIFICATION_KEYBOARD_FRAME_CHANGED "com.xcode.meiflow.keyboard-frame.changed"
#define MF_NOTIFICATION_KEYBOARD_DISMISS_REQUESTED "com.xcode.meiflow.keyboard-dismiss.requested"

#endif
