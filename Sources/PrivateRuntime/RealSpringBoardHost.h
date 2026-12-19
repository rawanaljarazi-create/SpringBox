#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/// Real Objective-C SBLeafIconDataSource implementation matching iOS 27.0.1 SpringBoardHome.
@interface SBBoxLeafIconDataSource : NSObject
@property (nonatomic, copy) NSString *leafIdentifier;
@property (nonatomic, copy) NSString *bundleIdentifier;
@property (nonatomic, copy) NSString *displayName;
@property (nonatomic, strong, nullable) UIImage *iconImage;
@property (nonatomic, copy, nullable) id badgeNumberOrString;
@property (nonatomic, assign) BOOL allowsUninstall;
@end

/// Hosts real Apple SpringBoardHome.framework views (SBIconView, SBLeafIcon,
/// SBFloatingDockPlatterView, SBFolderBackgroundView) as SpringBox's actual Home Screen.
@interface RealSpringBoardHost : NSObject

/// Ensures all 6 private frameworks are dlopen'd once. Returns YES if SBIconView is live.
+ (BOOL)ensureFrameworksLoaded;

/// Short human-readable runtime status for Settings / Real SB.
+ (NSString *)runtimeSummary;

/// Creates a live Apple SBIconView backed by SBLeafIcon + SBBoxLeafIconDataSource.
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
                                  onHide:(nullable dispatch_block_t)onHide;

/// Updates an existing hosted SBIconView in place (art, label, badge, wiggle, corner radius).
+ (void)updateHostedIconView:(UIView *)containerView
                 displayName:(NSString *)displayName
                       image:(UIImage *)image
                    iconSize:(CGFloat)iconSize
                cornerRadius:(CGFloat)cornerRadius
                   showLabel:(BOOL)showLabel
                     editing:(BOOL)editing
                   badgeText:(nullable NSString *)badgeText
                  badgeColor:(nullable UIColor *)badgeColor;

/// Creates a live Apple SBFloatingDockPlatterView with frosted iOS glass backdrop
/// (fixing the opaque black default when hosted outside backboardd/SpringBoard).
+ (UIView *)makeHostedDockPlatterWithCornerRadius:(CGFloat)cornerRadius
                                    floatingStyle:(BOOL)floatingStyle;

/// Updates corner radius / style on an existing hosted SBFloatingDockPlatterView.
+ (void)updateHostedDockPlatter:(UIView *)platterView
                   cornerRadius:(CGFloat)cornerRadius
                  floatingStyle:(BOOL)floatingStyle;

@end

NS_ASSUME_NONNULL_END
