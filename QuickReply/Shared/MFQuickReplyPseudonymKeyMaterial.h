#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

// The App-held key behind a platform's stable session pseudonyms: 32 random
// bytes and a key ID, created once in the App's own container and never sent
// anywhere (only the key ID travels, so SpringBoard can tell when it changed).
// Record: 8-byte magic + key + key ID (76 bytes). Each platform keeps the
// magic it has always written: "MFQQKEY1" (QQ), "MFWXKEY1" (WeChat),
// "MFPSKEY1" (Douyin); 435 merged their three copies of this code.
// File: <directory>/<name>-pseudonym-material-v1.bin, 0600 in a 0700
// directory, excluded from backup. WeChat's own disk scan empties that
// directory (device, 2026-11-19), so WeChat also keeps the record in its
// standard defaults, where it lived alone from 234 to 1.0.4-002, and the
// file is rebuilt from that copy.
@interface MFQuickReplyPseudonymKeyMaterial : NSObject

@property (nonatomic, copy, readonly) NSData *key;
@property (nonatomic, copy, readonly) NSString *keyID;
// Where a loaded record came from: "file", "copy", "recovery" or "created".
@property (nonatomic, copy, readonly, nullable) NSString *origin;

- (instancetype)init NS_UNAVAILABLE;
+ (nullable instancetype)materialWithKey:(NSData *)key keyID:(NSString *)keyID;

// `name` is a short lowercase platform name ("qq", "douyin"); `magic` is
// eight ASCII characters. A wrong-size file is replaced; a 76-byte record
// with another magic or an invalid key ID is an error, never replaced.
+ (nullable instancetype)loadOrCreateNamed:(NSString *)name
                                     magic:(NSString *)magic
                            inDirectoryURL:(NSURL *)directoryURL
                                     error:(NSError * _Nullable * _Nullable)error;
// <Application Support>/MeiFlowQuickReplyIdentity of the current process; a
// factory reset removes that directory.
+ (nullable instancetype)loadOrCreateNamedInCurrentContainer:(NSString *)name
                                                       magic:(NSString *)magic
                                                       error:(NSError * _Nullable * _Nullable)error;
// The same with a copy of the record under `defaultsKey` in `defaults`. The
// file is the authority while it exists and the copy follows it. Without the
// file, the copy becomes the file again, then `recovery` (the same key held
// elsewhere); only when all are absent is a new key created. A copy with
// another magic or an invalid key ID is an error, never replaced.
+ (nullable instancetype)loadOrCreateNamed:(NSString *)name
                                     magic:(NSString *)magic
                            inDirectoryURL:(NSURL *)directoryURL
                        copyInUserDefaults:(nullable NSUserDefaults *)defaults
                               defaultsKey:(nullable NSString *)defaultsKey
                                  recovery:(nullable MFQuickReplyPseudonymKeyMaterial *)recovery
                                     error:(NSError * _Nullable * _Nullable)error;
+ (nullable instancetype)loadOrCreateNamedInCurrentContainer:(NSString *)name
                                                       magic:(NSString *)magic
                                          copyInUserDefaults:(nullable NSUserDefaults *)defaults
                                                 defaultsKey:(nullable NSString *)defaultsKey
                                                    recovery:(nullable MFQuickReplyPseudonymKeyMaterial *)recovery
                                                       error:(NSError * _Nullable * _Nullable)error;

@end

NS_ASSUME_NONNULL_END
