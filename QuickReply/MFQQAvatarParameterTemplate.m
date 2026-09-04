#import "MFQQAvatarParameterTemplate.h"

static NSUInteger const MFQQAvatarParameterMaximumDepth = 3;
static NSUInteger const MFQQAvatarParameterMaximumNodes = 64;
static NSUInteger const MFQQAvatarParameterMaximumCollectionCount = 16;
static NSUInteger const MFQQAvatarParameterMaximumStringBytes = 4096;
static NSUInteger const MFQQAvatarParameterMaximumKeyBytes = 128;

@interface MFQQAvatarParameterAnalysis : NSObject
@property (nonatomic, assign) BOOL parameterDictionary;
@property (nonatomic, assign) BOOL identityCoupled;
@property (nonatomic, assign) BOOL mutableObjectPresent;
@property (nonatomic, assign) BOOL customObjectPresent;
@property (nonatomic, assign) BOOL overLimit;
@property (nonatomic, assign) NSUInteger nodeCount;
@property (nonatomic, strong) NSMutableString *shape;
@end

@implementation MFQQAvatarParameterAnalysis
@end

@interface MFQQAvatarParameterTemplateTracker ()
@property (nonatomic, assign, readwrite, getter=isReady) BOOL ready;
@property (nonatomic, strong, nullable) NSDictionary *firstParameter;
@property (nonatomic, copy, nullable) NSString *firstIdentity;
@property (nonatomic, copy, nullable) NSString *firstShape;
@property (nonatomic, strong, nullable) NSDictionary *templateParameter;
@end

static BOOL MFQQAvatarParameterStringMatchesIdentity(NSString *value,
                                                      NSString *identity,
                                                      NSString *peer) {
    return value.length > 0 &&
        ([value isEqualToString:identity] || [value isEqualToString:peer]);
}

static BOOL MFQQAvatarParameterObjectIsMutable(id object) {
    NSString *className = object == nil ? @"" :
        NSStringFromClass([object class]);
    if ([className rangeOfString:@"Mutable"].location != NSNotFound) {
        return YES;
    }
    if ([object isKindOfClass:NSString.class]) {
        return [className isEqualToString:@"__NSCFString"];
    }
    if ([object isKindOfClass:NSArray.class]) {
        return [className hasSuffix:@"ArrayM"];
    }
    if ([object isKindOfClass:NSDictionary.class]) {
        return [className hasSuffix:@"DictionaryM"];
    }
    if ([object isKindOfClass:NSSet.class]) {
        return [className hasSuffix:@"SetM"];
    }
    if ([object isKindOfClass:NSData.class]) {
        return [className hasSuffix:@"DataM"];
    }
    return NO;
}

static void MFQQAvatarParameterAnalyzeObject(
    id object,
    NSString *identity,
    NSString *peer,
    NSUInteger depth,
    MFQQAvatarParameterAnalysis *analysis,
    NSMutableSet<NSValue *> *containerStack
) {
    if (analysis.overLimit || analysis.mutableObjectPresent ||
        analysis.customObjectPresent) {
        return;
    }
    analysis.nodeCount += 1;
    if (analysis.nodeCount > MFQQAvatarParameterMaximumNodes ||
        depth > MFQQAvatarParameterMaximumDepth) {
        analysis.overLimit = YES;
        return;
    }
    if (MFQQAvatarParameterObjectIsMutable(object)) {
        analysis.mutableObjectPresent = YES;
        return;
    }
    if ([object isKindOfClass:NSString.class]) {
        NSString *string = object;
        NSUInteger bytes = [string lengthOfBytesUsingEncoding:
            NSUTF8StringEncoding];
        if (bytes > MFQQAvatarParameterMaximumStringBytes ||
            [string rangeOfCharacterFromSet:
                NSCharacterSet.controlCharacterSet].location != NSNotFound) {
            analysis.overLimit = YES;
            return;
        }
        analysis.identityCoupled = analysis.identityCoupled ||
            MFQQAvatarParameterStringMatchesIdentity(
                string, identity, peer);
        [analysis.shape appendString:@"S"];
        return;
    }
    if ([object isKindOfClass:NSNumber.class]) {
        NSString *numberString = [(NSNumber *)object stringValue];
        analysis.identityCoupled = analysis.identityCoupled ||
            MFQQAvatarParameterStringMatchesIdentity(
                numberString, identity, peer);
        [analysis.shape appendString:@"N"];
        return;
    }
    if (object == NSNull.null) {
        [analysis.shape appendString:@"0"];
        return;
    }
    BOOL array = [object isKindOfClass:NSArray.class];
    BOOL dictionary = [object isKindOfClass:NSDictionary.class];
    if (!array && !dictionary) {
        analysis.customObjectPresent = YES;
        return;
    }
    NSValue *token = [NSValue valueWithPointer:
        (__bridge const void *)object];
    if ([containerStack containsObject:token]) {
        analysis.overLimit = YES;
        return;
    }
    [containerStack addObject:token];
    if (array) {
        NSArray *values = object;
        if (values.count > MFQQAvatarParameterMaximumCollectionCount) {
            analysis.overLimit = YES;
        } else {
            [analysis.shape appendFormat:@"A%lu[",
                (unsigned long)values.count];
            for (id value in values) {
                MFQQAvatarParameterAnalyzeObject(
                    value, identity, peer, depth + 1,
                    analysis, containerStack);
            }
            [analysis.shape appendString:@"]"];
        }
    } else {
        NSDictionary *values = object;
        if (values.count > MFQQAvatarParameterMaximumCollectionCount) {
            analysis.overLimit = YES;
        } else {
            NSMutableArray<NSString *> *keys =
                [NSMutableArray arrayWithCapacity:values.count];
            for (id key in values) {
                if (![key isKindOfClass:NSString.class] ||
                    MFQQAvatarParameterObjectIsMutable(key)) {
                    analysis.customObjectPresent = YES;
                    break;
                }
                NSString *stringKey = key;
                NSUInteger keyBytes = [stringKey
                    lengthOfBytesUsingEncoding:NSUTF8StringEncoding];
                if (stringKey.length == 0 ||
                    keyBytes > MFQQAvatarParameterMaximumKeyBytes ||
                    [stringKey rangeOfCharacterFromSet:
                        NSCharacterSet.controlCharacterSet].location !=
                            NSNotFound) {
                    analysis.overLimit = YES;
                    break;
                }
                analysis.identityCoupled = analysis.identityCoupled ||
                    MFQQAvatarParameterStringMatchesIdentity(
                        stringKey, identity, peer);
                [keys addObject:stringKey];
            }
            [keys sortUsingSelector:@selector(compare:)];
            [analysis.shape appendFormat:@"D%lu{",
                (unsigned long)values.count];
            for (NSString *key in keys) {
                [analysis.shape appendString:@"K"];
                MFQQAvatarParameterAnalyzeObject(
                    values[key], identity, peer, depth + 1,
                    analysis, containerStack);
            }
            [analysis.shape appendString:@"}"];
        }
    }
    [containerStack removeObject:token];
}

static MFQQAvatarParameterAnalysis *MFQQAvatarParameterAnalyze(
    id parameter,
    NSString *identity,
    NSString *peer
) {
    MFQQAvatarParameterAnalysis *analysis =
        [MFQQAvatarParameterAnalysis new];
    analysis.shape = [NSMutableString string];
    analysis.parameterDictionary =
        [parameter isKindOfClass:NSDictionary.class] &&
        !MFQQAvatarParameterObjectIsMutable(parameter);
    if (analysis.parameterDictionary) {
        MFQQAvatarParameterAnalyzeObject(
            parameter, identity, peer, 0, analysis,
            [NSMutableSet set]);
    } else if (parameter != nil) {
        if (MFQQAvatarParameterObjectIsMutable(parameter)) {
            analysis.mutableObjectPresent = YES;
        } else {
            analysis.customObjectPresent = YES;
        }
    }
    return analysis;
}

@implementation MFQQAvatarParameterTemplateTracker

- (NSDictionary<NSString *, NSNumber *> *)
    observeParameter:(id)parameter
             identity:(NSString *)identity
                 peer:(NSString *)peer {
    MFQQAvatarParameterAnalysis *analysis =
        MFQQAvatarParameterAnalyze(parameter, identity, peer);
    BOOL safeScalarTree = analysis.parameterDictionary &&
        !analysis.identityCoupled && !analysis.mutableObjectPresent &&
        !analysis.customObjectPresent && !analysis.overLimit;
    BOOL comparisonAvailable = self.firstParameter != nil &&
        [parameter isKindOfClass:NSDictionary.class];
    BOOL identityDistinctFromFirst = comparisonAvailable &&
        identity.length > 0 && self.firstIdentity.length > 0 &&
        ![identity isEqualToString:self.firstIdentity];
    BOOL sameObjectAsFirst = comparisonAvailable &&
        parameter == self.firstParameter;
    BOOL dictionaryEqual = comparisonAvailable &&
        [self.firstParameter isEqualToDictionary:parameter];
    BOOL keySetEqual = comparisonAvailable &&
        [[NSSet setWithArray:self.firstParameter.allKeys]
            isEqualToSet:[NSSet setWithArray:
                ((NSDictionary *)parameter).allKeys]];
    BOOL valueShapeEqual = comparisonAvailable &&
        [self.firstShape isEqualToString:analysis.shape];
    NSDictionary *copied = safeScalarTree ? [parameter copy] : nil;
    BOOL copyEqual = copied != nil &&
        [copied isEqualToDictionary:parameter];
    BOOL templateReady = safeScalarTree && comparisonAvailable &&
        identityDistinctFromFirst && dictionaryEqual && keySetEqual &&
        valueShapeEqual && copyEqual;
    if (self.firstParameter == nil && safeScalarTree && copied != nil) {
        self.firstParameter = parameter;
        self.firstIdentity = [identity copy];
        self.firstShape = [analysis.shape copy];
    }
    if (templateReady && !self.ready) {
        self.templateParameter = copied;
        self.ready = YES;
    }
    return @{
        @"parameterPresent": @(parameter != nil),
        @"parameterDictionary": @(analysis.parameterDictionary),
        @"parameterCount": @([parameter isKindOfClass:NSDictionary.class] ?
            [(NSDictionary *)parameter count] : 0),
        @"safeScalarTree": @(safeScalarTree),
        @"identityCoupled": @(analysis.identityCoupled),
        @"mutableObjectPresent": @(analysis.mutableObjectPresent),
        @"customObjectPresent": @(analysis.customObjectPresent),
        @"overLimit": @(analysis.overLimit),
        @"nodeCount": @(analysis.nodeCount),
        @"comparisonAvailable": @(comparisonAvailable),
        @"identityDistinctFromFirst": @(identityDistinctFromFirst),
        @"sameObjectAsFirst": @(sameObjectAsFirst),
        @"dictionaryEqual": @(dictionaryEqual),
        @"keySetEqual": @(keySetEqual),
        @"valueShapeEqual": @(valueShapeEqual),
        @"copyEqual": @(copyEqual),
        @"templateReady": @(self.ready || templateReady),
    };
}

- (NSDictionary *)copyTemplateIfReady {
    return self.ready ? [self.templateParameter copy] : nil;
}

- (NSString *)copyCanonicalJSONIfReady {
    if (!self.ready || self.templateParameter == nil ||
        ![NSJSONSerialization isValidJSONObject:self.templateParameter]) {
        return nil;
    }
    NSError *error = nil;
    NSData *data = [NSJSONSerialization
        dataWithJSONObject:self.templateParameter
                   options:NSJSONWritingSortedKeys
                     error:&error];
    if (data.length == 0 || error != nil) {
        return nil;
    }
    NSString *JSON = [[NSString alloc]
        initWithData:data encoding:NSUTF8StringEncoding];
    return JSON.length > 0 ? JSON : nil;
}

@end
