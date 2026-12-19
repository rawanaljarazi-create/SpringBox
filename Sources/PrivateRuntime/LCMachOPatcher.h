#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface LCMachOPatchResult : NSObject
@property (nonatomic, assign) BOOL success;
@property (nonatomic, assign) BOOL wasFat;
@property (nonatomic, copy) NSString *archName;
@property (nonatomic, assign) uint32_t originalFileType;
@property (nonatomic, assign) uint32_t patchedFileType;
@property (nonatomic, assign) BOOL pageZeroPatched;
@property (nonatomic, assign) NSInteger rpathsRewritten;
@property (nonatomic, assign) uint64_t entryOffset;
@property (nonatomic, assign) BOOL hasCodeSignature;
@property (nonatomic, copy) NSString *patchedPath;
@property (nonatomic, copy) NSArray<NSString *> *diagnostics;
@property (nonatomic, copy, nullable) NSString *errorMessage;
@end

@interface LCGuestLaunchResult : NSObject
@property (nonatomic, assign) BOOL dlopenSucceeded;
@property (nonatomic, strong, nullable) UIViewController *guestViewController;
@property (nonatomic, copy) NSArray<NSString *> *logs;
@property (nonatomic, copy, nullable) NSString *dlerrorMessage;
@end

/// LiveContainer-style Mach-O static patcher & in-process dlopen guest launcher.
@interface LCMachOPatcher : NSObject

/// Patches an arm64 Mach-O executable in place:
/// - Extracts arm64 slice if fat
/// - filetype: MH_EXECUTE -> MH_DYLIB
/// - flags: strips MH_PIE, adds MH_NO_REEXPORTED_DYLIBS
/// - __PAGEZERO: vmaddr = 0x100000000 - 0x4000, vmsize = 0x4000
/// - Rewrites @executable_path/ -> @loader_path/ in dylib/rpath load commands
+ (LCMachOPatchResult *)patchExecutableAtPath:(NSString *)path;

/// Attempts dlopen on a patched guest Mach-O and resolves its storyboard/root VC if available.
+ (LCGuestLaunchResult *)launchPatchedExecutableAtPath:(NSString *)executablePath
                                         appBundlePath:(NSString *)appBundlePath
                                         containerPath:(NSString *)containerPath;

@end

NS_ASSUME_NONNULL_END
