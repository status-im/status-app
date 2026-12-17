// iOS has no system back gesture for a Qt app: a swipe from the left screen edge
// is delivered as a Back key press (#18185).

#include <QtCore/qglobal.h>

#if defined(Q_OS_IOS)

#import <UIKit/UIKit.h>

#include <QGuiApplication>
#include <QQuickWindow>

#include <StatusQ/backkey.h>

#include "StatusQ/Controls/NativeSwipeHandlerItem_ios.h"

namespace {
constexpr CGFloat kMinSwipeDistance = 40;
}

@interface StatusEdgeSwipeBackTarget : NSObject <UIGestureRecognizerDelegate>
@end

@implementation StatusEdgeSwipeBackTarget

- (void)handleSwipe:(UIScreenEdgePanGestureRecognizer *)recognizer
{
    if (recognizer.state != UIGestureRecognizerStateEnded)
        return;

    UIView *view = recognizer.view;
    if ([recognizer translationInView:view].x < kMinSwipeDistance || [recognizer velocityInView:view].x < 0)
        return;

    sendBackKey(qobject_cast<QQuickWindow *>(QGuiApplication::focusWindow()));
}

// The sidebar handle zone keeps its swipe; any other recognizer waits for this one.
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)recognizer
    shouldRequireFailureOfGestureRecognizer:(UIGestureRecognizer *)other
{
    return [other.name isEqualToString:kSidebarSwipeRecognizerName];
}

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)recognizer
    shouldBeRequiredToFailByGestureRecognizer:(UIGestureRecognizer *)other
{
    return ![other.name isEqualToString:kSidebarSwipeRecognizerName];
}

@end

// On the root view rather than the window, so that native screens presented
// over the app keep their own gestures.
static void addEdgeSwipeRecognizer(UIWindowScene *scene)
{
    static StatusEdgeSwipeBackTarget *target = [[StatusEdgeSwipeBackTarget alloc] init];
    static NSString *const name = @"StatusEdgeSwipeBack";

    Class qtWindowClass = NSClassFromString(@"QUIWindow");
    for (UIWindow *window in scene.windows) {
        UIView *view = window.rootViewController.view;
        if (!view || !qtWindowClass || ![window isKindOfClass:qtWindowClass])
            continue;

        for (UIGestureRecognizer *existing in view.gestureRecognizers) {
            if ([existing.name isEqualToString:name])
                return;
        }

        UIScreenEdgePanGestureRecognizer *recognizer =
            [[UIScreenEdgePanGestureRecognizer alloc] initWithTarget:target action:@selector(handleSwipe:)];
        recognizer.edges = UIRectEdgeLeft;
        recognizer.name = name;
        recognizer.delegate = target;
        [view addGestureRecognizer:recognizer];
        [recognizer release];
        return;
    }
    qWarning("edge swipe back: no Qt window in the scene");
}

extern "C" Q_DECL_EXPORT void statusq_installEdgeSwipeBack()
{
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
            if (scene.activationState == UISceneActivationStateForegroundActive
                    && [scene isKindOfClass:UIWindowScene.class])
                addEdgeSwipeRecognizer((UIWindowScene *)scene);
        }
        [NSNotificationCenter.defaultCenter addObserverForName:UISceneDidActivateNotification
                                                        object:nil
                                                         queue:NSOperationQueue.mainQueue
                                                    usingBlock:^(NSNotification *notification) {
            if ([notification.object isKindOfClass:UIWindowScene.class])
                addEdgeSwipeRecognizer((UIWindowScene *)notification.object);
        }];
    });
}

#endif // Q_OS_IOS
