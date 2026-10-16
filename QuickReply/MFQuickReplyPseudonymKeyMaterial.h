#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

// The App-held key behind a platform's stable session pseudonyms: 32 random
// bytes and a key ID, created once in the App's own container and never sent
// anywhere (only the key ID travels, so SpringBoard can tell when it changed).
// Record: 8-byte magic + key + key ID (76 bytes). Each platform keeps the
// magic it has always written: "MFQQKEY1" (QQ), "MFWXKEY1" (WeChat),
// "MFPSKEY1" (Douyin); 435 merged their three copies of this code.
// File: <directory>/<name>-pseudonym-material-v1.bin, 0600 in a 0700
// directory, excluded from backup. WeChat keeps the record in its standard
// defaults instead.
@interface MFQuickReplyPseudonymKeyMaterial : NSObject

@property (nonatomic, copy, readonly) NSData *key;
@property (nonatomic, copy, readonly) NSString *keyID;

- (instancetype)init NS_UNAVAILABLE;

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
// The same record as NSData under `defaultsKey`; an invalid stored value is
// an error, never replaced.
+ (nullable instancetype)loadOrCreateWithMagic:(NSString *)magic
                                inUserDefaults:(NSUserDefaults *)defaults
                                    defaultsKey:(NSString *)defaultsKey
                                         error:(NSError * _Nullable * _Nullable)error;

@end

NS_ASSUME_NONNULL_END
