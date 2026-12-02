//
//  JKAlertThemeManager.m
//  JKAlertX
//
//  Created by albert on 2020/7/10.
//

#import "JKAlertThemeManager.h"
#include <objc/runtime.h>
#import "JKAlertThemeUtility.h"

@interface JKAlertThemeManager ()

@end

@implementation JKAlertThemeManager

#pragma mark
#pragma mark - Public Method

/**
 * 单例对象
 */
+ (instancetype)sharedManager {
    
    static JKAlertThemeManager *sharedManager_ = nil;
    
    static dispatch_once_t onceToken;
    
    dispatch_once(&onceToken, ^{
        
        sharedManager_ = [[self alloc] init];
    });
    
    return sharedManager_;
}

/**
 * 判断当前是否深色模式
 */
- (BOOL)checkIsDarkMode {
    
    BOOL isDark = NO;
    
    if (@available(iOS 13.0, *)) {
        
        if (self.autoSwitchDarkMode) {
            
            isDark = (UIUserInterfaceStyleDark == self.userInterfaceStyle);
            
            return isDark;
        }
    }
    
    isDark = [self.themeName isEqualToString:self.darkThemeName];
    
    return isDark;
}

- (void)setThemeStyle:(JKAlertThemeStyle)themeStyle {
    
    // 无变化
    if (_themeStyle == themeStyle) { return; }
    
    _themeStyle = themeStyle;
    
    [self postThemeStyleDidChangeNotification];
    
    switch (themeStyle) {
        case JKAlertThemeStyleSystem:
            if (@available(iOS 13.0, *)) {
                self.autoSwitchDarkMode = YES;
                self.themeName = [[JKAlertThemeManager sharedManager] checkIsDarkMode] ? self.darkThemeName : self.lightThemeName;
            } else {
                self.themeName = self.lightThemeName;
            }
            break;
        case JKAlertThemeStyleLight:
            if (@available(iOS 13.0, *)) {
                self.autoSwitchDarkMode = NO;
            }
            self.themeName = self.lightThemeName;
            break;
        case JKAlertThemeStyleDark:
            if (@available(iOS 13.0, *)) {
                self.autoSwitchDarkMode = NO;
            }
            self.themeName = self.darkThemeName;
            break;
            
        default:
            break;
    }
}

- (void)setThemeName:(NSString *)themeName {
    
    if (!themeName ||
        ![themeName isKindOfClass:[NSString class]] ||
        themeName.length <= 0) {
        
        return;
    }
    
    // 主题名称无变化
    if ([_themeName isEqualToString:themeName]) {
        
        return;
    }
    
    _themeName = [themeName copy];
    
    [self postThemeDidChangeNotification];
}

#pragma mark
#pragma mark - Private Method

- (void)postThemeStyleDidChangeNotification {
    
    if (@available(iOS 13.0, *)) {
        
        [[NSNotificationCenter defaultCenter] postNotificationName:JKAlertThemeStyleDidChangeNotification object:@(self.themeStyle)];
    }
}

- (void)postThemeDidChangeNotification {
    
    UIWindow *keyWindow = JKAlertThemeUtility.keyWindow;
    
    UIView *snapShotImageView = [keyWindow snapshotViewAfterScreenUpdates:NO];
    
    [keyWindow addSubview:snapShotImageView];
    
    [[NSNotificationCenter defaultCenter] postNotificationName:JKAlertThemeDidChangeNotification object:self.themeName];
    
    if (@available(iOS 10.0, *)) {
        
        [UIViewPropertyAnimator runningPropertyAnimatorWithDuration:0.25 delay:0 options:0 animations:^{
            
            snapShotImageView.alpha = 0;
            
        } completion:^(UIViewAnimatingPosition finalPosition) {
            
            [snapShotImageView removeFromSuperview];
        }];
        
    } else {
        
        [UIView animateWithDuration:0.5 animations:^{
            
            snapShotImageView.alpha = 0;
            
        } completion:^(BOOL finished) {
            
            [snapShotImageView removeFromSuperview];
        }];
    }
}

- (void)jkalert_traitCollectionDidChange:(UITraitCollection *)previousTraitCollection {
    [[JKAlertThemeManager sharedManager] jkalert_traitCollectionDidChange:previousTraitCollection];
    
    // 此时self类型为UIScreen
    if (@available(iOS 13.0, *)) {
        
        // 双屏设备上mainScreen不一定是App正在显示的那块屏，所以不再只认mainScreen
        // 任意一块屏的深浅色变了，都按App所在的屏幕重新读一次；样式没变时主题名不变，不会重复刷新
        BOOL appearanceChanged = [((UIScreen *)self).traitCollection hasDifferentColorAppearanceComparedToTraitCollection:previousTraitCollection];
        
        if (!appearanceChanged) { return; }
        
        // App所在屏幕的样式已经同步进管理器时，再处理只会把宿主自己设的主题名改回浅色、深色主题名
        BOOL styleSynced = ([JKAlertThemeManager currentScreen].traitCollection.userInterfaceStyle == [JKAlertThemeManager sharedManager].userInterfaceStyle);
        
        if ((UIScreen *)self != [UIScreen mainScreen]) {
            
            // mainScreen以外的屏幕（启动和开合时新建的屏幕对象、双屏设备的另一块屏、CarPlay、外接屏）发来的回调，只在样式没同步时处理
            // 单屏设备上非mainScreen的回调（启动时、切换增强对比度时）样式都已同步，会跳过，与原来只认mainScreen时一致
            if (styleSynced) { return; }
            
        } else if (styleSynced &&
                   ((UIScreen *)self).traitCollection.userInterfaceStyle != previousTraitCollection.userInterfaceStyle) {
            
            // mainScreen的深浅色变了、新样式却已经同步过：双屏设备上App在另一块屏时已按那块屏切过，这是合上后mainScreen补发的回调
            // mainScreen的其余回调照旧处理：样式变了还没同步的，以及只是深浅色以外的颜色外观变了的（如增强对比度）
            return;
        }
        
        [[JKAlertThemeManager sharedManager] traitCollectionDidChangeUserInterfaceStyle];
    }
}

/// App所在的屏幕：取App界面场景的屏幕，优先前台活跃的场景，取不到时取mainScreen
/// 只认UIWindowSceneSessionRoleApplication，避免跟随CarPlay等深浅色独立的屏幕
+ (UIScreen *)currentScreen API_AVAILABLE(ios(13.0)) {
    
    UIScreen *screen = nil;
    
    for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
        
        if (![scene isKindOfClass:[UIWindowScene class]] ||
            ![scene.session.role isEqualToString:UIWindowSceneSessionRoleApplication]) {
            
            continue;
        }
        
        UIScreen *sceneScreen = ((UIWindowScene *)scene).screen;
        
        if (!sceneScreen) { continue; }
        
        screen = sceneScreen;
        
        if (UISceneActivationStateForegroundActive == scene.activationState) { break; }
    }
    
    return screen ? screen : [UIScreen mainScreen];
}

- (void)traitCollectionDidChangeUserInterfaceStyle {
    
    if (@available(iOS 13.0, *)) {
        
        _userInterfaceStyle = [JKAlertThemeManager currentScreen].traitCollection.userInterfaceStyle;
        
        BOOL isDark = (UIUserInterfaceStyleDark == _userInterfaceStyle);
        
        if (!self.autoSwitchDarkMode) { return; }
        
        self.themeName = isDark ? self.darkThemeName : self.lightThemeName;
    }
}

+ (void)swizzleInstanceMethodWithOriginalClass:(Class)originalClass
                              originalSelector:(SEL)originalSelector
                                 swizzledClass:(Class)swizzledClass
                              swizzledSelector:(SEL)swizzledSelector {
    
    Method originalMethod = class_getInstanceMethod(originalClass, originalSelector);
    
    Method swizzledMethod = class_getInstanceMethod(swizzledClass, swizzledSelector);
    
    // Method中包含IMP函数指针，通过替换IMP，使SEL调用不同函数实现
    // isAdd 返回值表示是否添加成功
    BOOL isAdd = class_addMethod(originalClass, originalSelector,
                                 method_getImplementation(swizzledMethod),
                                 method_getTypeEncoding(swizzledMethod));
    
    // class_addMethod : 如果发现方法已经存在，会失败返回，也可以用来做检查用,我们这里是为了避免源方法没有实现的情况;
    // 如果方法没有存在,我们则先尝试添加被替换的方法的实现
    if (isAdd) {
        
        class_replaceMethod(swizzledClass, swizzledSelector,
                            method_getImplementation(originalMethod),
                            method_getTypeEncoding(originalMethod));
    } else {
        
        // 添加失败：说明源方法已经有实现，直接将两个方法的实现交换即
        method_exchangeImplementations(originalMethod, swizzledMethod);
    }
}

#pragma mark
#pragma mark - Override

+ (void)load {
    
    // 交换UIScreen的 '- traitCollectionDidChange:' 方法来监听系统深色/浅色模式改变
    [self swizzleInstanceMethodWithOriginalClass:[UIScreen class] originalSelector:@selector(traitCollectionDidChange:) swizzledClass:[self class] swizzledSelector:@selector(jkalert_traitCollectionDidChange:)];
}

- (instancetype)init {
    if (self = [super init]) {
        
        if (@available(iOS 13.0, *)) {
            
            _userInterfaceStyle = [JKAlertThemeManager currentScreen].traitCollection.userInterfaceStyle;
            
            self.autoSwitchDarkMode = YES;
            
            _themeName = (UIUserInterfaceStyleDark == _userInterfaceStyle) ? self.darkThemeName : self.lightThemeName;
        }
    }
    return self;
}

#pragma mark
#pragma mark - Property

- (NSString *)lightThemeName {
    if (!_lightThemeName) {
        _lightThemeName = JKAlertDefaultThemeLight;
    }
    return _lightThemeName;
}

- (NSString *)darkThemeName {
    if (!_darkThemeName) {
        _darkThemeName = JKAlertDefaultThemeDark;
    }
    return _darkThemeName;
}
@end
