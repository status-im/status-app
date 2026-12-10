// The launch logo's animation, over the launch storyboard's image: the logo fills from
// the bottom once, then a light sweeps up through it until its view goes.
// Core Animation runs it off the main thread, which is busy loading the app.

#include <TargetConditionals.h>

#if TARGET_OS_IOS

#import <QuartzCore/QuartzCore.h>
#import <UIKit/UIKit.h>

static const CFTimeInterval kFillSeconds = 0.6;
static const CFTimeInterval kSettleSeconds = 0.18;
static const CFTimeInterval kSweepSeconds = 1.05;
// Far longer than a launch: an endless group does not run
static const CFTimeInterval kSweepingSeconds = 3600;
// In logo heights; the sweep starts below the logo and ends above it
static const CGFloat kSweepHeight = 0.49;
static const CGFloat kSweepTopAtStart = 1.135;
static const CGFloat kSweepTopAtEnd = -0.833;

static UIImageView *launchLogoView(UIView *view)
{
    if ([view isKindOfClass:UIImageView.class] && ((UIImageView *)view).image)
        return (UIImageView *)view;
    for (UIView *subview in view.subviews) {
        if (UIImageView *found = launchLogoView(subview))
            return found;
    }
    return nil;
}

static CABasicAnimation *launchAnimation(NSString *keyPath, id from, id to, CFTimeInterval begin,
                                         CFTimeInterval duration)
{
    CABasicAnimation *animation = [CABasicAnimation animationWithKeyPath:keyPath];
    animation.fromValue = from;
    animation.toValue = to;
    animation.beginTime = begin;
    animation.duration = duration;
    animation.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionLinear];
    // Its start value until it begins
    animation.fillMode = kCAFillModeBackwards;
    return animation;
}

// Begin times count from when the animations reach the screen, however late the busy main thread hands them over
static void addLaunchAnimations(CALayer *layer, NSArray<CAAnimation *> *animations, CFTimeInterval duration)
{
    CAAnimationGroup *sequence = [CAAnimationGroup animation];
    sequence.animations = animations;
    sequence.duration = duration;
    // Kept while the app is inactive
    sequence.removedOnCompletion = NO;
    [layer addAnimation:sequence forKey:@"launch"];
}

// For the launch view's appearance, which the thread's current one need not be
static UIColor *launchColor(NSString *name, UITraitCollection *traits)
{
    return [[UIColor colorNamed:name inBundle:nil compatibleWithTraitCollection:traits]
        resolvedColorWithTraitCollection:traits];
}

extern "C" void statusq_animateLaunchLogo(UIView *launchView)
{
    [launchView layoutIfNeeded];
    UIImageView *logoView = launchLogoView(launchView);
    UITraitCollection *traits = launchView.traitCollection;
    UIColor *filled = launchColor(@"LaunchLogoFilled", traits);
    UIColor *settled = launchColor(@"LaunchLogoSettled", traits);
    // Without them the logo stays as the launch screen has it
    if (!logoView || !filled || !settled)
        return;

    // Over the image as its view places it: centered, at its own size
    const CGSize size = logoView.image.size;
    const CGRect bounds = logoView.bounds;
    UIView *logo = [[UIView alloc] initWithFrame:CGRectMake(CGRectGetMidX(bounds) - size.width / 2,
                                                            CGRectGetMidY(bounds) - size.height / 2,
                                                            size.width, size.height)];
    logo.userInteractionEnabled = NO;
    logo.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleRightMargin
                            | UIViewAutoresizingFlexibleTopMargin | UIViewAutoresizingFlexibleBottomMargin;

    CALayer *shape = [CALayer layer];
    shape.frame = logo.bounds;
    shape.contents = (__bridge id)logoView.image.CGImage;
    logo.layer.mask = shape;

    CALayer *fill = [CALayer layer];
    fill.frame = logo.bounds;
    [logo.layer addSublayer:fill];
    [logoView addSubview:logo];
    [logo release];

    if (UIAccessibilityIsReduceMotionEnabled()) {
        fill.backgroundColor = filled.CGColor;
        return;
    }
    fill.backgroundColor = settled.CGColor;

    // Shown by its animations alone: should the system drop them, the sweep goes too
    const CGFloat sweepHeight = kSweepHeight * size.height;
    CAGradientLayer *sweep = [CAGradientLayer layer];
    sweep.frame = CGRectMake(0, 0, size.width, sweepHeight);
    sweep.colors = @[ (__bridge id)[filled colorWithAlphaComponent:0].CGColor,
                      (__bridge id)filled.CGColor,
                      (__bridge id)[filled colorWithAlphaComponent:0].CGColor ];
    sweep.opacity = 0;
    [logo.layer addSublayer:sweep];

    addLaunchAnimations(fill,
                        @[ launchAnimation(@"position.y", @(size.height * 1.5), @(size.height / 2),
                                           0, kFillSeconds),
                           launchAnimation(@"backgroundColor", (__bridge id)filled.CGColor,
                                           (__bridge id)settled.CGColor, kFillSeconds, kSettleSeconds) ],
                        kFillSeconds + kSettleSeconds);

    CABasicAnimation *appear = launchAnimation(@"opacity", @0, @1, kFillSeconds, kSettleSeconds);
    appear.fillMode = kCAFillModeBoth;
    CABasicAnimation *sweeping = launchAnimation(@"position.y",
                                                 @(sweepHeight / 2 + kSweepTopAtStart * size.height),
                                                 @(sweepHeight / 2 + kSweepTopAtEnd * size.height),
                                                 kFillSeconds, kSweepSeconds);
    sweeping.repeatCount = HUGE_VALF;
    addLaunchAnimations(sweep, @[ appear, sweeping ], kSweepingSeconds);
}

#endif // TARGET_OS_IOS
