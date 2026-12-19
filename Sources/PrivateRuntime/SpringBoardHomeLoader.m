#import "SpringBoardHomeLoader.h"
#import "RealSpringBoardHost.h"
#import <dlfcn.h>
#import <objc/runtime.h>
#import <objc/message.h>

@implementation SBHHostedStage
- (instancetype)init {
    if ((self = [super init])) { _trace = @[]; }
    return self;
}
@end

static NSArray<NSString *> *SBHFrameworkPaths(void) {
    return @[
        @"/System/Library/PrivateFrameworks/SpringBoardHome.framework/SpringBoardHome",
        @"/System/Library/PrivateFrameworks/SpringBoardFoundation.framework/SpringBoardFoundation",
        @"/System/Library/PrivateFrameworks/SpringBoardUIServices.framework/SpringBoardUIServices",
        @"/System/Library/PrivateFrameworks/FrontBoard.framework/FrontBoard",
        @"/System/Library/PrivateFrameworks/FrontBoardServices.framework/FrontBoardServices",
        @"/System/Library/PrivateFrameworks/BoardServices.framework/BoardServices",
    ];
}

static NSMutableDictionary<NSString *, NSValue *> *SBHHandles(void) {
    static NSMutableDictionary *d;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ d = [NSMutableDictionary dictionary]; });
    return d;
}

static NSArray<NSString *> *SBHKeyClasses(void) {
    return @[@"SBIconView", @"SBIconListView", @"SBRootFolderView", @"SBHIconManager", @"SBHIconModel",
             @"SBLeafIcon", @"SBIcon", @"SBFloatingDockViewController", @"SBFloatingDockView",
             @"SBFloatingDockPlatterView", @"SBFolderBackgroundView", @"SBHomeScreenController", @"SBIconImageView"];
}

/// Safe NSClassFromString.
static Class SBHClass(NSString *name) {
    Class c = Nil;
    @try { c = NSClassFromString(name); } @catch (NSException *ex) { c = Nil; }
    return c;
}

static BOOL SBHResponds(id obj, SEL sel) {
    BOOL r = NO;
    @try { r = obj != nil && [obj respondsToSelector:sel]; } @catch (NSException *ex) { r = NO; }
    return r;
}

static void SBHLog(NSMutableArray<NSString *> *log, NSString *fmt, ...) NS_FORMAT_FUNCTION(2, 3);
static void SBHLog(NSMutableArray<NSString *> *log, NSString *fmt, ...) {
    va_list args;
    va_start(args, fmt);
    NSString *s = [[NSString alloc] initWithFormat:fmt arguments:args];
    va_end(args);
    [log addObject:s];
}

/// Type encoding of an instance/class method, or NULL.
static const char *SBHTypeEncoding(id target, SEL sel) {
    const char *enc = NULL;
    @try {
        NSMethodSignature *sig = [target methodSignatureForSelector:sel];
        if (sig) {
            Method m = class_isMetaClass(object_getClass(target))
                ? class_getClassMethod(target, sel)
                : class_getInstanceMethod(object_getClass(target), sel);
            if (m) enc = method_getTypeEncoding(m);
        }
    } @catch (NSException *ex) { enc = NULL; }
    return enc;
}

/// Argument type (skipping return + stack size) at index.
static NSString *SBHArgType(id target, SEL sel, NSUInteger index) {
    NSString *result = nil;
    @try {
        NSMethodSignature *sig = [target methodSignatureForSelector:sel];
        if (sig && index < sig.numberOfArguments) {
            const char *t = [sig getArgumentTypeAtIndex:index];
            if (t) result = [NSString stringWithUTF8String:t];
        }
    } @catch (NSException *ex) { result = nil; }
    return result;
}

@implementation SpringBoardHomeLoader

+ (NSArray<NSDictionary<NSString *, id> *> *)loadFrameworks {
    NSMutableArray *results = [NSMutableArray array];
    for (NSString *path in SBHFrameworkPaths()) {
        NSString *name = path.lastPathComponent;
        NSMutableDictionary *entry = [NSMutableDictionary dictionary];
        entry[@"name"] = name;
        entry[@"path"] = path;
        @try {
            void *h = [SBHHandles()[name] pointerValue];
            if (!h) {
                dlerror();
                h = dlopen(path.fileSystemRepresentation, RTLD_NOW);
                if (h) SBHHandles()[name] = [NSValue valueWithPointer:h];
            }
            if (h) {
                entry[@"loaded"] = @YES;
                Dl_info info;
                const char *img = NULL;
                if (dladdr(h, &info) && info.dli_fname) img = info.dli_fname;
                entry[@"status"] = @"loaded";
                entry[@"image"] = img ? [NSString stringWithUTF8String:img] : path;
                entry[@"error"] = @"";
            } else {
                const char *e = dlerror();
                entry[@"loaded"] = @NO;
                entry[@"status"] = @"failed";
                entry[@"image"] = @"";
                entry[@"error"] = e ? [NSString stringWithUTF8String:e] : @"unknown dlerror";
            }
        } @catch (NSException *ex) {
            entry[@"loaded"] = @NO;
            entry[@"status"] = @"exception";
            entry[@"image"] = @"";
            entry[@"error"] = [NSString stringWithFormat:@"%@: %@", ex.name, ex.reason ?: @""];
        }
        [results addObject:entry];
    }
    return results;
}

+ (NSArray<NSString *> *)springBoardHomeClassNames {
    [self loadFrameworks];
    NSMutableSet<NSString *> *names = [NSMutableSet set];
    @try {
        unsigned int count = 0;
        const char **list = objc_copyClassNamesForImage("/System/Library/PrivateFrameworks/SpringBoardHome.framework/SpringBoardHome", &count);
        if (list) {
            for (unsigned int i = 0; i < count; i++) {
                if (list[i]) [names addObject:[NSString stringWithUTF8String:list[i]]];
            }
            free(list);
        }
    } @catch (NSException *ex) { }

    if (names.count == 0) {
        @try {
            unsigned int count = 0;
            Class *all = objc_copyClassList(&count);
            if (all) {
                for (unsigned int i = 0; i < count; i++) {
                    Class c = all[i];
                    const char *img = class_getImageName(c);
                    const char *n = class_getName(c);
                    if (!n) continue;
                    NSString *name = [NSString stringWithUTF8String:n];
                    BOOL fromHome = img && strstr(img, "SpringBoardHome") != NULL;
                    BOOL sbPrefix = ([name hasPrefix:@"SBH"] || [name hasPrefix:@"SBIcon"] || [name hasPrefix:@"SBFolder"] ||
                                     [name hasPrefix:@"SBRoot"] || [name hasPrefix:@"SBFloatingDock"] || [name hasPrefix:@"SBDock"]);
                    if (fromHome || (img == NULL && sbPrefix) || sbPrefix) {
                        if (fromHome || sbPrefix) [names addObject:name];
                    }
                }
                free(all);
            }
        } @catch (NSException *ex) { }
    }
    return [[names allObjects] sortedArrayUsingSelector:@selector(localizedCaseInsensitiveCompare:)];
}

static NSArray<NSString *> *SBHMethods(Class c) {
    NSMutableArray *out = [NSMutableArray array];
    if (!c) return out;
    @try {
        unsigned int n = 0;
        Method *ms = class_copyMethodList(c, &n);
        if (ms) {
            for (unsigned int i = 0; i < n; i++) {
                const char *t = method_getTypeEncoding(ms[i]);
                [out addObject:[NSString stringWithFormat:@"- %@  %s", NSStringFromSelector(method_getName(ms[i])), t ?: ""]];
            }
            free(ms);
        }
        Class meta = object_getClass(c);
        n = 0;
        ms = class_copyMethodList(meta, &n);
        if (ms) {
            for (unsigned int i = 0; i < n; i++) {
                const char *t = method_getTypeEncoding(ms[i]);
                [out addObject:[NSString stringWithFormat:@"+ %@  %s", NSStringFromSelector(method_getName(ms[i])), t ?: ""]];
            }
            free(ms);
        }
    } @catch (NSException *ex) { }
    return [out sortedArrayUsingSelector:@selector(compare:)];
}

+ (NSDictionary<NSString *, NSArray<NSString *> *> *)inspectClassNamed:(NSString *)name {
    NSMutableArray *props = [NSMutableArray array];
    NSMutableArray *ivars = [NSMutableArray array];
    NSString *superName = @"";
    NSString *image = @"";
    Class c = SBHClass(name);
    if (c) {
        @try {
            Class s = class_getSuperclass(c);
            if (s) superName = [NSString stringWithUTF8String:class_getName(s)];
            const char *img = class_getImageName(c);
            if (img) image = [NSString stringWithUTF8String:img];
            unsigned int n = 0;
            objc_property_t *ps = class_copyPropertyList(c, &n);
            if (ps) {
                for (unsigned int i = 0; i < n; i++) {
                    const char *a = property_getAttributes(ps[i]);
                    [props addObject:[NSString stringWithFormat:@"%s  %s", property_getName(ps[i]), a ?: ""]];
                }
                free(ps);
            }
            n = 0;
            Ivar *iv = class_copyIvarList(c, &n);
            if (iv) {
                for (unsigned int i = 0; i < n; i++) {
                    const char *nm = ivar_getName(iv[i]);
                    const char *t = ivar_getTypeEncoding(iv[i]);
                    [ivars addObject:[NSString stringWithFormat:@"%s  %s", nm ?: "?", t ?: ""]];
                }
                free(iv);
            }
        } @catch (NSException *ex) { }
    }
    return @{
        @"found": @[c ? @"yes" : @"no"],
        @"superclass": @[superName],
        @"image": @[image],
        @"methods": SBHMethods(c),
        @"properties": [props sortedArrayUsingSelector:@selector(compare:)],
        @"ivars": ivars,
    };
}

+ (NSString *)fullReport {
    NSMutableString *r = [NSMutableString string];
    [r appendString:@"SpringBox — SpringBoardHome runtime report\n"];
    [r appendFormat:@"iOS %@\n\n== Frameworks (dlopen RTLD_NOW) ==\n", UIDevice.currentDevice.systemVersion];
    for (NSDictionary *e in [self loadFrameworks]) {
        [r appendFormat:@"%@: %@\n  path: %@\n", e[@"name"], e[@"status"], e[@"path"]];
        NSString *img = e[@"image"];
        if (img.length) [r appendFormat:@"  image: %@\n", img];
        NSString *err = e[@"error"];
        if (err.length) [r appendFormat:@"  dlerror: %@\n", err];
    }
    NSArray *classes = [self springBoardHomeClassNames];
    [r appendFormat:@"\n== SpringBoardHome classes: %lu ==\n%@\n", (unsigned long)classes.count, [classes componentsJoinedByString:@", "]];
    for (NSString *k in SBHKeyClasses()) {
        NSDictionary *d = [self inspectClassNamed:k];
        [r appendFormat:@"\n== %@ ==\n", k];
        if (![d[@"found"] containsObject:@"yes"]) { [r appendString:@"not found\n"]; continue; }
        [r appendFormat:@"superclass: %@\nimage: %@\n", [d[@"superclass"] firstObject], [d[@"image"] firstObject]];
        NSArray *m = d[@"methods"];
        [r appendFormat:@"methods (%lu):\n", (unsigned long)m.count];
        NSUInteger limit = MIN(m.count, (NSUInteger)80);
        for (NSUInteger i = 0; i < limit; i++) [r appendFormat:@"  %@\n", m[i]];
        if (m.count > limit) [r appendFormat:@"  … %lu more\n", (unsigned long)(m.count - limit)];
        [r appendFormat:@"properties: %@\n", [d[@"properties"] componentsJoinedByString:@", "]];
        [r appendFormat:@"ivars: %@\n", [d[@"ivars"] componentsJoinedByString:@", "]];
    }
    return r;
}

/// Try to allocate + init an object of class with a list of candidate initializers.
static id SBHTryInit(Class cls, NSArray<NSString *> *selectors, CGRect frame, NSMutableArray<NSString *> *log) {
    if (!cls) return nil;
    for (NSString *selName in selectors) {
        SEL sel = NSSelectorFromString(selName);
        id obj = nil;
        @try {
            id raw = [cls alloc];
            if (!raw) { SBHLog(log, @"  alloc %@ returned nil", NSStringFromClass(cls)); continue; }
            if (![selName isEqualToString:@"init"]) {
                if (!SBHResponds(raw, sel)) {
                    SBHLog(log, @"  %@ does not respond to %@", NSStringFromClass(cls), selName);
                    continue;
                }
            }
            if ([selName isEqualToString:@"init"]) {
                obj = [raw init];
            } else if ([selName isEqualToString:@"initWithFrame:"]) {
                NSString *t = SBHArgType(raw, sel, 2);
                if (![t hasPrefix:@"{"]) { SBHLog(log, @"  %@ arg type %@ not CGRect, skipped", selName, t); continue; }
                id (*fn)(id, SEL, CGRect) = (id (*)(id, SEL, CGRect))objc_msgSend;
                obj = fn(raw, sel, frame);
            } else {
                NSMethodSignature *sig = [raw methodSignatureForSelector:sel];
                if (!sig) { continue; }
                if (sig.numberOfArguments == 2) {
                    obj = ((id (*)(id, SEL))objc_msgSend)(raw, sel);
                } else if (sig.numberOfArguments == 3) {
                    NSString *t = SBHArgType(raw, sel, 2) ?: @"?";
                    if ([t hasPrefix:@"@"]) {
                        SBHLog(log, @"  %@ takes an object (%@); calling with nil", selName, t);
                        obj = ((id (*)(id, SEL, id))objc_msgSend)(raw, sel, nil);
                    } else if ([t hasPrefix:@"{"]) {
                        SBHLog(log, @"  %@ takes struct %@; skipped", selName, t);
                        continue;
                    } else {
                        SBHLog(log, @"  %@ takes scalar %@; calling with 0", selName, t);
                        obj = ((id (*)(id, SEL, NSInteger))objc_msgSend)(raw, sel, 0);
                    }
                } else {
                    SBHLog(log, @"  %@ has %lu args; skipped", selName, (unsigned long)sig.numberOfArguments);
                    continue;
                }
            }
            if (obj) {
                SBHLog(log, @"  ✔ %@ %@ succeeded → %@", NSStringFromClass(cls), selName, NSStringFromClass([obj class]));
                return obj;
            }
            SBHLog(log, @"  %@ %@ returned nil", NSStringFromClass(cls), selName);
        } @catch (NSException *ex) {
            SBHLog(log, @"  ✖ %@ %@ threw %@: %@", NSStringFromClass(cls), selName, ex.name, ex.reason ?: @"");
        }
    }
    return nil;
}

static UIView *SBHAsView(id obj, NSMutableArray<NSString *> *log) {
    if (!obj) return nil;
    @try {
        if ([obj isKindOfClass:[UIView class]]) return (UIView *)obj;
        if ([obj isKindOfClass:[UIViewController class]]) {
            UIView *v = ((UIViewController *)obj).view;
            SBHLog(log, @"  %@ is a view controller; using its view %@", NSStringFromClass([obj class]), v ? NSStringFromClass([v class]) : @"nil");
            return v;
        }
        SBHLog(log, @"  %@ is not a UIView", NSStringFromClass([obj class]));
    } @catch (NSException *ex) {
        SBHLog(log, @"  view extraction threw %@: %@", ex.name, ex.reason ?: @"");
    }
    return nil;
}

+ (SBHHostedStage *)buildHostedStageWithSize:(CGSize)size editing:(BOOL)editing {
    SBHHostedStage *stage = [SBHHostedStage new];
    NSMutableArray<NSString *> *log = [NSMutableArray array];
    CGFloat W = MAX(size.width, 200);
    UIView *container = [[UIView alloc] initWithFrame:CGRectMake(0, 0, W, MAX(size.height, 200))];
    container.backgroundColor = [UIColor clearColor];
    container.clipsToBounds = YES;
    CGFloat y = 8;
    NSInteger hosted = 0;

    for (NSDictionary *e in [self loadFrameworks]) {
        SBHLog(log, @"dlopen %@: %@%@", e[@"name"], e[@"status"], [e[@"error"] length] ? [NSString stringWithFormat:@" (%@)", e[@"error"]] : @"");
    }

    // 1. SBIconView
    @try {
        Class iconViewCls = SBHClass(@"SBIconView");
        SBHLog(log, @"SBIconView class: %@", iconViewCls ? @"found" : @"not found");
        if (iconViewCls) {
            CGRect f = CGRectMake(0, 0, 60, 60);
            id iconView = SBHTryInit(iconViewCls, @[@"initWithConfigurationOptions:", @"initWithContentType:", @"initWithFrame:", @"init"], f, log);
            UIView *v = SBHAsView(iconView, log);
            if (v) {
                // Try to give it an icon model object.
                @try {
                    Class leaf = SBHClass(@"SBLeafIcon") ?: SBHClass(@"SBIcon");
                    SEL setIcon = NSSelectorFromString(@"setIcon:");
                    if (leaf && SBHResponds(v, setIcon) && [SBHArgType(v, setIcon, 2) hasPrefix:@"@"]) {
                        id icon = SBHTryInit(leaf, @[@"init"], CGRectZero, log);
                        if (icon) {
                            ((void (*)(id, SEL, id))objc_msgSend)(v, setIcon, icon);
                            SBHLog(log, @"  setIcon: applied %@", NSStringFromClass([icon class]));
                        }
                    } else {
                        SBHLog(log, @"  setIcon: %@", SBHResponds(v, setIcon) ? @"present (icon class missing)" : @"not available");
                    }
                } @catch (NSException *ex) {
                    SBHLog(log, @"  setIcon: threw %@: %@", ex.name, ex.reason ?: @"");
                }
                @try {
                    SEL setEditing = NSSelectorFromString(@"setEditing:");
                    if (SBHResponds(v, setEditing)) {
                        ((void (*)(id, SEL, BOOL))objc_msgSend)(v, setEditing, editing);
                        SBHLog(log, @"  setEditing:%@ applied", editing ? @"YES" : @"NO");
                    } else {
                        SBHLog(log, @"  setEditing: not available");
                    }
                } @catch (NSException *ex) {
                    SBHLog(log, @"  setEditing: threw %@: %@", ex.name, ex.reason ?: @"");
                }
                @try {
                    SEL iv = NSSelectorFromString(@"iconImageView");
                    if (SBHResponds(v, iv)) {
                        id img = ((id (*)(id, SEL))objc_msgSend)(v, iv);
                        SBHLog(log, @"  iconImageView → %@", img ? NSStringFromClass([img class]) : @"nil");
                    } else {
                        SBHLog(log, @"  iconImageView not available");
                    }
                } @catch (NSException *ex) {
                    SBHLog(log, @"  iconImageView threw %@: %@", ex.name, ex.reason ?: @"");
                }
                @try {
                    if (CGRectIsEmpty(v.bounds)) v.frame = f;
                    v.frame = CGRectMake((W - v.bounds.size.width) / 2.0, y, v.bounds.size.width, v.bounds.size.height);
                    [container addSubview:v];
                    y += v.bounds.size.height + 12;
                    hosted++;
                    SBHLog(log, @"  hosted %@ frame %@", NSStringFromClass([v class]), NSStringFromCGRect(v.frame));
                } @catch (NSException *ex) {
                    SBHLog(log, @"  adding SBIconView threw %@: %@", ex.name, ex.reason ?: @"");
                }
            }
        }
    } @catch (NSException *ex) {
        SBHLog(log, @"SBIconView stage threw %@: %@", ex.name, ex.reason ?: @"");
    }

    // 2. Dock / folder backgrounds
    for (NSString *clsName in @[@"SBFloatingDockPlatterView", @"SBFloatingDockView", @"SBFolderBackgroundView"]) {
        @try {
            Class c = SBHClass(clsName);
            SBHLog(log, @"%@ class: %@", clsName, c ? @"found" : @"not found");
            if (!c) continue;
            if (!class_getInstanceMethod(c, @selector(init)) && ![c isSubclassOfClass:[UIView class]] && ![c isSubclassOfClass:[UIViewController class]]) {
                SBHLog(log, @"  %@ is not a view class; skipped", clsName);
                continue;
            }
            CGRect f = CGRectMake(0, 0, W - 28, 96);
            id obj = SBHTryInit(c, @[@"initWithFrame:", @"init"], f, log);
            UIView *v = SBHAsView(obj, log);
            if (!v) continue;
            v.frame = CGRectMake(14, y, W - 28, 96);
            v.backgroundColor = [UIColor clearColor];
            v.opaque = NO;
            v.layer.cornerRadius = 34;
            v.layer.cornerCurve = kCACornerCurveContinuous;
            v.layer.borderWidth = 0.8;
            v.layer.borderColor = [[UIColor whiteColor] colorWithAlphaComponent:0.24].CGColor;
            v.clipsToBounds = YES;
            SEL setUsesGlass = NSSelectorFromString(@"setUsesGlass:");
            if (SBHResponds(v, setUsesGlass)) {
                ((void (*)(id, SEL, BOOL))objc_msgSend)(v, setUsesGlass, YES);
                SBHLog(log, @"  setUsesGlass:YES applied");
            }
            UIBlurEffect *blur = [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemUltraThinMaterialDark];
            UIVisualEffectView *blurV = [[UIVisualEffectView alloc] initWithEffect:blur];
            blurV.frame = v.bounds;
            blurV.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
            [v insertSubview:blurV atIndex:0];
            [container addSubview:v];
            y += 108;
            hosted++;
            SBHLog(log, @"  hosted %@ frame %@", NSStringFromClass([v class]), NSStringFromCGRect(v.frame));
        } @catch (NSException *ex) {
            SBHLog(log, @"%@ stage threw %@: %@", clsName, ex.name, ex.reason ?: @"");
        }
    }

    SBHLog(log, @"Hosted %ld real view(s).", (long)hosted);
    CGRect cf = container.frame;
    cf.size.height = MAX(y, 60);
    container.frame = cf;
    stage.stageView = container;
    stage.trace = log;
    return stage;
}

@end
