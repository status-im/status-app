// iOS drops the launch screen as soon as Qt shows its window, long before the
// app has its first screen: the launch storyboard is kept over that window
// until statusq_releaseLaunchCover().

#include <QtCore/qglobal.h>

#if defined(Q_OS_IOS)

#import <UIKit/UIKit.h>

#include <QtCore/QDebug>
#include <QtCore/QString>

#include <dispatch/dispatch.h>

static const NSInteger kLaunchCoverTag = 0x53544c43;
static const int64_t kMaxCoverSeconds = 20;

extern "C" void statusq_releaseLaunchCover();
// launch_logo_animation_ios.mm
extern "C" void statusq_animateLaunchLogo(UIView *launchView);

// Main thread only
static bool s_done = false;

static void coverWindow(UIWindow *window)
{
    UIView *cover = nil;
    @try {
        NSString *name = [NSBundle.mainBundle objectForInfoDictionaryKey:@"UILaunchStoryboardName"];
        cover = [[UIStoryboard storyboardWithName:name bundle:nil] instantiateInitialViewController].view;
    } @catch (NSException *exception) {
        qWarning() << "launch cover: cannot load the launch storyboard:"
                   << QString::fromNSString(exception.reason);
    }
    if (!cover)
        return;

    cover.tag = kLaunchCoverTag;
    cover.frame = window.bounds;
    cover.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [window addSubview:cover];
    statusq_animateLaunchLogo(cover);

    // In case UIKit adds the root view after telling that the window is visible
    dispatch_async(dispatch_get_main_queue(), ^{
        [cover.superview bringSubviewToFront:cover];
    });
    // Last resort: QML timers stand still while iOS holds back rendering
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, kMaxCoverSeconds * NSEC_PER_SEC),
                   dispatch_get_main_queue(), ^{
        statusq_releaseLaunchCover();
    });
}

static void installLaunchCover()
{
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        // queue:nil runs the block within the call that shows the window
        [NSNotificationCenter.defaultCenter addObserverForName:UIWindowDidBecomeVisibleNotification
                                                        object:nil
                                                         queue:nil
                                                    usingBlock:^(NSNotification *notification) {
            if (s_done)
                return;
            Class qtWindowClass = NSClassFromString(@"QUIWindow");
            if (!qtWindowClass) {
                s_done = true;
                qWarning("launch cover: QUIWindow class not found, the launch screen is not kept");
                return;
            }
            if (![notification.object isKindOfClass:qtWindowClass])
                return;
            s_done = true;
            coverWindow((UIWindow *)notification.object);
        }];
    });
}

extern "C" Q_DECL_EXPORT void statusq_releaseLaunchCover()
{
    s_done = true;
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:UIWindowScene.class])
            continue;
        for (UIWindow *window in ((UIWindowScene *)scene).windows)
            [[window viewWithTag:kLaunchCoverTag] removeFromSuperview];
    }
}

__attribute__((constructor))
static void statusq_autoInstallLaunchCover()
{
    installLaunchCover();
}

#endif // Q_OS_IOS
