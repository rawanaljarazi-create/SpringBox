#import "LCMachOPatcher.h"
#import <mach-o/loader.h>
#import <mach-o/fat.h>
#import <dlfcn.h>
#import <libkern/OSByteOrder.h>

@implementation LCMachOPatchResult
@end

@implementation LCGuestLaunchResult
@end

@implementation LCMachOPatcher

+ (LCMachOPatchResult *)patchExecutableAtPath:(NSString *)path {
    LCMachOPatchResult *res = [LCMachOPatchResult new];
    res.patchedPath = path;
    NSMutableArray<NSString *> *diag = [NSMutableArray array];

    NSError *readErr = nil;
    NSData *raw = [NSData dataWithContentsOfFile:path options:0 error:&readErr];
    if (!raw || raw.length < sizeof(struct mach_header_64)) {
        res.success = NO;
        res.errorMessage = readErr.localizedDescription ?: @"File too small or unreadable.";
        [diag addObject:[NSString stringWithFormat:@"Error: %@", res.errorMessage]];
        res.diagnostics = diag;
        return res;
    }

    NSMutableData *sliceData = nil;
    uint32_t magic = *(const uint32_t *)raw.bytes;

    // 1. Handle FAT universal binary -> extract arm64 slice
    if (magic == FAT_MAGIC || magic == FAT_CIGAM) {
        res.wasFat = YES;
        const struct fat_header *fh = (const struct fat_header *)raw.bytes;
        uint32_t nfat = OSSwapBigToHostInt32(fh->nfat_arch);
        [diag addObject:[NSString stringWithFormat:@"Detected FAT Mach-O with %u slice(s)", nfat]];

        const struct fat_arch *archs = (const struct fat_arch *)((const uint8_t *)raw.bytes + sizeof(struct fat_header));
        for (uint32_t i = 0; i < nfat; i++) {
            if ((const uint8_t *)(archs + i + 1) > (const uint8_t *)raw.bytes + raw.length) break;
            cpu_type_t cputype = (cpu_type_t)OSSwapBigToHostInt32((uint32_t)archs[i].cputype);
            uint32_t offset = OSSwapBigToHostInt32(archs[i].offset);
            uint32_t size = OSSwapBigToHostInt32(archs[i].size);
            if (cputype == CPU_TYPE_ARM64 && (uint64_t)offset + (uint64_t)size <= raw.length) {
                sliceData = [[raw subdataWithRange:NSMakeRange(offset, size)] mutableCopy];
                [diag addObject:[NSString stringWithFormat:@"Extracted arm64 slice (offset=0x%x, size=%u bytes)", offset, size]];
                break;
            }
        }
        if (!sliceData) {
            res.success = NO;
            res.errorMessage = @"No arm64 slice found inside FAT binary.";
            [diag addObject:res.errorMessage];
            res.diagnostics = diag;
            return res;
        }
    } else if (magic == MH_MAGIC_64) {
        sliceData = [raw mutableCopy];
        [diag addObject:[NSString stringWithFormat:@"Detected thin 64-bit Mach-O (%lu bytes)", (unsigned long)raw.length]];
    } else {
        res.success = NO;
        res.errorMessage = [NSString stringWithFormat:@"Unsupported Mach-O magic: 0x%08x", magic];
        [diag addObject:res.errorMessage];
        res.diagnostics = diag;
        return res;
    }

    uint8_t *bytes = (uint8_t *)sliceData.mutableBytes;
    size_t len = sliceData.length;
    struct mach_header_64 *hdr = (struct mach_header_64 *)bytes;

    if (hdr->magic != MH_MAGIC_64 || hdr->cputype != CPU_TYPE_ARM64) {
        res.success = NO;
        res.errorMessage = @"Slice is not 64-bit ARM64 Mach-O.";
        [diag addObject:res.errorMessage];
        res.diagnostics = diag;
        return res;
    }

    res.archName = ((hdr->cpusubtype & ~CPU_SUBTYPE_MASK) == CPU_SUBTYPE_ARM64E) ? @"arm64e" : @"arm64";
    res.originalFileType = hdr->filetype;

    // 2. Patch MH_EXECUTE -> MH_DYLIB, strip MH_PIE, add MH_NO_REEXPORTED_DYLIBS
    if (hdr->filetype == MH_EXECUTE) {
        hdr->filetype = MH_DYLIB;
        [diag addObject:@"Patched mach_header_64.filetype: MH_EXECUTE (2) -> MH_DYLIB (6)"];
    } else {
        [diag addObject:[NSString stringWithFormat:@"Original filetype=%u (already non-MH_EXECUTE)", hdr->filetype]];
    }
    res.patchedFileType = hdr->filetype;

    uint32_t oldFlags = hdr->flags;
    hdr->flags &= ~MH_PIE;
    hdr->flags |= MH_NO_REEXPORTED_DYLIBS;
    [diag addObject:[NSString stringWithFormat:@"Patched flags: 0x%08x -> 0x%08x (-MH_PIE +MH_NO_REEXPORTED_DYLIBS)", oldFlags, hdr->flags]];

    // 3. Walk load commands
    size_t offset = sizeof(struct mach_header_64);
    NSInteger rpaths = 0;

    for (uint32_t i = 0; i < hdr->ncmds; i++) {
        if (offset + sizeof(struct load_command) > len) break;
        struct load_command *lc = (struct load_command *)(bytes + offset);
        if (lc->cmdsize < sizeof(struct load_command) || offset + lc->cmdsize > len) break;

        if (lc->cmd == LC_SEGMENT_64 && lc->cmdsize >= sizeof(struct segment_command_64)) {
            struct segment_command_64 *seg = (struct segment_command_64 *)lc;
            if (strncmp(seg->segname, "__PAGEZERO", 16) == 0) {
                uint64_t oldAddr = seg->vmaddr;
                uint64_t oldSize = seg->vmsize;
                seg->vmaddr = 0x100000000ULL - 0x4000ULL;
                seg->vmsize = 0x4000ULL;
                res.pageZeroPatched = YES;
                [diag addObject:[NSString stringWithFormat:@"Shrunk __PAGEZERO: vmaddr 0x%llx->0x%llx, vmsize 0x%llx->0x4000", oldAddr, seg->vmaddr, oldSize]];
            }
        } else if (lc->cmd == LC_MAIN && lc->cmdsize >= sizeof(struct entry_point_command)) {
            struct entry_point_command *ep = (struct entry_point_command *)lc;
            res.entryOffset = ep->entryoff;
            [diag addObject:[NSString stringWithFormat:@"Found LC_MAIN entryoff=0x%llx", ep->entryoff]];
        } else if (lc->cmd == LC_CODE_SIGNATURE) {
            res.hasCodeSignature = YES;
            [diag addObject:@"Detected LC_CODE_SIGNATURE (note: jailed iOS requires ad-hoc/valid signing or JIT for dlopen)"];
        } else if (lc->cmd == LC_LOAD_DYLIB || lc->cmd == LC_LOAD_WEAK_DYLIB || lc->cmd == LC_REEXPORT_DYLIB || lc->cmd == LC_RPATH) {
            uint32_t strOffset = 0;
            if (lc->cmd == LC_RPATH && lc->cmdsize >= sizeof(struct rpath_command)) {
                strOffset = ((struct rpath_command *)lc)->path.offset;
            } else if (lc->cmdsize >= sizeof(struct dylib_command)) {
                strOffset = ((struct dylib_command *)lc)->dylib.name.offset;
            }
            if (strOffset > 0 && strOffset < lc->cmdsize) {
                char *strPtr = (char *)(bytes + offset + strOffset);
                size_t maxStrLen = lc->cmdsize - strOffset;
                const char *prefix = "@executable_path/";
                const char *replacement = "@loader_path/";
                size_t pLen = strlen(prefix);
                size_t rLen = strlen(replacement);
                if (maxStrLen > pLen && strncmp(strPtr, prefix, pLen) == 0) {
                    size_t tailLen = strnlen(strPtr + pLen, maxStrLen - pLen);
                    memmove(strPtr + rLen, strPtr + pLen, tailLen);
                    memcpy(strPtr, replacement, rLen);
                    // Zero-pad remaining bytes
                    memset(strPtr + rLen + tailLen, 0, pLen - rLen);
                    rpaths++;
                }
            }
        }

        offset += lc->cmdsize;
    }

    res.rpathsRewritten = rpaths;
    if (rpaths > 0) {
        [diag addObject:[NSString stringWithFormat:@"Rewrote %ld @executable_path/ -> @loader_path/ load command(s)", (long)rpaths]];
    }

    NSError *writeErr = nil;
    if (![sliceData writeToFile:path options:NSDataWritingAtomic error:&writeErr]) {
        res.success = NO;
        res.errorMessage = writeErr.localizedDescription ?: @"Failed to write patched Mach-O.";
        [diag addObject:[NSString stringWithFormat:@"Write error: %@", res.errorMessage]];
    } else {
        res.success = YES;
        [diag addObject:@"✔ LiveContainer-style Mach-O static patch written to disk."];
    }

    res.diagnostics = diag;
    return res;
}

+ (LCGuestLaunchResult *)launchPatchedExecutableAtPath:(NSString *)executablePath
                                         appBundlePath:(NSString *)appBundlePath
                                         containerPath:(NSString *)containerPath {
    LCGuestLaunchResult *res = [LCGuestLaunchResult new];
    NSMutableArray<NSString *> *logs = [NSMutableArray array];

    [logs addObject:[NSString stringWithFormat:@"Guest container HOME: %@", containerPath]];
    [logs addObject:[NSString stringWithFormat:@"Guest bundle: %@", appBundlePath]];
    [logs addObject:[NSString stringWithFormat:@"Calling dlopen(%@, RTLD_NOW | RTLD_GLOBAL)...", executablePath.lastPathComponent]];

    @try {
        setenv("HOME", containerPath.fileSystemRepresentation, 1);
        setenv("CFFIXED_USER_HOME", containerPath.fileSystemRepresentation, 1);

        dlerror(); // clear previous error
        void *handle = dlopen(executablePath.fileSystemRepresentation, RTLD_NOW | RTLD_GLOBAL);
        if (!handle) {
            const char *err = dlerror();
            NSString *errStr = err ? [NSString stringWithUTF8String:err] : @"Unknown dlopen error";
            res.dlopenSucceeded = NO;
            res.dlerrorMessage = errStr;
            [logs addObject:[NSString stringWithFormat:@"✘ dlopen failed: %@", errStr]];
            [logs addObject:@"Tip: On jailed iOS, guest binaries must be signed with your sideloading certificate/team ID or launched with JIT enabled."];
        } else {
            res.dlopenSucceeded = YES;
            [logs addObject:[NSString stringWithFormat:@"✔ dlopen succeeded! handle=%p", handle]];

            NSBundle *guestBundle = [NSBundle bundleWithPath:appBundlePath];
            NSDictionary *info = guestBundle.infoDictionary ?: @{};
            NSString *storyboardName = info[@"UIMainStoryboardFile"];
            if (storyboardName.length > 0 && guestBundle) {
                @try {
                    UIStoryboard *sb = [UIStoryboard storyboardWithName:storyboardName bundle:guestBundle];
                    UIViewController *vc = [sb instantiateInitialViewController];
                    if (vc) {
                        res.guestViewController = vc;
                        [logs addObject:[NSString stringWithFormat:@"✔ Instantiated initial VC from storyboard '%@': %@", storyboardName, NSStringFromClass([vc class])]];
                    }
                } @catch (NSException *sbEx) {
                    [logs addObject:[NSString stringWithFormat:@"Storyboard '%@' init threw: %@", storyboardName, sbEx.reason ?: sbEx.name]];
                }
            } else {
                [logs addObject:@"No UIMainStoryboardFile in Info.plist; binary loaded into process address space."];
            }
        }
    } @catch (NSException *ex) {
        res.dlopenSucceeded = NO;
        res.dlerrorMessage = ex.reason ?: ex.name;
        [logs addObject:[NSString stringWithFormat:@"Exception: %@ — %@", ex.name, ex.reason ?: @""]];
    }

    res.logs = logs;
    return res;
}

@end
