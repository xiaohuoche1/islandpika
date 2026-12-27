#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>
#import <ImageIO/ImageIO.h>
#import <AVFoundation/AVFoundation.h>
#import <math.h>

static NSString * const kIPPreferencesPath = @"/var/mobile/Library/Preferences/com.jiboteng.islandpika.plist";
static NSString * const kIPPreferencesDomain = @"com.jiboteng.islandpika";
static NSString * const kIPPreferencesNotification = @"com.jiboteng.islandpika/preferences.changed";
static NSString * const kIPCustomImagePaths[] = { @"/var/mobile/Library/IslandPika/custom.png", @"/var/mobile/Library/Preferences/IslandPika/custom.png" };
static const int kIPCustomImagePathCount = 2;

static BOOL gIPEnabled = YES;
static BOOL gIPPikachu = YES;
static BOOL gIPPig = NO;
static BOOL gIPSimulatedIsland = YES;
static BOOL gIPUseCustomImage = NO;
static BOOL gIPInteractive = YES;
static BOOL gIPChargingSleep = YES;
static BOOL gIPMusicBoost = YES;
static BOOL gIPNotificationPeek = YES;
static CGFloat gIPLapsPerSecond = 0.30;
static CGFloat gIPSizeMultiplier = 1.0;
static UIImage *gIPCustomImage = nil;
static NSTimeInterval gIPCustomImageModifiedTime = 0;

static NSString *IPExistingCustomImagePath(NSTimeInterval *outModified) {
    NSFileManager *fm = [NSFileManager defaultManager];
    for (int i = 0; i < kIPCustomImagePathCount; i++) {
        NSDictionary *attributes = [fm attributesOfItemAtPath:kIPCustomImagePaths[i] error:nil];
        NSTimeInterval modified = [attributes[NSFileModificationDate] timeIntervalSince1970];
        if (modified > 0) {
            if (outModified) *outModified = modified;
            return kIPCustomImagePaths[i];
        }
    }
    if (outModified) *outModified = 0;
    return nil;
}

// 用 ImageIO 生成缩略图来解码：无论用户塞进来多大的图，解码上限都是 256px，
// 不会在 SpringBoard 里整张解码造成内存暴涨被系统杀掉。
static UIImage *IPDecodeCustomImage(NSString *path) {
    if (path.length == 0) return nil;
    NSURL *url = [NSURL fileURLWithPath:path];
    CGImageSourceRef source = CGImageSourceCreateWithURL((__bridge CFURLRef)url, NULL);
    if (!source) return nil;

    NSDictionary *options = @{
        (id)kCGImageSourceCreateThumbnailFromImageAlways: @YES,
        (id)kCGImageSourceCreateThumbnailWithTransform: @YES,
        (id)kCGImageSourceThumbnailMaxPixelSize: @(256),
        (id)kCGImageSourceShouldCacheImmediately: @YES,
    };
    CGImageRef thumbnail = CGImageSourceCreateThumbnailAtIndex(
        source, 0, (__bridge CFDictionaryRef)options);
    CFRelease(source);
    if (!thumbnail) return nil;

    UIImage *image = [UIImage imageWithCGImage:thumbnail
                                         scale:2.0
                                   orientation:UIImageOrientationUp];
    CGImageRelease(thumbnail);
    return image;
}

static void IPLoadCustomImageIfNeeded(BOOL force) {
    NSTimeInterval modified = 0;
    NSString *path = IPExistingCustomImagePath(&modified);
    if (!force && modified == gIPCustomImageModifiedTime) return;
    gIPCustomImageModifiedTime = modified;

    UIImage *image = nil;
    @try {
        image = IPDecodeCustomImage(path);
    } @catch (__unused NSException *exception) {
        image = nil;
    }
    gIPCustomImage = image;
}

static id IPPrefValue(NSString *key) {
    // 优先走 cfprefsd（和设置 App 写入的完全同一个域，不依赖 plist 是否已落盘）
    id value = nil;
    CFPropertyListRef copied = CFPreferencesCopyAppValue((__bridge CFStringRef)key,
                                                        (__bridge CFStringRef)kIPPreferencesDomain);
    if (copied) {
        value = (__bridge_transfer id)copied;
    }
    if (!value) {
        // 兜底：直接读 plist（有些越狱环境 cfprefsd 还没刷新）
        NSDictionary *filePrefs = [NSDictionary dictionaryWithContentsOfFile:kIPPreferencesPath];
        if ([filePrefs isKindOfClass:[NSDictionary class]]) {
            value = filePrefs[key];
        }
    }
    return value;
}

static void IPReloadPreferences(void) {
    NSNumber *enabled = IPPrefValue(@"enabled");
    NSNumber *pikachu = IPPrefValue(@"pikachuEnabled");
    NSNumber *pig = IPPrefValue(@"pigEnabled");
    NSNumber *simulatedIsland = IPPrefValue(@"simulatedIsland");
    NSNumber *useCustomImage = IPPrefValue(@"useCustomImage");
    NSNumber *speed = IPPrefValue(@"lapsPerSecond");
    NSNumber *size = IPPrefValue(@"sizeMultiplier");
    NSNumber *interactive = IPPrefValue(@"interactive");
    NSNumber *chargingSleep = IPPrefValue(@"chargingSleep");
    NSNumber *musicBoost = IPPrefValue(@"musicBoost");
    NSNumber *notificationPeek = IPPrefValue(@"notificationPeek");

    gIPEnabled = [enabled isKindOfClass:[NSNumber class]] ? enabled.boolValue : YES;
    gIPPikachu = [pikachu isKindOfClass:[NSNumber class]] ? pikachu.boolValue : YES;
    gIPPig = [pig isKindOfClass:[NSNumber class]] ? pig.boolValue : NO;
    gIPSimulatedIsland = [simulatedIsland isKindOfClass:[NSNumber class]]
        ? simulatedIsland.boolValue : YES;
    gIPUseCustomImage = [useCustomImage isKindOfClass:[NSNumber class]]
        ? useCustomImage.boolValue : NO;
    gIPLapsPerSecond = [speed isKindOfClass:[NSNumber class]]
        ? MIN(MAX(speed.doubleValue, 0.05), 0.80) : 0.30;
    gIPSizeMultiplier = [size isKindOfClass:[NSNumber class]]
        ? MIN(MAX(size.doubleValue, 0.50), 2.00) : 1.0;
    gIPInteractive = [interactive isKindOfClass:[NSNumber class]]
        ? interactive.boolValue : YES;
    gIPChargingSleep = [chargingSleep isKindOfClass:[NSNumber class]]
        ? chargingSleep.boolValue : YES;
    gIPMusicBoost = [musicBoost isKindOfClass:[NSNumber class]]
        ? musicBoost.boolValue : YES;
    gIPNotificationPeek = [notificationPeek isKindOfClass:[NSNumber class]]
        ? notificationPeek.boolValue : YES;
    IPLoadCustomImageIfNeeded(NO);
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

static void IPDrawPig(CGContextRef ctx, BOOL legPhase) {
    UIColor *base = IPColor(1.00, 0.63, 0.74, 1.0);
    UIColor *light = IPColor(1.00, 0.80, 0.87, 1.0);
    UIColor *dark = IPColor(0.87, 0.43, 0.57, 1.0);
    UIColor *snout = IPColor(1.00, 0.74, 0.82, 1.0);
    UIColor *ink = IPColor(0.32, 0.10, 0.18, 1.0);
    CGFloat swing = legPhase ? 1.5 : -1.5;
    CGFloat bob = legPhase ? -0.7 : 0.7;
    CGContextTranslateCTM(ctx, 0, bob);

    CGContextSaveGState(ctx);
    CGContextSetFillColorWithColor(ctx, IPColor(0, 0, 0, 0.24).CGColor);
    CGContextFillEllipseInRect(ctx, CGRectMake(-17, 12.5, 34, 6));
    CGContextRestoreGState(ctx);

    // 卷尾巴
    CGContextSaveGState(ctx);
    CGContextSetStrokeColorWithColor(ctx, dark.CGColor);
    CGContextSetLineWidth(ctx, 1.5);
    CGContextBeginPath(ctx);
    for (int i = 0; i <= 44; i++) {
        CGFloat t = (CGFloat)i / 44.0;
        CGFloat angle = t * 6.6;
        CGFloat r = 1.0 + 4.4 * (1.0 - t);
        CGFloat x = -13.5 + cos(angle) * r;
        CGFloat y = -1.5 + sin(angle) * r;
        if (i == 0) CGContextMoveToPoint(ctx, x, y); else CGContextAddLineToPoint(ctx, x, y);
    }
    CGContextStrokePath(ctx);
    CGContextRestoreGState(ctx);

    // 四条腿（前后交替摆动）
    CGFloat legX[] = {-8.5, -3.5, 6.0, 11.0};
    for (int i = 0; i < 4; i++) {
        CGFloat phase = (i == 0 || i == 3) ? swing : -swing;
        UIBezierPath *leg = [UIBezierPath bezierPathWithRoundedRect:
            CGRectMake(legX[i] + phase - 1.9, 7.5, 3.8, 9.0) cornerRadius:1.9];
        [dark setFill];
        [leg fill];
    }

    // 身体
    UIBezierPath *body = [UIBezierPath bezierPathWithOvalInRect:
        CGRectMake(-14.5, -10.0, 27.0, 21.0)];
    [base setFill];
    [body fill];

    // 头
    UIBezierPath *head = [UIBezierPath bezierPathWithOvalInRect:
        CGRectMake(1.0, -11.5, 19.5, 19.0)];
    [base setFill];
    [head fill];

    // 耳朵
    CGPoint earL[] = { CGPointMake(4.0, -9.0), CGPointMake(6.6, -16.4), CGPointMake(10.4, -9.4) };
    CGPoint earR[] = { CGPointMake(10.6, -9.6), CGPointMake(14.4, -15.6), CGPointMake(17.0, -8.0) };
    IPDrawPolygon(ctx, earL, 3, dark, IPColor(0.62, 0.26, 0.38, 0.5));
    IPDrawPolygon(ctx, earR, 3, dark, IPColor(0.62, 0.26, 0.38, 0.5));

    // 猪鼻
    UIBezierPath *nose = [UIBezierPath bezierPathWithRoundedRect:
        CGRectMake(15.0, -2.2, 8.0, 6.6) cornerRadius:3.3];
    [snout setFill];
    [nose fill];
    [dark setStroke];
    nose.lineWidth = 0.7;
    [nose stroke];
    CGContextSetFillColorWithColor(ctx, ink.CGColor);
    CGContextFillEllipseInRect(ctx, CGRectMake(16.9, 0.0, 1.7, 2.4));
    CGContextFillEllipseInRect(ctx, CGRectMake(19.6, 0.0, 1.7, 2.4));

    // 眼睛（带高光）
    CGContextSetFillColorWithColor(ctx, ink.CGColor);
    CGContextFillEllipseInRect(ctx, CGRectMake(10.0, -7.0, 2.7, 2.9));
    CGContextSetFillColorWithColor(ctx, IPColor(1, 1, 1, 0.95).CGColor);
    CGContextFillEllipseInRect(ctx, CGRectMake(10.6, -6.6, 1.0, 1.1));

    // 腮红 + 笑嘴
    CGContextSetFillColorWithColor(ctx, IPColor(1.0, 0.45, 0.55, 0.42).CGColor);
    CGContextFillEllipseInRect(ctx, CGRectMake(6.2, -0.6, 4.0, 2.6));
    CGContextSetStrokeColorWithColor(ctx, ink.CGColor);
    CGContextSetLineWidth(ctx, 0.9);
    CGContextBeginPath(ctx);
    CGContextAddArc(ctx, 13.4, 2.4, 2.6, 0.18 * M_PI, 0.82 * M_PI, 0);
    CGContextStrokePath(ctx);

    // 额头高光
    CGContextSetFillColorWithColor(ctx, IPColor(1, 1, 1, 0.38).CGColor);
    CGContextFillEllipseInRect(ctx, CGRectMake(4.0, -9.4, 6.0, 3.4));
}

@interface IPPikachuView : UIView
@property (nonatomic, assign) BOOL legPhase;
@property (nonatomic, assign) NSInteger petStyle;
@property (nonatomic, strong) UIImage *customImage;
@property (nonatomic, copy) void (^onTap)(IPPikachuView *pet);
@property (nonatomic, copy) void (^onDoubleTap)(IPPikachuView *pet);
@property (nonatomic, copy) void (^onLongPress)(IPPikachuView *pet);
@end

@implementation IPPikachuView {
    NSTimeInterval _lastTapTime;
    NSTimer *_longPressTimer;
    BOOL _longPressFired;
    BOOL _touchActive;
}

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.backgroundColor = [UIColor clearColor];
        self.opaque = NO;
        // 只有宠物本身接收触摸，命中区在 pointInside: 里收窄，
        // 其余区域的触摸仍然穿透给 SpringBoard / 灵动岛。
        self.userInteractionEnabled = YES;
        self.multipleTouchEnabled = NO;
        self.contentMode = UIViewContentModeRedraw;
        self.layer.zPosition = 9999.0;
    }
    return self;
}

- (BOOL)pointInside:(CGPoint)point withEvent:(UIEvent *)event {
    if (!gIPEnabled || !gIPInteractive || self.hidden) return NO;
    // 命中区比画出来的稍大一点，手指更容易点到
    CGRect hitRect = CGRectInset(self.bounds, -22.0, -18.0);
    return CGRectContainsPoint(hitRect, point);
}

- (void)longPressTimerFired:(NSTimer *)timer {
    _longPressTimer = nil;
    if (!_touchActive) return;
    _longPressFired = YES;
    if (self.onLongPress) self.onLongPress(self);
}

- (void)touchesBegan:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    if (!gIPEnabled || !gIPInteractive) {
        [super touchesBegan:touches withEvent:event];
        return;
    }
    _touchActive = YES;
    _longPressFired = NO;
    [_longPressTimer invalidate];
    _longPressTimer = [NSTimer timerWithTimeInterval:0.45
                                              target:self
                                            selector:@selector(longPressTimerFired:)
                                            userInfo:nil
                                             repeats:NO];
    [[NSRunLoop mainRunLoop] addTimer:_longPressTimer
                              forMode:NSRunLoopCommonModes];
}

- (void)touchesEnded:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    if (!gIPEnabled || !gIPInteractive) {
        [super touchesEnded:touches withEvent:event];
        return;
    }
    _touchActive = NO;
    [_longPressTimer invalidate];
    _longPressTimer = nil;
    if (_longPressFired) return;

    // 单击立刻有反应（跳一下+气泡）；0.3 秒内第二下再追加冲刺，
    // 双击不用等系统判定超时，手感更快。
    NSTimeInterval now = CACurrentMediaTime();
    BOOL isDoubleTap = (now - _lastTapTime) < 0.35;
    _lastTapTime = now;
    if (isDoubleTap) {
        if (self.onDoubleTap) self.onDoubleTap(self);
    } else {
        if (self.onTap) self.onTap(self);
    }
}

- (void)touchesCancelled:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    _touchActive = NO;
    [_longPressTimer invalidate];
    _longPressTimer = nil;
    if (!gIPEnabled || !gIPInteractive) {
        [super touchesCancelled:touches withEvent:event];
    }
}

- (void)setLegPhase:(BOOL)legPhase {
    if (_legPhase == legPhase) return;
    _legPhase = legPhase;
    [self setNeedsDisplay];
}

- (void)setPetStyle:(NSInteger)petStyle {
    if (_petStyle == petStyle) return;
    _petStyle = petStyle;
    [self setNeedsDisplay];
}

- (void)setCustomImage:(UIImage *)customImage {
    if (_customImage == customImage) return;
    _customImage = customImage;
    [self setNeedsDisplay];
}

- (void)drawRect:(CGRect)rect {
    @try {
        [self ip_drawPetInRect:rect];
    } @catch (__unused NSException *exception) {
        // 任何绘制异常都不能把 SpringBoard 带走
    }
}

- (void)ip_drawPetInRect:(CGRect)rect {
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    if (!ctx) return;

    CGContextTranslateCTM(ctx, CGRectGetMidX(rect), CGRectGetMidY(rect));
    CGContextSetLineCap(ctx, kCGLineCapRound);
    CGContextSetLineJoin(ctx, kCGLineJoinRound);

    if (self.petStyle == 1) {
        IPDrawPig(ctx, self.legPhase);
        return;
    }

    if (self.customImage) {
        CGSize imageSize = self.customImage.size;
        if (imageSize.width > 0 && imageSize.height > 0) {
            CGFloat bob = self.legPhase ? -0.7 : 0.7;
            CGContextTranslateCTM(ctx, 0, bob);
            CGContextSaveGState(ctx);
            CGContextSetFillColorWithColor(ctx, IPColor(0, 0, 0, 0.24).CGColor);
            CGContextFillEllipseInRect(ctx, CGRectMake(-16, 13.5, 32, 5.5));
            CGContextRestoreGState(ctx);

            CGFloat scale = MIN(56.0 / imageSize.width, 40.0 / imageSize.height);
            CGSize drawSize = CGSizeMake(imageSize.width * scale,
                                         imageSize.height * scale);
            CGRect drawRect = CGRectMake(-drawSize.width / 2.0,
                                         -drawSize.height / 2.0,
                                         drawSize.width,
                                         drawSize.height);
            CGContextSaveGState(ctx);
            CGContextSetInterpolationQuality(ctx, kCGInterpolationHigh);
            @try {
                [self.customImage drawInRect:drawRect];
            } @catch (__unused NSException *exception) {
                // 图片本身有问题就当作没图，不能让 SpringBoard 崩
            }
            CGContextRestoreGState(ctx);
            return;
        }
    }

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

@interface IPFallbackIslandView : UIView
@end

@implementation IPFallbackIslandView

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.backgroundColor = [UIColor blackColor];
        self.userInteractionEnabled = NO;
        self.layer.cornerCurve = kCACornerCurveContinuous;
        self.layer.shadowColor = [UIColor blackColor].CGColor;
        self.layer.shadowOpacity = 0.22;
        self.layer.shadowRadius = 5.0;
        self.layer.shadowOffset = CGSizeMake(0, 1.5);
    }
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    self.layer.cornerRadius = CGRectGetHeight(self.bounds) / 2.0;
    [self setNeedsDisplay];
}

- (void)drawRect:(CGRect)rect {
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    if (!ctx) return;
    CGFloat radius = MIN(5.0, CGRectGetHeight(rect) * 0.14);
    CGPoint lens = CGPointMake(CGRectGetMaxX(rect) - CGRectGetHeight(rect) * 0.52,
                               CGRectGetMidY(rect));
    CGContextSetFillColorWithColor(ctx, IPColor(0.05, 0.08, 0.14, 1.0).CGColor);
    CGContextFillEllipseInRect(ctx, CGRectMake(lens.x - radius, lens.y - radius,
                                               radius * 2.0, radius * 2.0));
    CGContextSetFillColorWithColor(ctx, IPColor(0.25, 0.45, 0.75, 0.85).CGColor);
    CGContextFillEllipseInRect(ctx, CGRectMake(lens.x - radius * 0.38,
                                               lens.y - radius * 0.38,
                                               radius * 0.76, radius * 0.76));
}

@end

#pragma mark - Manager

@interface IPManager : NSObject
@property (nonatomic, strong) NSHashTable<UIView *> *candidates;
@property (nonatomic, weak) UIWindow *fallbackWindow;
@property (nonatomic, strong) UIWindow *simulatedWindow;
@property (nonatomic, strong) IPFallbackIslandView *simulatedIslandView;
@property (nonatomic, strong) NSArray<IPPikachuView *> *pets;
@property (nonatomic, strong) UILabel *bubbleLabel;
@property (nonatomic, weak) IPPikachuView *bubbleAnchorPet;
@property (nonatomic, strong) CADisplayLink *displayLink;
@property (nonatomic, strong) NSTimer *scanTimer;
@property (nonatomic, assign) CFTimeInterval lastTimestamp;
@property (nonatomic, assign) CGFloat lapFraction;
@property (nonatomic, assign) NSTimeInterval lastScanTime;
@property (nonatomic, assign) NSTimeInterval firstMissingIslandTime;
// 互动状态。时间统一用 CACurrentMediaTime() / displayLink.timestamp，同一个时钟
@property (nonatomic, assign) NSTimeInterval jumpStartTime;
@property (nonatomic, assign) NSTimeInterval dashUntil;
@property (nonatomic, assign) NSTimeInterval pauseUntil;
@property (nonatomic, assign) NSTimeInterval wakeUntil;
@property (nonatomic, assign) NSTimeInterval bubbleUntil;
@property (nonatomic, assign) NSTimeInterval lastNotificationTime;
@property (nonatomic, assign) NSTimeInterval nextMusicBubbleTime;
@property (nonatomic, assign) NSTimeInterval nextLowBatteryBubbleTime;
@property (nonatomic, assign) NSTimeInterval nextSleepBubbleTime;
@property (nonatomic, assign) NSTimeInterval lastAudioCheckTime;
@property (nonatomic, assign) NSUInteger tapCycle;
@property (nonatomic, assign) BOOL isCharging;
@property (nonatomic, assign) BOOL audioPlaying;
@property (nonatomic, assign) BOOL sleeping;
@property (nonatomic, assign) float batteryLevel;
+ (instancetype)sharedManager;
- (void)start;
- (void)registerCandidate:(UIView *)view;
- (void)scanForCandidates;
- (void)scanView:(UIView *)view depth:(NSUInteger)depth;
- (void)handleNotificationPeek;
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
        _simulatedIslandView = [[IPFallbackIslandView alloc] initWithFrame:CGRectZero];
        _simulatedIslandView.hidden = YES;
        NSMutableArray *pets = [NSMutableArray array];
        for (NSInteger style = 0; style < 3; style++) {
            IPPikachuView *pet = [[IPPikachuView alloc] initWithFrame:
                                  CGRectMake(0, 0, 64, 54)];
            pet.petStyle = style;
            pet.hidden = YES;
            [pets addObject:pet];
        }
        _pets = pets;
        _batteryLevel = -1.0f;

        _bubbleLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        _bubbleLabel.font = [UIFont systemFontOfSize:13.0 weight:UIFontWeightSemibold];
        _bubbleLabel.textColor = [UIColor blackColor];
        _bubbleLabel.textAlignment = NSTextAlignmentCenter;
        _bubbleLabel.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.92];
        _bubbleLabel.layer.cornerRadius = 10.0;
        _bubbleLabel.layer.masksToBounds = YES;
        _bubbleLabel.layer.zPosition = 10000.0;
        _bubbleLabel.userInteractionEnabled = NO;
        _bubbleLabel.hidden = YES;

        __weak IPManager *weakSelf = self;
        for (IPPikachuView *pet in _pets) {
            pet.onTap = ^(IPPikachuView *view) { [weakSelf handleTapOnPet:view]; };
            pet.onDoubleTap = ^(IPPikachuView *view) { [weakSelf handleDoubleTapOnPet:view]; };
            pet.onLongPress = ^(IPPikachuView *view) { [weakSelf handleLongPressOnPet:view]; };
        }
    }
    return self;
}

#pragma mark - 互动

- (void)showBubble:(NSString *)text duration:(NSTimeInterval)duration anchor:(IPPikachuView *)pet {
    if (!text.length) return;
    if (![self.bubbleLabel.text isEqualToString:text]) {
        self.bubbleLabel.text = text;
        [self.bubbleLabel sizeToFit];
        CGRect frame = self.bubbleLabel.frame;
        frame.size.width = MAX(frame.size.width + 14.0, 26.0);
        frame.size.height = MAX(frame.size.height + 6.0, 22.0);
        self.bubbleLabel.frame = frame;
    }
    self.bubbleAnchorPet = pet;
    self.bubbleLabel.alpha = 1.0;
    self.bubbleLabel.hidden = NO;
    self.bubbleUntil = CACurrentMediaTime() + duration;
}

- (void)playHaptic {
    @try {
        UIImpactFeedbackGenerator *generator = [[UIImpactFeedbackGenerator alloc]
            initWithStyle:UIImpactFeedbackStyleLight];
        [generator impactOccurred];
    } @catch (__unused NSException *exception) {
        // 震动只是点缀，出错也不能影响宠物
    }
}

- (void)handleTapOnPet:(IPPikachuView *)pet {
    if (!gIPEnabled || !gIPInteractive) return;
    NSTimeInterval now = CACurrentMediaTime();
    self.jumpStartTime = now;
    self.pauseUntil = 0;
    self.wakeUntil = now + 3.0;
    NSArray *bubbles = @[@"⚡", @"❤️", @"♪"];
    [self showBubble:bubbles[self.tapCycle % bubbles.count] duration:0.9 anchor:pet];
    self.tapCycle += 1;
    [self playHaptic];
}

- (void)handleDoubleTapOnPet:(IPPikachuView *)pet {
    if (!gIPEnabled || !gIPInteractive) return;
    NSTimeInterval now = CACurrentMediaTime();
    self.jumpStartTime = now;
    self.dashUntil = now + 2.0;
    self.pauseUntil = 0;
    self.wakeUntil = now + 3.0;
    [self showBubble:@"💨" duration:1.0 anchor:pet];
    [self playHaptic];
}

- (void)handleLongPressOnPet:(IPPikachuView *)pet {
    if (!gIPEnabled || !gIPInteractive) return;
    NSTimeInterval now = CACurrentMediaTime();
    self.pauseUntil = now + 3.0;
    self.wakeUntil = now + 3.0;
    [self showBubble:@"👀" duration:1.6 anchor:pet];
    [self playHaptic];
}

- (void)handleNotificationPeek {
    if (!gIPEnabled || !gIPNotificationPeek) return;
    NSTimeInterval now = CACurrentMediaTime();
    if (now - self.lastNotificationTime < 1.0) return;
    self.lastNotificationTime = now;
    self.pauseUntil = now + 2.5;
    self.wakeUntil = now + 2.5;
    self.jumpStartTime = now;
    IPPikachuView *pet = nil;
    for (IPPikachuView *candidate in self.pets) {
        if (!candidate.hidden) { pet = candidate; break; }
    }
    [self showBubble:@"🔔" duration:1.4 anchor:pet];
}

- (void)updateBatteryState {
    @try {
        UIDevice *device = [UIDevice currentDevice];
        device.batteryMonitoringEnabled = YES;
        UIDeviceBatteryState state = device.batteryState;
        self.isCharging = (state == UIDeviceBatteryStateCharging ||
                           state == UIDeviceBatteryStateFull);
        self.batteryLevel = device.batteryLevel;
    } @catch (__unused NSException *exception) {
        self.isCharging = NO;
        self.batteryLevel = -1.0f;
    }
}

- (void)batteryStateChanged:(NSNotification *)notification {
    [self updateBatteryState];
}

- (void)start {
    IPReloadPreferences();
    [self updateBatteryState];
    NSNotificationCenter *center = [NSNotificationCenter defaultCenter];
    [center addObserver:self
               selector:@selector(batteryStateChanged:)
                   name:UIDeviceBatteryStateDidChangeNotification
                 object:nil];
    [center addObserver:self
               selector:@selector(batteryStateChanged:)
                   name:UIDeviceBatteryLevelDidChangeNotification
                 object:nil];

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
    if ([(NSArray *)self.pets containsObject:view] || view == self.simulatedIslandView) return;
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
            if (window == self.simulatedWindow) continue;
            [self scanView:window depth:0];
        }
    } @catch (__unused NSException *exception) {
        // SpringBoard internals vary by iOS build. Failing a scan should
        // never take SpringBoard down; the next scan can try again.
    }
}

- (void)scanTimerFired:(NSTimer *)timer {
    IPReloadPreferences();
    [self updateBatteryState];
    // A light periodic scan copes with the aperture hierarchy being rebuilt
    // after resprings, calls, recording, or major Dynamic Island changes.
    // While the current island is tracking normally, do not walk the whole
    // SpringBoard window tree every second.
    CGRect rect = CGRectZero;
    UIWindow *window = nil;
    CGFloat radius = 0;
    BOOL tracking = [self currentIslandRect:&rect window:&window cornerRadius:&radius];
    NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
    if (!tracking || now - self.lastScanTime > 10.0) {
        [self scanForCandidates];
    }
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

- (UIWindow *)ensureSimulatedWindow {
    if (self.simulatedWindow) return self.simulatedWindow;

    CGRect bounds = [UIScreen mainScreen].bounds;
    UIWindow *window = nil;
    if (@available(iOS 13.0, *)) {
        UIWindowScene *scene = [UIApplication sharedApplication].keyWindow.windowScene;
        if (!scene) {
            for (UIScene *candidate in [UIApplication sharedApplication].connectedScenes) {
                if ([candidate isKindOfClass:[UIWindowScene class]]) {
                    scene = (UIWindowScene *)candidate;
                    break;
                }
            }
        }
        if (scene) {
            window = [[UIWindow alloc] initWithWindowScene:scene];
            window.frame = bounds;
        }
    }
    if (!window) {
        window = [[UIWindow alloc] initWithFrame:bounds];
    }

    UIViewController *rootViewController = [[UIViewController alloc] init];
    rootViewController.view.backgroundColor = [UIColor clearColor];
    rootViewController.view.userInteractionEnabled = NO;
    window.rootViewController = rootViewController;
    window.backgroundColor = [UIColor clearColor];
    window.userInteractionEnabled = NO;
    window.windowLevel = UIWindowLevelStatusBar + 200.0;
    window.hidden = YES;
    self.simulatedWindow = window;
    return window;
}

- (CGRect)simulatedIslandRectInBounds:(CGRect)bounds {
    CGFloat shortSide = MIN(CGRectGetWidth(bounds), CGRectGetHeight(bounds));
    CGFloat scale = MIN(MAX(shortSide / 430.0, 0.78), 1.0);
    CGFloat width = 126.0 * scale;
    CGFloat height = 37.0 * scale;
    return CGRectMake((CGRectGetWidth(bounds) - width) / 2.0,
                      11.0 * scale,
                      width,
                      height);
}

- (BOOL)petVisibleForStyle:(NSInteger)style {
    if (!gIPEnabled) return NO;
    if (style == 0) return gIPPikachu;
    if (style == 1) return gIPPig;
    return gIPUseCustomImage && gIPCustomImage != nil;
}

- (void)hideAllPets {
    for (IPPikachuView *pet in self.pets) pet.hidden = YES;
}

- (void)tick:(CADisplayLink *)displayLink {
    if (!gIPEnabled) {
        [self hideAllPets];
        self.bubbleLabel.hidden = YES;
        self.simulatedIslandView.hidden = YES;
        self.simulatedWindow.hidden = YES;
        self.lastTimestamp = displayLink.timestamp;
        return;
    }

    CFTimeInterval dt = self.lastTimestamp > 0
        ? MIN(MAX(displayLink.timestamp - self.lastTimestamp, 0.0), 0.10)
        : 0.0;
    self.lastTimestamp = displayLink.timestamp;

    NSTimeInterval now = displayLink.timestamp;

    // 音乐播放检测：用 AVAudioSession 的公开标志，SpringBoard 里取不到就一直不触发，不会崩
    if (gIPMusicBoost && now - self.lastAudioCheckTime > 0.5) {
        self.lastAudioCheckTime = now;
        @try {
            self.audioPlaying = [AVAudioSession sharedInstance].isOtherAudioPlaying;
        } @catch (__unused NSException *exception) {
            self.audioPlaying = NO;
        }
    } else if (!gIPMusicBoost) {
        self.audioPlaying = NO;
    }

    // 运动状态：拖住/互动暂停、充电睡觉、低电量走慢、音乐加速
    BOOL paused = now < self.pauseUntil;
    BOOL chargingSleepActive = gIPChargingSleep && self.isCharging &&
                               now >= self.wakeUntil && !paused;
    BOOL lowBattery = !self.isCharging && self.batteryLevel >= 0.0f &&
                      self.batteryLevel <= 0.20f;
    BOOL musicActive = gIPMusicBoost && self.audioPlaying;
    self.sleeping = chargingSleepActive;

    if (!self.sleeping) {
        CGFloat multiplier = 1.0;
        if (paused) {
            multiplier = 0.0;
        } else {
            if (now < self.dashUntil) multiplier *= 3.0;
            if (musicActive) multiplier *= 1.6;
            if (lowBattery) multiplier *= 0.55;
        }
        self.lapFraction += dt * gIPLapsPerSecond * multiplier;
        self.lapFraction -= floor(self.lapFraction);
    }

    CGRect islandRect = CGRectZero;
    UIWindow *window = nil;
    CGFloat cornerRadius = 0;
    UIView *hostView = nil;
    CGRect hostBounds = CGRectZero;
    BOOL usingSimulatedIsland = NO;

    if ([self currentIslandRect:&islandRect window:&window cornerRadius:&cornerRadius]) {
        self.firstMissingIslandTime = 0;
        self.simulatedIslandView.hidden = YES;
        self.simulatedWindow.hidden = YES;
        hostView = window;
        hostBounds = window.bounds;
    } else {
        NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
        if (self.firstMissingIslandTime == 0) {
            self.firstMissingIslandTime = now;
        }
        if (now - self.lastScanTime > 0.75) {
            [self scanForCandidates];
        }

        // Give SpringBoard a moment to create the real Dynamic Island.
        // After that, iOS 15 and non-Dynamic-Island models get a simulated
        // island so the tweak still works across the full target range.
        if (!gIPSimulatedIsland || now - self.firstMissingIslandTime < 2.5) {
            [self hideAllPets];
            self.bubbleLabel.hidden = YES;
            self.simulatedIslandView.hidden = YES;
            self.simulatedWindow.hidden = YES;
            return;
        }

        UIWindow *simulatedWindow = [self ensureSimulatedWindow];
        simulatedWindow.frame = [UIScreen mainScreen].bounds;
        simulatedWindow.hidden = NO;
        hostView = simulatedWindow.rootViewController.view;
        hostBounds = simulatedWindow.bounds;
        islandRect = [self simulatedIslandRectInBounds:hostBounds];
        cornerRadius = CGRectGetHeight(islandRect) / 2.0;
        usingSimulatedIsland = YES;

        if (self.simulatedIslandView.superview != hostView) {
            [self.simulatedIslandView removeFromSuperview];
            [hostView addSubview:self.simulatedIslandView];
        }
        self.simulatedIslandView.frame = islandRect;
        self.simulatedIslandView.hidden = NO;
    }

    if (usingSimulatedIsland) {
        [hostView bringSubviewToFront:self.simulatedIslandView];
    }

    // 每只宠物在跑道上的起始位置错开，避免叠在一起
    static const CGFloat offsets[3] = { 0.0, 0.52, 0.26 };

    for (NSInteger index = 0; index < (NSInteger)self.pets.count; index++) {
        IPPikachuView *pet = self.pets[index];
        if (![self petVisibleForStyle:index]) {
            pet.hidden = YES;
            continue;
        }
        if (pet.superview != hostView) {
            [pet removeFromSuperview];
            [hostView addSubview:pet];
        }

        CGFloat fraction = self.lapFraction + offsets[index];
        fraction -= floor(fraction);

        IPBorderPoint border = IPPointOnRoundedRect(islandRect, cornerRadius, fraction);

        // Near the bottom it is a little larger; near the top it is smaller.
        // That gives depth and also stops the ears being cut off by the screen.
        CGFloat depthScale = 0.72 + border.depth * 0.32;
        CGFloat scale = 0.54 * depthScale * gIPSizeMultiplier;
        // Feet end near local y = +17. A 13-unit outward offset puts the legs
        // across the border line while keeping the body outside it.
        CGFloat outwardOffset = 13.0 * scale;

        CGPoint center = CGPointMake(border.point.x + border.outward.x * outwardOffset,
                                     border.point.y + border.outward.y * outwardOffset);

        CGFloat halfWidth = 32.0 * scale;
        CGFloat halfHeight = 22.0 * scale;
        center.x = MIN(MAX(center.x, halfWidth * 0.72),
                       CGRectGetWidth(hostBounds) - halfWidth * 0.72);
        center.y = MIN(MAX(center.y, halfHeight * 0.92),
                       CGRectGetHeight(hostBounds) - halfHeight * 0.72);

        // 点一下跳一下 + 转一圈；放音乐随节奏颠；睡着呼吸起伏
        CGFloat extraRotation = 0.0;
        CGFloat jumpOffset = 0.0;
        NSTimeInterval jumpAge = now - self.jumpStartTime;
        if (self.jumpStartTime > 0 && jumpAge >= 0 && jumpAge < 0.6) {
            CGFloat progress = jumpAge / 0.6;
            jumpOffset = sin(progress * M_PI) * 13.0;
            extraRotation += progress * M_PI * 2.0;
        }
        if (musicActive && !paused && !self.sleeping) {
            jumpOffset += fabs(sin(now * 9.0)) * 2.2;
        }
        if (self.sleeping) {
            scale *= 1.0 + 0.05 * sin(now * 2.2);
            extraRotation += 0.04 * sin(now * 2.2);
        } else if (paused) {
            extraRotation += 0.05 * sin(now * 3.0);
        } else if (lowBattery) {
            extraRotation += 0.06 * sin(now * 1.5);
        }
        center.x += border.outward.x * jumpOffset;
        center.y += border.outward.y * jumpOffset;

        if (index == 2) pet.customImage = gIPCustomImage;
        pet.hidden = NO;
        pet.center = center;
        pet.transform = CGAffineTransformScale(
            CGAffineTransformMakeRotation(border.tangentAngle + extraRotation), scale, scale);

        if (!self.sleeping && !paused) {
            CGFloat travelled = fraction * border.perimeter;
            pet.legPhase = ((NSInteger)floor(travelled / 9.0) % 2) == 0;
        }
    }

    for (IPPikachuView *pet in self.pets) {
        if (!pet.hidden) [hostView bringSubviewToFront:pet];
    }

    // 状态气泡：睡着 Zzz、放音乐 ♪、低电量 🪫，只在不显示互动气泡时冒
    if (now >= self.bubbleUntil) {
        IPPikachuView *anchor = self.bubbleAnchorPet;
        if (self.sleeping && now >= self.nextSleepBubbleTime) {
            [self showBubble:@"Zzz" duration:1.4 anchor:anchor];
            self.nextSleepBubbleTime = now + 2.6;
        } else if (musicActive && !paused && now >= self.nextMusicBubbleTime) {
            [self showBubble:@"♪" duration:1.2 anchor:anchor];
            self.nextMusicBubbleTime = now + 6.0;
        } else if (lowBattery && now >= self.nextLowBatteryBubbleTime) {
            [self showBubble:@"🪫" duration:1.4 anchor:anchor];
            self.nextLowBatteryBubbleTime = now + 18.0;
        }
    }

    [self layoutBubbleOnHost:hostView bounds:hostBounds now:now];
}

- (void)layoutBubbleOnHost:(UIView *)hostView bounds:(CGRect)hostBounds now:(NSTimeInterval)now {
    if (self.bubbleLabel.hidden) return;
    NSTimeInterval remaining = self.bubbleUntil - now;
    if (remaining <= 0) {
        self.bubbleLabel.hidden = YES;
        return;
    }
    if (self.bubbleLabel.superview != hostView) {
        [self.bubbleLabel removeFromSuperview];
        [hostView addSubview:self.bubbleLabel];
    }
    if (hostView.subviews.lastObject != self.bubbleLabel) {
        [hostView bringSubviewToFront:self.bubbleLabel];
    }
    // 气泡是宠物的兄弟视图，不跟着旋转，永远正着显示；贴在宠物外侧，压边收进来
    IPPikachuView *pet = self.bubbleAnchorPet;
    CGPoint petCenter = pet && !pet.hidden ? pet.center : CGPointMake(CGRectGetMidX(hostBounds) / 2.0,
                                                                    CGRectGetMinY(hostBounds) + 60.0);
    CGPoint bubbleCenter = CGPointMake(petCenter.x + 30.0, petCenter.y + 30.0);
    bubbleCenter.x = MIN(MAX(bubbleCenter.x, 20.0),
                         CGRectGetWidth(hostBounds) - 20.0);
    bubbleCenter.y = MIN(MAX(bubbleCenter.y, 16.0),
                         CGRectGetHeight(hostBounds) - 16.0);
    self.bubbleLabel.center = bubbleCenter;
    self.bubbleLabel.alpha = MIN(1.0, remaining / 0.35);
}

@end

#pragma mark - Optional private-class hooks

typedef void (*IPVoidIMP)(id, SEL);
typedef void (*IPBoolIMP)(id, SEL, BOOL);
static IPVoidIMP gIPOriginalContainerLayout = NULL;
static IPVoidIMP gIPOriginalContentLayout = NULL;
static IPVoidIMP gIPOriginalApertureVCLayout = NULL;
static IPBoolIMP gIPOriginalShortLookViewWillAppear = NULL;
static IPBoolIMP gIPOriginalLongLookViewWillAppear = NULL;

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

static void IPShortLookViewWillAppear(id self, SEL _cmd, BOOL animated) {
    if (gIPOriginalShortLookViewWillAppear) {
        gIPOriginalShortLookViewWillAppear(self, _cmd, animated);
    }
    [[IPManager sharedManager] handleNotificationPeek];
}

static void IPLongLookViewWillAppear(id self, SEL _cmd, BOOL animated) {
    if (gIPOriginalLongLookViewWillAppear) {
        gIPOriginalLongLookViewWillAppear(self, _cmd, animated);
    }
    [[IPManager sharedManager] handleNotificationPeek];
}

static BOOL IPInstallHookBool(Class cls, SEL selector, IMP replacement,
                              IPBoolIMP *original) {
    if (!cls || !selector || !replacement || !original || *original) return NO;
    Method method = class_getInstanceMethod(cls, selector);
    if (!method) return NO;

    IMP originalIMP = method_getImplementation(method);
    const char *types = method_getTypeEncoding(method);
    *original = (IPBoolIMP)originalIMP;

    // 与上面的 hook 一样做继承保护：不能直接改掉 UIViewController 自己的 viewWillAppear:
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
    // 通知探头：短横幅 / 长横幅出现时让宠物探一下头，类不存在就静默跳过
    IPInstallHookBool(NSClassFromString(@"NCNotificationShortLookViewController"),
                      @selector(viewWillAppear:),
                      (IMP)IPShortLookViewWillAppear,
                      &gIPOriginalShortLookViewWillAppear);
    IPInstallHookBool(NSClassFromString(@"NCNotificationLongLookViewController"),
                      @selector(viewWillAppear:),
                      (IMP)IPLongLookViewWillAppear,
                      &gIPOriginalLongLookViewWillAppear);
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
