#import "RealSpringBoardHost.h"
#import "SpringBoardHomeLoader.h"
#import <objc/runtime.h>
#import <objc/message.h>
#import <QuartzCore/QuartzCore.h>

// Exact struct layout verified from iOS 27.0.1 SpringBoardHome dump:
// {SBIconImageInfo={CGSize=dd}dd}
typedef struct SBBoxIconImageInfo {
    CGSize size;
    CGFloat scale;
    CGFloat continuousCornerRadius;
} SBBoxIconImageInfo;

@implementation SBBoxLeafIconDataSource

- (NSUInteger)priorityForIcon:(id)icon {
    return 1;
}

- (NSString *)uniqueIdentifier {
    return self.leafIdentifier ?: self.bundleIdentifier ?: @"com.springbox.icon";
}

- (NSString *)icon:(id)icon displayNameForLocation:(id)location {
    return self.displayName ?: @"";
}

- (UIImage *)icon:(id)icon defaultImageWithInfo:(SBBoxIconImageInfo)info {
    return self.iconImage;
}

- (UIImage *)icon:(id)icon imageWithInfo:(SBBoxIconImageInfo)info {
    return self.iconImage;
}

- (UIImage *)icon:(id)icon unmaskedImageWithInfo:(SBBoxIconImageInfo)info {
    return self.iconImage;
}

- (UIImage *)icon:(id)icon generateImageWithInfo:(SBBoxIconImageInfo)info {
    return self.iconImage;
}

- (UIImage *)icon:(id)icon imageWithInfo:(SBBoxIconImageInfo)info traitCollection:(UITraitCollection *)tc options:(NSUInteger)options {
    return self.iconImage;
}

- (BOOL)iconAllowsLaunch:(id)icon {
    return YES;
}

- (BOOL)iconSupportsUninstall:(id)icon {
    return self.allowsUninstall;
}

- (id)badgeNumberOrStringForIcon:(id)icon {
    return self.badgeNumberOrString;
}

- (id)icon:(id)icon badgeNumberOrStringForLocation:(id)location {
    return self.badgeNumberOrString;
}

- (NSInteger)icon:(id)icon accessoryTypeForLocation:(id)location {
    return self.badgeNumberOrString ? 1 : 0;
}

@end

// Associated gesture & state holder for each hosted SBIconView container
@interface SBBoxIconContainerState : NSObject
@property (nonatomic, strong, nullable) UIView *sbIconView;
@property (nonatomic, strong, nullable) id sbLeafIcon;
@property (nonatomic, strong, nullable) SBBoxLeafIconDataSource *dataSource;
@property (nonatomic, strong, nullable) UIImageView *fallbackImageView;
@property (nonatomic, strong, nullable) UILabel *labelView;
@property (nonatomic, strong, nullable) UILabel *badgeView;
@property (nonatomic, strong, nullable) UIButton *hideButton;
@property (nonatomic, copy, nullable) dispatch_block_t onTap;
@property (nonatomic, copy, nullable) dispatch_block_t onLongPress;
@property (nonatomic, copy, nullable) dispatch_block_t onHide;
@property (nonatomic, assign) BOOL editing;
@end

@implementation SBBoxIconContainerState

- (void)handleTap:(UITapGestureRecognizer *)gr {
    if (gr.state == UIGestureRecognizerStateEnded) {
        if (self.onTap) self.onTap();
    }
}

- (void)handleLongPress:(UILongPressGestureRecognizer *)gr {
    if (gr.state == UIGestureRecognizerStateBegan) {
        UIImpactFeedbackGenerator *gen = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium];
        [gen impactOccurred];
        if (self.onLongPress) self.onLongPress();
    }
}

- (void)handleHideTapped:(UIButton *)sender {
    if (self.onHide) self.onHide();
}

@end

static const void *kSBBoxIconStateKey = &kSBBoxIconStateKey;
static const NSInteger kSBBoxGlassBackdropTag = 770127;
static const NSInteger kSBBoxGlassTintTag = 770128;

/// SBIconView installs its own tap / long-press / context-menu interactions that expect a live
/// SBIconController. Inside the sandbox they recognise the touch and cancel ancestor recognizers,
/// so hosted icons never delivered taps. Disable interaction on SBIconView and every subview so it
/// only renders; SwiftUI owns tap, press-down and long-press.
static void SBBoxDisableInteractionRecursively(UIView *view) {
    if (!view) return;
    view.userInteractionEnabled = NO;
    for (UIGestureRecognizer *gr in [view.gestureRecognizers copy]) {
        gr.enabled = NO;
    }
    for (UIView *sub in view.subviews) {
        SBBoxDisableInteractionRecursively(sub);
    }
}

@implementation RealSpringBoardHost

+ (BOOL)ensureFrameworksLoaded {
    static BOOL loaded = NO;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        [SpringBoardHomeLoader loadFrameworks];
        loaded = (NSClassFromString(@"SBIconView") != nil);
    });
    return loaded;
}

+ (NSString *)runtimeSummary {
    BOOL live = [self ensureFrameworksLoaded];
    BOOL hasIcon = (NSClassFromString(@"SBIconView") != nil);
    BOOL hasDock = (NSClassFromString(@"SBFloatingDockPlatterView") != nil);
    if (live && hasIcon && hasDock) {
        return @"SpringBoardHome.framework LIVE (SBIconView + SBFloatingDockPlatterView)";
    } else if (hasIcon) {
        return @"SpringBoardHome.framework LIVE (SBIconView)";
    }
    return @"Fallback SwiftUI host (SpringBoardHome unavailable)";
}

+ (void)applyWiggle:(BOOL)editing toLayer:(CALayer *)layer seed:(NSUInteger)seed {
    if (!layer) return;
    if (!editing) {
        [layer removeAnimationForKey:@"sbh_wiggle_rot"];
        [layer removeAnimationForKey:@"sbh_wiggle_pos"];
        return;
    }
    if ([layer animationForKey:@"sbh_wiggle_rot"]) return;

    CGFloat dir = (seed % 2 == 0) ? 1.0 : -1.0;
    CAKeyframeAnimation *rot = [CAKeyframeAnimation animationWithKeyPath:@"transform.rotation.z"];
    rot.values = @[@(-0.042 * dir), @(0.042 * dir), @(-0.042 * dir)];
    rot.duration = 0.26 + ((seed % 5) * 0.012);
    rot.repeatCount = HUGE_VALF;
    rot.removedOnCompletion = NO;
    [layer addAnimation:rot forKey:@"sbh_wiggle_rot"];

    CAKeyframeAnimation *pos = [CAKeyframeAnimation animationWithKeyPath:@"transform.translation.y"];
    pos.values = @[@(-0.8), @(0.8), @(-0.8)];
    pos.duration = 0.22 + ((seed % 3) * 0.015);
    pos.repeatCount = HUGE_VALF;
    pos.removedOnCompletion = NO;
    [layer addAnimation:pos forKey:@"sbh_wiggle_pos"];
}

+ (UIView *)makeHostedIconViewWithLeafId:(NSString *)leafId
                                bundleId:(NSString *)bundleId
                             displayName:(NSString *)displayName
                                   image:(UIImage *)image
                                iconSize:(CGFloat)iconSize
                            cornerRadius:(CGFloat)cornerRadius
                               showLabel:(BOOL)showLabel
                                 editing:(BOOL)editing
                               badgeText:(nullable NSString *)badgeText
                              badgeColor:(nullable UIColor *)badgeColor
                                   onTap:(dispatch_block_t)onTap
                             onLongPress:(dispatch_block_t)onLongPress
                                  onHide:(nullable dispatch_block_t)onHide {
    [self ensureFrameworksLoaded];

    CGFloat totalHeight = showLabel ? (iconSize + 20.0) : iconSize;
    CGFloat totalWidth = MAX(iconSize + 14.0, 68.0);
    UIView *container = [[UIView alloc] initWithFrame:CGRectMake(0, 0, totalWidth, totalHeight)];
    container.backgroundColor = [UIColor clearColor];
    container.clipsToBounds = NO;
    container.userInteractionEnabled = NO;

    SBBoxIconContainerState *state = [SBBoxIconContainerState new];
    state.onTap = onTap;
    state.onLongPress = onLongPress;
    state.onHide = onHide;
    state.editing = editing;
    objc_setAssociatedObject(container, kSBBoxIconStateKey, state, OBJC_ASSOCIATION_RETAIN_NONATOMIC);

    SBBoxLeafIconDataSource *ds = [SBBoxLeafIconDataSource new];
    ds.leafIdentifier = leafId;
    ds.bundleIdentifier = bundleId;
    ds.displayName = displayName;
    ds.iconImage = image;
    ds.badgeNumberOrString = badgeText;
    ds.allowsUninstall = (onHide != nil);
    state.dataSource = ds;

    UIView *hostedSBIcon = nil;
    @try {
        Class iconViewCls = NSClassFromString(@"SBIconView");
        if (iconViewCls) {
            SEL initOpts = NSSelectorFromString(@"initWithConfigurationOptions:");
            if ([iconViewCls instancesRespondToSelector:initOpts]) {
                id raw = [iconViewCls alloc];
                raw = ((id (*)(id, SEL, NSUInteger))objc_msgSend)(raw, initOpts, 0);
                if ([raw isKindOfClass:[UIView class]]) {
                    hostedSBIcon = (UIView *)raw;
                }
            }
            if (!hostedSBIcon) {
                id raw = [[iconViewCls alloc] initWithFrame:CGRectMake(0, 0, iconSize, iconSize)];
                if ([raw isKindOfClass:[UIView class]]) {
                    hostedSBIcon = (UIView *)raw;
                }
            }
        }

        if (hostedSBIcon) {
            state.sbIconView = hostedSBIcon;
            hostedSBIcon.backgroundColor = [UIColor clearColor];

            // Create real SBLeafIcon with leafIdentifier + applicationBundleID
            Class leafCls = NSClassFromString(@"SBLeafIcon");
            id leafIcon = nil;
            if (leafCls) {
                SEL initLeaf = NSSelectorFromString(@"initWithLeafIdentifier:applicationBundleID:");
                if ([leafCls instancesRespondToSelector:initLeaf]) {
                    leafIcon = ((id (*)(id, SEL, id, id))objc_msgSend)([leafCls alloc], initLeaf, leafId, bundleId);
                } else {
                    leafIcon = [[leafCls alloc] init];
                }
                if (leafIcon) {
                    SEL addDS = NSSelectorFromString(@"addIconDataSource:");
                    if ([leafIcon respondsToSelector:addDS]) {
                        ((void (*)(id, SEL, id))objc_msgSend)(leafIcon, addDS, ds);
                    }
                    state.sbLeafIcon = leafIcon;
                }
            }

            // Configure SBIconView exact iOS 27.0.1 properties
            SBBoxIconImageInfo info;
            info.size = CGSizeMake(iconSize, iconSize);
            info.scale = [UIScreen mainScreen].scale;
            info.continuousCornerRadius = cornerRadius;

            SEL setInfo = NSSelectorFromString(@"setIconImageInfo:");
            if ([hostedSBIcon respondsToSelector:setInfo]) {
                ((void (*)(id, SEL, SBBoxIconImageInfo))objc_msgSend)(hostedSBIcon, setInfo, info);
            }
            SEL setFlat = NSSelectorFromString(@"setPrefersFlatImageLayers:");
            if ([hostedSBIcon respondsToSelector:setFlat]) {
                ((void (*)(id, SEL, BOOL))objc_msgSend)(hostedSBIcon, setFlat, YES);
            }
            SEL setAllowsLabel = NSSelectorFromString(@"setAllowsLabelArea:");
            if ([hostedSBIcon respondsToSelector:setAllowsLabel]) {
                ((void (*)(id, SEL, BOOL))objc_msgSend)(hostedSBIcon, setAllowsLabel, NO);
            }
            SEL setLabelHidden = NSSelectorFromString(@"setLabelHidden:");
            if ([hostedSBIcon respondsToSelector:setLabelHidden]) {
                ((void (*)(id, SEL, BOOL))objc_msgSend)(hostedSBIcon, setLabelHidden, YES);
            }
            SEL setAllowsAccessory = NSSelectorFromString(@"setAllowsAccessoryView:");
            if ([hostedSBIcon respondsToSelector:setAllowsAccessory]) {
                ((void (*)(id, SEL, BOOL))objc_msgSend)(hostedSBIcon, setAllowsAccessory, NO);
            }
            SEL setAllowsEditAnim = NSSelectorFromString(@"setAllowsEditingAnimation:");
            if ([hostedSBIcon respondsToSelector:setAllowsEditAnim]) {
                ((void (*)(id, SEL, BOOL))objc_msgSend)(hostedSBIcon, setAllowsEditAnim, YES);
            }
            SEL setOverrideImage = NSSelectorFromString(@"setOverrideImage:");
            if ([hostedSBIcon respondsToSelector:setOverrideImage] && image) {
                ((void (*)(id, SEL, id))objc_msgSend)(hostedSBIcon, setOverrideImage, image);
            }
            SEL setIconSel = NSSelectorFromString(@"setIcon:");
            if (leafIcon && [hostedSBIcon respondsToSelector:setIconSel]) {
                ((void (*)(id, SEL, id))objc_msgSend)(hostedSBIcon, setIconSel, leafIcon);
            }
            SEL setOverrideBadge = NSSelectorFromString(@"setOverrideBadgeNumberOrString:");
            if ([hostedSBIcon respondsToSelector:setOverrideBadge]) {
                ((void (*)(id, SEL, id))objc_msgSend)(hostedSBIcon, setOverrideBadge, badgeText);
            }

            // Ensure SBIconImageView displays our rendered icon cleanly
            SEL ivSel = NSSelectorFromString(@"iconImageView");
            if ([hostedSBIcon respondsToSelector:ivSel]) {
                UIView *imgView = ((id (*)(id, SEL))objc_msgSend)(hostedSBIcon, ivSel);
                if ([imgView isKindOfClass:[UIView class]]) {
                    if ([imgView respondsToSelector:setInfo]) {
                        ((void (*)(id, SEL, SBBoxIconImageInfo))objc_msgSend)(imgView, setInfo, info);
                    }
                    SEL setDisp = NSSelectorFromString(@"setDisplayedImage:");
                    if ([imgView respondsToSelector:setDisp] && image) {
                        ((void (*)(id, SEL, id))objc_msgSend)(imgView, setDisp, image);
                    }
                    imgView.layer.cornerRadius = cornerRadius;
                    imgView.layer.cornerCurve = kCACornerCurveContinuous;
                    imgView.clipsToBounds = YES;
                }
            }

            hostedSBIcon.frame = CGRectMake((totalWidth - iconSize) / 2.0, 0, iconSize, iconSize);
            hostedSBIcon.layer.cornerRadius = cornerRadius;
            hostedSBIcon.layer.cornerCurve = kCACornerCurveContinuous;
            hostedSBIcon.clipsToBounds = YES;
            [container addSubview:hostedSBIcon];

            // Overlay crisp artwork inside SBIconView's bounds if IconServices rendered the placeholder grid
            UIImageView *artOverlay = [[UIImageView alloc] initWithFrame:hostedSBIcon.bounds];
            artOverlay.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
            artOverlay.contentMode = UIViewContentModeScaleAspectFill;
            artOverlay.image = image;
            artOverlay.layer.cornerRadius = cornerRadius;
            artOverlay.layer.cornerCurve = kCACornerCurveContinuous;
            artOverlay.clipsToBounds = YES;
            artOverlay.userInteractionEnabled = NO;
            [hostedSBIcon addSubview:artOverlay];
            state.fallbackImageView = artOverlay;
            SBBoxDisableInteractionRecursively(hostedSBIcon);
        }
    } @catch (NSException *ex) {
        hostedSBIcon = nil;
    }

    if (!hostedSBIcon) {
        // Fallback if SpringBoardHome is not available (e.g. simulator)
        UIImageView *iv = [[UIImageView alloc] initWithFrame:CGRectMake((totalWidth - iconSize) / 2.0, 0, iconSize, iconSize)];
        iv.image = image;
        iv.contentMode = UIViewContentModeScaleAspectFill;
        iv.layer.cornerRadius = cornerRadius;
        iv.layer.cornerCurve = kCACornerCurveContinuous;
        iv.clipsToBounds = YES;
        [container addSubview:iv];
        state.fallbackImageView = iv;
    }

    // Native-styled SpringBoard label
    UILabel *label = [[UILabel alloc] initWithFrame:CGRectMake(0, iconSize + 5.0, totalWidth, 15.0)];
    label.font = [UIFont systemFontOfSize:11.5 weight:UIFontWeightMedium];
    label.textColor = [UIColor whiteColor];
    label.textAlignment = NSTextAlignmentCenter;
    label.lineBreakMode = NSLineBreakByTruncatingTail;
    label.shadowColor = [[UIColor blackColor] colorWithAlphaComponent:0.55];
    label.shadowOffset = CGSizeMake(0, 1);
    label.text = displayName;
    label.hidden = !showLabel;
    [container addSubview:label];
    state.labelView = label;

    // ColorBadges-aware badge pill
    UILabel *badge = [[UILabel alloc] initWithFrame:CGRectZero];
    badge.font = [UIFont systemFontOfSize:12.0 weight:UIFontWeightBold];
    badge.textColor = [UIColor whiteColor];
    badge.textAlignment = NSTextAlignmentCenter;
    badge.layer.cornerRadius = 11.0;
    badge.clipsToBounds = YES;
    badge.userInteractionEnabled = NO;
    [container addSubview:badge];
    state.badgeView = badge;

    // Wiggle "-" hide button
    UIButton *hideBtn = [UIButton buttonWithType:UIButtonTypeCustom];
    hideBtn.frame = CGRectMake((totalWidth - iconSize) / 2.0 - 6.0, -6.0, 22.0, 22.0);
    hideBtn.backgroundColor = [[UIColor whiteColor] colorWithAlphaComponent:0.88];
    hideBtn.layer.cornerRadius = 11.0;
    [hideBtn setTitle:@"−" forState:UIControlStateNormal];
    [hideBtn setTitleColor:[UIColor blackColor] forState:UIControlStateNormal];
    hideBtn.titleLabel.font = [UIFont systemFontOfSize:15.0 weight:UIFontWeightBold];
    [hideBtn addTarget:state action:@selector(handleHideTapped:) forControlEvents:UIControlEventTouchUpInside];
    hideBtn.hidden = YES;
    hideBtn.userInteractionEnabled = NO;
    [container addSubview:hideBtn];
    state.hideButton = hideBtn;

    // Touch handling lives in SwiftUI (Button + simultaneous long-press) so page swipes keep working.

    [self updateHostedIconView:container
                   displayName:displayName
                         image:image
                      iconSize:iconSize
                  cornerRadius:cornerRadius
                     showLabel:showLabel
                       editing:editing
                     badgeText:badgeText
                    badgeColor:badgeColor];

    return container;
}

+ (void)updateHostedIconView:(UIView *)containerView
                 displayName:(NSString *)displayName
                       image:(UIImage *)image
                    iconSize:(CGFloat)iconSize
                cornerRadius:(CGFloat)cornerRadius
                   showLabel:(BOOL)showLabel
                     editing:(BOOL)editing
                   badgeText:(nullable NSString *)badgeText
                  badgeColor:(nullable UIColor *)badgeColor {
    SBBoxIconContainerState *state = objc_getAssociatedObject(containerView, kSBBoxIconStateKey);
    if (!state) return;

    CGFloat totalWidth = MAX(containerView.bounds.size.width, MAX(iconSize + 14.0, 68.0));
    CGFloat iconX = (totalWidth - iconSize) / 2.0;

    state.dataSource.displayName = displayName;
    state.dataSource.iconImage = image;
    state.dataSource.badgeNumberOrString = badgeText;
    state.editing = editing;

    if (state.sbIconView) {
        @try {
            SBBoxIconImageInfo info;
            info.size = CGSizeMake(iconSize, iconSize);
            info.scale = [UIScreen mainScreen].scale;
            info.continuousCornerRadius = cornerRadius;

            SEL setInfo = NSSelectorFromString(@"setIconImageInfo:");
            if ([state.sbIconView respondsToSelector:setInfo]) {
                ((void (*)(id, SEL, SBBoxIconImageInfo))objc_msgSend)(state.sbIconView, setInfo, info);
            }
            SEL setOverrideImage = NSSelectorFromString(@"setOverrideImage:");
            if ([state.sbIconView respondsToSelector:setOverrideImage] && image) {
                ((void (*)(id, SEL, id))objc_msgSend)(state.sbIconView, setOverrideImage, image);
            }
            SEL setEditingSel = NSSelectorFromString(@"setEditing:");
            if ([state.sbIconView respondsToSelector:setEditingSel]) {
                ((void (*)(id, SEL, BOOL))objc_msgSend)(state.sbIconView, setEditingSel, editing);
            }
            SEL setOverrideBadge = NSSelectorFromString(@"setOverrideBadgeNumberOrString:");
            if ([state.sbIconView respondsToSelector:setOverrideBadge]) {
                ((void (*)(id, SEL, id))objc_msgSend)(state.sbIconView, setOverrideBadge, badgeText);
            }
        } @catch (NSException *ex) {
            // Safe guard
        }
        state.sbIconView.frame = CGRectMake(iconX, 0, iconSize, iconSize);
        state.sbIconView.layer.cornerRadius = cornerRadius;
        state.sbIconView.layer.cornerCurve = kCACornerCurveContinuous;
        SBBoxDisableInteractionRecursively(state.sbIconView);
    }
    containerView.userInteractionEnabled = NO;

    if (state.fallbackImageView) {
        state.fallbackImageView.image = image;
        state.fallbackImageView.layer.cornerRadius = cornerRadius;
        state.fallbackImageView.layer.cornerCurve = kCACornerCurveContinuous;
        if (!state.sbIconView) {
            state.fallbackImageView.frame = CGRectMake(iconX, 0, iconSize, iconSize);
        }
    }

    state.labelView.text = displayName;
    state.labelView.hidden = !showLabel;
    state.labelView.frame = CGRectMake(0, iconSize + 5.0, totalWidth, 15.0);

    if (badgeText.length > 0 && !editing) {
        state.badgeView.hidden = NO;
        state.badgeView.text = badgeText;
        state.badgeView.backgroundColor = badgeColor ?: [UIColor systemRedColor];
        CGFloat badgeW = MAX(22.0, [badgeText sizeWithAttributes:@{NSFontAttributeName: state.badgeView.font}].width + 12.0);
        state.badgeView.frame = CGRectMake(iconX + iconSize - badgeW * 0.65, -6.0, badgeW, 22.0);
        [containerView bringSubviewToFront:state.badgeView];
    } else {
        state.badgeView.hidden = YES;
    }

    state.hideButton.frame = CGRectMake(iconX - 6.0, -6.0, 22.0, 22.0);
    state.hideButton.hidden = !(editing && state.onHide != nil);
    if (!state.hideButton.hidden) {
        [containerView bringSubviewToFront:state.hideButton];
    }

    UIView *targetAnimView = state.sbIconView ?: state.fallbackImageView;
    [self applyWiggle:editing toLayer:targetAnimView.layer seed:displayName.hash];
}

+ (UIView *)makeHostedDockPlatterWithCornerRadius:(CGFloat)cornerRadius
                                    floatingStyle:(BOOL)floatingStyle {
    [self ensureFrameworksLoaded];

    UIView *platter = nil;
    @try {
        Class platterCls = NSClassFromString(@"SBFloatingDockPlatterView");
        if (platterCls) {
            id obj = [[platterCls alloc] initWithFrame:CGRectMake(0, 0, 340, 88)];
            if ([obj isKindOfClass:[UIView class]]) {
                platter = (UIView *)obj;
            }
        }
    } @catch (NSException *ex) {
        platter = nil;
    }

    if (!platter) {
        platter = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 340, 88)];
    }

    // Clear opaque black default from SBFloatingDockPlatterView when hosted outside backboardd
    platter.backgroundColor = [UIColor clearColor];
    platter.opaque = NO;
    platter.clipsToBounds = YES;
    platter.userInteractionEnabled = NO;
    for (UIView *sub in platter.subviews) {
        if (![sub isKindOfClass:[UIImageView class]]) {
            sub.backgroundColor = [UIColor clearColor];
            sub.opaque = NO;
        }
    }

    // Insert translucent frosted iOS glass backdrop
    UIBlurEffect *blur = [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemUltraThinMaterialDark];
    UIVisualEffectView *blurView = [[UIVisualEffectView alloc] initWithEffect:blur];
    blurView.tag = kSBBoxGlassBackdropTag;
    blurView.frame = platter.bounds;
    blurView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    blurView.userInteractionEnabled = NO;
    [platter insertSubview:blurView atIndex:0];

    UIView *tintView = [[UIView alloc] initWithFrame:platter.bounds];
    tintView.tag = kSBBoxGlassTintTag;
    tintView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    tintView.backgroundColor = [[UIColor whiteColor] colorWithAlphaComponent:0.12];
    tintView.userInteractionEnabled = NO;
    [platter insertSubview:tintView aboveSubview:blurView];

    [self updateHostedDockPlatter:platter cornerRadius:cornerRadius floatingStyle:floatingStyle];
    return platter;
}

+ (void)updateHostedDockPlatter:(UIView *)platterView
                   cornerRadius:(CGFloat)cornerRadius
                  floatingStyle:(BOOL)floatingStyle {
    @try {
        SEL setMaxRadius = NSSelectorFromString(@"setMaximumContinuousCornerRadius:");
        if ([platterView respondsToSelector:setMaxRadius]) {
            ((void (*)(id, SEL, CGFloat))objc_msgSend)(platterView, setMaxRadius, cornerRadius);
        }
        SEL setHasShadow = NSSelectorFromString(@"setHasShadow:");
        if ([platterView respondsToSelector:setHasShadow]) {
            ((void (*)(id, SEL, BOOL))objc_msgSend)(platterView, setHasShadow, floatingStyle);
        }
    } @catch (NSException *ex) {
        // Safe guard
    }

    platterView.backgroundColor = [UIColor clearColor];
    platterView.layer.cornerRadius = cornerRadius;
    platterView.layer.cornerCurve = kCACornerCurveContinuous;
    platterView.layer.borderWidth = 0.8;
    platterView.layer.borderColor = [[UIColor whiteColor] colorWithAlphaComponent:0.24].CGColor;
    platterView.clipsToBounds = YES;
}

@end
