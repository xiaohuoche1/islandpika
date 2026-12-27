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
static BOOL gIPDino = NO;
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
static BOOL gIPAvoidLandscape = YES;
static BOOL gIPAvoidGame = YES;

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
    NSNumber *dino = IPPrefValue(@"dinoEnabled");
    NSNumber *simulatedIsland = IPPrefValue(@"simulatedIsland");
    NSNumber *useCustomImage = IPPrefValue(@"useCustomImage");
    NSNumber *speed = IPPrefValue(@"lapsPerSecond");
    NSNumber *size = IPPrefValue(@"sizeMultiplier");
    NSNumber *interactive = IPPrefValue(@"interactive");
    NSNumber *chargingSleep = IPPrefValue(@"chargingSleep");
    NSNumber *musicBoost = IPPrefValue(@"musicBoost");
    NSNumber *notificationPeek = IPPrefValue(@"notificationPeek");
    NSNumber *avoidLandscape = IPPrefValue(@"avoidLandscape");
    NSNumber *avoidGame = IPPrefValue(@"avoidGame");

    gIPEnabled = [enabled isKindOfClass:[NSNumber class]] ? enabled.boolValue : YES;
    gIPPikachu = [pikachu isKindOfClass:[NSNumber class]] ? pikachu.boolValue : YES;
    gIPPig = [pig isKindOfClass:[NSNumber class]] ? pig.boolValue : NO;
    gIPDino = [dino isKindOfClass:[NSNumber class]] ? dino.boolValue : NO;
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
    gIPAvoidLandscape = [avoidLandscape isKindOfClass:[NSNumber class]]
        ? avoidLandscape.boolValue : YES;
    gIPAvoidGame = [avoidGame isKindOfClass:[NSNumber class]]
        ? avoidGame.boolValue : YES;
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

#pragma mark - 自动规避（横屏 / 游戏）

typedef id (*IPAnyIMP)(id, SEL);
typedef BOOL (*IPFlagIMP)(id, SEL);

static id IPAnyCall(id target, SEL selector) {
    if (!target || !selector) return nil;
    @try {
        if (![target respondsToSelector:selector]) return nil;
        IPAnyIMP imp = (IPAnyIMP)[target methodForSelector:selector];
        return imp ? imp(target, selector) : nil;
    } @catch (__unused NSException *exception) {
        return nil;
    }
}

static BOOL IPAnyBool(id target, SEL selector, BOOL *outValue) {
    if (!target || !selector) return NO;
    @try {
        if (![target respondsToSelector:selector]) return NO;
        IPFlagIMP imp = (IPFlagIMP)[target methodForSelector:selector];
        if (!imp) return NO;
        if (outValue) *outValue = imp(target, selector) ? YES : NO;
        return YES;
    } @catch (__unused NSException *exception) {
        return NO;
    }
}

// 横屏：主屏宽 > 高。SpringBoard 的 bounds 会随方向交换，比读状态栏方向更稳，
// 而且相机、视频、游戏这些横屏场景天然都命中。
static BOOL IPIsLandscape(void) {
    CGRect bounds = [UIScreen mainScreen].bounds;
    return CGRectGetWidth(bounds) > CGRectGetHeight(bounds) + 1.0;
}

static BOOL IPBundleIDLooksLikeGame(NSString *bundleID) {
    if (![bundleID isKindOfClass:[NSString class]] || bundleID.length == 0) return NO;
    static NSArray *prefixes = nil;
    if (!prefixes) {
        prefixes = @[ @"com.tencent.tmgp.", @"com.tencent.ig", @"com.miHoYo.", @"com.hoyoverse.",
                      @"com.netease.", @"com.hypergryph.", @"com.bluepoch.", @"com.eyougame.",
                      @"com.yostar.", @"com.bilibili.", @"com.garena.", @"com.roblox.",
                      @"com.supercell.", @"com.mojang.", @"com.epicgames.", @"com.ea.",
                      @"com.ubisoft.", @"com.gameloft.", @"com.king.", @"com.playrix.",
                      @"com.outfit7.", @"com.miniclip.", @"com.wooga.", @"com.rovio.",
                      @"com.kiloo.", @"com.lilith.", @"com.archosaur.", @"com.hermes.",
                      @"com.tgc.", @"com.percent.", @"com.papegames.", @"com.megafun." ];
    }
    for (NSString *prefix in prefixes) {
        if ([bundleID hasPrefix:prefix]) return YES;
    }
    NSString *lower = [bundleID lowercaseString];
    if ([lower containsString:@".game"] || [lower containsString:@"tmgp"]) return YES;
    return NO;
}

static BOOL IPAppDeclaresGameCategory(id app) {
    id info = IPAnyCall(app, NSSelectorFromString(@"applicationInfo"));
    id plist = IPAnyCall(info, NSSelectorFromString(@"infoPlist"));
    if (![plist isKindOfClass:[NSDictionary class]]) {
        plist = IPAnyCall(info, NSSelectorFromString(@"rawInfoPlist"));
    }
    if (![plist isKindOfClass:[NSDictionary class]]) return NO;
    id category = ((NSDictionary *)plist)[@"LSApplicationCategoryType"];
    return [category isKindOfClass:[NSString class]] &&
           [category isEqualToString:@"public.app-category.games"];
}

// 前台 App 的 bundle id；同时判断它是不是游戏。桌面（SpringBoard 前台）返回 nil。
// 结果缓存 1 秒，避免每帧都去遍历应用列表。
static NSString *IPFrontmostApp(BOOL *outIsGame) {
    static NSString *cachedID = nil;
    static BOOL cachedIsGame = NO;
    static NSTimeInterval cachedAt = 0;

    NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
    if (now - cachedAt < 1.0 && cachedAt > 0) {
        if (outIsGame) *outIsGame = cachedIsGame;
        return cachedID;
    }

    NSString *result = nil;
    BOOL isGame = NO;
    @try {
        Class controllerClass = NSClassFromString(@"SBApplicationController");
        id controller = IPAnyCall(controllerClass, NSSelectorFromString(@"sharedInstance"));
        NSArray *apps = IPAnyCall(controller, NSSelectorFromString(@"allApplications"));
        if ([apps isKindOfClass:[NSArray class]]) {
            for (id app in apps) {
                id state = IPAnyCall(app, NSSelectorFromString(@"processState"));
                BOOL foreground = NO;
                if (!IPAnyBool(state, NSSelectorFromString(@"isForeground"), &foreground)) {
                    IPAnyBool(state, NSSelectorFromString(@"foreground"), &foreground);
                }
                if (!foreground) continue;
                id bundleID = IPAnyCall(app, NSSelectorFromString(@"bundleIdentifier"));
                if (![bundleID isKindOfClass:[NSString class]] || [bundleID length] == 0) continue;
                result = bundleID;
                isGame = IPBundleIDLooksLikeGame(bundleID) || IPAppDeclaresGameCategory(app);
                break;
            }
        }
        if (!result) {
            UIApplication *application = [UIApplication sharedApplication];
            id front = IPAnyCall(application, NSSelectorFromString(@"_accessibilityFrontMostApplication"));
            if (!front) front = IPAnyCall(application, NSSelectorFromString(@"frontmostApplication"));
            id bundleID = IPAnyCall(front, NSSelectorFromString(@"bundleIdentifier"));
            if ([bundleID isKindOfClass:[NSString class]] && [bundleID length] > 0) {
                result = bundleID;
                isGame = IPBundleIDLooksLikeGame(bundleID);
            }
        }
    } @catch (__unused NSException *exception) {
        result = nil;
        isGame = NO;
    }

    cachedID = result;
    cachedIsGame = isGame;
    cachedAt = now;
    if (outIsGame) *outIsGame = isGame;
    return result;
}

// 所有宠物/边框/叼信的总闸：横屏、游戏，命中就整体收起
static BOOL IPShouldSuppress(void) {
    if (gIPAvoidLandscape && IPIsLandscape()) return YES;
    if (gIPAvoidGame) {
        BOOL isGame = NO;
        NSString *front = IPFrontmostApp(&isGame);
        if (isGame) return YES;
        // 前台是普通 App 时岛本身已经被盖住，宠物自然看不见；这里只管游戏
        if (front.length == 0) return NO;
    }
    return NO;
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

static void IPDrawDino(CGContextRef ctx, BOOL legPhase) {
    UIColor *base = IPColor(0.36, 0.77, 0.45, 1.0);
    UIColor *light = IPColor(0.64, 0.90, 0.67, 1.0);
    UIColor *dark = IPColor(0.19, 0.54, 0.30, 1.0);
    UIColor *ink = IPColor(0.05, 0.19, 0.11, 1.0);
    UIColor *white = IPColor(1.0, 1.0, 1.0, 1.0);
    CGFloat swing = legPhase ? 1.4 : -1.4;
    CGFloat bob = legPhase ? -0.7 : 0.7;
    CGContextTranslateCTM(ctx, 0, bob);

    // 影子
    CGContextSaveGState(ctx);
    CGContextSetFillColorWithColor(ctx, IPColor(0, 0, 0, 0.24).CGColor);
    CGContextFillEllipseInRect(ctx, CGRectMake(-17, 12.5, 35, 6));
    CGContextRestoreGState(ctx);

    // 尾巴：从屁股往左上甩，末端上翘
    CGContextSaveGState(ctx);
    CGContextSetStrokeColorWithColor(ctx, dark.CGColor);
    CGContextSetLineWidth(ctx, 4.0);
    CGContextSetLineCap(ctx, kCGLineCapRound);
    CGContextBeginPath(ctx);
    CGContextMoveToPoint(ctx, -11.0, 1.5);
    CGContextAddQuadCurveToPoint(ctx, -18.0, 4.0, -19.5, -4.0);
    CGContextStrokePath(ctx);
    CGContextRestoreGState(ctx);

    // 四条腿，前后交替
    CGFloat legX[] = {-7.5, -2.5, 4.0, 9.0};
    for (int i = 0; i < 4; i++) {
        CGFloat phase = (i == 0 || i == 3) ? swing : -swing;
        UIBezierPath *leg = [UIBezierPath bezierPathWithRoundedRect:
            CGRectMake(legX[i] + phase - 1.9, 7.0, 3.8, 9.2) cornerRadius:1.9];
        [dark setFill];
        [leg fill];
    }

    // 背上一排三角刺
    for (int i = 0; i < 4; i++) {
        CGFloat x = -9.0 + i * 4.6;
        CGFloat y = -8.0 + fabs(x) * 0.10;
        CGPoint tri[3] = {
            CGPointMake(x - 2.2, y),
            CGPointMake(x, y - 5.2),
            CGPointMake(x + 2.2, y)
        };
        IPDrawPolygon(ctx, tri, 3, dark, IPColor(0.13, 0.40, 0.22, 1.0));
    }

    // 身体
    UIBezierPath *body = [UIBezierPath bezierPathWithOvalInRect:
        CGRectMake(-14.5, -9.5, 26.0, 20.0)];
    [base setFill];
    [body fill];

    // 肚皮
    UIBezierPath *belly = [UIBezierPath bezierPathWithOvalInRect:
        CGRectMake(-8.5, 0.5, 15.0, 9.0)];
    [light setFill];
    [belly fill];

    // 头（右侧，略微抬高）
    UIBezierPath *head = [UIBezierPath bezierPathWithOvalInRect:
        CGRectMake(3.5, -13.5, 17.5, 17.0)];
    [base setFill];
    [head fill];

    // 吻部
    UIBezierPath *snout = [UIBezierPath bezierPathWithOvalInRect:
        CGRectMake(12.0, -5.5, 10.5, 8.0)];
    [base setFill];
    [snout fill];

    // 鼻孔和嘴
    CGContextSetFillColorWithColor(ctx, ink.CGColor);
    CGContextFillEllipseInRect(ctx, CGRectMake(19.0, -3.2, 1.6, 1.4));
    CGContextSetStrokeColorWithColor(ctx, ink.CGColor);
    CGContextSetLineWidth(ctx, 0.8);
    CGContextBeginPath(ctx);
    CGContextMoveToPoint(ctx, 15.2, 1.4);
    CGContextAddLineToPoint(ctx, 20.4, 1.4);
    CGContextStrokePath(ctx);

    // 眼睛
    CGContextSetFillColorWithColor(ctx, white.CGColor);
    CGContextFillEllipseInRect(ctx, CGRectMake(12.2, -9.4, 5.4, 5.4));
    CGContextSetFillColorWithColor(ctx, ink.CGColor);
    CGContextFillEllipseInRect(ctx, CGRectMake(13.7, -8.1, 2.6, 2.6));
    CGContextSetFillColorWithColor(ctx, IPColor(1, 1, 1, 0.85).CGColor);
    CGContextFillEllipseInRect(ctx, CGRectMake(14.2, -7.6, 1.0, 1.0));

    // 前爪
    IPDrawCapsule(ctx, CGPointMake(0.5, 3.6), 7.0, 3.2, -0.55, dark);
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

    if (self.petStyle == 3) {
        IPDrawDino(ctx, self.legPhase);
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
        self.backgroundColor = [UIColor clearColor];
        self.opaque = NO;
        self.userInteractionEnabled = NO;
        self.layer.shadowColor = [UIColor blackColor].CGColor;
        self.layer.shadowOpacity = 0.22;
        self.layer.shadowRadius = 5.0;
        self.layer.shadowOffset = CGSizeMake(0, 1.5);
    }
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGRect bounds = self.bounds;
    CGFloat width = CGRectGetWidth(bounds);
    CGFloat height = CGRectGetHeight(bounds);
    if (!isfinite(width) || !isfinite(height) || width < 2.0 || height < 2.0) {
        self.layer.shadowPath = NULL;
        return;
    }
    CGFloat radius = MIN(width, height) / 2.0;
    UIBezierPath *path = [UIBezierPath bezierPathWithRoundedRect:bounds
                                                       cornerRadius:radius];
    self.layer.shadowPath = path.CGPath;
    [self setNeedsDisplay];
}

- (void)drawRect:(CGRect)rect {
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    if (!ctx) return;
    CGFloat width = CGRectGetWidth(rect);
    CGFloat height = CGRectGetHeight(rect);
    if (!isfinite(width) || !isfinite(height) || width < 2.0 || height < 2.0) return;

    // 真机灵动岛是一条胶囊：圆角半径恒等于高度一半。半径超短边一半会让
    // CoreGraphics 断言，所以统一 clamp 一次。
    CGFloat radius = MIN(MIN(width, height) / 2.0, height / 2.0);
    if (!isfinite(radius) || radius <= 0.0) return;

    CGRect body = CGRectMake(0, 0, width, height);
    CGMutablePathRef path = CGPathCreateMutable();
    CGPathAddRoundedRect(path, NULL, body, radius, radius);

    CGContextSaveGState(ctx);
    CGContextAddPath(ctx, path);
    CGContextClip(ctx);

    // 主体：接近纯黑，顶部略亮，做出玻璃质感
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGFloat colors[8] = { 0.085f, 0.095f, 0.110f, 1.0f, 0.012f, 0.012f, 0.018f, 1.0f };
    CGFloat locations[2] = { 0.0f, 1.0f };
    CGGradientRef gradient = CGGradientCreateWithColorComponents(space, colors, locations, 2);
    if (gradient) {
        CGContextDrawLinearGradient(ctx, gradient, CGPointMake(0, 0),
                                    CGPointMake(0, height), 0);
        CGGradientRelease(gradient);
    }
    CGColorSpaceRelease(space);

    // 顶边一圈极淡的高光，让圆角轮廓清楚，不至于糊成黑块
    CGContextSetStrokeColorWithColor(ctx, IPColor(1.0, 1.0, 1.0, 0.08).CGColor);
    CGContextSetLineWidth(ctx, 1.0);
    CGContextAddPath(ctx, path);
    CGContextStrokePath(ctx);

    // 右侧摄像头：深灰环 + 冷色内点 + 一点反光
    CGFloat lensRadius = MIN(height * 0.20, width * 0.10);
    CGPoint lens = CGPointMake(width - height * 0.45, height / 2.0);
    CGContextSetFillColorWithColor(ctx, IPColor(0.10, 0.11, 0.13, 1.0).CGColor);
    CGContextFillEllipseInRect(ctx, CGRectMake(lens.x - lensRadius, lens.y - lensRadius,
                                               lensRadius * 2.0, lensRadius * 2.0));
    CGFloat inner = lensRadius * 0.62;
    CGContextSetFillColorWithColor(ctx, IPColor(0.04, 0.15, 0.30, 1.0).CGColor);
    CGContextFillEllipseInRect(ctx, CGRectMake(lens.x - inner, lens.y - inner,
                                               inner * 2.0, inner * 2.0));
    CGFloat glare = lensRadius * 0.20;
    CGContextSetFillColorWithColor(ctx, IPColor(0.34, 0.56, 0.86, 0.55).CGColor);
    CGContextFillEllipseInRect(ctx, CGRectMake(lens.x - inner * 0.45 - glare,
                                               lens.y - inner * 0.45 - glare,
                                               glare * 2.0, glare * 2.0));

    CGContextRestoreGState(ctx);
    CGPathRelease(path);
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
        for (NSInteger style = 0; style < 4; style++) {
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
    if (IPShouldSuppress()) return;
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

    // 被规避暂停的逐帧动画，条件解除后恢复
    if (self.displayLink.paused && gIPEnabled && !IPShouldSuppress()) {
        self.lastTimestamp = 0;
        self.displayLink.paused = NO;
    }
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
    if (IPShouldSuppress()) return NO;
    if (style == 0) return gIPPikachu;
    if (style == 1) return gIPPig;
    if (style == 2) return gIPUseCustomImage && gIPCustomImage != nil;
    if (style == 3) return gIPDino;
    return NO;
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

    // 横屏 / 游戏：立刻全部收起，并且把逐帧动画停掉。
    // scanTimer 每秒会检查一次，条件解除就重新开起来。
    if (IPShouldSuppress()) {
        [self hideAllPets];
        self.bubbleLabel.hidden = YES;
        self.simulatedIslandView.hidden = YES;
        self.simulatedWindow.hidden = YES;
        self.lastTimestamp = displayLink.timestamp;
        displayLink.paused = YES;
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
    static const CGFloat offsets[4] = { 0.0, 0.52, 0.26, 0.78 };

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



#pragma mark - ChargePet 模块（并入灵动岛宠物）

// ChargePet 0.1.0 — 锁屏充电宠物
// SpringBoard-only. Plug in: pet swims up from the bottom of the screen and
// bobs around with a battery bubble. Unplug: it swims away. Full: "充满啦".
// Reuses the IslandPika custom image when present; otherwise draws a simple
// Pikachu-ish pet. All private-class hooks are guarded: missing class or
// method simply means that extra never installs — it must never crash.

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>
#import <ImageIO/ImageIO.h>
#import <math.h>

static NSString * const kCPPreferencesPath = @"/var/mobile/Library/Preferences/com.jiboteng.islandpika.plist";
static NSString * const kCPPreferencesNotification = @"com.jiboteng.islandpika/preferences.changed";

static NSString * const kCPPreferencesDomain = @"com.jiboteng.islandpika";

// 设置 App 写的是 cfprefsd 里的域，plist 文件不一定马上落盘；两边合并读，
// 以 cfprefsd 为准，文件当兜底。这样改完设置立刻生效，不会读不到值。
static NSDictionary *CPMergedPreferences(void) {
    NSMutableDictionary *merged = [NSMutableDictionary dictionary];
    NSDictionary *filePrefs = [NSDictionary dictionaryWithContentsOfFile:kCPPreferencesPath];
    if ([filePrefs isKindOfClass:[NSDictionary class]]) {
        [merged addEntriesFromDictionary:filePrefs];
    }
    CFPropertyListRef copied = CFPreferencesCopyMultiple(
        NULL,
        (__bridge CFStringRef)kCPPreferencesDomain,
        kCFPreferencesCurrentUser,
        kCFPreferencesAnyHost);
    if (copied) {
        NSDictionary *live = (__bridge_transfer NSDictionary *)copied;
        if ([live isKindOfClass:[NSDictionary class]]) {
            [merged addEntriesFromDictionary:live];
        }
    }
    return merged;
}

static UIImage *gCPCustomImage = nil;
static NSTimeInterval gCPCustomImageModifiedTime = 0;

static NSString * const kCPCustomImagePaths[] = {
    @"/var/mobile/Library/IslandPika/custom.png",
    @"/var/mobile/Library/Preferences/IslandPika/custom.png",
};
static const int kCPCustomImagePathCount = 2;

static NSString *CPExistingCustomImagePath(NSTimeInterval *outModified) {
    NSFileManager *fm = [NSFileManager defaultManager];
    for (int i = 0; i < kCPCustomImagePathCount; i++) {
        NSDictionary *attributes = [fm attributesOfItemAtPath:kCPCustomImagePaths[i] error:nil];
        NSTimeInterval modified = [attributes[NSFileModificationDate] timeIntervalSince1970];
        if (modified > 0) {
            if (outModified) *outModified = modified;
            return kCPCustomImagePaths[i];
        }
    }
    if (outModified) *outModified = 0;
    return nil;
}

// 用 ImageIO 缩略图解码：用户塞多大的图，解码上限都只有 256px，
// 不会在 SpringBoard 里整图解码把内存撑爆进安全模式。
static UIImage *CPDecodeCustomImage(NSString *path) {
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

static void CPLoadCustomImageIfNeeded(BOOL force) {
    NSTimeInterval modified = 0;
    NSString *path = CPExistingCustomImagePath(&modified);
    if (!force && modified == gCPCustomImageModifiedTime) return;
    gCPCustomImageModifiedTime = modified;
    UIImage *image = nil;
    @try {
        image = CPDecodeCustomImage(path);
    } @catch (__unused NSException *exception) {
        image = nil;
    }
    gCPCustomImage = image;
}

static BOOL gCPEnabled = NO;
static BOOL gCPShowPercent = YES;
static CGFloat gCPSizeMultiplier = 1.0;

static void CPReloadPreferences(void) {
    NSDictionary *prefs = CPMergedPreferences();
    if (![prefs isKindOfClass:[NSDictionary class]]) {
        gCPEnabled = NO;
        gCPShowPercent = YES;
        gCPSizeMultiplier = 1.0;
        CPLoadCustomImageIfNeeded(YES);
        return;
    }
    NSNumber *enabled = prefs[@"chargePet"];
    NSNumber *showPercent = prefs[@"chargePetPercent"];
    NSNumber *size = prefs[@"chargePetSize"];
    gCPEnabled = enabled ? enabled.boolValue : NO;
    gCPShowPercent = showPercent ? showPercent.boolValue : YES;
    gCPSizeMultiplier = size ? MIN(MAX(size.doubleValue, 0.50), 2.00) : 1.0;
    CPLoadCustomImageIfNeeded(YES);
}

#pragma mark - Pet drawing (simplified, front-facing)

static UIColor *CPColor(CGFloat r, CGFloat g, CGFloat b, CGFloat a) {
    return [UIColor colorWithRed:r green:g blue:b alpha:a];
}

static void CPFillEllipse(CGContextRef ctx, CGRect rect, UIColor *fill) {
    CGContextSetFillColorWithColor(ctx, fill.CGColor);
    CGContextFillEllipseInRect(ctx, rect);
}

static void CPFillPolygon(CGContextRef ctx, const CGPoint *points,
                          NSUInteger count, UIColor *fill) {
    if (count < 3) return;
    CGContextBeginPath(ctx);
    CGContextMoveToPoint(ctx, points[0].x, points[0].y);
    for (NSUInteger i = 1; i < count; i++) {
        CGContextAddLineToPoint(ctx, points[i].x, points[i].y);
    }
    CGContextClosePath(ctx);
    CGContextSetFillColorWithColor(ctx, fill.CGColor);
    CGContextFillPath(ctx);
}

// Draws one ear: a rotated capsule, yellow with a black tip.
static void CPDrawEar(CGContextRef ctx, CGPoint base, CGFloat length,
                      CGFloat width, CGFloat angle) {
    CGContextSaveGState(ctx);
    CGContextTranslateCTM(ctx, base.x, base.y);
    CGContextRotateCTM(ctx, angle);
    CGRect ear = CGRectMake(-width / 2.0, -length, width, length);
    UIBezierPath *path = [UIBezierPath bezierPathWithRoundedRect:ear
                                                    cornerRadius:width / 2.0];
    [CPColor(1.0, 0.84, 0.10, 1.0) setFill];
    [path fill];
    CGContextAddPath(ctx, path.CGPath);
    CGContextClip(ctx);
    CGContextSetFillColorWithColor(ctx, CPColor(0.10, 0.08, 0.08, 1.0).CGColor);
    CGContextFillRect(ctx, CGRectMake(-width / 2.0, -length, width, length * 0.38));
    CGContextRestoreGState(ctx);
}

@interface CPPetView : UIView
@property (nonatomic, strong) UIImage *customImage;
@property (nonatomic, assign) BOOL happy;
@end

@implementation CPPetView

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.backgroundColor = [UIColor clearColor];
        self.opaque = NO;
        self.userInteractionEnabled = NO;
        self.contentMode = UIViewContentModeRedraw;
    }
    return self;
}

- (void)setCustomImage:(UIImage *)customImage {
    if (_customImage == customImage) return;
    _customImage = customImage;
    [self setNeedsDisplay];
}

- (void)setHappy:(BOOL)happy {
    if (_happy == happy) return;
    _happy = happy;
    [self setNeedsDisplay];
}

- (void)drawRect:(CGRect)rect {
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    if (!ctx) return;
    CGFloat w = CGRectGetWidth(rect);
    CGFloat h = CGRectGetHeight(rect);
    if (w <= 0 || h <= 0) return;

    if (self.customImage) {
        CGSize imageSize = self.customImage.size;
        if (imageSize.width > 0 && imageSize.height > 0) {
            CGFloat scale = MIN(w / imageSize.width, h / imageSize.height);
            CGSize drawSize = CGSizeMake(imageSize.width * scale,
                                         imageSize.height * scale);
            CGRect drawRect = CGRectMake((w - drawSize.width) / 2.0,
                                         h - drawSize.height,
                                         drawSize.width, drawSize.height);
            [self.customImage drawInRect:drawRect];
            return;
        }
    }

    // Work in a 100x100 design space, scaled to fit, anchored to the bottom.
    CGFloat s = MIN(w, h) / 100.0;
    CGContextTranslateCTM(ctx, (w - 100.0 * s) / 2.0, h - 100.0 * s);
    CGContextScaleCTM(ctx, s, s);

    UIColor *yellow = CPColor(1.0, 0.84, 0.10, 1.0);
    UIColor *yellowDark = CPColor(0.93, 0.68, 0.05, 1.0);
    UIColor *brown = CPColor(0.45, 0.26, 0.05, 1.0);
    UIColor *black = CPColor(0.10, 0.08, 0.08, 1.0);
    UIColor *red = CPColor(0.92, 0.16, 0.14, 1.0);

    // Soft ground shadow.
    CPFillEllipse(ctx, CGRectMake(22, 90, 56, 8), CPColor(0, 0, 0, 0.16));

    // Lightning tail, peeking out on the right.
    const CGPoint tail[] = {{66, 78}, {88, 62}, {79, 60}, {95, 40},
                            {72, 56}, {80, 58}, {60, 70}};
    CPFillPolygon(ctx, tail, 7, yellowDark);
    const CGPoint tailBase[] = {{66, 78}, {76, 70}, {60, 70}};
    CPFillPolygon(ctx, tailBase, 3, brown);

    // Ears (behind the head).
    CPDrawEar(ctx, CGPointMake(34, 34), 34, 11, -0.62);
    CPDrawEar(ctx, CGPointMake(66, 34), 34, 11, 0.62);

    // Feet.
    CPFillEllipse(ctx, CGRectMake(28, 86, 20, 9), yellowDark);
    CPFillEllipse(ctx, CGRectMake(52, 86, 20, 9), yellowDark);

    // Body + head (one chubby blob, head wider).
    CPFillEllipse(ctx, CGRectMake(28, 58, 44, 34), yellow);
    CPFillEllipse(ctx, CGRectMake(20, 22, 60, 52), yellow);
    // Belly highlight.
    CPFillEllipse(ctx, CGRectMake(38, 64, 24, 22), CPColor(1.0, 0.93, 0.55, 0.85));
    // Head highlight.
    CPFillEllipse(ctx, CGRectMake(30, 27, 20, 12), CPColor(1.0, 1.0, 1.0, 0.35));

    // Arms.
    CGContextSaveGState(ctx);
    CGContextTranslateCTM(ctx, 27, 66);
    CGContextRotateCTM(ctx, 0.7);
    CPFillEllipse(ctx, CGRectMake(-4, -11, 8, 22), yellowDark);
    CGContextRestoreGState(ctx);
    CGContextSaveGState(ctx);
    CGContextTranslateCTM(ctx, 73, 66);
    CGContextRotateCTM(ctx, -0.7);
    CPFillEllipse(ctx, CGRectMake(-4, -11, 8, 22), yellowDark);
    CGContextRestoreGState(ctx);

    // Red cheeks (bigger when full/happy).
    CGFloat cheek = self.happy ? 9.0 : 7.5;
    CPFillEllipse(ctx, CGRectMake(23, 52, cheek * 2, cheek * 2), red);
    CPFillEllipse(ctx, CGRectMake(77 - cheek * 2, 52, cheek * 2, cheek * 2), red);

    // Eyes.
    if (self.happy) {
        // ^ ^ happy arcs.
        CGContextSetStrokeColorWithColor(ctx, black.CGColor);
        CGContextSetLineWidth(ctx, 2.6);
        CGContextSetLineCap(ctx, kCGLineCapRound);
        CGContextBeginPath(ctx);
        CGContextAddArc(ctx, 38, 47, 4.5, M_PI * 1.08, M_PI * 1.92, NO);
        CGContextStrokePath(ctx);
        CGContextBeginPath(ctx);
        CGContextAddArc(ctx, 62, 47, 4.5, M_PI * 1.08, M_PI * 1.92, NO);
        CGContextStrokePath(ctx);
    } else {
        CPFillEllipse(ctx, CGRectMake(34.5, 42, 7, 9), black);
        CPFillEllipse(ctx, CGRectMake(58.5, 42, 7, 9), black);
        CPFillEllipse(ctx, CGRectMake(36, 43.5, 2.6, 3.2),
                      CPColor(1, 1, 1, 0.95));
        CPFillEllipse(ctx, CGRectMake(60, 43.5, 2.6, 3.2),
                      CPColor(1, 1, 1, 0.95));
    }

    // Nose + mouth.
    CPFillEllipse(ctx, CGRectMake(48.6, 52, 2.8, 1.8), black);
    CGContextSetStrokeColorWithColor(ctx, black.CGColor);
    CGContextSetLineWidth(ctx, 1.8);
    CGContextSetLineCap(ctx, kCGLineCapRound);
    if (self.happy) {
        // Open smile.
        CGContextBeginPath(ctx);
        CGContextMoveToPoint(ctx, 43, 57);
        CGContextAddQuadCurveToPoint(ctx, 50, 66, 57, 57);
        CGContextClosePath(ctx);
        CGContextSetFillColorWithColor(ctx, CPColor(0.55, 0.16, 0.12, 1.0).CGColor);
        CGContextFillPath(ctx);
        CPFillEllipse(ctx, CGRectMake(46, 60.5, 8, 3.6),
                      CPColor(0.95, 0.45, 0.45, 1.0));
    } else {
        CGContextBeginPath(ctx);
        CGContextMoveToPoint(ctx, 50, 55.5);
        CGContextAddQuadCurveToPoint(ctx, 46, 59, 43, 57.5);
        CGContextMoveToPoint(ctx, 50, 55.5);
        CGContextAddQuadCurveToPoint(ctx, 54, 59, 57, 57.5);
        CGContextStrokePath(ctx);
    }
}

@end

#pragma mark - Bubble label

@interface CPBubbleLabel : UILabel
@end

@implementation CPBubbleLabel

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.backgroundColor = CPColor(0.08, 0.08, 0.12, 0.82);
        self.textColor = [UIColor whiteColor];
        self.font = [UIFont boldSystemFontOfSize:15.0];
        self.textAlignment = NSTextAlignmentCenter;
        self.userInteractionEnabled = NO;
        self.layer.cornerRadius = 14.0;
        self.layer.masksToBounds = YES;
        self.layer.borderWidth = 1.0;
        self.layer.borderColor = CPColor(1, 1, 1, 0.25).CGColor;
    }
    return self;
}

- (CGSize)intrinsicContentSize {
    CGSize size = [super intrinsicContentSize];
    return CGSizeMake(size.width + 22.0, size.height + 10.0);
}

- (void)drawTextInRect:(CGRect)rect {
    [super drawTextInRect:CGRectInset(rect, 11.0, 5.0)];
}

@end

#pragma mark - Passthrough window

@interface CPPassthroughWindow : UIWindow
@end

@implementation CPPassthroughWindow

// Touches pass everywhere: the pet is decoration, never interactive.
- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    return nil;
}

@end

#pragma mark - Manager

typedef NS_ENUM(NSInteger, CPVisibility) {
    CPVisibilityHidden = 0,
    CPVisibilityEntering,
    CPVisibilityShown,
    CPVisibilityLeaving,
};

#pragma mark - Lock screen detection

// 充电宠物只该出现在锁屏。优先问 SBLockScreenManager，拿不到方法就扫 UI，
// 两者都不确定时按「没锁屏」处理 —— 宁可不显示，也不能挡在主屏幕上。
static BOOL CPViewTreeIsLockScreen(UIView *view, NSUInteger depth) {
    if (!view || depth > 10) return NO;
    if (!view.hidden && view.alpha > 0.02) {
        NSString *name = NSStringFromClass([view class]);
        if ([name containsString:@"LockScreen"] || [name containsString:@"CoverSheet"]) {
            if (CGRectGetWidth(view.bounds) > 100.0 && CGRectGetHeight(view.bounds) > 100.0) {
                return YES;
            }
        }
    }
    for (UIView *subview in view.subviews) {
        if (CPViewTreeIsLockScreen(subview, depth + 1)) return YES;
    }
    return NO;
}

static BOOL CPIsLockScreenShowing(void) {
    BOOL known = NO;
    @try {
        Class managerClass = NSClassFromString(@"SBLockScreenManager");
        if (managerClass) {
            id manager = IPAnyCall(managerClass, NSSelectorFromString(@"sharedInstance"));
            BOOL value = NO;
            if (IPAnyBool(manager, NSSelectorFromString(@"isUILocked"), &value)) {
                known = YES;
                if (value) return YES;
            }
            if (IPAnyBool(manager, NSSelectorFromString(@"isLockScreenActive"), &value)) {
                known = YES;
                if (value) return YES;
            }
            if (IPAnyBool(manager, NSSelectorFromString(@"isLockScreenVisible"), &value)) {
                known = YES;
                if (value) return YES;
            }
        }
        if (known) return NO;

        for (UIWindow *window in [UIApplication sharedApplication].windows) {
            if (window.hidden || window.alpha < 0.02) continue;
            if ([NSStringFromClass([window class]) containsString:@"LockScreen"]) return YES;
            if (CPViewTreeIsLockScreen(window, 0)) return YES;
        }
    } @catch (__unused NSException *exception) {
        return NO;
    }
    return NO;
}

@interface CPManager : NSObject
@property (nonatomic, strong) CPPassthroughWindow *window;
@property (nonatomic, strong) UIView *container;
@property (nonatomic, strong) CPPetView *petView;
@property (nonatomic, strong) CPBubbleLabel *bubble;
@property (nonatomic, strong) NSTimer *bubbleTimer;
@property (nonatomic, strong) NSTimer *gateTimer;
@property (nonatomic, assign) CPVisibility visibility;
@property (nonatomic, assign) BOOL emojiFlashing;
@property (nonatomic, assign) BOOL flashUsesBolt;
@property (nonatomic, assign) CGRect lastBounds;
+ (instancetype)sharedManager;
- (void)start;
- (void)preferencesChanged;
- (void)evaluateBatteryAnimated:(BOOL)animated;
- (void)lockScreenAppeared;
- (void)gateTimerFired:(NSTimer *)timer;
@end

@implementation CPManager

+ (instancetype)sharedManager {
    static CPManager *manager;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        manager = [[CPManager alloc] init];
    });
    return manager;
}

- (void)start {
    CPReloadPreferences();
    [UIDevice currentDevice].batteryMonitoringEnabled = YES;

    NSNotificationCenter *center = [NSNotificationCenter defaultCenter];
    [center addObserver:self
               selector:@selector(batteryStateChanged:)
                   name:UIDeviceBatteryStateDidChangeNotification
                 object:nil];
    [center addObserver:self
               selector:@selector(batteryLevelChanged:)
                   name:UIDeviceBatteryLevelDidChangeNotification
                 object:nil];

    // Battery state can read Unknown/-1 for a moment after SpringBoard
    // starts (or right after enabling monitoring), so re-check a few times.
    for (NSNumber *delay in @[@0.5, @2.0, @5.0]) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
                                     (int64_t)(delay.doubleValue * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            [self evaluateBatteryAnimated:YES];
        });
    }
    if (!self.gateTimer) {
        // 充电状态是事件驱动的，横屏/进游戏这类变化不会推事件，
        // 所以每秒钟自己看一眼总闸，进去就收、出来再放。
        self.gateTimer = [NSTimer scheduledTimerWithTimeInterval:1.0
                                                          target:self
                                                        selector:@selector(gateTimerFired:)
                                                        userInfo:nil
                                                         repeats:YES];
    }
    [self evaluateBatteryAnimated:YES];
}

- (void)gateTimerFired:(NSTimer *)timer {
    @try {
        if (!gCPEnabled) return;
        if (IPShouldSuppress() || !CPIsLockScreenShowing()) {
            if (self.visibility != CPVisibilityHidden &&
                self.visibility != CPVisibilityLeaving) {
                [self hideAnimated:YES];
            }
            return;
        }
        if ([self isChargingOrFull] &&
            (self.visibility == CPVisibilityHidden ||
             self.visibility == CPVisibilityLeaving)) {
            [self showAnimated:YES];
            [self refreshBubble];
        }
    } @catch (__unused NSException *exception) {
        // 门控只是锦上添花，出错不能影响充电
    }
}

- (void)preferencesChanged {
    CPReloadPreferences();
    self.petView.customImage = gCPCustomImage;
    if (self.visibility == CPVisibilityShown ||
        self.visibility == CPVisibilityEntering) {
        [self layoutContainerKeepingBottomAnchor];
    }
    [self evaluateBatteryAnimated:YES];
}

#pragma mark Battery

- (BOOL)isChargingOrFull {
    UIDeviceBatteryState state = [UIDevice currentDevice].batteryState;
    return state == UIDeviceBatteryStateCharging ||
           state == UIDeviceBatteryStateFull;
}

- (BOOL)isFull {
    UIDevice *device = [UIDevice currentDevice];
    if (device.batteryState == UIDeviceBatteryStateFull) return YES;
    return device.batteryState == UIDeviceBatteryStateCharging &&
           device.batteryLevel >= 0.999f;
}

- (void)batteryStateChanged:(NSNotification *)note {
    [self evaluateBatteryAnimated:YES];
}

- (void)batteryLevelChanged:(NSNotification *)note {
    if (self.visibility == CPVisibilityShown ||
        self.visibility == CPVisibilityEntering) {
        [self refreshBubble];
    } else {
        [self evaluateBatteryAnimated:YES];
    }
}

- (void)evaluateBatteryAnimated:(BOOL)animated {
    @try {
        if (!gCPEnabled || IPShouldSuppress() || !CPIsLockScreenShowing()) {
            [self hideAnimated:animated];
            return;
        }
        UIDeviceBatteryState state = [UIDevice currentDevice].batteryState;
        if (state == UIDeviceBatteryStateCharging ||
            state == UIDeviceBatteryStateFull) {
            [self showAnimated:animated];
            [self refreshBubble];
        } else if (state == UIDeviceBatteryStateUnplugged) {
            [self hideAnimated:animated];
        }
        // Unknown: leave things as they are; a later notification or the
        // startup re-checks will settle it.
    } @catch (__unused NSException *exception) {
        // Never take SpringBoard down over a battery read.
    }
}

- (void)lockScreenAppeared {
    // Cover sheet came up: if we should be visible, make sure the window
    // is actually on screen (it can get buried across lock/unlock cycles).
    if (!gCPEnabled || IPShouldSuppress() || ![self isChargingOrFull]) return;
    if (self.visibility == CPVisibilityHidden ||
        self.visibility == CPVisibilityLeaving) {
        [self showAnimated:YES];
    } else if (self.window) {
        self.window.hidden = NO;
        [self layoutContainerKeepingBottomAnchor];
    }
    [self refreshBubble];
}

#pragma mark Window / layout

- (CPPassthroughWindow *)ensureWindow {
    if (self.window) return self.window;

    CGRect bounds = [UIScreen mainScreen].bounds;
    CPPassthroughWindow *window = nil;
    if (@available(iOS 13.0, *)) {
        UIWindowScene *scene = nil;
        for (UIScene *candidate in [UIApplication sharedApplication].connectedScenes) {
            if ([candidate isKindOfClass:[UIWindowScene class]]) {
                scene = (UIWindowScene *)candidate;
                break;
            }
        }
        if (scene) {
            window = [[CPPassthroughWindow alloc] initWithWindowScene:scene];
            window.frame = bounds;
        }
    }
    if (!window) {
        window = [[CPPassthroughWindow alloc] initWithFrame:bounds];
    }

    UIViewController *rootViewController = [[UIViewController alloc] init];
    rootViewController.view.backgroundColor = [UIColor clearColor];
    rootViewController.view.userInteractionEnabled = NO;
    window.rootViewController = rootViewController;
    window.backgroundColor = [UIColor clearColor];
    window.userInteractionEnabled = NO;
    // Above the cover sheet / lock screen so the pet shows while locked,
    // but the window is fully passthrough so nothing is ever blocked.
    window.windowLevel = UIWindowLevelAlert + 100.0;
    window.hidden = YES;

    self.container = [[UIView alloc] initWithFrame:CGRectZero];
    self.container.backgroundColor = [UIColor clearColor];
    self.container.userInteractionEnabled = NO;
    self.petView = [[CPPetView alloc] initWithFrame:CGRectZero];
    self.petView.customImage = gCPCustomImage;
    self.bubble = [[CPBubbleLabel alloc] initWithFrame:CGRectZero];
    [self.container addSubview:self.petView];
    [self.container addSubview:self.bubble];
    [rootViewController.view addSubview:self.container];

    self.window = window;
    self.lastBounds = bounds;
    return window;
}

- (CGFloat)petSide {
    return 96.0 * gCPSizeMultiplier;
}

// Sizes the container (bubble on top, pet below) and places its center at
// the resting spot: bottom-center, above the home indicator.
- (void)layoutContainerKeepingBottomAnchor {
    CPPassthroughWindow *window = [self ensureWindow];
    CGRect bounds = window.bounds;
    if (CGRectIsEmpty(bounds)) bounds = [UIScreen mainScreen].bounds;
    self.lastBounds = bounds;

    CGFloat petSide = [self petSide];
    CGSize bubbleSize = self.bubble.hidden
        ? CGSizeZero
        : [self.bubble intrinsicContentSize];
    CGFloat bubbleGap = self.bubble.hidden ? 0 : 6.0;
    CGFloat containerWidth = MAX(petSide, bubbleSize.width);
    CGFloat containerHeight = bubbleSize.height + bubbleGap + petSide;

    self.bubble.frame = CGRectMake((containerWidth - bubbleSize.width) / 2.0,
                                   0, bubbleSize.width, bubbleSize.height);
    self.petView.frame = CGRectMake((containerWidth - petSide) / 2.0,
                                    bubbleSize.height + bubbleGap,
                                    petSide, petSide);
    self.container.bounds = CGRectMake(0, 0, containerWidth, containerHeight);

    CGFloat safeBottom = 0;
    if (@available(iOS 11.0, *)) {
        safeBottom = window.safeAreaInsets.bottom;
    }
    CGFloat restingCenterY = CGRectGetHeight(bounds) - safeBottom - 14.0
                             - containerHeight / 2.0;
    self.container.center = CGPointMake(CGRectGetWidth(bounds) / 2.0,
                                        restingCenterY);
}

#pragma mark Show / hide

- (void)startBobbing {
    [self.petView.layer removeAnimationForKey:@"cp.bob"];
    CABasicAnimation *bob = [CABasicAnimation animationWithKeyPath:@"transform.translation.y"];
    bob.fromValue = @(-4.0);
    bob.toValue = @(4.0);
    bob.duration = 1.1;
    bob.autoreverses = YES;
    bob.repeatCount = HUGE_VALF;
    bob.timingFunction = [CAMediaTimingFunction
        functionWithName:kCAMediaTimingFunctionEaseInEaseOut];
    [self.petView.layer addAnimation:bob forKey:@"cp.bob"];

    [self.petView.layer removeAnimationForKey:@"cp.sway"];
    CABasicAnimation *sway = [CABasicAnimation animationWithKeyPath:@"transform.rotation.z"];
    sway.fromValue = @(-0.045);
    sway.toValue = @(0.045);
    sway.duration = 1.6;
    sway.autoreverses = YES;
    sway.repeatCount = HUGE_VALF;
    sway.timingFunction = [CAMediaTimingFunction
        functionWithName:kCAMediaTimingFunctionEaseInEaseOut];
    [self.petView.layer addAnimation:sway forKey:@"cp.sway"];
}

- (void)stopBobbing {
    [self.petView.layer removeAnimationForKey:@"cp.bob"];
    [self.petView.layer removeAnimationForKey:@"cp.sway"];
}

- (void)showAnimated:(BOOL)animated {
    if (self.visibility == CPVisibilityShown ||
        self.visibility == CPVisibilityEntering) {
        return;
    }
    CPPassthroughWindow *window = [self ensureWindow];
    self.petView.customImage = gCPCustomImage;
    [self refreshBubbleTextOnly];
    [self layoutContainerKeepingBottomAnchor];

    CGPoint restingCenter = self.container.center;
    CGFloat belowY = CGRectGetHeight(window.bounds)
                     + CGRectGetHeight(self.container.bounds) / 2.0 + 8.0;
    self.container.transform = CGAffineTransformIdentity;
    self.container.alpha = 1.0;
    window.hidden = NO;
    [self startBobbing];
    [self startBubbleTimer];

    if (!animated) {
        self.container.center = restingCenter;
        self.visibility = CPVisibilityShown;
        return;
    }

    self.visibility = CPVisibilityEntering;
    self.container.center = CGPointMake(restingCenter.x, belowY);
    [UIView animateWithDuration:0.75
                          delay:0
         usingSpringWithDamping:0.72
          initialSpringVelocity:0.6
                        options:UIViewAnimationOptionCurveEaseOut |
                                UIViewAnimationOptionBeginFromCurrentState
                     animations:^{
        self.container.center = restingCenter;
    } completion:^(BOOL finished) {
        if (self.visibility == CPVisibilityEntering) {
            self.visibility = CPVisibilityShown;
        }
    }];
}

- (void)hideAnimated:(BOOL)animated {
    if (self.visibility == CPVisibilityHidden ||
        self.visibility == CPVisibilityLeaving) {
        return;
    }
    [self stopBubbleTimer];
    self.emojiFlashing = NO;

    if (!animated || !self.window) {
        self.visibility = CPVisibilityHidden;
        [self stopBobbing];
        self.window.hidden = YES;
        return;
    }

    self.visibility = CPVisibilityLeaving;
    CGFloat belowY = CGRectGetHeight(self.window.bounds)
                     + CGRectGetHeight(self.container.bounds) / 2.0 + 8.0;
    // Swim away: sink below the bottom edge with a little wiggle.
    [UIView animateKeyframesWithDuration:0.65
                                   delay:0
                                 options:UIViewKeyframeAnimationOptionCalculationModeLinear
                              animations:^{
        [UIView addKeyframeWithRelativeStartTime:0
                                relativeDuration:1.0
                                      animations:^{
            self.container.center = CGPointMake(self.container.center.x, belowY);
        }];
        [UIView addKeyframeWithRelativeStartTime:0
                                relativeDuration:0.33
                                      animations:^{
            self.container.transform = CGAffineTransformMakeRotation(-0.14);
        }];
        [UIView addKeyframeWithRelativeStartTime:0.33
                                relativeDuration:0.34
                                      animations:^{
            self.container.transform = CGAffineTransformMakeRotation(0.14);
        }];
        [UIView addKeyframeWithRelativeStartTime:0.67
                                relativeDuration:0.33
                                      animations:^{
            self.container.transform = CGAffineTransformIdentity;
        }];
    } completion:^(BOOL finished) {
        if (self.visibility == CPVisibilityLeaving) {
            self.visibility = CPVisibilityHidden;
            [self stopBobbing];
            self.window.hidden = YES;
            self.container.transform = CGAffineTransformIdentity;
        }
    }];
}

#pragma mark Bubble

- (void)refreshBubble {
    [self refreshBubbleTextOnly];
    if (self.visibility == CPVisibilityShown ||
        self.visibility == CPVisibilityEntering) {
        [self layoutContainerKeepingBottomAnchor];
    }
}

- (void)refreshBubbleTextOnly {
    BOOL full = [self isFull];
    self.petView.happy = full;

    if (self.emojiFlashing) return; // flash timer restores the text

    if (full) {
        self.bubble.text = @"充满啦 🎉";
        self.bubble.hidden = NO;
    } else if (gCPShowPercent) {
        float level = [UIDevice currentDevice].batteryLevel;
        if (level >= 0) {
            self.bubble.text = [NSString stringWithFormat:@"⚡ %d%%",
                                (int)lroundf(level * 100.0f)];
        } else {
            self.bubble.text = @"⚡ …";
        }
        self.bubble.hidden = NO;
    } else {
        self.bubble.hidden = YES;
    }
}

- (void)startBubbleTimer {
    if (self.bubbleTimer) return;
    self.bubbleTimer = [NSTimer scheduledTimerWithTimeInterval:6.0
                                                          target:self
                                                        selector:@selector(bubbleTimerFired:)
                                                        userInfo:nil
                                                         repeats:YES];
}

- (void)stopBubbleTimer {
    [self.bubbleTimer invalidate];
    self.bubbleTimer = nil;
}

- (void)bubbleTimerFired:(NSTimer *)timer {
    // Cheap orientation/resize check while visible.
    if (self.window && !CGRectEqualToRect(self.window.bounds, self.lastBounds)) {
        [self layoutContainerKeepingBottomAnchor];
    }
    CPLoadCustomImageIfNeeded(NO);
    if (self.petView.customImage != gCPCustomImage) {
        self.petView.customImage = gCPCustomImage;
    }

    if (self.visibility != CPVisibilityShown || self.emojiFlashing) return;
    if ([self isFull]) return; // keep "充满啦" steady

    self.flashUsesBolt = !self.flashUsesBolt;
    self.emojiFlashing = YES;
    self.bubble.text = self.flashUsesBolt ? @"⚡⚡" : @"💧";
    self.bubble.hidden = NO;
    [self layoutContainerKeepingBottomAnchor];

    // Little bubble pop.
    self.bubble.transform = CGAffineTransformMakeScale(0.7, 0.7);
    [UIView animateWithDuration:0.35
                          delay:0
         usingSpringWithDamping:0.55
          initialSpringVelocity:0.8
                        options:UIViewAnimationOptionCurveEaseOut
                     animations:^{
        self.bubble.transform = CGAffineTransformIdentity;
    } completion:nil];

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
                                 (int64_t)(1.8 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        self.emojiFlashing = NO;
        [self refreshBubble];
    });
}

@end

#pragma mark - Preferences notification

static void CPPreferencesChanged(CFNotificationCenterRef center,
                                 void *observer,
                                 CFStringRef name,
                                 const void *object,
                                 CFDictionaryRef userInfo) {
    dispatch_async(dispatch_get_main_queue(), ^{
        [[CPManager sharedManager] preferencesChanged];
    });
}

#pragma mark - Optional guarded lock-screen hook

// Re-assert visibility when the cover sheet (lock screen) appears, so the
// pet is there on wake while charging. Fully guarded: if the private class
// or method is absent on this iOS build, nothing installs and the battery
// notifications alone drive show/hide.
typedef void (*CPViewWillAppearIMP)(id, SEL, BOOL);
static CPViewWillAppearIMP gCPOriginalCoverSheetWillAppear = NULL;
static BOOL gCPCoverSheetHookInstalled = NO;

static void CPCoverSheetViewWillAppear(id self, SEL _cmd, BOOL animated) {
    if (gCPOriginalCoverSheetWillAppear) {
        gCPOriginalCoverSheetWillAppear(self, _cmd, animated);
    }
    dispatch_async(dispatch_get_main_queue(), ^{
        [[CPManager sharedManager] lockScreenAppeared];
    });
}

static void CPInstallCoverSheetHook(void) {
    if (gCPCoverSheetHookInstalled) return;
    @try {
        Class cls = NSClassFromString(@"CSCoverSheetViewController");
        if (!cls) cls = NSClassFromString(@"SBLockScreenViewController");
        if (!cls) return;
        SEL selector = @selector(viewWillAppear:);
        if (![cls instancesRespondToSelector:selector]) return;
        Method method = class_getInstanceMethod(cls, selector);
        if (!method) return;

        gCPOriginalCoverSheetWillAppear =
            (CPViewWillAppearIMP)method_getImplementation(method);
        const char *types = method_getTypeEncoding(method);
        // If inherited, add an override on this class only — never touch
        // UIViewController's own implementation.
        if (!class_addMethod(cls, selector,
                             (IMP)CPCoverSheetViewWillAppear, types)) {
            method_setImplementation(method, (IMP)CPCoverSheetViewWillAppear);
        }
        gCPCoverSheetHookInstalled = YES;
    } @catch (__unused NSException *exception) {
        gCPOriginalCoverSheetWillAppear = NULL;
    }
}

static void CPBoot(void) {
    @autoreleasepool {

        CPReloadPreferences();
        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(),
                                        NULL,
                                        CPPreferencesChanged,
                                        (__bridge CFStringRef)kCPPreferencesNotification,
                                        NULL,
                                        CFNotificationSuspensionBehaviorDeliverImmediately);

        dispatch_async(dispatch_get_main_queue(), ^{
            CPInstallCoverSheetHook();
            [[CPManager sharedManager] start];

            // Private classes can appear a little after SpringBoard starts.
            for (NSNumber *delay in @[@0.5, @1.5, @3.0, @6.0]) {
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
                                             (int64_t)(delay.doubleValue * NSEC_PER_SEC)),
                               dispatch_get_main_queue(), ^{
                    CPInstallCoverSheetHook();
                });
            }
        });
    }

}


#pragma mark - IslandGlow 模块（并入灵动岛宠物）

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <AVFoundation/AVFoundation.h>
#import <objc/runtime.h>
#import <ImageIO/ImageIO.h>
#import <math.h>

// IslandGlow — 灵动岛音乐律动边框
// SpringBoard only. Tracks the real Dynamic Island (System Aperture)
// container like IslandPika; when other audio is playing it draws an
// animated gradient glow and/or simulated equalizer bars around the
// island's rounded-rect border. No island found -> hidden (no simulated
// island). Bars are a simulated rhythm (smoothed pseudo-random heights),
// NOT a real audio FFT — SpringBoard has no access to other apps' PCM.

static NSString * const kIGPreferencesPath =
    @"/var/mobile/Library/Preferences/com.jiboteng.islandpika.plist";
static NSString * const kIGPreferencesNotification =
    @"com.jiboteng.islandpika/preferences.changed";

static NSString * const kIGPreferencesDomain = @"com.jiboteng.islandpika";

// 设置 App 写的是 cfprefsd 里的域，plist 文件不一定马上落盘；两边合并读，
// 以 cfprefsd 为准，文件当兜底。这样改完设置立刻生效，不会读不到值。
static NSDictionary *IGMergedPreferences(void) {
    NSMutableDictionary *merged = [NSMutableDictionary dictionary];
    NSDictionary *filePrefs = [NSDictionary dictionaryWithContentsOfFile:kIGPreferencesPath];
    if ([filePrefs isKindOfClass:[NSDictionary class]]) {
        [merged addEntriesFromDictionary:filePrefs];
    }
    CFPropertyListRef copied = CFPreferencesCopyMultiple(
        NULL,
        (__bridge CFStringRef)kIGPreferencesDomain,
        kCFPreferencesCurrentUser,
        kCFPreferencesAnyHost);
    if (copied) {
        NSDictionary *live = (__bridge_transfer NSDictionary *)copied;
        if ([live isKindOfClass:[NSDictionary class]]) {
            [merged addEntriesFromDictionary:live];
        }
    }
    return merged;
}


// Style: 0 = 流光 glow, 1 = 波形 bars, 2 = 流光 + 波形, -1 = 全关
static BOOL gIGEnabled = NO;
static BOOL gIGGlowEnabled = YES;
static BOOL gIGBarsEnabled = YES;
static NSInteger gIGStyle = 2;
static CGFloat gIGGlowWidth = 3.0;     // pt, 1.0–8.0
static CGFloat gIGGlowIntensity = 1.0; // 0.2–1.5
static CGFloat gIGSpeed = 1.0;         // multiplier, 0.3–3.0

static void IGReloadPreferences(void) {
    NSDictionary *prefs =
        IGMergedPreferences();
    if (![prefs isKindOfClass:[NSDictionary class]]) {
        gIGEnabled = NO;
        gIGStyle = 2;
        gIGGlowWidth = 3.0;
        gIGGlowIntensity = 1.0;
        gIGSpeed = 1.0;
        return;
    }
    NSNumber *enabled = prefs[@"islandGlow"];
    NSNumber *glowOn = prefs[@"glowFlow"];
    NSNumber *barsOn = prefs[@"glowBars"];
    NSNumber *width = prefs[@"glowWidth"];
    NSNumber *intensity = prefs[@"glowIntensity"];
    NSNumber *speed = prefs[@"glowSpeed"];
    gIGEnabled = enabled ? enabled.boolValue : NO;
    gIGGlowEnabled = glowOn ? glowOn.boolValue : YES;
    gIGBarsEnabled = barsOn ? barsOn.boolValue : YES;
    if (gIGGlowEnabled && gIGBarsEnabled) gIGStyle = 2;
    else if (gIGGlowEnabled) gIGStyle = 0;
    else if (gIGBarsEnabled) gIGStyle = 1;
    else gIGStyle = -1;
    gIGGlowWidth = width ? MIN(MAX(width.doubleValue, 1.0), 8.0) : 3.0;
    gIGGlowIntensity =
        intensity ? MIN(MAX(intensity.doubleValue, 0.2), 1.5) : 1.0;
    gIGSpeed = speed ? MIN(MAX(speed.doubleValue, 0.3), 3.0) : 1.0;
}

#pragma mark - Glow / bars overlay view

// Padding around the island inside the overlay so glow and outward bars
// have room. The top side will partly run off the physical screen edge
// (the island sits ~11pt from the top); bars are therefore only placed
// along the bottom and the two sides.
static const CGFloat kIGOverlayPadding = 30.0;
static const NSUInteger kIGMaxBars = 96;

typedef struct {
    CGPoint base;    // point on the island border (overlay coordinates)
    CGPoint dir;     // outward unit direction
    CGFloat phase;   // per-bar pseudo-random phase
    CGFloat freq;    // per-bar bounce frequency factor
    CGFloat maxLen;  // max bar length
    CGFloat current; // smoothed current length
} IGBar;

@interface IGGlowView : UIView {
    IGBar _bars[kIGMaxBars];
    NSUInteger _barCount;
}
@property (nonatomic, strong) CAShapeLayer *haloLayer;
@property (nonatomic, strong) CAGradientLayer *gradientLayer;
@property (nonatomic, strong) CAShapeLayer *maskLayer;
@property (nonatomic, strong) CAShapeLayer *dashLayer;
@property (nonatomic, strong) CALayer *barsLayer;
@property (nonatomic, strong) NSMutableArray<CALayer *> *barLayers;
@property (nonatomic, assign) CGSize islandSize;
@property (nonatomic, assign) CGFloat islandCornerRadius;
@property (nonatomic, assign) CGFloat huePhase;   // 0..1, advances with time
@property (nonatomic, assign) CGFloat dashPhase;
@property (nonatomic, assign) NSTimeInterval elapsed;
- (void)layoutForIslandSize:(CGSize)size cornerRadius:(CGFloat)radius;
- (void)applyPreferences;
- (void)advanceWithDelta:(CFTimeInterval)dt;
@end

@implementation IGGlowView

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.backgroundColor = [UIColor clearColor];
        self.opaque = NO;
        self.userInteractionEnabled = NO; // touches pass through
        self.alpha = 0.0;
        self.hidden = YES;
        self.layer.zPosition = 9999.0;

        _haloLayer = [CAShapeLayer layer];
        _haloLayer.fillColor = [UIColor clearColor].CGColor;
        _haloLayer.lineCap = kCALineCapRound;
        _haloLayer.shadowOffset = CGSizeZero;
        [self.layer addSublayer:_haloLayer];

        _gradientLayer = [CAGradientLayer layer];
        if (@available(iOS 12.0, *)) {
            _gradientLayer.type = kCAGradientLayerConic;
        }
        _gradientLayer.startPoint = CGPointMake(0.5, 0.5);
        _gradientLayer.endPoint = CGPointMake(0.5, 0.0);
        _maskLayer = [CAShapeLayer layer];
        _maskLayer.fillColor = [UIColor clearColor].CGColor;
        _maskLayer.strokeColor = [UIColor whiteColor].CGColor;
        _maskLayer.lineCap = kCALineCapRound;
        _gradientLayer.mask = _maskLayer;
        [self.layer addSublayer:_gradientLayer];

        _dashLayer = [CAShapeLayer layer];
        _dashLayer.fillColor = [UIColor clearColor].CGColor;
        _dashLayer.lineCap = kCALineCapRound;
        _dashLayer.lineDashPattern = @[@18, @14];
        [self.layer addSublayer:_dashLayer];

        _barsLayer = [CALayer layer];
        [self.layer addSublayer:_barsLayer];
        _barLayers = [NSMutableArray array];
        _islandSize = CGSizeZero;
    }
    return self;
}

// The overlay itself never intercepts touches, even if a future change
// flips userInteractionEnabled back on.
- (BOOL)pointInside:(CGPoint)point withEvent:(UIEvent *)event {
    return NO;
}

- (CGRect)islandRectInOverlay {
    return CGRectMake(kIGOverlayPadding, kIGOverlayPadding,
                      self.islandSize.width, self.islandSize.height);
}

- (void)rebuildBars {
    for (CALayer *layer in self.barLayers) [layer removeFromSuperlayer];
    [self.barLayers removeAllObjects];
    _barCount = 0;

    CGRect r = [self islandRectInOverlay];
    CGFloat w = CGRectGetWidth(r), h = CGRectGetHeight(r);
    if (w < 40.0 || h < 20.0) return;

    // Spacing adapts so an expanded (music) island stays under the cap.
    CGFloat perimeterish = w + 2.0 * h;
    CGFloat step = MAX(10.0, perimeterish / 52.0);
    CGFloat inset = MIN(self.islandCornerRadius * 0.55, 22.0);

    // Bottom edge: vertical bars hanging below the island.
    for (CGFloat x = CGRectGetMinX(r) + inset;
         x <= CGRectGetMaxX(r) - inset && _barCount < kIGMaxBars;
         x += step) {
        IGBar *b = &_bars[_barCount];
        b->base = CGPointMake(x, CGRectGetMaxY(r));
        b->dir = CGPointMake(0, 1);
        b->maxLen = 16.0;
        _barCount++;
    }
    // Left and right edges: horizontal bars pointing outward.
    for (CGFloat y = CGRectGetMinY(r) + 9.0;
         y <= CGRectGetMaxY(r) - 7.0 && _barCount + 1 < kIGMaxBars;
         y += step) {
        IGBar *l = &_bars[_barCount];
        l->base = CGPointMake(CGRectGetMinX(r), y);
        l->dir = CGPointMake(-1, 0);
        l->maxLen = 13.0;
        _barCount++;
        IGBar *rt = &_bars[_barCount];
        rt->base = CGPointMake(CGRectGetMaxX(r), y);
        rt->dir = CGPointMake(1, 0);
        rt->maxLen = 13.0;
        _barCount++;
    }

    for (NSUInteger i = 0; i < _barCount; i++) {
        IGBar *b = &_bars[i];
        // Deterministic pseudo-random phase/frequency per bar.
        CGFloat s = sin((CGFloat)(i + 1) * 12.9898) * 43758.5453;
        CGFloat frac = s - floor(s);
        b->phase = frac * M_PI * 2.0;
        b->freq = 0.75 + frac * 0.9;
        b->current = b->maxLen * 0.3;

        CALayer *layer = [CALayer layer];
        layer.cornerRadius = 1.75;
        [self.barsLayer addSublayer:layer];
        [self.barLayers addObject:layer];
    }
}

- (void)layoutForIslandSize:(CGSize)size cornerRadius:(CGFloat)radius {
    self.islandSize = size;
    self.islandCornerRadius = radius;

    CGRect bounds = self.bounds;
    CGRect r = [self islandRectInOverlay];
    CGFloat cr = MIN(MAX(radius, 0.0), MIN(size.width, size.height) / 2.0);
    UIBezierPath *path = [UIBezierPath bezierPathWithRoundedRect:r
                                                    cornerRadius:cr];

    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    self.haloLayer.frame = bounds;
    self.haloLayer.path = path.CGPath;
    self.gradientLayer.frame = bounds;
    self.maskLayer.frame = bounds;
    self.maskLayer.path = path.CGPath;
    self.dashLayer.frame = bounds;
    self.dashLayer.path = path.CGPath;
    self.barsLayer.frame = bounds;
    [CATransaction commit];

    [self rebuildBars];
    [self applyPreferences];
}

- (void)applyPreferences {
    BOOL showGlow = (gIGStyle == 0 || gIGStyle == 2);
    BOOL showBars = (gIGStyle == 1 || gIGStyle == 2);
    self.haloLayer.hidden = !showGlow;
    self.gradientLayer.hidden = !showGlow;
    self.dashLayer.hidden = !showGlow;
    self.barsLayer.hidden = !showBars;

    self.haloLayer.lineWidth = gIGGlowWidth * 2.4;
    self.haloLayer.opacity = 0.32 * gIGGlowIntensity;
    self.haloLayer.shadowRadius = gIGGlowWidth * 2.5;
    self.haloLayer.shadowOpacity = 0.85 * MIN(gIGGlowIntensity, 1.0);
    self.maskLayer.lineWidth = gIGGlowWidth;
    self.gradientLayer.opacity = MIN(0.95 * gIGGlowIntensity, 1.0);
    self.dashLayer.lineWidth = MAX(gIGGlowWidth * 0.65, 1.0);
    self.dashLayer.opacity = MIN(0.9 * gIGGlowIntensity, 1.0);
    self.barsLayer.opacity = MIN(0.95 * gIGGlowIntensity, 1.0);
}

static UIColor *IGHueColor(CGFloat hue, CGFloat sat, CGFloat bri, CGFloat a) {
    hue = hue - floor(hue);
    return [UIColor colorWithHue:hue saturation:sat brightness:bri alpha:a];
}

- (void)advanceWithDelta:(CFTimeInterval)dt {
    if (dt <= 0) return;
    self.elapsed += dt;
    // Full hue cycle ~12.5s at speed 1.0.
    self.huePhase += dt * 0.08 * gIGSpeed;
    self.huePhase -= floor(self.huePhase);
    self.dashPhase -= dt * 42.0 * gIGSpeed;

    BOOL showGlow = (gIGStyle == 0 || gIGStyle == 2);
    BOOL showBars = (gIGStyle == 1 || gIGStyle == 2);

    [CATransaction begin];
    [CATransaction setDisableActions:YES];

    if (showGlow) {
        NSMutableArray *colors = [NSMutableArray arrayWithCapacity:7];
        for (NSInteger i = 0; i <= 6; i++) {
            UIColor *c = IGHueColor(self.huePhase + i / 6.0, 0.85, 1.0, 1.0);
            [colors addObject:(id)c.CGColor];
        }
        self.gradientLayer.colors = colors;
        UIColor *main = IGHueColor(self.huePhase, 0.85, 1.0, 1.0);
        self.haloLayer.strokeColor = main.CGColor;
        self.haloLayer.shadowColor = main.CGColor;
        self.dashLayer.strokeColor =
            IGHueColor(self.huePhase + 0.5, 0.25, 1.0, 1.0).CGColor;
        self.dashLayer.lineDashPhase = self.dashPhase;
    }

    if (showBars) {
        CGFloat t = (CGFloat)self.elapsed;
        CGFloat smooth = MIN(1.0, dt * 9.0 * MAX(gIGSpeed, 0.5));
        for (NSUInteger i = 0; i < _barCount && i < self.barLayers.count;
             i++) {
            IGBar *b = &_bars[i];
            // Simulated rhythm: two detuned sines per bar. This is not
            // derived from the actual audio signal (no FFT).
            CGFloat v = sin(t * 7.0 * gIGSpeed * b->freq + b->phase) * 0.62
                      + sin(t * 11.3 * gIGSpeed * b->freq
                            + b->phase * 1.7) * 0.38;
            CGFloat target = b->maxLen * (0.22 + 0.78 * fabs(v));
            b->current += (target - b->current) * smooth;

            CGFloat len = MAX(b->current, 2.5);
            CGFloat thick = 3.5;
            CGPoint center = CGPointMake(
                b->base.x + b->dir.x * (len / 2.0 + 2.0),
                b->base.y + b->dir.y * (len / 2.0 + 2.0));
            CALayer *layer = self.barLayers[i];
            layer.frame = (b->dir.y != 0)
                ? CGRectMake(center.x - thick / 2.0, center.y - len / 2.0,
                             thick, len)
                : CGRectMake(center.x - len / 2.0, center.y - thick / 2.0,
                             len, thick);
            layer.backgroundColor = IGHueColor(
                self.huePhase + (CGFloat)i * 0.018, 0.8, 1.0, 1.0).CGColor;
        }
    }

    [CATransaction commit];
}

@end

#pragma mark - Manager

@interface IGManager : NSObject
@property (nonatomic, strong) NSHashTable<UIView *> *candidates;
@property (nonatomic, strong) IGGlowView *overlay;
@property (nonatomic, strong) CADisplayLink *displayLink;
@property (nonatomic, strong) NSTimer *pollTimer;
@property (nonatomic, assign) CFTimeInterval lastTimestamp;
@property (nonatomic, assign) NSTimeInterval lastScanTime;
@property (nonatomic, assign) BOOL audioPlaying;
@property (nonatomic, assign) BOOL trackingIsland;
+ (instancetype)sharedManager;
- (void)start;
- (void)registerCandidate:(UIView *)view;
- (void)scanForCandidates;
- (void)scanView:(UIView *)view depth:(NSUInteger)depth;
- (void)applyPreferences;
- (void)pollAudio;
@end

@implementation IGManager

+ (instancetype)sharedManager {
    static IGManager *manager;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        manager = [[IGManager alloc] init];
    });
    return manager;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _candidates = [NSHashTable weakObjectsHashTable];
        _overlay = [[IGGlowView alloc] initWithFrame:CGRectZero];
    }
    return self;
}

- (void)applyPreferences {
    [self.overlay applyPreferences];
}

- (void)start {
    IGReloadPreferences();
    [self applyPreferences];
    [self pollAudio];

    if (!self.displayLink) {
        self.displayLink = [CADisplayLink displayLinkWithTarget:self
                                                         selector:@selector(tick:)];
        if (@available(iOS 15.0, *)) {
            self.displayLink.preferredFrameRateRange =
                CAFrameRateRangeMake(30, 60, 60);
        } else {
            self.displayLink.preferredFramesPerSecond = 60;
        }
        [self.displayLink addToRunLoop:[NSRunLoop mainRunLoop]
                               forMode:NSRunLoopCommonModes];
    }

    if (!self.pollTimer) {
        self.pollTimer = [NSTimer scheduledTimerWithTimeInterval:1.0
                                                            target:self
                                                          selector:@selector(pollTimerFired:)
                                                          userInfo:nil
                                                           repeats:YES];
    }
    [self scanForCandidates];
}

- (void)pollAudio {
    @try {
        self.audioPlaying =
            [AVAudioSession sharedInstance].isOtherAudioPlaying;
    } @catch (__unused NSException *exception) {
        self.audioPlaying = NO;
    }
}

- (void)pollTimerFired:(NSTimer *)timer {
    [self pollAudio];
    if (!gIGEnabled || !self.audioPlaying) return;
    // Rescan only while we should be visible but are not tracking, plus a
    // slow periodic rescan in case the aperture hierarchy was rebuilt.
    NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
    if (!self.trackingIsland || now - self.lastScanTime > 10.0) {
        [self scanForCandidates];
    }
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
        // SpringBoard internals vary by iOS build; a failed scan must
        // never take SpringBoard down. The next scan can try again.
    }
}

// Adapted from IslandPika's currentIslandRect, minus the simulated /
// physical-geometry fallbacks: IslandGlow hides when no real island
// container is found.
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

    if (!largestView) return NO;

    CGRect unionRect = largestRect;
    for (NSUInteger i = 0; i < validViews.count; i++) {
        UIView *view = validViews[i];
        if (view.window != largestView.window) continue;
        CGRect rect = validRects[i].CGRectValue;
        if (CGRectGetMaxY(rect) < CGRectGetMinY(largestRect) - 90.0 ||
            CGRectGetMinY(rect) > CGRectGetMaxY(largestRect) + 90.0) {
            continue;
        }
        unionRect = CGRectUnion(unionRect, rect);
    }

    if (CGRectGetWidth(unionRect) < 70.0 ||
        CGRectGetHeight(unionRect) < 26.0 ||
        CGRectGetHeight(unionRect) > 300.0) {
        return NO;
    }

    CGFloat radius = largestView.layer.cornerRadius;
    if (radius <= 0.5 || CGRectGetHeight(unionRect) > 52.0) {
        radius = MIN(CGRectGetHeight(unionRect) / 2.0, 38.0);
    }
    if (outRect) *outRect = unionRect;
    if (outWindow) *outWindow = largestView.window;
    if (outRadius) *outRadius = radius;
    return YES;
}

- (void)tick:(CADisplayLink *)displayLink {
    CFTimeInterval dt = self.lastTimestamp > 0
        ? MIN(MAX(displayLink.timestamp - self.lastTimestamp, 0.0), 0.10)
        : 0.0;
    self.lastTimestamp = displayLink.timestamp;

    BOOL wantVisible = gIGEnabled && self.audioPlaying && !IPShouldSuppress();
    if (!wantVisible && self.overlay.alpha <= 0.001) {
        self.overlay.hidden = YES;
        self.trackingIsland = NO;
        return; // cheap idle path: no island tracking while silent/off
    }

    CGRect islandRect = CGRectZero;
    UIWindow *window = nil;
    CGFloat cornerRadius = 0;
    BOOL found = wantVisible &&
        [self currentIslandRect:&islandRect
                         window:&window
                   cornerRadius:&cornerRadius];
    self.trackingIsland = found;

    if (found) {
        if (self.overlay.superview != window) {
            [self.overlay removeFromSuperview];
            [window addSubview:self.overlay];
        }
        if (window.subviews.lastObject != self.overlay) {
            [window bringSubviewToFront:self.overlay];
        }
        CGRect frame = CGRectInset(islandRect,
                                   -kIGOverlayPadding, -kIGOverlayPadding);
        BOOL sizeChanged =
            fabs(CGRectGetWidth(frame) - CGRectGetWidth(self.overlay.frame)) > 0.5 ||
            fabs(CGRectGetHeight(frame) - CGRectGetHeight(self.overlay.frame)) > 0.5;
        self.overlay.frame = frame;
        if (sizeChanged ||
            fabs(cornerRadius - self.overlay.islandCornerRadius) > 0.5) {
            [self.overlay layoutForIslandSize:islandRect.size
                                 cornerRadius:cornerRadius];
        }
    }

    CGFloat target = found ? 1.0 : 0.0;
    CGFloat alpha = self.overlay.alpha;
    CGFloat step = dt * 3.0; // ~0.33s fade in/out
    alpha += MIN(MAX(target - alpha, -step), step);
    self.overlay.alpha = MIN(MAX(alpha, 0.0), 1.0);
    self.overlay.hidden = self.overlay.alpha <= 0.001;

    if (!self.overlay.hidden) {
        [self.overlay advanceWithDelta:dt];
    }
}

@end

static void IGPreferencesChanged(CFNotificationCenterRef center,
                                 void *observer,
                                 CFStringRef name,
                                 const void *object,
                                 CFDictionaryRef userInfo) {
    dispatch_async(dispatch_get_main_queue(), ^{
        IGReloadPreferences();
        [[IGManager sharedManager] applyPreferences];
        [[IGManager sharedManager] pollAudio];
    });
}

#pragma mark - Optional private-class hooks (guarded)

typedef void (*IGVoidIMP)(id, SEL);
static IGVoidIMP gIGOriginalContainerLayout = NULL;
static IGVoidIMP gIGOriginalContentLayout = NULL;
static IGVoidIMP gIGOriginalApertureVCLayout = NULL;

static void IGContainerLayoutSubviews(id self, SEL _cmd) {
    if (gIGOriginalContainerLayout) gIGOriginalContainerLayout(self, _cmd);
    [[IGManager sharedManager] registerCandidate:(UIView *)self];
}

static void IGContentLayoutSubviews(id self, SEL _cmd) {
    if (gIGOriginalContentLayout) gIGOriginalContentLayout(self, _cmd);
    [[IGManager sharedManager] registerCandidate:(UIView *)self];
}

static void IGApertureVCLayout(id self, SEL _cmd) {
    if (gIGOriginalApertureVCLayout) gIGOriginalApertureVCLayout(self, _cmd);
    UIView *view = nil;
    if ([self respondsToSelector:@selector(view)]) {
        view = [self view];
    }
    if (view) {
        [[IGManager sharedManager] scanView:view depth:0];
    }
}

static BOOL IGInstallHook(Class cls, SEL selector, IMP replacement,
                          IGVoidIMP *original) {
    if (!cls || !selector || !replacement || !original || *original) {
        return NO;
    }
    Method method = class_getInstanceMethod(cls, selector);
    if (!method) return NO;

    IMP originalIMP = method_getImplementation(method);
    const char *types = method_getTypeEncoding(method);
    *original = (IGVoidIMP)originalIMP;

    // If the private class inherits the method, add an override to that
    // class only. Replacing the inherited Method would alter UIView.
    if (!class_addMethod(cls, selector, replacement, types)) {
        method_setImplementation(method, replacement);
    }
    return YES;
}

static void IGInstallHooks(void) {
    IGInstallHook(NSClassFromString(@"SBSystemApertureContainerView"),
                  @selector(layoutSubviews),
                  (IMP)IGContainerLayoutSubviews,
                  &gIGOriginalContainerLayout);
    IGInstallHook(NSClassFromString(@"_SBSystemApertureContainerViewContentView"),
                  @selector(layoutSubviews),
                  (IMP)IGContentLayoutSubviews,
                  &gIGOriginalContentLayout);
    IGInstallHook(NSClassFromString(@"SBSystemApertureViewController"),
                  @selector(viewDidLayoutSubviews),
                  (IMP)IGApertureVCLayout,
                  &gIGOriginalApertureVCLayout);
}

static void IGBoot(void) {
    @autoreleasepool {

        IGReloadPreferences();
        CFNotificationCenterAddObserver(
            CFNotificationCenterGetDarwinNotifyCenter(),
            NULL,
            IGPreferencesChanged,
            (__bridge CFStringRef)kIGPreferencesNotification,
            NULL,
            CFNotificationSuspensionBehaviorDeliverImmediately);

        dispatch_async(dispatch_get_main_queue(), ^{
            IGInstallHooks();
            [[IGManager sharedManager] start];

            // Private classes / aperture window can appear a little after
            // SpringBoard starts; retry briefly.
            for (NSNumber *delay in @[@0.5, @1.5, @3.0, @6.0]) {
                dispatch_after(
                    dispatch_time(DISPATCH_TIME_NOW,
                                  (int64_t)(delay.doubleValue * NSEC_PER_SEC)),
                    dispatch_get_main_queue(), ^{
                        IGInstallHooks();
                        [[IGManager sharedManager] scanForCandidates];
                    });
            }
        });
    }

}


#pragma mark - DesktopPet 模块（并入灵动岛宠物）

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>
#import <ImageIO/ImageIO.h>
#import <math.h>
#import <stdlib.h>

// DesktopPet — a pet that wanders around the home screen.
// SpringBoard only (see DesktopPet.plist filter + the bundle check in %ctor).
// Everything private is looked up by name, checked with respondsToSelector:,
// and wrapped in @try/@catch so a changed SpringBoard internal can at worst
// make the pet stay visible, never crash SpringBoard.

static NSString * const kDPPreferencesPath = @"/var/mobile/Library/Preferences/com.jiboteng.islandpika.plist";
static NSString * const kDPPreferencesNotification = @"com.jiboteng.islandpika/preferences.changed";

static NSString * const kDPPreferencesDomain = @"com.jiboteng.islandpika";

// 设置 App 写的是 cfprefsd 里的域，plist 文件不一定马上落盘；两边合并读，
// 以 cfprefsd 为准，文件当兜底。这样改完设置立刻生效，不会读不到值。
static NSDictionary *DPMergedPreferences(void) {
    NSMutableDictionary *merged = [NSMutableDictionary dictionary];
    NSDictionary *filePrefs = [NSDictionary dictionaryWithContentsOfFile:kDPPreferencesPath];
    if ([filePrefs isKindOfClass:[NSDictionary class]]) {
        [merged addEntriesFromDictionary:filePrefs];
    }
    CFPropertyListRef copied = CFPreferencesCopyMultiple(
        NULL,
        (__bridge CFStringRef)kDPPreferencesDomain,
        kCFPreferencesCurrentUser,
        kCFPreferencesAnyHost);
    if (copied) {
        NSDictionary *live = (__bridge_transfer NSDictionary *)copied;
        if ([live isKindOfClass:[NSDictionary class]]) {
            [merged addEntriesFromDictionary:live];
        }
    }
    return merged;
}

// Shared with IslandPika: if the user picked a custom pet image there, reuse it.
static UIImage *gDPCustomImage = nil;
static NSTimeInterval gDPCustomImageModifiedTime = -1;

static NSString * const kDPCustomImagePaths[] = {
    @"/var/mobile/Library/IslandPika/custom.png",
    @"/var/mobile/Library/Preferences/IslandPika/custom.png",
};
static const int kDPCustomImagePathCount = 2;

static NSString *DPExistingCustomImagePath(NSTimeInterval *outModified) {
    NSFileManager *fm = [NSFileManager defaultManager];
    for (int i = 0; i < kDPCustomImagePathCount; i++) {
        NSDictionary *attributes = [fm attributesOfItemAtPath:kDPCustomImagePaths[i] error:nil];
        NSTimeInterval modified = [attributes[NSFileModificationDate] timeIntervalSince1970];
        if (modified > 0) {
            if (outModified) *outModified = modified;
            return kDPCustomImagePaths[i];
        }
    }
    if (outModified) *outModified = 0;
    return nil;
}

// 用 ImageIO 缩略图解码：用户塞多大的图，解码上限都只有 256px，
// 不会在 SpringBoard 里整图解码把内存撑爆进安全模式。
static UIImage *DPDecodeCustomImage(NSString *path) {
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

static void DPLoadCustomImageIfNeeded(BOOL force) {
    NSTimeInterval modified = 0;
    NSString *path = DPExistingCustomImagePath(&modified);
    if (!force && modified == gDPCustomImageModifiedTime) return;
    gDPCustomImageModifiedTime = modified;
    UIImage *image = nil;
    @try {
        image = DPDecodeCustomImage(path);
    } @catch (__unused NSException *exception) {
        image = nil;
    }
    gDPCustomImage = image;
}

static BOOL gDPEnabled = NO;
static BOOL gDPTapInteraction = YES;
static CGFloat gDPSizeMultiplier = 1.0;
static CGFloat gDPSpeedMultiplier = 1.0;

static void DPReloadPreferences(void) {
    NSDictionary *prefs = DPMergedPreferences();
    if (![prefs isKindOfClass:[NSDictionary class]]) {
        gDPEnabled = NO;
        gDPTapInteraction = YES;
        gDPSizeMultiplier = 1.0;
        gDPSpeedMultiplier = 1.0;
        DPLoadCustomImageIfNeeded(YES);
        return;
    }
    NSNumber *enabled = prefs[@"desktopPet"];
    NSNumber *tap = prefs[@"desktopPetTap"];
    NSNumber *size = prefs[@"desktopPetSize"];
    NSNumber *speed = prefs[@"desktopPetSpeed"];
    gDPEnabled = enabled ? enabled.boolValue : NO;
    gDPTapInteraction = tap ? tap.boolValue : YES;
    gDPSizeMultiplier = size ? MIN(MAX(size.doubleValue, 0.5), 2.0) : 1.0;
    gDPSpeedMultiplier = speed ? MIN(MAX(speed.doubleValue, 0.4), 2.5) : 1.0;
    DPLoadCustomImageIfNeeded(YES);
}

@class DPManager;
static void DPPreferencesChanged(CFNotificationCenterRef center,
                                 void *observer,
                                 CFStringRef name,
                                 const void *object,
                                 CFDictionaryRef userInfo);

#pragma mark - Pet drawing (adapted from IslandPika's drawn fallback pet)

static UIColor *DPColor(CGFloat r, CGFloat g, CGFloat b, CGFloat a) {
    return [UIColor colorWithRed:r green:g blue:b alpha:a];
}

static void DPDrawGradientEllipse(CGContextRef ctx, CGRect rect,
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
    CGContextSetStrokeColorWithColor(ctx, DPColor(0.72, 0.42, 0.03, 0.28).CGColor);
    CGContextSetLineWidth(ctx, 0.7);
    CGContextStrokeEllipseInRect(ctx, CGRectInset(rect, 0.35, 0.35));
    CGContextRestoreGState(ctx);
}

static void DPDrawCapsule(CGContextRef ctx, CGPoint center, CGFloat length,
                          CGFloat width, CGFloat angle, UIColor *fill) {
    CGContextSaveGState(ctx);
    CGContextTranslateCTM(ctx, center.x, center.y);
    CGContextRotateCTM(ctx, angle);
    CGRect rect = CGRectMake(-length / 2.0, -width / 2.0, length, width);
    UIBezierPath *path = [UIBezierPath bezierPathWithRoundedRect:rect
                                                    cornerRadius:width / 2.0];
    [fill setFill];
    [path fill];
    [DPColor(0.45, 0.25, 0.02, 0.20) setStroke];
    path.lineWidth = 0.6;
    [path stroke];
    CGContextRestoreGState(ctx);
}

static void DPDrawPolygon(CGContextRef ctx, const CGPoint *points, NSUInteger count,
                          UIColor *fill, UIColor *stroke) {
    if (count < 3) return;
    for (int pass = 0; pass < 2; pass++) {
        CGContextSaveGState(ctx);
        CGContextBeginPath(ctx);
        CGContextMoveToPoint(ctx, points[0].x, points[0].y);
        for (NSUInteger i = 1; i < count; i++) {
            CGContextAddLineToPoint(ctx, points[i].x, points[i].y);
        }
        CGContextClosePath(ctx);
        if (pass == 0) {
            CGContextSetFillColorWithColor(ctx, fill.CGColor);
            CGContextFillPath(ctx);
        } else {
            CGContextSetStrokeColorWithColor(ctx, stroke.CGColor);
            CGContextSetLineWidth(ctx, 0.7);
            CGContextStrokePath(ctx);
        }
        CGContextRestoreGState(ctx);
    }
}

// The pet faces +x in local coordinates; the manager flips it horizontally
// with the view transform when it walks left.
@interface DPPetView : UIView
@property (nonatomic, assign) BOOL legPhase;
@property (nonatomic, strong) UIImage *customImage;
@end

@implementation DPPetView

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.backgroundColor = [UIColor clearColor];
        self.opaque = NO;
        self.userInteractionEnabled = YES;
        self.contentMode = UIViewContentModeRedraw;
    }
    return self;
}

- (void)setLegPhase:(BOOL)legPhase {
    if (_legPhase == legPhase) return;
    _legPhase = legPhase;
    [self setNeedsDisplay];
}

- (void)setCustomImage:(UIImage *)customImage {
    if (_customImage == customImage) return;
    _customImage = customImage;
    [self setNeedsDisplay];
}

- (void)drawRect:(CGRect)rect {
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    if (!ctx) return;
    CGContextTranslateCTM(ctx, CGRectGetMidX(rect), CGRectGetMidY(rect));
    CGContextSetLineCap(ctx, kCGLineCapRound);
    CGContextSetLineJoin(ctx, kCGLineJoinRound);

    if (self.customImage) {
        CGSize imageSize = self.customImage.size;
        if (imageSize.width > 0 && imageSize.height > 0) {
            CGFloat bob = self.legPhase ? -1.2 : 1.2;
            CGContextTranslateCTM(ctx, 0, bob);
            CGContextSaveGState(ctx);
            CGContextSetFillColorWithColor(ctx, DPColor(0, 0, 0, 0.22).CGColor);
            CGContextFillEllipseInRect(ctx, CGRectMake(-18, 20, 36, 6));
            CGContextRestoreGState(ctx);
            CGFloat scale = MIN(62.0 / imageSize.width, 52.0 / imageSize.height);
            CGSize drawSize = CGSizeMake(imageSize.width * scale,
                                         imageSize.height * scale);
            CGRect drawRect = CGRectMake(-drawSize.width / 2.0,
                                         -drawSize.height / 2.0,
                                         drawSize.width, drawSize.height);
            CGContextSaveGState(ctx);
            CGContextSetShadowWithColor(ctx, CGSizeMake(0, 1.5), 3.0,
                                        DPColor(0, 0, 0, 0.28).CGColor);
            [self.customImage drawInRect:drawRect];
            CGContextRestoreGState(ctx);
            return;
        }
    }

    UIColor *lightYellow = DPColor(1.00, 0.96, 0.58, 1.0);
    UIColor *yellow = DPColor(1.00, 0.82, 0.12, 1.0);
    UIColor *darkYellow = DPColor(0.92, 0.62, 0.04, 1.0);
    UIColor *farYellow = DPColor(0.88, 0.60, 0.05, 1.0);
    UIColor *brown = DPColor(0.48, 0.27, 0.08, 1.0);
    UIColor *black = DPColor(0.05, 0.04, 0.03, 1.0);
    UIColor *red = DPColor(0.94, 0.12, 0.10, 1.0);

    CGFloat swing = self.legPhase ? 0.48 : -0.48;
    CGFloat bob = self.legPhase ? -1.0 : 1.0;
    CGContextTranslateCTM(ctx, 0, bob);

    CGContextSaveGState(ctx);
    CGContextSetFillColorWithColor(ctx, DPColor(0, 0, 0, 0.22).CGColor);
    CGContextFillEllipseInRect(ctx, CGRectMake(-19, 17, 38, 6.5));
    CGContextRestoreGState(ctx);

    CGPoint tail[] = {
        CGPointMake(-12, 1), CGPointMake(-24, -3), CGPointMake(-19, 3),
        CGPointMake(-30, 0), CGPointMake(-23, 11), CGPointMake(-18, 6),
        CGPointMake(-11, 9)
    };
    DPDrawPolygon(ctx, tail, 7, yellow, DPColor(0.55, 0.32, 0.02, 0.35));
    CGPoint tailBase[] = {
        CGPointMake(-14, 3), CGPointMake(-18, 6),
        CGPointMake(-13, 10), CGPointMake(-10, 7)
    };
    DPDrawPolygon(ctx, tailBase, 4, brown, DPColor(0.30, 0.16, 0.03, 0.35));

    DPDrawCapsule(ctx, CGPointMake(5, -12), 24, 6.0, 0.62, farYellow);
    DPDrawCapsule(ctx, CGPointMake(-2, -16.5), 9, 6.0, 0.62, black);
    DPDrawCapsule(ctx, CGPointMake(10, 10), 13, 5.0, M_PI_2 - swing, farYellow);
    DPDrawCapsule(ctx, CGPointMake(-11, 10), 13, 5.0, M_PI_2 + swing, farYellow);

    CGContextSaveGState(ctx);
    CGContextSetShadowWithColor(ctx, CGSizeMake(1.5, 2.5), 3.0,
                                DPColor(0, 0, 0, 0.28).CGColor);
    DPDrawGradientEllipse(ctx, CGRectMake(-19, -9, 35, 21),
                          lightYellow, yellow, darkYellow);
    CGContextRestoreGState(ctx);

    DPDrawCapsule(ctx, CGPointMake(-10, -6), 10, 3.0, 0.82, brown);
    DPDrawCapsule(ctx, CGPointMake(-15, -2.5), 9, 3.0, 0.82, brown);

    DPDrawCapsule(ctx, CGPointMake(8, -11), 23, 6.4, 0.55, yellow);
    DPDrawCapsule(ctx, CGPointMake(0.5, -15.5), 9, 6.4, 0.55, black);

    DPDrawGradientEllipse(ctx, CGRectMake(3, -14, 23, 21),
                          lightYellow, yellow, darkYellow);
    DPDrawGradientEllipse(ctx, CGRectMake(15, -5, 13, 10),
                          DPColor(1.0, 0.98, 0.72, 1.0),
                          DPColor(1.0, 0.88, 0.28, 1.0), yellow);

    DPDrawGradientEllipse(ctx, CGRectMake(16, -1, 8.5, 8.5),
                          DPColor(1.0, 0.42, 0.34, 1.0), red,
                          DPColor(0.72, 0.05, 0.05, 1.0));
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

    DPDrawCapsule(ctx, CGPointMake(7, 5), 11, 4.2, M_PI_2 - swing * 0.55, yellow);
    DPDrawCapsule(ctx, CGPointMake(12, 11), 14, 5.4, M_PI_2 + swing, yellow);
    DPDrawCapsule(ctx, CGPointMake(-9, 11), 14, 5.4, M_PI_2 - swing, yellow);
}

@end

#pragma mark - Passthrough overlay window

// Touches pass through everywhere except on the pet itself, so the home
// screen underneath stays fully usable.
@interface DPPassthroughWindow : UIWindow
@property (nonatomic, weak) UIView *petView;
@property (nonatomic, assign) BOOL petInteractive;
@end

@implementation DPPassthroughWindow

- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    if (!self.petInteractive || !self.petView || self.petView.hidden) return nil;
    CGPoint inPet = [self.petView convertPoint:point fromView:self];
    // Slightly generous hit area so a small pet is still easy to grab.
    CGRect hitBounds = CGRectInset(self.petView.bounds, -10.0, -10.0);
    if (CGRectContainsPoint(hitBounds, inPet)) return self.petView;
    return nil;
}

@end

#pragma mark - Guarded private-state queries

typedef BOOL (*DPBoolIMP)(id, SEL);
typedef id (*DPIdIMP)(id, SEL);

static BOOL DPCallBool(id target, SEL selector, BOOL *outValue) {
    if (!target || !selector) return NO;
    @try {
        if (![target respondsToSelector:selector]) return NO;
        DPBoolIMP imp = (DPBoolIMP)[target methodForSelector:selector];
        if (!imp) return NO;
        if (outValue) *outValue = imp(target, selector);
        return YES;
    } @catch (__unused NSException *exception) {
        return NO;
    }
}

static id DPCallId(id target, SEL selector) {
    if (!target || !selector) return nil;
    @try {
        if (![target respondsToSelector:selector]) return nil;
        DPIdIMP imp = (DPIdIMP)[target methodForSelector:selector];
        if (!imp) return nil;
        return imp(target, selector);
    } @catch (__unused NSException *exception) {
        return nil;
    }
}

// YES only when we positively detect the lock screen. If the private class
// or selectors are missing we return NO (pet may show on the lock screen).
static BOOL DPIsLocked(void) {
    Class cls = NSClassFromString(@"SBLockScreenManager");
    if (!cls) return NO;
    id manager = DPCallId(cls, NSSelectorFromString(@"sharedInstance"));
    if (!manager) return NO;
    BOOL value = NO;
    if (DPCallBool(manager, NSSelectorFromString(@"isUILocked"), &value) && value) {
        return YES;
    }
    if (DPCallBool(manager, NSSelectorFromString(@"isLockScreenActive"), &value) && value) {
        return YES;
    }
    return NO;
}

// Bundle id of the frontmost app, or nil when SpringBoard itself is frontmost
// (home screen) or when detection is unavailable. Callers must treat nil as
// "probably home screen" — that is the honest limitation of this approach.
static NSString *DPFrontmostBundleID(void) {
    UIApplication *app = [UIApplication sharedApplication];
    id front = DPCallId(app, NSSelectorFromString(@"_accessibilityFrontMostApplication"));
    if (!front) front = DPCallId(app, NSSelectorFromString(@"frontmostApplication"));
    if (!front) return nil;
    id bundleID = DPCallId(front, NSSelectorFromString(@"bundleIdentifier"));
    if (![bundleID isKindOfClass:[NSString class]]) {
        bundleID = DPCallId(front, NSSelectorFromString(@"displayIdentifier"));
    }
    return [bundleID isKindOfClass:[NSString class]] ? bundleID : nil;
}

#pragma mark - Manager

typedef NS_ENUM(NSInteger, DPState) {
    DPStateWalking,
    DPStatePaused,    // sitting still for a bit
    DPStateJumpSpin,  // tap reaction
    DPStateDragging,
    DPStateFalling,   // dropped, bouncing
};

static CGFloat DPRandom(CGFloat min, CGFloat max) {
    if (max <= min) return min;
    return min + (max - min) * (arc4random_uniform(10001) / 10000.0);
}

@interface DPManager : NSObject
@property (nonatomic, strong) DPPassthroughWindow *window;
@property (nonatomic, strong) DPPetView *petView;
@property (nonatomic, strong) UILabel *bubbleLabel;
@property (nonatomic, strong) CADisplayLink *displayLink;
@property (nonatomic, strong) NSTimer *pollTimer;
@property (nonatomic, assign) CFTimeInterval lastTimestamp;
@property (nonatomic, assign) NSTimeInterval lastVisibilityCheck;
@property (nonatomic, assign) BOOL shouldBeVisible;
@property (nonatomic, assign) DPState state;
@property (nonatomic, assign) CGPoint petCenter;
@property (nonatomic, assign) CGPoint waypoint;
@property (nonatomic, assign) CGFloat facing;        // +1 right, -1 left
@property (nonatomic, assign) CGFloat distanceWalked;
@property (nonatomic, assign) CGFloat speedBoost;    // >1 while running off after a drop
@property (nonatomic, assign) NSTimeInterval stateEndsAt;
@property (nonatomic, assign) NSTimeInterval jumpStartedAt;
@property (nonatomic, assign) CGPoint dragOffset;
@property (nonatomic, assign) CGFloat fallVelocityY;
@property (nonatomic, assign) CGFloat fallFloorY;
@property (nonatomic, assign) NSTimeInterval bubbleUntil;
@property (nonatomic, assign) CGSize lastBoundsSize;
+ (instancetype)sharedManager;
- (void)start;
- (void)refreshVisibility;
- (void)applyPreferences;
@end

@implementation DPManager

+ (instancetype)sharedManager {
    static DPManager *manager;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        manager = [[DPManager alloc] init];
    });
    return manager;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _state = DPStateWalking;
        _facing = 1.0;
        _speedBoost = 1.0;
        _petCenter = CGPointMake(120, 320);
        _waypoint = CGPointMake(280, 420);
    }
    return self;
}

#pragma mark Setup

- (DPPassthroughWindow *)ensureWindow {
    if (self.window) return self.window;

    CGRect bounds = [UIScreen mainScreen].bounds;
    DPPassthroughWindow *window = nil;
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
        window = [[DPPassthroughWindow alloc] initWithWindowScene:scene];
        window.frame = bounds;
    } else {
        window = [[DPPassthroughWindow alloc] initWithFrame:bounds];
    }

    UIViewController *root = [[UIViewController alloc] init];
    root.view.backgroundColor = [UIColor clearColor];
    window.rootViewController = root;
    window.backgroundColor = [UIColor clearColor];
    window.opaque = NO;
    // Above the status bar and home screen, below alerts. We never make it
    // key, so it cannot steal keyboard/first-responder status.
    window.windowLevel = UIWindowLevelStatusBar + 100.0;
    window.hidden = YES;

    self.petView = [[DPPetView alloc] initWithFrame:CGRectMake(0, 0, 72, 56)];
    self.petView.center = self.petCenter;
    [root.view addSubview:self.petView];
    window.petView = self.petView;

    self.bubbleLabel = [[UILabel alloc] initWithFrame:CGRectZero];
    self.bubbleLabel.font = [UIFont systemFontOfSize:19.0];
    self.bubbleLabel.textAlignment = NSTextAlignmentCenter;
    self.bubbleLabel.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.88];
    self.bubbleLabel.layer.cornerRadius = 13.0;
    self.bubbleLabel.layer.masksToBounds = YES;
    self.bubbleLabel.alpha = 0.0;
    self.bubbleLabel.userInteractionEnabled = NO;
    [root.view addSubview:self.bubbleLabel];

    UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc]
        initWithTarget:self action:@selector(handleTap:)];
    UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc]
        initWithTarget:self action:@selector(handlePan:)];
    [tap requireGestureRecognizerToFail:pan];
    [self.petView addGestureRecognizer:tap];
    [self.petView addGestureRecognizer:pan];

    self.window = window;
    self.lastBoundsSize = bounds.size;
    return window;
}

- (void)start {
    DPReloadPreferences();
    [self ensureWindow];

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
    if (!self.pollTimer) {
        // Cheap 2 Hz poll: visibility (lock screen / in-app), custom image
        // changes, and resuming the display link after it was paused.
        self.pollTimer = [NSTimer scheduledTimerWithTimeInterval:0.5
                                                          target:self
                                                        selector:@selector(pollTimerFired:)
                                                        userInfo:nil
                                                         repeats:YES];
    }
    [self refreshVisibility];
}

- (void)applyPreferences {
    DPReloadPreferences();
    if (self.petView) self.petView.customImage = gDPCustomImage;
    [self refreshVisibility];
}

#pragma mark Visibility

- (void)refreshVisibility {
    self.lastVisibilityCheck = [NSDate timeIntervalSinceReferenceDate];
    BOOL visible = gDPEnabled;
    if (visible && IPShouldSuppress()) visible = NO;
    if (visible && DPIsLocked()) visible = NO;
    if (visible) {
        NSString *front = DPFrontmostBundleID();
        if (front.length > 0 && ![front isEqualToString:@"com.apple.springboard"]) {
            visible = NO; // a real app is frontmost: hide inside apps
        }
    }
    self.shouldBeVisible = visible;

    DPPassthroughWindow *window = [self ensureWindow];
    if (!window.windowScene) {
        // Created before SpringBoard had a scene: attach to one now, or the
        // window would never appear on screen.
        for (UIScene *candidate in [UIApplication sharedApplication].connectedScenes) {
            if ([candidate isKindOfClass:[UIWindowScene class]]) {
                window.windowScene = (UIWindowScene *)candidate;
                break;
            }
        }
    }
    window.petInteractive = gDPTapInteraction;
    window.frame = [UIScreen mainScreen].bounds;
    if (window.hidden == visible) {
        window.hidden = !visible;
    }
    if (self.displayLink) self.displayLink.paused = !visible;
    if (visible) {
        self.lastTimestamp = 0; // avoid a huge dt after being hidden
        if (self.petView) self.petView.customImage = gDPCustomImage;
    }
}

- (void)pollTimerFired:(NSTimer *)timer {
    DPLoadCustomImageIfNeeded(NO);
    [self refreshVisibility];
}

#pragma mark Geometry helpers

- (CGRect)safeAreaForPet {
    CGRect bounds = [UIScreen mainScreen].bounds;
    CGFloat halfW = 36.0 * gDPSizeMultiplier + 6.0;
    CGFloat halfH = 28.0 * gDPSizeMultiplier + 6.0;
    // Keep clear of the Dynamic Island / status bar at the very top and the
    // home indicator at the very bottom.
    CGFloat minY = MAX(96.0, halfH + 56.0);
    CGFloat maxY = CGRectGetHeight(bounds) - halfH - 24.0;
    if (maxY < minY) maxY = minY;
    return CGRectMake(halfW, minY,
                      MAX(CGRectGetWidth(bounds) - halfW * 2.0, 1.0),
                      maxY - minY);
}

- (CGPoint)randomWaypoint {
    CGRect safe = [self safeAreaForPet];
    return CGPointMake(DPRandom(CGRectGetMinX(safe), CGRectGetMaxX(safe)),
                       DPRandom(CGRectGetMinY(safe), CGRectGetMaxY(safe)));
}

- (CGPoint)clampToSafeArea:(CGPoint)point {
    CGRect safe = [self safeAreaForPet];
    point.x = MIN(MAX(point.x, CGRectGetMinX(safe)), CGRectGetMaxX(safe));
    point.y = MIN(MAX(point.y, CGRectGetMinY(safe)), CGRectGetMaxY(safe));
    return point;
}

- (void)showBubble:(NSString *)text duration:(NSTimeInterval)duration {
    if (!self.bubbleLabel) return;
    self.bubbleLabel.text = text;
    [self.bubbleLabel sizeToFit];
    CGRect frame = self.bubbleLabel.frame;
    frame.size.width += 16.0;
    frame.size.height += 8.0;
    self.bubbleLabel.frame = frame;
    self.bubbleUntil = [NSDate timeIntervalSinceReferenceDate] + duration;
}

#pragma mark Gestures

- (void)handleTap:(UITapGestureRecognizer *)recognizer {
    if (!gDPTapInteraction || recognizer.state != UIGestureRecognizerStateEnded) return;
    if (self.state == DPStateDragging || self.state == DPStateFalling) return;
    self.state = DPStateJumpSpin;
    self.jumpStartedAt = [NSDate timeIntervalSinceReferenceDate];
    self.stateEndsAt = self.jumpStartedAt + 0.72;
    [self showBubble:(arc4random_uniform(2) == 0 ? @"⚡" : @"❤️") duration:0.9];
}

- (void)handlePan:(UIPanGestureRecognizer *)recognizer {
    if (!gDPTapInteraction || !self.window) return;
    CGPoint touch = [recognizer locationInView:self.window];
    switch (recognizer.state) {
        case UIGestureRecognizerStateBegan:
            self.state = DPStateDragging;
            self.dragOffset = CGPointMake(self.petCenter.x - touch.x,
                                          self.petCenter.y - touch.y);
            [self showBubble:@"💢" duration:0.8];
            break;
        case UIGestureRecognizerStateChanged: {
            CGRect bounds = [UIScreen mainScreen].bounds;
            CGPoint center = CGPointMake(touch.x + self.dragOffset.x,
                                         touch.y + self.dragOffset.y);
            center.x = MIN(MAX(center.x, 30.0), CGRectGetWidth(bounds) - 30.0);
            center.y = MIN(MAX(center.y, 60.0), CGRectGetHeight(bounds) - 30.0);
            self.petCenter = center;
            break;
        }
        case UIGestureRecognizerStateEnded:
        case UIGestureRecognizerStateCancelled:
        case UIGestureRecognizerStateFailed: {
            // Drop a little, bounce, then run off.
            CGRect safe = [self safeAreaForPet];
            self.fallFloorY = MIN(self.petCenter.y + 90.0, CGRectGetMaxY(safe));
            self.fallFloorY = MAX(self.fallFloorY, CGRectGetMinY(safe));
            if (self.petCenter.y > self.fallFloorY) {
                CGPoint floorCenter = self.petCenter;
                floorCenter.y = self.fallFloorY;
                self.petCenter = floorCenter;
            }
            CGFloat velocityY = [recognizer velocityInView:self.window].y;
            self.fallVelocityY = MIN(MAX(velocityY, -200.0), 500.0);
            self.state = DPStateFalling;
            break;
        }
        default:
            break;
    }
}

#pragma mark Tick

- (void)tick:(CADisplayLink *)displayLink {
    if (!self.shouldBeVisible) return;
    NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
    if (now - self.lastVisibilityCheck > 0.4) {
        [self refreshVisibility];
        if (!self.shouldBeVisible) return;
    }

    CFTimeInterval dt = self.lastTimestamp > 0
        ? MIN(MAX(displayLink.timestamp - self.lastTimestamp, 0.0), 0.05)
        : 0.0;
    self.lastTimestamp = displayLink.timestamp;

    CGRect bounds = [UIScreen mainScreen].bounds;
    if (!CGSizeEqualToSize(bounds.size, self.lastBoundsSize)) {
        self.lastBoundsSize = bounds.size;
        self.window.frame = bounds;
        self.petCenter = [self clampToSafeArea:self.petCenter];
        self.waypoint = [self randomWaypoint];
    }

    CGFloat rotation = 0.0;
    CGFloat squash = 0.0;
    CGFloat yOffset = 0.0;

    switch (self.state) {
        case DPStateWalking: {
            CGFloat dx = self.waypoint.x - self.petCenter.x;
            CGFloat dy = self.waypoint.y - self.petCenter.y;
            CGFloat distance = hypot(dx, dy);
            CGFloat speed = 58.0 * gDPSpeedMultiplier * self.speedBoost;
            if (distance < 4.0) {
                self.speedBoost = 1.0;
                if (arc4random_uniform(100) < 38) {
                    // Sit down for a while, sometimes with a bubble.
                    self.state = DPStatePaused;
                    self.stateEndsAt = now + DPRandom(1.6, 4.2);
                    if (arc4random_uniform(100) < 55) {
                        [self showBubble:(arc4random_uniform(2) == 0 ? @"💤" : @"♪")
                                duration:1.6];
                    }
                } else {
                    self.waypoint = [self randomWaypoint];
                }
                break;
            }
            if (fabs(dx) > 2.0) self.facing = dx > 0 ? 1.0 : -1.0;
            CGFloat step = MIN(speed * dt, distance);
            CGPoint moved = self.petCenter;
            moved.x += dx / distance * step;
            moved.y += dy / distance * step;
            self.petCenter = moved;
            self.distanceWalked += step;
            self.petView.legPhase = ((NSInteger)floor(self.distanceWalked / 8.0) % 2) == 0;
            yOffset = sin(self.distanceWalked / 8.0 * M_PI) * 1.4; // leg bob
            rotation = sin(self.distanceWalked / 8.0 * M_PI) * 0.03;
            break;
        }
        case DPStatePaused:
            squash = 0.06; // settled, slightly squashed sitting pose
            if (now >= self.stateEndsAt) {
                self.state = DPStateWalking;
                self.waypoint = [self randomWaypoint];
            }
            break;
        case DPStateJumpSpin: {
            CGFloat t = MIN(MAX((now - self.jumpStartedAt) / 0.72, 0.0), 1.0);
            yOffset = -52.0 * sin(t * M_PI);
            rotation = self.facing * t * M_PI * 2.0;
            squash = (t < 0.12 || t > 0.88) ? 0.10 : -0.05;
            if (now >= self.stateEndsAt) {
                self.state = DPStateWalking;
                self.waypoint = [self randomWaypoint];
            }
            break;
        }
        case DPStateDragging:
            // Struggle wiggle while held.
            rotation = sin(now * 26.0) * 0.20;
            squash = sin(now * 26.0) * 0.05;
            self.petView.legPhase = ((NSInteger)floor(now * 10.0) % 2) == 0;
            break;
        case DPStateFalling: {
            self.fallVelocityY += 1900.0 * dt; // gravity pt/s^2
            CGPoint falling = self.petCenter;
            falling.y += self.fallVelocityY * dt;
            self.petCenter = falling;
            if (self.petCenter.y >= self.fallFloorY) {
                CGPoint floorCenter = self.petCenter;
                floorCenter.y = self.fallFloorY;
                self.petCenter = floorCenter;
                if (fabs(self.fallVelocityY) > 260.0) {
                    self.fallVelocityY = -self.fallVelocityY * 0.42;
                    squash = 0.16;
                } else {
                    // Landed: run off to a far waypoint, faster than usual.
                    self.state = DPStateWalking;
                    self.speedBoost = 2.3;
                    CGRect safe = [self safeAreaForPet];
                    CGFloat farX = self.petCenter.x < CGRectGetMidX(safe)
                        ? DPRandom(CGRectGetMidX(safe), CGRectGetMaxX(safe))
                        : DPRandom(CGRectGetMinX(safe), CGRectGetMidX(safe));
                    self.waypoint = CGPointMake(farX,
                        DPRandom(CGRectGetMinY(safe), CGRectGetMaxY(safe)));
                    [self showBubble:@"💨" duration:0.7];
                }
            }
            break;
        }
    }

    CGFloat size = gDPSizeMultiplier;
    self.petView.center = CGPointMake(self.petCenter.x, self.petCenter.y + yOffset);
    self.petView.transform = CGAffineTransformScale(
        CGAffineTransformMakeRotation(rotation),
        self.facing * size * (1.0 + squash),
        size * (1.0 - squash));

    // Bubble follows above the pet and fades out.
    NSTimeInterval bubbleLeft = self.bubbleUntil - now;
    if (bubbleLeft > 0) {
        self.bubbleLabel.alpha = MIN(bubbleLeft / 0.3, 1.0);
        self.bubbleLabel.center = CGPointMake(
            MIN(MAX(self.petCenter.x, 34.0), CGRectGetWidth(bounds) - 34.0),
            self.petCenter.y + yOffset - 34.0 * size - 14.0);
    } else if (self.bubbleLabel.alpha != 0.0) {
        self.bubbleLabel.alpha = 0.0;
    }
}

@end

static void DPPreferencesChanged(CFNotificationCenterRef center,
                                 void *observer,
                                 CFStringRef name,
                                 const void *object,
                                 CFDictionaryRef userInfo) {
    dispatch_async(dispatch_get_main_queue(), ^{
        [[DPManager sharedManager] applyPreferences];
    });
}

#pragma mark - Optional guarded private hooks

// These only nudge a visibility re-check when the home screen / lock screen
// appears; the 2 Hz poll is the real mechanism. If the private classes do
// not exist on this iOS build, nothing is hooked and polling still works.
typedef void (*DPAppearIMP)(id, SEL, BOOL);
static DPAppearIMP gDPOriginalIconControllerAppear = NULL;
static DPAppearIMP gDPOriginalLockScreenAppear = NULL;

static void DPVisibilityNudge(id self, SEL _cmd, BOOL animated, DPAppearIMP original) {
    if (original) original(self, _cmd, animated);
    dispatch_async(dispatch_get_main_queue(), ^{
        [[DPManager sharedManager] refreshVisibility];
    });
}

static void DPIconControllerAppear(id self, SEL _cmd, BOOL animated) {
    DPVisibilityNudge(self, _cmd, animated, gDPOriginalIconControllerAppear);
}

static void DPLockScreenAppear(id self, SEL _cmd, BOOL animated) {
    DPVisibilityNudge(self, _cmd, animated, gDPOriginalLockScreenAppear);
}

static BOOL DPInstallHook(Class cls, SEL selector, IMP replacement, DPAppearIMP *original) {
    if (!cls || !selector || !replacement || !original || *original) return NO;
    Method method = class_getInstanceMethod(cls, selector);
    if (!method) return NO;
    *original = (DPAppearIMP)method_getImplementation(method);
    const char *types = method_getTypeEncoding(method);
    // Add an override on the private class itself when the method is
    // inherited, so we never rewrite UIViewController's implementation.
    if (!class_addMethod(cls, selector, replacement, types)) {
        method_setImplementation(method, replacement);
    }
    return YES;
}

static void DPInstallHooks(void) {
    SEL appear = NSSelectorFromString(@"viewDidAppear:");
    DPInstallHook(NSClassFromString(@"SBIconController"), appear,
                  (IMP)DPIconControllerAppear, &gDPOriginalIconControllerAppear);
    DPInstallHook(NSClassFromString(@"SBLockScreenViewController"), appear,
                  (IMP)DPLockScreenAppear, &gDPOriginalLockScreenAppear);
}

static void DPBoot(void) {
    @autoreleasepool {

        DPReloadPreferences();
        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(),
                                        NULL,
                                        DPPreferencesChanged,
                                        (__bridge CFStringRef)kDPPreferencesNotification,
                                        NULL,
                                        CFNotificationSuspensionBehaviorDeliverImmediately);

        dispatch_async(dispatch_get_main_queue(), ^{
            DPInstallHooks();
            [[DPManager sharedManager] start];
            for (NSNumber *delay in @[@1.0, @3.0]) {
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
                                             (int64_t)(delay.doubleValue * NSEC_PER_SEC)),
                               dispatch_get_main_queue(), ^{
                    DPInstallHooks();
                    [[DPManager sharedManager] refreshVisibility];
                });
            }
        });
    }

}


#pragma mark - NotifyPet 模块（并入灵动岛宠物）

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>
#import <ImageIO/ImageIO.h>
#import <math.h>

// NotifyPet 通知叼信 0.1.0
// SpringBoard only. Every private class hook is guarded: the class is looked
// up by name at runtime, must exist and be a UIViewController subclass, and
// the method must exist. If a class is absent on this iOS build, that hook
// is simply not installed and the tweak stays silent (the settings-page test
// button still works). Nothing here may crash SpringBoard.

static NSString * const kNPPreferencesPath = @"/var/mobile/Library/Preferences/com.jiboteng.islandpika.plist";
static NSString * const kNPPreferencesNotification = @"com.jiboteng.islandpika/preferences.changed";

static NSString * const kNPPreferencesDomain = @"com.jiboteng.islandpika";

// 设置 App 写的是 cfprefsd 里的域，plist 文件不一定马上落盘；两边合并读，
// 以 cfprefsd 为准，文件当兜底。这样改完设置立刻生效，不会读不到值。
static NSDictionary *NPMergedPreferences(void) {
    NSMutableDictionary *merged = [NSMutableDictionary dictionary];
    NSDictionary *filePrefs = [NSDictionary dictionaryWithContentsOfFile:kNPPreferencesPath];
    if ([filePrefs isKindOfClass:[NSDictionary class]]) {
        [merged addEntriesFromDictionary:filePrefs];
    }
    CFPropertyListRef copied = CFPreferencesCopyMultiple(
        NULL,
        (__bridge CFStringRef)kNPPreferencesDomain,
        kCFPreferencesCurrentUser,
        kCFPreferencesAnyHost);
    if (copied) {
        NSDictionary *live = (__bridge_transfer NSDictionary *)copied;
        if ([live isKindOfClass:[NSDictionary class]]) {
            [merged addEntriesFromDictionary:live];
        }
    }
    return merged;
}

static NSString * const kNPTestNotification = @"com.jiboteng.islandpika/test";
// Reuse the IslandPika custom pet image when the user has set one.
static UIImage *gNPCustomImage = nil;
static NSTimeInterval gNPCustomImageModifiedTime = 0;

static NSString * const kNPCustomImagePaths[] = {
    @"/var/mobile/Library/IslandPika/custom.png",
    @"/var/mobile/Library/Preferences/IslandPika/custom.png",
};
static const int kNPCustomImagePathCount = 2;

static NSString *NPExistingCustomImagePath(NSTimeInterval *outModified) {
    NSFileManager *fm = [NSFileManager defaultManager];
    for (int i = 0; i < kNPCustomImagePathCount; i++) {
        NSDictionary *attributes = [fm attributesOfItemAtPath:kNPCustomImagePaths[i] error:nil];
        NSTimeInterval modified = [attributes[NSFileModificationDate] timeIntervalSince1970];
        if (modified > 0) {
            if (outModified) *outModified = modified;
            return kNPCustomImagePaths[i];
        }
    }
    if (outModified) *outModified = 0;
    return nil;
}

// 用 ImageIO 缩略图解码：用户塞多大的图，解码上限都只有 256px，
// 不会在 SpringBoard 里整图解码把内存撑爆进安全模式。
static UIImage *NPDecodeCustomImage(NSString *path) {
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

static void NPLoadCustomImageIfNeeded(BOOL force) {
    NSTimeInterval modified = 0;
    NSString *path = NPExistingCustomImagePath(&modified);
    if (!force && modified == gNPCustomImageModifiedTime) return;
    gNPCustomImageModifiedTime = modified;
    UIImage *image = nil;
    @try {
        image = NPDecodeCustomImage(path);
    } @catch (__unused NSException *exception) {
        image = nil;
    }
    gNPCustomImage = image;
}

static BOOL gNPEnabled = NO;
static CGFloat gNPSizeMultiplier = 1.0;
static BOOL gNPEnterFromRight = NO;

static void NPReloadPreferences(void) {
    NSDictionary *prefs = NPMergedPreferences();
    if (![prefs isKindOfClass:[NSDictionary class]]) {
        gNPEnabled = NO;
        gNPSizeMultiplier = 1.0;
        gNPEnterFromRight = NO;
        NPLoadCustomImageIfNeeded(YES);
        return;
    }
    NSNumber *enabled = prefs[@"notifyPet"];
    NSNumber *size = prefs[@"notifyPetSize"];
    NSNumber *fromRight = prefs[@"notifyPetFromRight"];
    gNPEnabled = enabled ? enabled.boolValue : NO;
    gNPSizeMultiplier = size ? MIN(MAX(size.doubleValue, 0.50), 2.00) : 1.0;
    gNPEnterFromRight = fromRight ? fromRight.boolValue : NO;
    NPLoadCustomImageIfNeeded(YES);
}

static void NPTriggerRun(BOOL isTest);
static void NPCancelRun(void);

static void NPPreferencesChanged(CFNotificationCenterRef center,
                                 void *observer,
                                 CFStringRef name,
                                 const void *object,
                                 CFDictionaryRef userInfo) {
    dispatch_async(dispatch_get_main_queue(), ^{
        NPReloadPreferences();
        if (!gNPEnabled) NPCancelRun();
    });
}

static void NPTestRequested(CFNotificationCenterRef center,
                            void *observer,
                            CFStringRef name,
                            const void *object,
                            CFDictionaryRef userInfo) {
    dispatch_async(dispatch_get_main_queue(), ^{
        NPTriggerRun(YES);
    });
}

#pragma mark - Pet drawing (adapted from IslandPika)

static UIColor *NPColor(CGFloat r, CGFloat g, CGFloat b, CGFloat a) {
    return [UIColor colorWithRed:r green:g blue:b alpha:a];
}

static void NPDrawGradientEllipse(CGContextRef ctx, CGRect rect,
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
    CGContextSetStrokeColorWithColor(ctx, NPColor(0.72, 0.42, 0.03, 0.28).CGColor);
    CGContextSetLineWidth(ctx, 0.7);
    CGContextStrokeEllipseInRect(ctx, CGRectInset(rect, 0.35, 0.35));
    CGContextRestoreGState(ctx);
}

static void NPDrawCapsule(CGContextRef ctx, CGPoint center, CGFloat length,
                          CGFloat width, CGFloat angle, UIColor *fill) {
    CGContextSaveGState(ctx);
    CGContextTranslateCTM(ctx, center.x, center.y);
    CGContextRotateCTM(ctx, angle);
    CGRect rect = CGRectMake(-length / 2.0, -width / 2.0, length, width);
    UIBezierPath *path = [UIBezierPath bezierPathWithRoundedRect:rect
                                                    cornerRadius:width / 2.0];
    [fill setFill];
    [path fill];
    [NPColor(0.45, 0.25, 0.02, 0.20) setStroke];
    path.lineWidth = 0.6;
    [path stroke];
    CGContextRestoreGState(ctx);
}

static void NPDrawPolygon(CGContextRef ctx, const CGPoint *points, NSUInteger count,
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

@interface NPPetView : UIView
@property (nonatomic, assign) BOOL legPhase;
@property (nonatomic, strong) UIImage *customImage;
@end

@implementation NPPetView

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

- (void)setCustomImage:(UIImage *)customImage {
    if (_customImage == customImage) return;
    _customImage = customImage;
    [self setNeedsDisplay];
}

- (void)drawRect:(CGRect)rect {
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    if (!ctx) return;

    CGContextTranslateCTM(ctx, CGRectGetMidX(rect), CGRectGetMidY(rect));
    CGContextSetLineCap(ctx, kCGLineCapRound);
    CGContextSetLineJoin(ctx, kCGLineJoinRound);

    if (self.customImage) {
        CGSize imageSize = self.customImage.size;
        if (imageSize.width > 0 && imageSize.height > 0) {
            CGFloat bob = self.legPhase ? -0.7 : 0.7;
            CGContextTranslateCTM(ctx, 0, bob);
            CGContextSaveGState(ctx);
            CGContextSetFillColorWithColor(ctx, NPColor(0, 0, 0, 0.24).CGColor);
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
            CGContextSetShadowWithColor(ctx, CGSizeMake(0, 1.5), 3.0,
                                        NPColor(0, 0, 0, 0.28).CGColor);
            [self.customImage drawInRect:drawRect];
            CGContextRestoreGState(ctx);
            return;
        }
    }

    UIColor *lightYellow = NPColor(1.00, 0.96, 0.58, 1.0);
    UIColor *yellow = NPColor(1.00, 0.82, 0.12, 1.0);
    UIColor *darkYellow = NPColor(0.92, 0.62, 0.04, 1.0);
    UIColor *farYellow = NPColor(0.88, 0.60, 0.05, 1.0);
    UIColor *brown = NPColor(0.48, 0.27, 0.08, 1.0);
    UIColor *black = NPColor(0.05, 0.04, 0.03, 1.0);
    UIColor *red = NPColor(0.94, 0.12, 0.10, 1.0);

    CGFloat swing = self.legPhase ? 0.48 : -0.48;
    CGFloat bob = self.legPhase ? -0.7 : 0.7;
    CGContextTranslateCTM(ctx, 0, bob);

    // Soft contact shadow: this plus the radial gradients gives the small
    // character a rounded, pseudo-3D look without a 3D engine in SpringBoard.
    CGContextSaveGState(ctx);
    CGContextSetFillColorWithColor(ctx, NPColor(0, 0, 0, 0.24).CGColor);
    CGContextFillEllipseInRect(ctx, CGRectMake(-17, 12.5, 34, 6));
    CGContextRestoreGState(ctx);

    // Lightning tail, behind the body and pointing backwards.
    CGPoint tail[] = {
        CGPointMake(-12, 1), CGPointMake(-24, -3), CGPointMake(-19, 3),
        CGPointMake(-30, 0), CGPointMake(-23, 11), CGPointMake(-18, 6),
        CGPointMake(-11, 9)
    };
    NPDrawPolygon(ctx, tail, 7, yellow, NPColor(0.55, 0.32, 0.02, 0.35));
    CGPoint tailBase[] = {
        CGPointMake(-14, 3), CGPointMake(-18, 6),
        CGPointMake(-13, 10), CGPointMake(-10, 7)
    };
    NPDrawPolygon(ctx, tailBase, 4, brown, NPColor(0.30, 0.16, 0.03, 0.35));

    // Far ear and far legs are darker for depth.
    NPDrawCapsule(ctx, CGPointMake(5, -12), 24, 6.0, 0.62, farYellow);
    NPDrawCapsule(ctx, CGPointMake(-2, -16.5), 9, 6.0, 0.62, black);
    NPDrawCapsule(ctx, CGPointMake(10, 10), 13, 5.0, M_PI_2 - swing, farYellow);
    NPDrawCapsule(ctx, CGPointMake(-11, 10), 13, 5.0, M_PI_2 + swing, farYellow);

    // Body.
    CGContextSaveGState(ctx);
    CGContextSetShadowWithColor(ctx, CGSizeMake(1.5, 2.5), 3.0,
                                NPColor(0, 0, 0, 0.28).CGColor);
    NPDrawGradientEllipse(ctx, CGRectMake(-19, -9, 35, 21),
                          lightYellow, yellow, darkYellow);
    CGContextRestoreGState(ctx);

    // Back stripes.
    NPDrawCapsule(ctx, CGPointMake(-10, -6), 10, 3.0, 0.82, brown);
    NPDrawCapsule(ctx, CGPointMake(-15, -2.5), 9, 3.0, 0.82, brown);

    // Near ear.
    NPDrawCapsule(ctx, CGPointMake(8, -11), 23, 6.4, 0.55, yellow);
    NPDrawCapsule(ctx, CGPointMake(0.5, -15.5), 9, 6.4, 0.55, black);

    // Head faces +x, which is rotated to the direction of travel.
    NPDrawGradientEllipse(ctx, CGRectMake(3, -14, 23, 21),
                          lightYellow, yellow, darkYellow);
    NPDrawGradientEllipse(ctx, CGRectMake(15, -5, 13, 10),
                          NPColor(1.0, 0.98, 0.72, 1.0),
                          NPColor(1.0, 0.88, 0.28, 1.0),
                          yellow);

    // Red cheek, eye, nose and mouth.
    NPDrawGradientEllipse(ctx, CGRectMake(16, -1, 8.5, 8.5),
                          NPColor(1.0, 0.42, 0.34, 1.0), red,
                          NPColor(0.72, 0.05, 0.05, 1.0));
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
    NPDrawCapsule(ctx, CGPointMake(7, 5), 11, 4.2, M_PI_2 - swing * 0.55, yellow);
    NPDrawCapsule(ctx, CGPointMake(12, 11), 14, 5.4, M_PI_2 + swing, yellow);
    NPDrawCapsule(ctx, CGPointMake(-9, 11), 14, 5.4, M_PI_2 - swing, yellow);
}

@end

#pragma mark - Manager

@interface NPManager : NSObject
@property (nonatomic, strong) UIWindow *overlayWindow;
@property (nonatomic, strong) UIView *containerView;   // pet + bubble, moves as one
@property (nonatomic, strong) NPPetView *petView;
@property (nonatomic, strong) UILabel *bubbleLabel;
@property (nonatomic, strong) NSTimer *legTimer;
@property (nonatomic, assign) BOOL animating;
@property (nonatomic, assign) NSTimeInterval lastRunStart;
@property (nonatomic, assign) NSUInteger generation;
+ (instancetype)sharedManager;
- (void)triggerRun:(BOOL)isTest;
- (void)cancelRun;
@end

@implementation NPManager

+ (instancetype)sharedManager {
    static NPManager *manager;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        manager = [[NPManager alloc] init];
    });
    return manager;
}

- (UIWindow *)ensureOverlayWindow {
    if (self.overlayWindow) return self.overlayWindow;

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
    // Passthrough: the overlay must NEVER intercept notification taps.
    rootViewController.view.userInteractionEnabled = NO;
    window.rootViewController = rootViewController;
    window.backgroundColor = [UIColor clearColor];
    window.userInteractionEnabled = NO;
    window.windowLevel = UIWindowLevelStatusBar + 500.0;
    window.hidden = YES;
    self.overlayWindow = window;

    self.containerView = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 180, 120)];
    self.containerView.backgroundColor = [UIColor clearColor];
    self.containerView.userInteractionEnabled = NO;
    [rootViewController.view addSubview:self.containerView];

    self.petView = [[NPPetView alloc] initWithFrame:CGRectMake(0, 0, 64, 44)];
    self.petView.center = CGPointMake(90, 88);
    self.petView.userInteractionEnabled = NO;
    [self.containerView addSubview:self.petView];

    self.bubbleLabel = [[UILabel alloc] initWithFrame:CGRectZero];
    self.bubbleLabel.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.95];
    self.bubbleLabel.textColor = [UIColor blackColor];
    self.bubbleLabel.font = [UIFont boldSystemFontOfSize:15.0];
    self.bubbleLabel.textAlignment = NSTextAlignmentCenter;
    self.bubbleLabel.layer.cornerRadius = 13.0;
    self.bubbleLabel.layer.masksToBounds = YES;
    self.bubbleLabel.layer.borderColor =
        [UIColor colorWithWhite:0.0 alpha:0.12].CGColor;
    self.bubbleLabel.layer.borderWidth = 0.5;
    self.bubbleLabel.userInteractionEnabled = NO;
    [self.containerView addSubview:self.bubbleLabel];

    return window;
}

- (void)setBubbleText:(NSString *)text {
    self.bubbleLabel.text = text;
    CGSize fit = [self.bubbleLabel sizeThatFits:CGSizeMake(170, 40)];
    CGFloat width = MIN(MAX(fit.width + 22.0, 44.0), 178.0);
    CGFloat height = MAX(fit.height + 10.0, 28.0);
    self.bubbleLabel.frame = CGRectMake((180.0 - width) / 2.0, 6.0, width, height);
}

- (void)startLegTimer {
    [self.legTimer invalidate];
    __weak NPManager *weakSelf = self;
    self.legTimer = [NSTimer scheduledTimerWithTimeInterval:0.12
                                                      repeats:YES
                                                        block:^(NSTimer *timer) {
        NPManager *strongSelf = weakSelf;
        if (!strongSelf) return;
        strongSelf.petView.legPhase = !strongSelf.petView.legPhase;
    }];
}

- (void)finishRun:(NSUInteger)generation {
    if (generation != self.generation) return;
    [self.legTimer invalidate];
    self.legTimer = nil;
    self.animating = NO;
    [self.containerView.layer removeAllAnimations];
    self.overlayWindow.hidden = YES;
}

- (void)cancelRun {
    self.generation++;
    [self.legTimer invalidate];
    self.legTimer = nil;
    self.animating = NO;
    [self.containerView.layer removeAllAnimations];
    self.overlayWindow.hidden = YES;
}

- (void)triggerRun:(BOOL)isTest {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{ [self triggerRun:isTest]; });
        return;
    }
    if (!gNPEnabled || self.animating) return;
    if (!isTest && IPShouldSuppress()) return;

    // Debounce: one notification = one run. Banner view controllers can
    // appear several times for a single notification (will/did appear,
    // multiple candidate classes, list cells), so ignore repeats for ~4s.
    // The settings test button bypasses the cooldown, not the master switch.
    NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
    if (!isTest && now - self.lastRunStart < 4.0) return;
    self.lastRunStart = now;

    @try {
        [self runAnimation];
    } @catch (__unused NSException *exception) {
        // Never take SpringBoard down over a pet animation.
        [self cancelRun];
    }
}

- (void)runAnimation {
    NPLoadCustomImageIfNeeded(NO);
    UIWindow *window = [self ensureOverlayWindow];
    CGRect bounds = [UIScreen mainScreen].bounds;
    window.frame = bounds;
    window.hidden = NO;

    self.animating = YES;
    NSUInteger generation = ++self.generation;

    BOOL fromRight = gNPEnterFromRight;
    CGFloat scale = gNPSizeMultiplier;
    // Drawn pet faces +x. Entering from the right means running leftwards,
    // so flip only the pet view; the bubble stays readable.
    self.petView.customImage = gNPCustomImage;
    self.petView.transform = CGAffineTransformMakeScale(fromRight ? -scale : scale,
                                                        scale);
    [self setBubbleText:@"✉️"];

    // 通知横幅（岛下面那一坨）大概占到 y≈200，把整组宠物压到它下面；
    // 小屏按屏高比例再算一次，保证不会跑到屏幕中间偏下。
    CGFloat centerY = MAX(165.0, CGRectGetHeight(bounds) * 0.175);
    CGFloat offscreen = 110.0;
    CGFloat startX = fromRight ? CGRectGetWidth(bounds) + offscreen : -offscreen;
    CGFloat stopX = CGRectGetMidX(bounds);
    CGFloat endX = fromRight ? -offscreen : CGRectGetWidth(bounds) + offscreen;

    [self.containerView.layer removeAllAnimations];
    self.containerView.transform = CGAffineTransformIdentity;
    self.containerView.center = CGPointMake(startX, centerY);
    [self startLegTimer];

    // Gentle bob for the whole run; transform is independent of center.
    [UIView animateWithDuration:0.28
                          delay:0
                        options:UIViewAnimationOptionAutoreverse |
                                UIViewAnimationOptionRepeat |
                                UIViewAnimationOptionAllowUserInteraction
                     animations:^{
        self.containerView.transform = CGAffineTransformMakeTranslation(0, -6.0);
    } completion:nil];

    __weak NPManager *weakSelf = self;
    // 1) Run in carrying the envelope.
    [UIView animateWithDuration:0.9
                          delay:0
                        options:UIViewAnimationOptionCurveEaseOut |
                                UIViewAnimationOptionAllowUserInteraction
                     animations:^{
        self.containerView.center = CGPointMake(stopX, centerY);
    } completion:^(BOOL finished) {
        NPManager *strongSelf = weakSelf;
        if (!strongSelf || generation != strongSelf.generation) return;
        if (!finished) { [strongSelf finishRun:generation]; return; }

        // 2) Pause ~2.5s, bobbing, with the message bubble.
        [strongSelf setBubbleText:@"有新消息！"];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
                                     (int64_t)(2.5 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            if (generation != strongSelf.generation) return;
            // 3) Run off the opposite edge.
            [UIView animateWithDuration:0.9
                                  delay:0
                                options:UIViewAnimationOptionCurveEaseIn |
                                        UIViewAnimationOptionAllowUserInteraction
                             animations:^{
                strongSelf.containerView.center = CGPointMake(endX, centerY);
            } completion:^(BOOL finished2) {
                [strongSelf finishRun:generation];
            }];
        });
    }];
}

@end

static void NPTriggerRun(BOOL isTest) {
    [[NPManager sharedManager] triggerRun:isTest];
}

static void NPCancelRun(void) {
    [[NPManager sharedManager] cancelRun];
}

#pragma mark - Guarded private-class hooks
//
// Only viewWillAppear:/viewDidAppear: are hooked, whose signature
// (void, BOOL) is known from UIViewController. Guessed private selectors
// with unknown arguments are deliberately NOT hooked: calling such an
// original with the wrong arguments could crash SpringBoard.
//
// Candidate classes (all looked up by name; missing = silently skipped):
//   NCNotificationShortLookViewController - iOS 16 banner short-look content
//   NCNotificationBannerViewController    - possible banner container name
//   SBNotificationBannerViewController    - possible SpringBoard-side name
//   NCNotificationListViewController      - notification list / cover sheet
// The exact banner class on iOS 16.5 needs on-device verification; the
// settings test button verifies the animation independently of these hooks.

typedef void (*NPVoidBoolIMP)(id, SEL, BOOL);

#define NP_MAX_HOOKS 8
static NPVoidBoolIMP gNPOriginals[NP_MAX_HOOKS];
static NSUInteger gNPHookCount = 0;
static NSMutableSet<NSString *> *gNPInstalledHookKeys = nil;
static NSMutableArray<Class> *gNPInstalledClassesWill = nil;
static NSMutableArray<Class> *gNPInstalledClassesDid = nil;

#define NP_HOOK_TRAMPOLINE(N)                                                  \
    static void NPHookTrampoline##N(id self, SEL _cmd, BOOL animated) {        \
        if (gNPOriginals[N]) gNPOriginals[N](self, _cmd, animated);            \
        NPTriggerRun(NO);                                                      \
    }
NP_HOOK_TRAMPOLINE(0)
NP_HOOK_TRAMPOLINE(1)
NP_HOOK_TRAMPOLINE(2)
NP_HOOK_TRAMPOLINE(3)
NP_HOOK_TRAMPOLINE(4)
NP_HOOK_TRAMPOLINE(5)
NP_HOOK_TRAMPOLINE(6)
NP_HOOK_TRAMPOLINE(7)

static IMP NPTrampolineForSlot(NSUInteger slot) {
    switch (slot) {
        case 0: return (IMP)NPHookTrampoline0;
        case 1: return (IMP)NPHookTrampoline1;
        case 2: return (IMP)NPHookTrampoline2;
        case 3: return (IMP)NPHookTrampoline3;
        case 4: return (IMP)NPHookTrampoline4;
        case 5: return (IMP)NPHookTrampoline5;
        case 6: return (IMP)NPHookTrampoline6;
        case 7: return (IMP)NPHookTrampoline7;
        default: return NULL;
    }
}

// Same inherited-method handling as IslandPika's IPInstallHook: if the class
// inherits the method, add an override to that class only instead of
// replacing the inherited Method (which would alter the superclass).
static BOOL NPInstallHook(Class cls, SEL selector) {
    if (!cls || !selector || gNPHookCount >= NP_MAX_HOOKS) return NO;
    if (![cls isSubclassOfClass:[UIViewController class]]) return NO;

    NSString *key = [NSString stringWithFormat:@"%@/%@",
                     NSStringFromClass(cls), NSStringFromSelector(selector)];
    if ([gNPInstalledHookKeys containsObject:key]) return NO;

    // If a superclass/subclass already carries our override for this
    // selector, hooking both could chain into our own trampoline. The
    // already-installed hook will fire for this class too, so skip.
    BOOL isWill = selector == @selector(viewWillAppear:);
    NSMutableArray<Class> *installed = isWill ? gNPInstalledClassesWill
                                              : gNPInstalledClassesDid;
    for (Class other in installed) {
        if ([cls isSubclassOfClass:other] || [other isSubclassOfClass:cls]) {
            [gNPInstalledHookKeys addObject:key];
            return NO;
        }
    }

    Method method = class_getInstanceMethod(cls, selector);
    if (!method) return NO;

    NSUInteger slot = gNPHookCount;
    IMP replacement = NPTrampolineForSlot(slot);
    if (!replacement) return NO;
    gNPOriginals[slot] = (NPVoidBoolIMP)method_getImplementation(method);
    const char *types = method_getTypeEncoding(method);
    if (!class_addMethod(cls, selector, replacement, types)) {
        method_setImplementation(method, replacement);
    }
    gNPHookCount++;
    [gNPInstalledHookKeys addObject:key];
    [installed addObject:cls];
    return YES;
}

static void NPInstallHooks(void) {
    if (!gNPInstalledHookKeys) {
        gNPInstalledHookKeys = [NSMutableSet set];
        gNPInstalledClassesWill = [NSMutableArray array];
        gNPInstalledClassesDid = [NSMutableArray array];
    }
    NSArray<NSString *> *candidates = @[
        @"NCNotificationShortLookViewController",
        @"NCNotificationBannerViewController",
        @"SBNotificationBannerViewController",
        @"NCNotificationListViewController",
    ];
    for (NSString *name in candidates) {
        Class cls = NSClassFromString(name);
        if (!cls) continue;  // absent on this iOS build: silently off
        NPInstallHook(cls, @selector(viewWillAppear:));
        NPInstallHook(cls, @selector(viewDidAppear:));
    }
}

static void NPBoot(void) {
    @autoreleasepool {

        NPReloadPreferences();
        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(),
                                        NULL,
                                        NPPreferencesChanged,
                                        (__bridge CFStringRef)kNPPreferencesNotification,
                                        NULL,
                                        CFNotificationSuspensionBehaviorDeliverImmediately);
        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(),
                                        NULL,
                                        NPTestRequested,
                                        (__bridge CFStringRef)kNPTestNotification,
                                        NULL,
                                        CFNotificationSuspensionBehaviorDeliverImmediately);

        dispatch_async(dispatch_get_main_queue(), ^{
            NPInstallHooks();
            // Notification classes may load a little after SpringBoard
            // starts, so retry briefly. Already-installed hooks are
            // tracked and never installed twice.
            for (NSNumber *delay in @[@0.5, @1.5, @3.0, @6.0]) {
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
                                             (int64_t)(delay.doubleValue * NSEC_PER_SEC)),
                               dispatch_get_main_queue(), ^{
                    NPInstallHooks();
                });
            }
        });
    }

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

            // 并入的四个子模块
            CPBoot();
            IGBoot();
            DPBoot();
            NPBoot();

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
