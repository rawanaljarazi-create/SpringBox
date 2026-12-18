#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/// Result of one hosted real Apple view attempt.
@interface SBHHostedStage : NSObject
@property (nonatomic, strong, nullable) UIView *stageView;
@property (nonatomic, copy) NSArray<NSString *> *trace;
@end

/// Runtime bridge that probes Apple's private SpringBoard frameworks via dlopen /
/// the Objective-C runtime. Every private call is guarded so a missing framework,
/// class, or selector on a given iOS version is reported instead of crashing.
@interface SpringBoardHomeLoader : NSObject

/// dlopen each private framework with RTLD_NOW. Keys: name, path, loaded (NSNumber), status, error.
+ (NSArray<NSDictionary<NSString *, id> *> *)loadFrameworks;

/// Live classes from the SpringBoardHome image (fallback: SB/SBH-prefixed classes).
+ (NSArray<NSString *> *)springBoardHomeClassNames;

/// Methods, properties and ivars of a class (and its metaclass methods).
+ (NSDictionary<NSString *, NSArray<NSString *> *> *)inspectClassNamed:(NSString *)name;

/// Framework load results + details of the key SpringBoard home classes.
+ (NSString *)fullReport;

/// Try to instantiate real SpringBoardHome views inside a sandboxed container.
+ (SBHHostedStage *)buildHostedStageWithSize:(CGSize)size editing:(BOOL)editing;

@end

NS_ASSUME_NONNULL_END
