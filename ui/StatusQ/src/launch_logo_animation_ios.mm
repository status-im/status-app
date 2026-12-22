// The launch logo's animation, over the launch storyboard's image, played once: the logo
// fills from the bottom, then dims as a light sweeps up through it and brightens to its
// final tone, growing from 95% to full size all along.
// Core Animation runs it off the main thread, which is busy loading the app.

#include <TargetConditionals.h>

#if TARGET_OS_IOS

#import <QuartzCore/QuartzCore.h>
#import <UIKit/UIKit.h>

// For the system's own launch animation, which may still cover the first of it
static const CFTimeInterval kStartDelay = 0.3;
static const CFTimeInterval kFillSeconds = 2;
static const CFTimeInterval kDimSeconds = 0.65;
static const CFTimeInterval kSweepSeconds = 2;
static const CFTimeInterval kGrowSeconds = 5;
static const CGFloat kStartScale = 0.95;
// In logo heights; the sweep starts below the logo and ends above it
static const CGFloat kSweepHeight = 5.0 / 6;
static const float kSweepOpacity = 0.65;
static const float kSweepEndOpacity = 0.4225;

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

static CAMediaTimingFunction *linear()
{
    return [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionLinear];
}

// 3t² - 2t³
static CAMediaTimingFunction *smoothstep()
{
    return [CAMediaTimingFunction functionWithControlPoints:1.0f / 3 :0 :2.0f / 3 :1];
}

// Quick at first, slowing towards the end: 1 - (1 - t)^1.65
static CAMediaTimingFunction *easeOut()
{
    return [CAMediaTimingFunction functionWithControlPoints:0.58f :0.957f :0.94f :1];
}

// From the delayed start; the layer's own value is where it ends
static CABasicAnimation *launchAnimation(NSString *keyPath, id from, id to, CFTimeInterval begin,
                                         CFTimeInterval duration, CAMediaTimingFunction *timing)
{
    CABasicAnimation *animation = [CABasicAnimation animationWithKeyPath:keyPath];
    animation.fromValue = from;
    animation.toValue = to;
    animation.beginTime = kStartDelay + begin;
    animation.duration = duration;
    animation.timingFunction = timing;
    // Its start value until it begins
    animation.fillMode = kCAFillModeBackwards;
    return animation;
}

// Begin times count from when the animations reach the screen, however late the busy main thread hands them over
static void addLaunchAnimations(CALayer *layer, NSArray<CAAnimation *> *animations)
{
    CAAnimationGroup *sequence = [CAAnimationGroup animation];
    sequence.animations = animations;
    sequence.duration = kStartDelay + kGrowSeconds;
    [layer addAnimation:sequence forKey:@"launch"];
}

// For the launch view's appearance, which the thread's current one need not be
static UIColor *launchColor(NSString *name, UITraitCollection *traits)
{
    return [[UIColor colorNamed:name inBundle:nil compatibleWithTraitCollection:traits]
        resolvedColorWithTraitCollection:traits];
}

static CALayer *launchLayer(CALayer *parent, UIColor *color)
{
    CALayer *layer = [CALayer layer];
    layer.frame = parent.bounds;
    layer.backgroundColor = color.CGColor;
    [parent addSublayer:layer];
    return layer;
}

extern "C" void statusq_animateLaunchLogo(UIView *launchView)
{
    // Nothing moves: the logo stays as the launch screen has it
    if (UIAccessibilityIsReduceMotionEnabled())
        return;

    [launchView layoutIfNeeded];
    UIImageView *logoView = launchLogoView(launchView);
    UITraitCollection *traits = launchView.traitCollection;
    UIColor *idle = launchColor(@"LaunchLogoIdle", traits);
    UIColor *filled = launchColor(@"LaunchLogoFilled", traits);
    UIColor *dimmed = launchColor(@"LaunchLogoDimmed", traits);
    UIColor *lit = launchColor(@"LaunchLogoLit", traits);
    if (!logoView || !idle || !filled || !dimmed || !lit)
        return;

    // Over the image, centered as it is, at the image's own size: the launch screen shows it smaller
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

    // Every layer is left as the animation ends: should the system drop it, the logo is in its final state
    CALayer *base = launchLayer(logo.layer, lit);
    CALayer *unfilled = launchLayer(logo.layer, idle);
    unfilled.opacity = 0;

    const CGFloat sweepHeight = kSweepHeight * size.height;
    CAGradientLayer *sweep = [CAGradientLayer layer];
    sweep.frame = CGRectMake(0, -sweepHeight, size.width, sweepHeight);
    sweep.colors = @[ (__bridge id)[filled colorWithAlphaComponent:0].CGColor,
                      (__bridge id)filled.CGColor,
                      (__bridge id)[filled colorWithAlphaComponent:0].CGColor ];
    sweep.opacity = kSweepEndOpacity;
    [logo.layer addSublayer:sweep];

    // On top, so the sweep comes in as it fades
    CALayer *fill = launchLayer(logo.layer, filled);
    fill.opacity = 0;

    // The overlay takes over from the image
    logoView.tintColor = UIColor.clearColor;
    [logoView addSubview:logo];
    [logo release];

    addLaunchAnimations(logo.layer,
                        @[ launchAnimation(@"transform.scale", @(kStartScale), @1, 0, kGrowSeconds, smoothstep()) ]);
    addLaunchAnimations(fill,
                        @[ launchAnimation(@"position.y", @(size.height * 1.5), @(size.height / 2),
                                           0, kFillSeconds, easeOut()),
                           launchAnimation(@"opacity", @1, @0, kFillSeconds, kDimSeconds, smoothstep()) ]);
    // Gone, and the tone under the sweep there, once the fill covers the logo
    addLaunchAnimations(unfilled, @[ launchAnimation(@"opacity", @1, @1, 0, kFillSeconds, linear()) ]);
    addLaunchAnimations(base,
                        @[ launchAnimation(@"backgroundColor", (__bridge id)dimmed.CGColor,
                                           (__bridge id)lit.CGColor, kFillSeconds, kSweepSeconds, linear()) ]);
    addLaunchAnimations(sweep,
                        @[ launchAnimation(@"position.y", @(size.height + sweepHeight / 2), @(-sweepHeight / 2),
                                           kFillSeconds, kSweepSeconds, linear()),
                           launchAnimation(@"opacity", @(kSweepOpacity), @(kSweepEndOpacity),
                                           kFillSeconds, kSweepSeconds, linear()) ]);
}

#endif // TARGET_OS_IOS
