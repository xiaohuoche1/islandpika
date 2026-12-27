#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>
#import <math.h>

static NSString * const kIPPreferencesDomain = @"com.jiboteng.islandpika";
static NSString * const kIPPreferencesNotification = @"com.jiboteng.islandpika/preferences.changed";

static BOOL gIPEnabled = YES;
static CGFloat gIPLapsPerSecond = 0.30;
static CGFloat gIPSizeMultiplier = 1.0;

static NSUserDefaults *IPDefaults(void) {
    static NSUserDefaults *defaults = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        defaults = [[NSUserDefaults alloc] initWithSuiteName:kIPPreferencesDomain];
    });
    return defaults;
}

static CGFloat IPSpeedForLevel(NSInteger level) {
    static const CGFloat values[4] = {0.12, 0.30, 0.50, 0.75};
    if (level < 0 || level > 3) return 0.30;
    return values[level];
}

static CGFloat IPSizeForLevel(NSInteger level) {
    static const CGFloat values[4] = {0.60, 1.00, 1.30, 1.50};
    if (level < 0 || level > 3) return 1.00;
    return values[level];
}

static void IPReloadPreferences(void) {
    NSUserDefaults *defaults = IPDefaults();
    NSNumber *enabled = [defaults objectForKey:@"enabled"];
    NSNumber *speed = [defaults objectForKey:@"speedLevel"];
    NSNumber *size = [defaults objectForKey:@"sizeLevel"];

    gIPEnabled = enabled ? enabled.boolValue : YES;
    gIPLapsPerSecond = IPSpeedForLevel(speed ? speed.integerValue : 1);
    gIPSizeMultiplier = IPSizeForLevel(size ? size.integerValue : 1);
}

static void IPPreferencesChanged(CFNotificationCenterRef center,
                                 void *observer,
                                 CFStringRef name,
                                 const void *object,
                                 CFDictionaryRef userInfo) {
    dispatch_async(dispatch_get_main_queue(), ^{
        IPReloadPreferences();
    });
}

#pragma mark - Pikachu drawing

static UIColor *IPColor(CGFloat r, CGFloat g, CGFloat b, CGFloat a) {
    return [UIColor colorWithRed:r green:g blue:b alpha:a];
}

static void IPDrawGradientEllipse(CGContextRef ctx, CGRect rect,
                                  UIColor *light, UIColor *base, UIColor *dark) {
    CGContextSaveGState(ctx);
    CGContextAddEllipseInRect(ctx, rect);
    CGContextClip(ctx);

    CGColorSpaceRef colorSpace = CGColorSpaceCreateDeviceRGB();
    NSArray *colors = @[(id)light.CGColor, (id)base.CGColor, (id)dark.CGColor];
    CGFloat locations[] = {0.0, 0.55, 1.0};
    CGGradientRef gradient = CGGradientCreateWithColors(colorSpace,
                                                         (__bridge CFArrayRef)colors,
                                                         locations);
    CGPoint center = CGPointMake(CGRectGetMinX(rect) + CGRectGetWidth(rect) * 0.34,
                                 CGRectGetMinY(rect) + CGRectGetHeight(rect) * 0.28);
    CGFloat radius = MAX(CGRectGetWidth(rect), CGRectGetHeight(rect)) * 0.78;
    CGContextDrawRadialGradient(ctx, gradient, center, 1.0, center, radius,
                                kCGGradientDrawsAfterEndLocation);
    CGGradientRelease(gradient);
    CGColorSpaceRelease(colorSpace);
    CGContextRestoreGState(ctx);

    CGContextSaveGState(ctx);
    CGContextSetStrokeColorWithColor(ctx, IPColor(0.72, 0.42, 0.03, 0.28).CGColor);
    CGContextSetLineWidth(ctx, 0.7);
    CGContextStrokeEllipseInRect(ctx, CGRectInset(rect, 0.35, 0.35));
    CGContextRestoreGState(ctx);
}

static void IPDrawCapsule(CGContextRef ctx, CGPoint center, CGFloat length,
                          CGFloat width, CGFloat angle, UIColor *fill) {
    CGContextSaveGState(ctx);
    CGContextTranslateCTM(ctx, center.x, center.y);
    CGContextRotateCTM(ctx, angle);
    CGRect rect = CGRectMake(-length / 2.0, -width / 2.0, length, width);
    UIBezierPath *path = [UIBezierPath bezierPathWithRoundedRect:rect
                                                    cornerRadius:width / 2.0];
    [fill setFill];
    [path fill];
    [IPColor(0.45, 0.25, 0.02, 0.20) setStroke];
    path.lineWidth = 0.6;
    [path stroke];
    CGContextRestoreGState(ctx);
}

static void IPDrawPolygon(CGContextRef ctx, const CGPoint *points, NSUInteger count,
                          UIColor *fill, UIColor *stroke) {
    if (count < 3) return;
    CGContextSaveGState(ctx);
    CGContextBeginPath(ctx);
    CGContextMoveToPoint(ctx, points[0].x, points[0].y);
    for (NSUInteger i = 1; i < count; i++) {
        CGContextAddLineToPoint(ctx, points[i].x, points[i].y);
    }
    CGContextClosePath(ctx);
    CGContextSetFillColorWithColor(ctx, fill.CGColor);
    CGContextFillPath(ctx);

    CGContextBeginPath(ctx);
    CGContextMoveToPoint(ctx, points[0].x, points[0].y);
    for (NSUInteger i = 1; i < count; i++) {
        CGContextAddLineToPoint(ctx, points[i].x, points[i].y);
    }
    CGContextClosePath(ctx);
    CGContextSetStrokeColorWithColor(ctx, stroke.CGColor);
    CGContextSetLineWidth(ctx, 0.7);
    CGContextStrokePath(ctx);
    CGContextRestoreGState(ctx);
}

@interface IPPikachuView : UIView
@property (nonatomic, assign) BOOL legPhase;
@end

@implementation IPPikachuView

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.backgroundColor = [UIColor clearColor];
        self.opaque = NO;
        self.userInteractionEnabled = NO;
        self.contentMode = UIViewContentModeRedraw;
        self.layer.zPosition = 9999.0;
    }
    return self;
}

- (void)setLegPhase:(BOOL)legPhase {
    if (_legPhase == legPhase) return;
    _legPhase = legPhase;
    [self setNeedsDisplay];
}

- (void)drawRect:(CGRect)rect {
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    if (!ctx) return;

    CGContextTranslateCTM(ctx, CGRectGetMidX(rect), CGRectGetMidY(rect));
    CGContextSetLineCap(ctx, kCGLineCapRound);
    CGContextSetLineJoin(ctx, kCGLineJoinRound);

    UIColor *lightYellow = IPColor(1.00, 0.96, 0.58, 1.0);
    UIColor *yellow = IPColor(1.00, 0.82, 0.12, 1.0);
    UIColor *darkYellow = IPColor(0.92, 0.62, 0.04, 1.0);
    UIColor *farYellow = IPColor(0.88, 0.60, 0.05, 1.0);
    UIColor *brown = IPColor(0.48, 0.27, 0.08, 1.0);
    UIColor *black = IPColor(0.05, 0.04, 0.03, 1.0);
    UIColor *red = IPColor(0.94, 0.12, 0.10, 1.0);

    CGFloat swing = self.legPhase ? 0.48 : -0.48;
    CGFloat bob = self.legPhase ? -0.7 : 0.7;
    CGContextTranslateCTM(ctx, 0, bob);

    // Soft contact shadow: this plus the radial gradients gives the small
    // character a rounded, pseudo-3D look without a 3D engine in SpringBoard.
    CGContextSaveGState(ctx);
    CGContextSetFillColorWithColor(ctx, IPColor(0, 0, 0, 0.24).CGColor);
    CGContextFillEllipseInRect(ctx, CGRectMake(-17, 12.5, 34, 6));
    CGContextRestoreGState(ctx);

    // Lightning tail, behind the body and pointing backwards.
    CGPoint tail[] = {
        CGPointMake(-12, 1), CGPointMake(-24, -3), CGPointMake(-19, 3),
        CGPointMake(-30, 0), CGPointMake(-23, 11), CGPointMake(-18, 6),
        CGPointMake(-11, 9)
    };
    IPDrawPolygon(ctx, tail, 7, yellow, IPColor(0.55, 0.32, 0.02, 0.35));
    CGPoint tailBase[] = {
        CGPointMake(-14, 3), CGPointMake(-18, 6),
        CGPointMake(-13, 10), CGPointMake(-10, 7)
    };
    IPDrawPolygon(ctx, tailBase, 4, brown, IPColor(0.30, 0.16, 0.03, 0.35));

    // Far ear and far legs are darker for depth.
    IPDrawCapsule(ctx, CGPointMake(5, -12), 24, 6.0, 0.62, farYellow);
    IPDrawCapsule(ctx, CGPointMake(-2, -16.5), 9, 6.0, 0.62, black);
    IPDrawCapsule(ctx, CGPointMake(10, 10), 13, 5.0, M_PI_2 - swing, farYellow);
    IPDrawCapsule(ctx, CGPointMake(-11, 10), 13, 5.0, M_PI_2 + swing, farYellow);

    // Body.
    CGContextSaveGState(ctx);
    CGContextSetShadowWithColor(ctx, CGSizeMake(1.5, 2.5), 3.0,
                                IPColor(0, 0, 0, 0.28).CGColor);
    IPDrawGradientEllipse(ctx, CGRectMake(-19, -9, 35, 21),
                          lightYellow, yellow, darkYellow);
    CGContextRestoreGState(ctx);

    // Back stripes.
    IPDrawCapsule(ctx, CGPointMake(-10, -6), 10, 3.0, 0.82, brown);
    IPDrawCapsule(ctx, CGPointMake(-15, -2.5), 9, 3.0, 0.82, brown);

    // Near ear.
    IPDrawCapsule(ctx, CGPointMake(8, -11), 23, 6.4, 0.55, yellow);
    IPDrawCapsule(ctx, CGPointMake(0.5, -15.5), 9, 6.4, 0.55, black);

    // Head faces +x, which is rotated to the direction of travel.
    IPDrawGradientEllipse(ctx, CGRectMake(3, -14, 23, 21),
                          lightYellow, yellow, darkYellow);
    IPDrawGradientEllipse(ctx, CGRectMake(15, -5, 13, 10),
                          IPColor(1.0, 0.98, 0.72, 1.0),
                          IPColor(1.0, 0.88, 0.28, 1.0),
                          yellow);

    // Red cheek, eye, nose and mouth.
    IPDrawGradientEllipse(ctx, CGRectMake(16, -1, 8.5, 8.5),
                          IPColor(1.0, 0.42, 0.34, 1.0), red,
                          IPColor(0.72, 0.05, 0.05, 1.0));
    CGContextSaveGState(ctx);
    CGContextSetFillColorWithColor(ctx, black.CGColor);
    CGContextFillEllipseInRect(ctx, CGRectMake(16.5, -8.5, 4.6, 5.2));
    CGContextSetFillColorWithColor(ctx, [UIColor whiteColor].CGColor);
    CGContextFillEllipseInRect(ctx, CGRectMake(18.4, -7.8, 1.5, 1.5));
    CGContextSetFillColorWithColor(ctx, black.CGColor);
    CGContextFillEllipseInRect(ctx, CGRectMake(26.2, -4.2, 2.2, 1.6));
    CGContextSetStrokeColorWithColor(ctx, black.CGColor);
    CGContextSetLineWidth(ctx, 0.9);
    CGContextBeginPath(ctx);
    CGContextAddArc(ctx, 24.5, -1.2, 2.4, 0.15, M_PI * 0.82, NO);
    CGContextStrokePath(ctx);
    CGContextRestoreGState(ctx);

    // Near arm and legs. The feet end near local y = +17; the manager places
    // that line on, or just inside, the island border.
    IPDrawCapsule(ctx, CGPointMake(7, 5), 11, 4.2, M_PI_2 - swing * 0.55, yellow);
    IPDrawCapsule(ctx, CGPointMake(12, 11), 14, 5.4, M_PI_2 + swing, yellow);
    IPDrawCapsule(ctx, CGPointMake(-9, 11), 14, 5.4, M_PI_2 - swing, yellow);
}

@end

#pragma mark - Rounded-rectangle border geometry

typedef struct {
    CGPoint point;
    CGPoint outward;
    CGFloat tangentAngle;
    CGFloat depth;
    CGFloat perimeter;
} IPBorderPoint;

static IPBorderPoint IPPointOnRoundedRect(CGRect rect, CGFloat cornerRadius, CGFloat fraction) {
    CGFloat width = MAX(CGRectGetWidth(rect), 1.0);
    CGFloat height = MAX(CGRectGetHeight(rect), 1.0);
    CGFloat r = MIN(MAX(cornerRadius, 0.0), MIN(width, height) / 2.0);
    CGFloat hStraight = MAX(width - 2.0 * r, 0.0);
    CGFloat vStraight = MAX(height - 2.0 * r, 0.0);
    CGFloat arc = M_PI * r / 2.0;
    CGFloat perimeter = MAX(2.0 * hStraight + 2.0 * vStraight + 4.0 * arc, 1.0);

    fraction = fraction - floor(fraction);
    CGFloat d = fraction * perimeter;
    CGFloat x = 0, y = 0, dx = 1, dy = 0;

    // Clockwise from the top edge. The local +y axis after rotating by the
    // tangent points into the island, so the body sits outside the border.
    if (d < hStraight) {
        x = -hStraight / 2.0 + d; y = -height / 2.0; dx = 1; dy = 0;
    } else if ((d -= hStraight) < arc) {
        CGFloat a = -M_PI_2 + (r > 0 ? d / r : 0);
        x = hStraight / 2.0 + cos(a) * r;
        y = -vStraight / 2.0 + sin(a) * r;
        dx = -sin(a); dy = cos(a);
    } else if ((d -= arc) < vStraight) {
        x = width / 2.0; y = -vStraight / 2.0 + d; dx = 0; dy = 1;
    } else if ((d -= vStraight) < arc) {
        CGFloat a = r > 0 ? d / r : 0;
        x = hStraight / 2.0 + cos(a) * r;
        y = vStraight / 2.0 + sin(a) * r;
        dx = -sin(a); dy = cos(a);
    } else if ((d -= arc) < hStraight) {
        x = hStraight / 2.0 - d; y = height / 2.0; dx = -1; dy = 0;
    } else if ((d -= hStraight) < arc) {
        CGFloat a = M_PI_2 + (r > 0 ? d / r : 0);
        x = -hStraight / 2.0 + cos(a) * r;
        y = vStraight / 2.0 + sin(a) * r;
        dx = -sin(a); dy = cos(a);
    } else if ((d -= arc) < vStraight) {
        x = -width / 2.0; y = vStraight / 2.0 - d; dx = 0; dy = -1;
    } else {
        d -= vStraight;
        CGFloat a = M_PI + (r > 0 ? d / r : 0);
        x = -hStraight / 2.0 + cos(a) * r;
        y = -vStraight / 2.0 + sin(a) * r;
        dx = -sin(a); dy = cos(a);
    }

    IPBorderPoint result;
    result.point = CGPointMake(CGRectGetMidX(rect) + x, CGRectGetMidY(rect) + y);
    result.outward = CGPointMake(dy, -dx);
    result.tangentAngle = atan2(dy, dx);
    result.depth = MIN(MAX((y + height / 2.0) / height, 0.0), 1.0);
    result.perimeter = perimeter;
    return result;
}

#pragma mark - Manager

@interface IPManager : NSObject
@property (nonatomic, strong) NSHashTable<UIView *> *candidates;
@property (nonatomic, weak) UIWindow *fallbackWindow;
@property (nonatomic, strong) IPPikachuView *overlay;
@property (nonatomic, strong) CADisplayLink *displayLink;
@property (nonatomic, strong) NSTimer *scanTimer;
@property (nonatomic, assign) CFTimeInterval lastTimestamp;
@property (nonatomic, assign) CGFloat lapFraction;
@property (nonatomic, assign) NSTimeInterval lastScanTime;
+ (instancetype)sharedManager;
- (void)start;
- (void)registerCandidate:(UIView *)view;
- (void)scanForCandidates;
- (void)scanView:(UIView *)view depth:(NSUInteger)depth;
@end

@implementation IPManager

+ (instancetype)sharedManager {
    static IPManager *manager;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        manager = [[IPManager alloc] init];
    });
    return manager;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _candidates = [NSHashTable weakObjectsHashTable];
        _overlay = [[IPPikachuView alloc] initWithFrame:CGRectMake(0, 0, 64, 44)];
        _overlay.hidden = YES;
    }
    return self;
}

- (void)start {
    IPReloadPreferences();

    if (!self.displayLink) {
        self.displayLink = [CADisplayLink displayLinkWithTarget:self
                                                         selector:@selector(tick:)];
        if (@available(iOS 15.0, *)) {
            self.displayLink.preferredFrameRateRange = CAFrameRateRangeMake(30, 60, 60);
        } else {
            self.displayLink.preferredFramesPerSecond = 60;
        }
        [self.displayLink addToRunLoop:[NSRunLoop mainRunLoop]
                               forMode:NSRunLoopCommonModes];
    }

    if (!self.scanTimer) {
        self.scanTimer = [NSTimer scheduledTimerWithTimeInterval:1.0
                                                            target:self
                                                          selector:@selector(scanTimerFired:)
                                                          userInfo:nil
                                                           repeats:YES];
    }
    [self scanForCandidates];
}

- (void)registerCandidate:(UIView *)view {
    if (![view isKindOfClass:[UIView class]]) return;
    if (view == self.overlay) return;
    if (![self.candidates containsObject:view]) {
        [self.candidates addObject:view];
    }
}

- (BOOL)isCandidateClassName:(NSString *)className {
    if (!className) return NO;
    BOOL aperture = [className containsString:@"SystemAperture"];
    BOOL container = [className containsString:@"Container"];
    BOOL content = [className containsString:@"ContainerViewContentView"];
    return aperture && (container || content);
}

- (void)scanView:(UIView *)view depth:(NSUInteger)depth {
    if (!view || depth > 14) return;

    NSString *className = NSStringFromClass([view class]);
    if ([className isEqualToString:@"SBSystemApertureWindow"] &&
        [view isKindOfClass:[UIWindow class]]) {
        self.fallbackWindow = (UIWindow *)view;
    }
    if ([self isCandidateClassName:className]) {
        [self registerCandidate:view];
    }

    for (UIView *subview in view.subviews) {
        [self scanView:subview depth:depth + 1];
    }
}

- (void)scanForCandidates {
    self.lastScanTime = [NSDate timeIntervalSinceReferenceDate];
    @try {
        for (UIWindow *window in [UIApplication sharedApplication].windows) {
            [self scanView:window depth:0];
        }
    } @catch (__unused NSException *exception) {
        // SpringBoard internals vary by iOS build. Failing a scan should
        // never take SpringBoard down; the next scan can try again.
    }
}

- (void)scanTimerFired:(NSTimer *)timer {
    // A light periodic scan copes with the aperture hierarchy being rebuilt
    // after resprings, calls, recording, or major Dynamic Island changes.
    [self scanForCandidates];
}

- (BOOL)currentIslandRect:(CGRect *)outRect
                   window:(UIWindow **)outWindow
             cornerRadius:(CGFloat *)outRadius {
    NSMutableArray<UIView *> *validViews = [NSMutableArray array];
    NSMutableArray<NSValue *> *validRects = [NSMutableArray array];
    UIView *largestView = nil;
    CGRect largestRect = CGRectZero;
    CGFloat largestArea = 0;

    for (UIView *view in self.candidates.allObjects) {
        if (!view.window || view.hidden || view.alpha < 0.03 ||
            view.layer.opacity < 0.03) {
            continue;
        }
        CGRect rect = [view convertRect:view.bounds toView:view.window];
        CGFloat width = CGRectGetWidth(rect);
        CGFloat height = CGRectGetHeight(rect);
        if (!isfinite(rect.origin.x) || !isfinite(rect.origin.y) ||
            width < 18.0 || height < 18.0 ||
            width > CGRectGetWidth(view.window.bounds) + 2.0 ||
            height > 300.0) {
            continue;
        }
        // Ignore a full-screen container if a future iOS version exposes one.
        if (width > CGRectGetWidth(view.window.bounds) * 0.98 &&
            height > CGRectGetHeight(view.window.bounds) * 0.55) {
            continue;
        }

        [validViews addObject:view];
        [validRects addObject:[NSValue valueWithCGRect:rect]];
        CGFloat area = width * height;
        if (area > largestArea) {
            largestArea = area;
            largestView = view;
            largestRect = rect;
        }
    }

    if (largestView) {
        CGRect unionRect = largestRect;
        for (NSUInteger i = 0; i < validViews.count; i++) {
            UIView *view = validViews[i];
            if (view.window != largestView.window) continue;
            CGRect rect = validRects[i].CGRectValue;
            // Only union pieces that plausibly belong to the same island.
            if (CGRectGetMaxY(rect) < CGRectGetMinY(largestRect) - 90.0 ||
                CGRectGetMinY(rect) > CGRectGetMaxY(largestRect) + 90.0) {
                continue;
            }
            unionRect = CGRectUnion(unionRect, rect);
        }

        if (CGRectGetWidth(unionRect) >= 70.0 &&
            CGRectGetHeight(unionRect) >= 26.0 &&
            CGRectGetHeight(unionRect) <= 300.0) {
            CGFloat radius = largestView.layer.cornerRadius;
            if (radius <= 0.5 || CGRectGetHeight(unionRect) > 52.0) {
                radius = MIN(CGRectGetHeight(unionRect) / 2.0, 38.0);
            }
            if (outRect) *outRect = unionRect;
            if (outWindow) *outWindow = largestView.window;
            if (outRadius) *outRadius = radius;
            return YES;
        }
    }

    // Fallback for a changed private hierarchy: use the physical island
    // geometry on a portrait Dynamic Island iPhone. This keeps the runner
    // visible, although only the container path above can adapt precisely.
    UIWindow *window = self.fallbackWindow;
    if (window && !window.hidden && window.alpha > 0.03 &&
        CGRectGetHeight(window.bounds) > CGRectGetWidth(window.bounds)) {
        CGFloat scale = CGRectGetWidth(window.bounds) / 430.0;
        CGRect rect = CGRectMake((CGRectGetWidth(window.bounds) - 126.0 * scale) / 2.0,
                                 11.0 * scale,
                                 126.0 * scale,
                                 37.0 * scale);
        if (outRect) *outRect = rect;
        if (outWindow) *outWindow = window;
        if (outRadius) *outRadius = CGRectGetHeight(rect) / 2.0;
        return YES;
    }

    return NO;
}

- (void)tick:(CADisplayLink *)displayLink {
    if (!gIPEnabled) {
        self.overlay.hidden = YES;
        self.lastTimestamp = displayLink.timestamp;
        return;
    }

    CFTimeInterval dt = self.lastTimestamp > 0
        ? MIN(MAX(displayLink.timestamp - self.lastTimestamp, 0.0), 0.10)
        : 0.0;
    self.lastTimestamp = displayLink.timestamp;
    self.lapFraction += dt * gIPLapsPerSecond;
    self.lapFraction -= floor(self.lapFraction);

    CGRect islandRect = CGRectZero;
    UIWindow *window = nil;
    CGFloat cornerRadius = 0;
    if (![self currentIslandRect:&islandRect window:&window cornerRadius:&cornerRadius]) {
        self.overlay.hidden = YES;
        if ([NSDate timeIntervalSinceReferenceDate] - self.lastScanTime > 0.75) {
            [self scanForCandidates];
        }
        return;
    }

    if (self.overlay.superview != window) {
        [self.overlay removeFromSuperview];
        [window addSubview:self.overlay];
    }
    if (window.subviews.lastObject != self.overlay) {
        [window bringSubviewToFront:self.overlay];
    }

    IPBorderPoint border = IPPointOnRoundedRect(islandRect, cornerRadius,
                                                 self.lapFraction);

    // Near the bottom it is a little larger; near the top it is smaller.
    // That gives depth and also stops the ears being cut off by the screen.
    CGFloat depthScale = 0.78 + border.depth * 0.30;
    CGFloat scale = 0.59 * depthScale * gIPSizeMultiplier;
    CGFloat outwardOffset = 6.5 * scale / 0.59;

    CGPoint center = CGPointMake(border.point.x + border.outward.x * outwardOffset,
                                 border.point.y + border.outward.y * outwardOffset);

    // The physical island is only about 11pt from the top of the display.
    // Keep most of the character on-screen there instead of letting it look
    // stuck or sliced by the top edge; its feet then sit just inside the
    // top border for that short stretch.
    CGFloat halfWidth = 32.0 * scale;
    CGFloat halfHeight = 22.0 * scale;
    center.x = MIN(MAX(center.x, halfWidth * 0.72),
                   CGRectGetWidth(window.bounds) - halfWidth * 0.72);
    center.y = MIN(MAX(center.y, halfHeight * 0.78),
                   CGRectGetHeight(window.bounds) - halfHeight * 0.72);

    self.overlay.hidden = NO;
    self.overlay.center = center;
    self.overlay.transform = CGAffineTransformScale(
        CGAffineTransformMakeRotation(border.tangentAngle), scale, scale);

    CGFloat travelled = self.lapFraction * border.perimeter;
    self.overlay.legPhase = ((NSInteger)floor(travelled / 9.0) % 2) == 0;
}

@end

#pragma mark - Optional private-class hooks

typedef void (*IPVoidIMP)(id, SEL);
static IPVoidIMP gIPOriginalContainerLayout = NULL;
static IPVoidIMP gIPOriginalContentLayout = NULL;
static IPVoidIMP gIPOriginalApertureVCLayout = NULL;

static void IPContainerLayoutSubviews(id self, SEL _cmd) {
    if (gIPOriginalContainerLayout) gIPOriginalContainerLayout(self, _cmd);
    [[IPManager sharedManager] registerCandidate:(UIView *)self];
}

static void IPContentLayoutSubviews(id self, SEL _cmd) {
    if (gIPOriginalContentLayout) gIPOriginalContentLayout(self, _cmd);
    [[IPManager sharedManager] registerCandidate:(UIView *)self];
}

static void IPApertureVCLayout(id self, SEL _cmd) {
    if (gIPOriginalApertureVCLayout) gIPOriginalApertureVCLayout(self, _cmd);
    UIView *view = nil;
    if ([self respondsToSelector:@selector(view)]) {
        view = [self view];
    }
    if (view) {
        [[IPManager sharedManager] scanView:view depth:0];
    }
}

static BOOL IPInstallHook(Class cls, SEL selector, IMP replacement, IPVoidIMP *original) {
    if (!cls || !selector || !replacement || !original || *original) return NO;
    Method method = class_getInstanceMethod(cls, selector);
    if (!method) return NO;

    IMP originalIMP = method_getImplementation(method);
    const char *types = method_getTypeEncoding(method);
    *original = (IPVoidIMP)originalIMP;

    // If the private class inherits the method, add an override to that class
    // only. Replacing the inherited Method directly would alter UIView.
    if (!class_addMethod(cls, selector, replacement, types)) {
        method_setImplementation(method, replacement);
    }
    return YES;
}

static void IPInstallHooks(void) {
    IPInstallHook(NSClassFromString(@"SBSystemApertureContainerView"),
                  @selector(layoutSubviews),
                  (IMP)IPContainerLayoutSubviews,
                  &gIPOriginalContainerLayout);
    IPInstallHook(NSClassFromString(@"_SBSystemApertureContainerViewContentView"),
                  @selector(layoutSubviews),
                  (IMP)IPContentLayoutSubviews,
                  &gIPOriginalContentLayout);
    IPInstallHook(NSClassFromString(@"SBSystemApertureViewController"),
                  @selector(viewDidLayoutSubviews),
                  (IMP)IPApertureVCLayout,
                  &gIPOriginalApertureVCLayout);
}

%ctor {
    @autoreleasepool {
        NSString *bundleID = [NSBundle mainBundle].bundleIdentifier;
        if (![bundleID isEqualToString:@"com.apple.springboard"]) return;

        IPReloadPreferences();
        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(),
                                        NULL,
                                        IPPreferencesChanged,
                                        (__bridge CFStringRef)kIPPreferencesNotification,
                                        NULL,
                                        CFNotificationSuspensionBehaviorDeliverImmediately);

        // 设置页改完参数后即使通知没送到，也每隔 2 秒对一次偏好，避免岛上皮卡丘不动。
        [NSTimer scheduledTimerWithTimeInterval:2.0
                                        repeats:YES
                                          block:^(NSTimer *timer) {
            IPReloadPreferences();
        }];

        dispatch_async(dispatch_get_main_queue(), ^{
            IPInstallHooks();
            [[IPManager sharedManager] start];

            // Private classes and the aperture window can appear a little
            // after SpringBoard starts, so retry briefly without polling
            // forever at a high rate.
            for (NSNumber *delay in @[@0.5, @1.5, @3.0, @6.0]) {
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
                                             (int64_t)(delay.doubleValue * NSEC_PER_SEC)),
                               dispatch_get_main_queue(), ^{
                    IPInstallHooks();
                    [[IPManager sharedManager] scanForCandidates];
                });
            }
        });
    }
}
