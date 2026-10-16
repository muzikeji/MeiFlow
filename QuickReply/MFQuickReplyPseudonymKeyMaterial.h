#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

// The App-held key behind a platform's stable session pseudonyms: 32 random
// bytes and a key ID, created once in the App's own container and never sent
// anywhere (only the key ID travels, so SpringBoard can tell when it changed).
// File: <directory>/<name>-pseudonym-material-v1.bin, 0600 in a 0700
// directory, excluded from backup; layout "MFPSKEY1" + key + key ID (76 bytes).
// Same contract as the QQ / WeChat material, for any platform (Douyin first).
@interface MFQuickReplyPseudonymKeyMaterial : NSObject

@property (nonatomic, copy, readonly) NSData *key;
@property (nonatomic, copy, readonly) NSString *keyID;

- (instancetype)init NS_UNAVAILABLE;

// `name` is a short lowercase platform name ("douyin").
+ (nullable instancetype)loadOrCreateNamed:(NSString *)name
                            inDirectoryURL:(NSURL *)directoryURL
                                     error:(NSError * _Nullable * _Nullable)error;
// <Application Support>/MeiFlowQuickReplyIdentity of the current process; a
// factory reset removes that directory.
+ (nullable instancetype)loadOrCreateNamedInCurrentContainer:(NSString *)name
                                                       error:(NSError * _Nullable * _Nullable)error;

@end

NS_ASSUME_NONNULL_END
