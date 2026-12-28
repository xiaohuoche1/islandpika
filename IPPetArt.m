#import "IPPetArt.h"

// 宠物矢量绘制：SpringBoard 跑道和设置页预览共用这一份。
// 只用 CoreGraphics / UIBezierPath / UIColor，不用字符串、不用 block。

#pragma mark - 基础工具

static UIColor *IPColor(CGFloat r, CGFloat g, CGFloat b, CGFloat a) {
    return [UIColor colorWithRed:r green:g blue:b alpha:a];
}

static void IPFillEllipseRect(CGContextRef ctx, CGRect rect, UIColor *fill) {
    CGContextSaveGState(ctx);
    CGContextSetFillColorWithColor(ctx, fill.CGColor);
    CGContextFillEllipseInRect(ctx, rect);
    CGContextRestoreGState(ctx);
}

static void IPStrokeEllipseRect(CGContextRef ctx, CGRect rect, UIColor *stroke, CGFloat width) {
    CGContextSaveGState(ctx);
    CGContextSetStrokeColorWithColor(ctx, stroke.CGColor);
    CGContextSetLineWidth(ctx, width);
    CGContextStrokeEllipseInRect(ctx, rect);
    CGContextRestoreGState(ctx);
}

static void IPFillRoundRect(CGContextRef ctx, CGRect rect, CGFloat radius, UIColor *fill) {
    CGContextSaveGState(ctx);
    UIBezierPath *path = [UIBezierPath bezierPathWithRoundedRect:rect cornerRadius:radius];
    [fill setFill];
    [path fill];
    CGContextRestoreGState(ctx);
}

static void IPStrokeSegment(CGContextRef ctx, CGPoint a, CGPoint b,
                            UIColor *color, CGFloat width) {
    CGContextSaveGState(ctx);
    CGContextSetStrokeColorWithColor(ctx, color.CGColor);
    CGContextSetLineWidth(ctx, width);
    CGContextSetLineCap(ctx, kCGLineCapRound);
    CGContextBeginPath(ctx);
    CGContextMoveToPoint(ctx, a.x, a.y);
    CGContextAddLineToPoint(ctx, b.x, b.y);
    CGContextStrokePath(ctx);
    CGContextRestoreGState(ctx);
}

static void IPStrokeQuadCurve(CGContextRef ctx, CGPoint a, CGPoint control, CGPoint b,
                              UIColor *color, CGFloat width) {
    CGContextSaveGState(ctx);
    CGContextSetStrokeColorWithColor(ctx, color.CGColor);
    CGContextSetLineWidth(ctx, width);
    CGContextSetLineCap(ctx, kCGLineCapRound);
    CGContextBeginPath(ctx);
    CGContextMoveToPoint(ctx, a.x, a.y);
    CGContextAddQuadCurveToPoint(ctx, control.x, control.y, b.x, b.y);
    CGContextStrokePath(ctx);
    CGContextRestoreGState(ctx);
}

static void IPDrawContactShadow(CGContextRef ctx) {
    CGContextSaveGState(ctx);
    CGContextSetFillColorWithColor(ctx, IPColor(0, 0, 0, 0.24).CGColor);
    CGContextFillEllipseInRect(ctx, CGRectMake(-17, 12.5, 34, 6));
    CGContextRestoreGState(ctx);
}

static void IPDrawEyeDot(CGContextRef ctx, CGFloat x, CGFloat y, CGFloat r, UIColor *ink) {
    IPFillEllipseRect(ctx, CGRectMake(x - r, y - r, r * 2.0, r * 2.0), ink);
    IPFillEllipseRect(ctx, CGRectMake(x - r * 0.30, y - r * 0.72, r * 0.9, r * 0.9),
                      IPColor(1, 1, 1, 0.92));
}

// 四条腿，前后交替摆动；xs 是四条腿的横坐标
static void IPDrawLegSet(CGContextRef ctx, UIColor *color, CGFloat swing,
                         const CGFloat *xs, NSUInteger count,
                         CGFloat y, CGFloat height, CGFloat width) {
    for (NSUInteger i = 0; i < count; i++) {
        CGFloat phase = (i == 0 || i == count - 1) ? swing : -swing;
        UIBezierPath *leg = [UIBezierPath bezierPathWithRoundedRect:
            CGRectMake(xs[i] + phase - width / 2.0, y, width, height)
                                                    cornerRadius:width / 2.0];
        [color setFill];
        [leg fill];
    }
}

static void IPDrawFourLegs(CGContextRef ctx, UIColor *color, CGFloat swing) {
    CGFloat xs[4] = { -8.0, -2.5, 4.0, 9.5 };
    IPDrawLegSet(ctx, color, swing, xs, 4, 7.0, 9.2, 3.8);
}

// 小角：从 base 点往 angle 方向长 length，宽 width
static void IPDrawHorn(CGContextRef ctx, CGPoint base, CGFloat length, CGFloat width,
                       CGFloat angle, UIColor *color) {
    CGContextSaveGState(ctx);
    CGContextTranslateCTM(ctx, base.x, base.y);
    CGContextRotateCTM(ctx, angle);
    UIBezierPath *path = [UIBezierPath bezierPathWithRoundedRect:
        CGRectMake(-length * 0.15, -length, width, length) cornerRadius:width / 2.0];
    [color setFill];
    [path fill];
    CGContextRestoreGState(ctx);
}

static void IPDrawTri(CGContextRef ctx, CGPoint a, CGPoint b, CGPoint c, UIColor *fill) {
    CGContextSaveGState(ctx);
    CGContextSetFillColorWithColor(ctx, fill.CGColor);
    CGContextBeginPath(ctx);
    CGContextMoveToPoint(ctx, a.x, a.y);
    CGContextAddLineToPoint(ctx, b.x, b.y);
    CGContextAddLineToPoint(ctx, c.x, c.y);
    CGContextClosePath(ctx);
    CGContextFillPath(ctx);
    CGContextRestoreGState(ctx);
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

#pragma mark - 0 皮卡丘

static void IPDrawPikachu(CGContextRef ctx, BOOL legPhase) {
    UIColor *lightYellow = IPColor(1.00, 0.96, 0.58, 1.0);
    UIColor *yellow = IPColor(1.00, 0.82, 0.12, 1.0);
    UIColor *darkYellow = IPColor(0.92, 0.62, 0.04, 1.0);
    UIColor *farYellow = IPColor(0.88, 0.60, 0.05, 1.0);
    UIColor *brown = IPColor(0.48, 0.27, 0.08, 1.0);
    UIColor *black = IPColor(0.05, 0.04, 0.03, 1.0);
    UIColor *red = IPColor(0.94, 0.12, 0.10, 1.0);

    CGFloat swing = legPhase ? 0.48 : -0.48;
    CGFloat bob = legPhase ? -0.7 : 0.7;
    CGContextTranslateCTM(ctx, 0, bob);

    CGContextSaveGState(ctx);
    CGContextSetFillColorWithColor(ctx, IPColor(0, 0, 0, 0.24).CGColor);
    CGContextFillEllipseInRect(ctx, CGRectMake(-17, 12.5, 34, 6));
    CGContextRestoreGState(ctx);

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

    IPDrawCapsule(ctx, CGPointMake(5, -12), 24, 6.0, 0.62, farYellow);
    IPDrawCapsule(ctx, CGPointMake(-2, -16.5), 9, 6.0, 0.62, black);
    IPDrawCapsule(ctx, CGPointMake(10, 10), 13, 5.0, M_PI_2 - swing, farYellow);
    IPDrawCapsule(ctx, CGPointMake(-11, 10), 13, 5.0, M_PI_2 + swing, farYellow);

    CGContextSaveGState(ctx);
    CGContextSetShadowWithColor(ctx, CGSizeMake(1.5, 2.5), 3.0,
                                IPColor(0, 0, 0, 0.28).CGColor);
    IPDrawGradientEllipse(ctx, CGRectMake(-19, -9, 35, 21),
                          lightYellow, yellow, darkYellow);
    CGContextRestoreGState(ctx);

    IPDrawCapsule(ctx, CGPointMake(-10, -6), 10, 3.0, 0.82, brown);
    IPDrawCapsule(ctx, CGPointMake(-15, -2.5), 9, 3.0, 0.82, brown);

    IPDrawCapsule(ctx, CGPointMake(8, -11), 23, 6.4, 0.55, yellow);
    IPDrawCapsule(ctx, CGPointMake(0.5, -15.5), 9, 6.4, 0.55, black);

    IPDrawGradientEllipse(ctx, CGRectMake(3, -14, 23, 21),
                          lightYellow, yellow, darkYellow);
    IPDrawGradientEllipse(ctx, CGRectMake(15, -5, 13, 10),
                          IPColor(1.0, 0.98, 0.72, 1.0),
                          IPColor(1.0, 0.88, 0.28, 1.0),
                          yellow);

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

    IPDrawCapsule(ctx, CGPointMake(7, 5), 11, 4.2, M_PI_2 - swing * 0.55, yellow);
    IPDrawCapsule(ctx, CGPointMake(12, 11), 14, 5.4, M_PI_2 + swing, yellow);
    IPDrawCapsule(ctx, CGPointMake(-9, 11), 14, 5.4, M_PI_2 - swing, yellow);
}

#pragma mark - 1 开心猪 / 生肖猪

static void IPDrawPigWithPalette(CGContextRef ctx, BOOL legPhase,
                                 UIColor *base, UIColor *dark, UIColor *snout, UIColor *ink) {
    CGFloat swing = legPhase ? 1.5 : -1.5;
    CGFloat bob = legPhase ? -0.7 : 0.7;
    CGContextTranslateCTM(ctx, 0, bob);

    IPDrawContactShadow(ctx);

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

    CGFloat legX[] = {-8.5, -3.5, 6.0, 11.0};
    for (int i = 0; i < 4; i++) {
        CGFloat phase = (i == 0 || i == 3) ? swing : -swing;
        UIBezierPath *leg = [UIBezierPath bezierPathWithRoundedRect:
            CGRectMake(legX[i] + phase - 1.9, 7.5, 3.8, 9.0) cornerRadius:1.9];
        [dark setFill];
        [leg fill];
    }

    UIBezierPath *body = [UIBezierPath bezierPathWithOvalInRect:
        CGRectMake(-14.5, -10.0, 27.0, 21.0)];
    [base setFill];
    [body fill];

    UIBezierPath *head = [UIBezierPath bezierPathWithOvalInRect:
        CGRectMake(1.0, -11.5, 19.5, 19.0)];
    [base setFill];
    [head fill];

    CGPoint earL[] = { CGPointMake(4.0, -9.0), CGPointMake(6.6, -16.4), CGPointMake(10.4, -9.4) };
    CGPoint earR[] = { CGPointMake(10.6, -9.6), CGPointMake(14.4, -15.6), CGPointMake(17.0, -8.0) };
    IPDrawPolygon(ctx, earL, 3, dark, IPColor(0.62, 0.26, 0.38, 0.5));
    IPDrawPolygon(ctx, earR, 3, dark, IPColor(0.62, 0.26, 0.38, 0.5));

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

    CGContextSetFillColorWithColor(ctx, ink.CGColor);
    CGContextFillEllipseInRect(ctx, CGRectMake(10.0, -7.0, 2.7, 2.9));
    CGContextSetFillColorWithColor(ctx, IPColor(1, 1, 1, 0.95).CGColor);
    CGContextFillEllipseInRect(ctx, CGRectMake(10.6, -6.6, 1.0, 1.1));

    CGContextSetFillColorWithColor(ctx, IPColor(1.0, 0.45, 0.55, 0.42).CGColor);
    CGContextFillEllipseInRect(ctx, CGRectMake(6.2, -0.6, 4.0, 2.6));
    CGContextSetStrokeColorWithColor(ctx, ink.CGColor);
    CGContextSetLineWidth(ctx, 0.9);
    CGContextBeginPath(ctx);
    CGContextAddArc(ctx, 13.4, 2.4, 2.6, 0.18 * M_PI, 0.82 * M_PI, 0);
    CGContextStrokePath(ctx);

    CGContextSetFillColorWithColor(ctx, IPColor(1, 1, 1, 0.38).CGColor);
    CGContextFillEllipseInRect(ctx, CGRectMake(4.0, -9.4, 6.0, 3.4));
}

static void IPDrawHappyPig(CGContextRef ctx, BOOL legPhase) {
    IPDrawPigWithPalette(ctx, legPhase,
                         IPColor(1.00, 0.63, 0.74, 1.0),
                         IPColor(0.87, 0.43, 0.57, 1.0),
                         IPColor(1.00, 0.74, 0.82, 1.0),
                         IPColor(0.32, 0.10, 0.18, 1.0));
}

#pragma mark - 3 小恐龙

static void IPDrawDino(CGContextRef ctx, BOOL legPhase) {
    UIColor *base = IPColor(0.36, 0.77, 0.45, 1.0);
    UIColor *light = IPColor(0.64, 0.90, 0.67, 1.0);
    UIColor *dark = IPColor(0.19, 0.54, 0.30, 1.0);
    UIColor *ink = IPColor(0.05, 0.19, 0.11, 1.0);
    UIColor *white = IPColor(1.0, 1.0, 1.0, 1.0);
    CGFloat swing = legPhase ? 1.4 : -1.4;
    CGFloat bob = legPhase ? -0.7 : 0.7;
    CGContextTranslateCTM(ctx, 0, bob);

    IPDrawContactShadow(ctx);

    IPStrokeQuadCurve(ctx, CGPointMake(-11.0, 1.5), CGPointMake(-18.0, 4.0),
                      CGPointMake(-19.5, -4.0), dark, 4.0);

    CGFloat legX[] = {-7.5, -2.5, 4.0, 9.0};
    IPDrawLegSet(ctx, dark, swing, legX, 4, 7.0, 9.2, 3.8);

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

    UIBezierPath *body = [UIBezierPath bezierPathWithOvalInRect:
        CGRectMake(-14.5, -9.5, 26.0, 20.0)];
    [base setFill];
    [body fill];

    UIBezierPath *belly = [UIBezierPath bezierPathWithOvalInRect:
        CGRectMake(-8.5, 0.5, 15.0, 9.0)];
    [light setFill];
    [belly fill];

    UIBezierPath *head = [UIBezierPath bezierPathWithOvalInRect:
        CGRectMake(3.5, -13.5, 17.5, 17.0)];
    [base setFill];
    [head fill];

    UIBezierPath *snout = [UIBezierPath bezierPathWithOvalInRect:
        CGRectMake(12.0, -5.5, 10.5, 8.0)];
    [base setFill];
    [snout fill];

    CGContextSetFillColorWithColor(ctx, ink.CGColor);
    CGContextFillEllipseInRect(ctx, CGRectMake(19.0, -3.2, 1.6, 1.4));
    CGContextSetStrokeColorWithColor(ctx, ink.CGColor);
    CGContextSetLineWidth(ctx, 0.8);
    CGContextBeginPath(ctx);
    CGContextMoveToPoint(ctx, 15.2, 1.4);
    CGContextAddLineToPoint(ctx, 20.4, 1.4);
    CGContextStrokePath(ctx);

    CGContextSetFillColorWithColor(ctx, white.CGColor);
    CGContextFillEllipseInRect(ctx, CGRectMake(12.2, -9.4, 5.4, 5.4));
    CGContextSetFillColorWithColor(ctx, ink.CGColor);
    CGContextFillEllipseInRect(ctx, CGRectMake(13.7, -8.1, 2.6, 2.6));
    CGContextSetFillColorWithColor(ctx, IPColor(1, 1, 1, 0.85).CGColor);
    CGContextFillEllipseInRect(ctx, CGRectMake(14.2, -7.6, 1.0, 1.0));

    IPDrawCapsule(ctx, CGPointMake(0.5, 3.6), 7.0, 3.2, -0.55, dark);
}

#pragma mark - 十二生肖

// 4 鼠
static void IPDrawZodiacMouse(CGContextRef ctx, BOOL legPhase) {
    UIColor *base = IPColor(0.74, 0.75, 0.79, 1.0);
    UIColor *light = IPColor(0.92, 0.92, 0.95, 1.0);
    UIColor *dark = IPColor(0.50, 0.51, 0.57, 1.0);
    UIColor *pink = IPColor(0.98, 0.70, 0.75, 1.0);
    UIColor *ink = IPColor(0.12, 0.12, 0.16, 1.0);
    CGFloat swing = legPhase ? 1.3 : -1.3;
    CGContextTranslateCTM(ctx, 0, legPhase ? -0.6 : 0.6);

    IPDrawContactShadow(ctx);
    // 细长尾巴
    IPStrokeQuadCurve(ctx, CGPointMake(-12, 4), CGPointMake(-22, 7), CGPointMake(-25, -4),
                      dark, 1.7);
    IPDrawFourLegs(ctx, dark, swing);

    IPFillEllipseRect(ctx, CGRectMake(-14, -8, 26, 19), base);
    IPFillEllipseRect(ctx, CGRectMake(-7, 1, 15, 9), light);

    // 两只大圆耳
    IPFillEllipseRect(ctx, CGRectMake(0, -17, 11, 11), base);
    IPStrokeEllipseRect(ctx, CGRectMake(0, -17, 11, 11), dark, 0.6);
    IPFillEllipseRect(ctx, CGRectMake(2.6, -14.4, 5.8, 5.8), pink);
    IPFillEllipseRect(ctx, CGRectMake(8, -18, 10, 10), base);
    IPStrokeEllipseRect(ctx, CGRectMake(8, -18, 10, 10), dark, 0.6);
    IPFillEllipseRect(ctx, CGRectMake(10.3, -15.7, 5.4, 5.4), pink);

    IPFillEllipseRect(ctx, CGRectMake(3, -11, 17, 15), base);
    // 尖吻
    IPDrawTri(ctx, CGPointMake(16, -4.5), CGPointMake(25, -3.0), CGPointMake(16, 1.5), light);
    IPFillEllipseRect(ctx, CGRectMake(23.0, -3.6, 2.2, 2.0), pink);
    IPDrawEyeDot(ctx, 12.5, -6.0, 1.7, ink);
    // 胡须
    IPStrokeSegment(ctx, CGPointMake(22, -1.4), CGPointMake(28, -3.6), ink, 0.5);
    IPStrokeSegment(ctx, CGPointMake(22, -0.4), CGPointMake(28.5, 0.2), ink, 0.5);
    IPStrokeSegment(ctx, CGPointMake(21.5, 0.6), CGPointMake(27, 3.4), ink, 0.5);
}

// 5 牛
static void IPDrawZodiacOx(CGContextRef ctx, BOOL legPhase) {
    UIColor *base = IPColor(0.62, 0.45, 0.33, 1.0);
    UIColor *light = IPColor(0.88, 0.76, 0.64, 1.0);
    UIColor *dark = IPColor(0.40, 0.27, 0.19, 1.0);
    UIColor *cream = IPColor(0.97, 0.94, 0.86, 1.0);
    UIColor *ink = IPColor(0.16, 0.10, 0.07, 1.0);
    CGFloat swing = legPhase ? 1.3 : -1.3;
    CGContextTranslateCTM(ctx, 0, legPhase ? -0.6 : 0.6);

    IPDrawContactShadow(ctx);
    // 细尾 + 尾梢
    IPStrokeQuadCurve(ctx, CGPointMake(-14, 0), CGPointMake(-22, 4), CGPointMake(-25, -2), dark, 1.9);
    IPFillEllipseRect(ctx, CGRectMake(-27, -5, 5, 5), dark);

    CGFloat legX[] = { -9.0, -3.5, 4.0, 10.0 };
    IPDrawLegSet(ctx, dark, swing, legX, 4, 7.0, 9.6, 4.6);

    IPFillEllipseRect(ctx, CGRectMake(-16, -9, 29, 21), base);
    IPFillEllipseRect(ctx, CGRectMake(-11, 0, 18, 11), light);

    // 牛角
    IPDrawHorn(ctx, CGPointMake(4, -11), 8.5, 4.2, -0.55, cream);
    IPDrawHorn(ctx, CGPointMake(13, -12), 9.0, 4.2, -0.30, cream);
    // 耳朵
    IPDrawCapsule(ctx, CGPointMake(1.5, -7.5), 6.5, 3.6, 0.15, dark);
    IPDrawCapsule(ctx, CGPointMake(17.0, -8.0), 6.5, 3.6, 0.35, dark);

    IPFillEllipseRect(ctx, CGRectMake(2, -11, 18, 16), base);
    // 额头白斑
    IPFillEllipseRect(ctx, CGRectMake(7.5, -10.5, 5.0, 7.5), cream);
    // 大口鼻
    IPFillEllipseRect(ctx, CGRectMake(13, -3, 13, 10), light);
    IPFillEllipseRect(ctx, CGRectMake(15.6, 0.4, 2.0, 2.6), dark);
    IPFillEllipseRect(ctx, CGRectMake(19.8, 0.4, 2.0, 2.6), dark);
    IPDrawEyeDot(ctx, 9.5, -6.2, 1.6, ink);
    IPStrokeSegment(ctx, CGPointMake(18, 4.6), CGPointMake(23, 4.6), ink, 0.7);
}

// 6 虎
static void IPDrawZodiacTiger(CGContextRef ctx, BOOL legPhase) {
    UIColor *base = IPColor(1.00, 0.62, 0.20, 1.0);
    UIColor *deep = IPColor(0.92, 0.46, 0.11, 1.0);
    UIColor *cream = IPColor(1.00, 0.96, 0.88, 1.0);
    UIColor *amber = IPColor(0.99, 0.79, 0.20, 1.0);
    UIColor *ink = IPColor(0.10, 0.06, 0.03, 1.0);
    CGFloat swing = legPhase ? 1.1 : -1.1;
    CGContextTranslateCTM(ctx, 0, legPhase ? -0.6 : 0.6);

    IPDrawContactShadow(ctx);

    // 尾巴：粗、上翘、黑环、白梢
    CGContextSaveGState(ctx);
    CGContextSetStrokeColorWithColor(ctx, deep.CGColor);
    CGContextSetLineWidth(ctx, 3.8);
    CGContextSetLineCap(ctx, kCGLineCapRound);
    CGContextBeginPath(ctx);
    CGContextMoveToPoint(ctx, -13.0, 1.5);
    CGContextAddQuadCurveToPoint(ctx, -21.5, -1.0, -22.0, -9.5);
    CGContextStrokePath(ctx);
    CGContextRestoreGState(ctx);
    IPStrokeSegment(ctx, CGPointMake(-15.6, -1.2), CGPointMake(-17.6, 0.4), ink, 2.4);
    IPStrokeSegment(ctx, CGPointMake(-19.2, -4.6), CGPointMake(-21.0, -3.2), ink, 2.4);
    IPFillEllipseRect(ctx, CGRectMake(-25.0, -12.8, 5.4, 5.4), cream);

    // 四条腿，深浅相间，爪子是白的
    IPFillRoundRect(ctx, CGRectMake(-12.2 + swing, 4.0, 5.2, 11.0), 2.6, deep);
    IPFillRoundRect(ctx, CGRectMake(-6.6 - swing, 4.0, 5.0, 11.0), 2.5, base);
    IPFillRoundRect(ctx, CGRectMake(2.4 + swing, 4.0, 4.8, 11.0), 2.4, deep);
    IPFillRoundRect(ctx, CGRectMake(8.0 - swing, 4.0, 4.8, 11.0), 2.4, base);
    IPFillEllipseRect(ctx, CGRectMake(-12.2 + swing, 12.4, 5.2, 4.2), cream);
    IPFillEllipseRect(ctx, CGRectMake(-6.6 - swing, 12.4, 5.0, 4.2), cream);
    IPFillEllipseRect(ctx, CGRectMake(2.4 + swing, 12.4, 4.8, 4.2), cream);
    IPFillEllipseRect(ctx, CGRectMake(8.0 - swing, 12.4, 4.8, 4.2), cream);

    // 身子 + 后臀 + 白肚皮
    IPFillEllipseRect(ctx, CGRectMake(-17.0, -10.5, 31.0, 22.0), base);
    IPFillEllipseRect(ctx, CGRectMake(-16.0, -4.0, 16.0, 15.0), deep);
    IPFillEllipseRect(ctx, CGRectMake(-8.5, 2.2, 16.0, 8.5), cream);

    // 身上虎纹
    IPStrokeSegment(ctx, CGPointMake(-13.0, -9.4), CGPointMake(-14.4, -2.2), ink, 2.2);
    IPStrokeSegment(ctx, CGPointMake(-8.0, -10.2), CGPointMake(-9.6, -3.2), ink, 2.2);
    IPStrokeSegment(ctx, CGPointMake(-3.0, -10.0), CGPointMake(-4.6, -3.6), ink, 2.2);
    IPStrokeSegment(ctx, CGPointMake(1.6, -9.0), CGPointMake(0.2, -3.8), ink, 2.0);

    // 两只圆耳
    IPFillEllipseRect(ctx, CGRectMake(1.4, -20.4, 10.0, 10.0), base);
    IPFillEllipseRect(ctx, CGRectMake(3.6, -18.2, 5.6, 5.6), ink);
    IPFillEllipseRect(ctx, CGRectMake(11.0, -21.0, 9.6, 9.6), base);
    IPFillEllipseRect(ctx, CGRectMake(13.0, -18.9, 5.2, 5.2), ink);

    // 头 + 白脸颊 + 白吻部
    IPFillEllipseRect(ctx, CGRectMake(2.6, -15.0, 21.0, 20.0), base);
    IPFillEllipseRect(ctx, CGRectMake(5.6, -3.4, 17.0, 11.0), cream);
    IPFillEllipseRect(ctx, CGRectMake(13.6, -6.8, 13.0, 10.2), cream);

    // 眼睛：白底 + 琥珀虹膜 + 黑瞳 + 高光
    IPFillEllipseRect(ctx, CGRectMake(8.4, -13.0, 7.6, 6.4), cream);
    IPFillEllipseRect(ctx, CGRectMake(9.6, -12.2, 5.2, 5.2), amber);
    IPFillEllipseRect(ctx, CGRectMake(10.5, -11.3, 2.7, 3.1), ink);
    IPFillEllipseRect(ctx, CGRectMake(11.2, -10.7, 1.1, 1.1), IPColor(1, 1, 1, 0.92));

    // 额头「王」+ 眉线
    IPStrokeSegment(ctx, CGPointMake(7.0, -17.4), CGPointMake(13.0, -17.4), ink, 1.3);
    IPStrokeSegment(ctx, CGPointMake(7.4, -15.2), CGPointMake(12.6, -15.2), ink, 1.3);
    IPStrokeSegment(ctx, CGPointMake(10.0, -18.6), CGPointMake(10.0, -14.4), ink, 1.3);

    // 鼻子 + 嘴 + 胡须
    IPDrawTri(ctx, CGPointMake(21.4, -4.8), CGPointMake(26.2, -3.8), CGPointMake(24.2, -0.6), ink);
    IPStrokeSegment(ctx, CGPointMake(23.2, -0.4), CGPointMake(23.2, 1.6), ink, 0.8);
    IPStrokeQuadCurve(ctx, CGPointMake(23.2, 1.4), CGPointMake(20.6, 3.2), CGPointMake(18.4, 1.2), ink, 0.8);
    IPStrokeSegment(ctx, CGPointMake(25.0, -2.8), CGPointMake(30.0, -4.6), ink, 0.6);
    IPStrokeSegment(ctx, CGPointMake(25.2, -1.4), CGPointMake(30.4, 0.0), ink, 0.6);

    // 腮边小虎纹
    IPStrokeSegment(ctx, CGPointMake(4.4, -6.6), CGPointMake(7.8, -5.8), ink, 1.3);
    IPStrokeSegment(ctx, CGPointMake(4.0, -3.4), CGPointMake(7.4, -2.8), ink, 1.3);
}

// 7 兔
static void IPDrawZodiacRabbit(CGContextRef ctx, BOOL legPhase) {
    UIColor *base = IPColor(0.98, 0.97, 0.98, 1.0);
    UIColor *shade = IPColor(0.87, 0.85, 0.89, 1.0);
    UIColor *pink = IPColor(1.00, 0.72, 0.80, 1.0);
    UIColor *ink = IPColor(0.15, 0.12, 0.15, 1.0);
    CGFloat swing = legPhase ? 1.4 : -1.4;
    CGContextTranslateCTM(ctx, 0, legPhase ? -0.7 : 0.7);

    IPDrawContactShadow(ctx);
    IPFillEllipseRect(ctx, CGRectMake(-19, -2, 8, 8), base);   // 圆球尾
    {
        CGFloat xs[4] = { -8.0, -2.5, 4.0, 9.5 };
        IPDrawLegSet(ctx, shade, swing, xs, 4, 7.0, 9.2, 3.8);
    }

    IPFillEllipseRect(ctx, CGRectMake(-13, -8, 25, 19), base);
    IPFillEllipseRect(ctx, CGRectMake(-6, 1, 14, 9), IPColor(1, 1, 1, 0.9));

    // 长耳朵
    IPDrawCapsule(ctx, CGPointMake(6, -13), 18.0, 5.4, -1.22, base);
    IPDrawCapsule(ctx, CGPointMake(6, -13), 13.0, 2.4, -1.22, pink);
    IPDrawCapsule(ctx, CGPointMake(12, -14), 17.0, 4.8, -1.02, base);
    IPDrawCapsule(ctx, CGPointMake(12, -14), 12.0, 2.0, -1.02, pink);

    IPFillEllipseRect(ctx, CGRectMake(4, -12, 16, 15), base);
    IPDrawEyeDot(ctx, 13.0, -6.0, 1.7, ink);
    IPDrawTri(ctx, CGPointMake(18.4, -3.0), CGPointMake(21.6, -3.0), CGPointMake(20.0, -0.8), pink);
    IPStrokeQuadCurve(ctx, CGPointMake(19.6, -0.4), CGPointMake(17.0, 2.2), CGPointMake(14.6, 0.6), ink, 0.7);
    IPFillEllipseRect(ctx, CGRectMake(6.5, -0.4, 4.2, 2.4), IPColor(1.0, 0.72, 0.80, 0.5));
    IPStrokeSegment(ctx, CGPointMake(20, -1.6), CGPointMake(25, -3.4), ink, 0.5);
    IPStrokeSegment(ctx, CGPointMake(20, -1.2), CGPointMake(25.4, -0.4), ink, 0.5);
}

// 8 龙
static void IPDrawZodiacDragon(CGContextRef ctx, BOOL legPhase) {
    UIColor *base = IPColor(0.30, 0.68, 0.46, 1.0);
    UIColor *light = IPColor(0.66, 0.89, 0.66, 1.0);
    UIColor *dark = IPColor(0.10, 0.36, 0.24, 1.0);
    UIColor *gold = IPColor(0.96, 0.78, 0.30, 1.0);
    UIColor *goldDeep = IPColor(0.84, 0.60, 0.16, 1.0);
    UIColor *red = IPColor(0.86, 0.20, 0.20, 1.0);
    UIColor *ink = IPColor(0.05, 0.15, 0.09, 1.0);
    CGContextTranslateCTM(ctx, 0, legPhase ? -0.6 : 0.6);

    IPDrawContactShadow(ctx);

    // 蛇形身体：先用深色粗线打底，再压一条亮绿主线
    CGContextSaveGState(ctx);
    CGContextSetLineCap(ctx, kCGLineCapRound);
    CGContextSetStrokeColorWithColor(ctx, dark.CGColor);
    CGContextSetLineWidth(ctx, 11.0);
    CGContextBeginPath(ctx);
    CGContextMoveToPoint(ctx, -19.5, 8.0);
    CGContextAddQuadCurveToPoint(ctx, -8.0, 13.0, -3.0, 1.5);
    CGContextAddQuadCurveToPoint(ctx, 1.5, -9.0, 9.5, -10.0);
    CGContextStrokePath(ctx);

    CGContextSetStrokeColorWithColor(ctx, base.CGColor);
    CGContextSetLineWidth(ctx, 8.4);
    CGContextBeginPath(ctx);
    CGContextMoveToPoint(ctx, -19.5, 8.0);
    CGContextAddQuadCurveToPoint(ctx, -8.0, 13.0, -3.0, 1.5);
    CGContextAddQuadCurveToPoint(ctx, 1.5, -9.0, 9.5, -10.0);
    CGContextStrokePath(ctx);
    CGContextRestoreGState(ctx);

    // 尾鳍
    IPDrawTri(ctx, CGPointMake(-20.0, 4.0), CGPointMake(-26.5, 2.0), CGPointMake(-21.0, 12.0), gold);

    // 背上一排金鳍
    IPDrawTri(ctx, CGPointMake(-14.0, 4.2), CGPointMake(-13.0, -2.6), CGPointMake(-11.4, 5.0), gold);
    IPDrawTri(ctx, CGPointMake(-9.0, 5.0), CGPointMake(-7.6, -1.4), CGPointMake(-6.2, 4.6), gold);
    IPDrawTri(ctx, CGPointMake(-3.6, 1.0), CGPointMake(-2.0, -4.6), CGPointMake(-0.6, 0.2), gold);
    IPDrawTri(ctx, CGPointMake(1.0, -4.6), CGPointMake(2.8, -9.8), CGPointMake(4.2, -4.6), gold);

    // 肚皮金鳞
    IPFillEllipseRect(ctx, CGRectMake(-14.5, 7.0, 6.0, 3.4), gold);
    IPFillEllipseRect(ctx, CGRectMake(-9.0, 8.0, 6.0, 3.4), gold);
    IPFillEllipseRect(ctx, CGRectMake(-3.6, 4.4, 5.4, 3.2), gold);
    IPFillEllipseRect(ctx, CGRectMake(1.4, -1.4, 5.0, 3.0), gold);

    // 四条短爪，末端金色爪尖
    IPDrawCapsule(ctx, CGPointMake(-13.0, 9.0), 8.0, 3.4, 1.30, dark);
    IPDrawCapsule(ctx, CGPointMake(-8.4, 9.6), 8.0, 3.2, 1.20, base);
    IPDrawCapsule(ctx, CGPointMake(0.6, 3.0), 7.0, 3.0, 1.10, dark);
    IPDrawCapsule(ctx, CGPointMake(5.4, 1.0), 7.0, 3.0, 1.00, base);
    IPFillEllipseRect(ctx, CGRectMake(-15.4, 12.4, 3.4, 2.6), gold);
    IPFillEllipseRect(ctx, CGRectMake(-9.6, 13.0, 3.2, 2.4), gold);
    IPFillEllipseRect(ctx, CGRectMake(-0.6, 6.2, 3.0, 2.4), gold);
    IPFillEllipseRect(ctx, CGRectMake(5.0, 4.2, 3.0, 2.4), gold);

    // 红鬃
    IPDrawTri(ctx, CGPointMake(2.0, -9.0), CGPointMake(-2.6, -13.0), CGPointMake(4.6, -12.0), red);
    IPDrawTri(ctx, CGPointMake(4.6, -11.0), CGPointMake(1.0, -17.0), CGPointMake(8.0, -14.4), red);

    // 头
    IPFillEllipseRect(ctx, CGRectMake(7.0, -15.5, 18.0, 15.0), base);
    // 长吻
    IPFillRoundRect(ctx, CGRectMake(16.0, -10.0, 12.0, 8.0), 3.4, base);
    IPFillRoundRect(ctx, CGRectMake(18.0, -8.6, 9.0, 4.0), 2.0, light);
    IPFillEllipseRect(ctx, CGRectMake(25.4, -9.4, 2.2, 2.0), ink);
    // 牙齿
    IPDrawTri(ctx, CGPointMake(21.0, -2.2), CGPointMake(22.6, -2.2), CGPointMake(21.8, 0.4),
              IPColor(1, 1, 1, 0.95));
    IPDrawTri(ctx, CGPointMake(24.0, -2.2), CGPointMake(25.6, -2.2), CGPointMake(24.8, 0.2),
              IPColor(1, 1, 1, 0.95));

    // 龙角（分叉鹿角）
    IPDrawHorn(ctx, CGPointMake(11.5, -14.5), 9.0, 3.0, -1.30, gold);
    IPDrawHorn(ctx, CGPointMake(10.2, -20.0), 4.6, 2.2, -0.60, goldDeep);
    IPDrawHorn(ctx, CGPointMake(16.0, -15.0), 8.0, 2.8, -1.45, gold);
    IPDrawHorn(ctx, CGPointMake(15.4, -20.0), 4.0, 2.0, -0.85, goldDeep);

    // 龙须：从吻部一路飘到身后
    IPStrokeQuadCurve(ctx, CGPointMake(25.0, -6.2), CGPointMake(16.0, 1.0), CGPointMake(0.0, 2.0), gold, 0.9);
    IPStrokeQuadCurve(ctx, CGPointMake(24.0, -4.4), CGPointMake(14.0, 5.0), CGPointMake(-1.0, 5.6), goldDeep, 0.8);

    // 眼：金眶红瞳
    IPFillEllipseRect(ctx, CGRectMake(13.6, -12.6, 7.0, 6.2), gold);
    IPFillEllipseRect(ctx, CGRectMake(15.2, -11.6, 4.2, 4.2), red);
    IPFillEllipseRect(ctx, CGRectMake(16.0, -10.8, 2.0, 2.4), ink);
    IPFillEllipseRect(ctx, CGRectMake(16.6, -10.4, 0.9, 0.9), IPColor(1, 1, 1, 0.9));
}

// 9 蛇
static void IPDrawZodiacSnake(CGContextRef ctx, BOOL legPhase) {
    UIColor *base = IPColor(0.38, 0.72, 0.46, 1.0);
    UIColor *light = IPColor(0.70, 0.90, 0.70, 1.0);
    UIColor *dark = IPColor(0.16, 0.44, 0.24, 1.0);
    UIColor *ink = IPColor(0.05, 0.15, 0.08, 1.0);
    UIColor *red = IPColor(0.92, 0.22, 0.24, 1.0);
    CGContextTranslateCTM(ctx, 0, legPhase ? -0.5 : 0.5);

    IPDrawContactShadow(ctx);
    // 身体：S 形盘着，粗描边 + 浅色肚皮线
    CGContextSaveGState(ctx);
    CGContextSetLineCap(ctx, kCGLineCapRound);
    CGContextSetStrokeColorWithColor(ctx, dark.CGColor);
    CGContextSetLineWidth(ctx, 8.0);
    CGContextBeginPath(ctx);
    CGContextMoveToPoint(ctx, -20.0, 7.0);
    CGContextAddQuadCurveToPoint(ctx, -6.0, 12.0, -1.0, 2.0);
    CGContextAddQuadCurveToPoint(ctx, 4.0, -7.0, 12.0, -7.5);
    CGContextStrokePath(ctx);

    CGContextSetStrokeColorWithColor(ctx, base.CGColor);
    CGContextSetLineWidth(ctx, 5.6);
    CGContextBeginPath(ctx);
    CGContextMoveToPoint(ctx, -20.0, 7.0);
    CGContextAddQuadCurveToPoint(ctx, -6.0, 12.0, -1.0, 2.0);
    CGContextAddQuadCurveToPoint(ctx, 4.0, -7.0, 12.0, -7.5);
    CGContextStrokePath(ctx);

    CGContextSetStrokeColorWithColor(ctx, light.CGColor);
    CGContextSetLineWidth(ctx, 1.4);
    CGContextBeginPath(ctx);
    CGContextMoveToPoint(ctx, -19.0, 8.2);
    CGContextAddQuadCurveToPoint(ctx, -6.0, 13.2, -1.0, 3.0);
    CGContextAddQuadCurveToPoint(ctx, 4.0, -5.8, 11.0, -6.4);
    CGContextStrokePath(ctx);
    CGContextRestoreGState(ctx);

    // 背上的小斑
    IPFillEllipseRect(ctx, CGRectMake(-11, 3.0, 3.4, 2.6), dark);
    IPFillEllipseRect(ctx, CGRectMake(-5, 0.6, 3.0, 2.4), dark);
    IPFillEllipseRect(ctx, CGRectMake(2.6, -4.2, 3.0, 2.4), dark);

    // 头
    IPFillEllipseRect(ctx, CGRectMake(9.0, -12.0, 14.0, 11.0), base);
    IPDrawEyeDot(ctx, 16.6, -8.4, 1.7, ink);
    IPFillEllipseRect(ctx, CGRectMake(21.4, -6.6, 1.6, 1.4), ink);
    // 分叉信子
    IPStrokeSegment(ctx, CGPointMake(22.6, -5.8), CGPointMake(27.0, -6.6), red, 0.9);
    IPStrokeSegment(ctx, CGPointMake(22.6, -5.8), CGPointMake(26.8, -4.2), red, 0.9);
}

// 10 马
static void IPDrawZodiacHorse(CGContextRef ctx, BOOL legPhase) {
    UIColor *base = IPColor(0.68, 0.46, 0.29, 1.0);
    UIColor *light = IPColor(0.91, 0.78, 0.62, 1.0);
    UIColor *dark = IPColor(0.40, 0.25, 0.14, 1.0);
    UIColor *mane = IPColor(0.26, 0.17, 0.10, 1.0);
    UIColor *ink = IPColor(0.11, 0.07, 0.04, 1.0);
    CGFloat swing = legPhase ? 1.5 : -1.5;
    CGContextTranslateCTM(ctx, 0, legPhase ? -0.7 : 0.7);

    IPDrawContactShadow(ctx);
    // 尾
    IPStrokeQuadCurve(ctx, CGPointMake(-14, -1), CGPointMake(-22, 2), CGPointMake(-26, 8), mane, 3.2);
    IPStrokeQuadCurve(ctx, CGPointMake(-14, -1), CGPointMake(-21, -2), CGPointMake(-25, 3), mane, 2.0);

    CGFloat legX[] = { -10.0, -4.0, 4.5, 10.5 };
    IPDrawLegSet(ctx, base, swing, legX, 4, 6.0, 10.0, 4.0);
    // 蹄
    for (int i = 0; i < 4; i++) {
        CGFloat phase = (i == 0 || i == 3) ? swing : -swing;
        IPFillRoundRect(ctx, CGRectMake(legX[i] + phase - 2.2, 13.6, 4.4, 3.4), 1.4, dark);
    }

    IPFillEllipseRect(ctx, CGRectMake(-16, -8, 29, 19), base);
    // 脖子
    IPDrawCapsule(ctx, CGPointMake(4, -6), 16.0, 9.0, -1.02, base);
    // 鬃毛
    IPDrawCapsule(ctx, CGPointMake(1, -7.5), 12.0, 5.0, -1.02, mane);
    IPDrawCapsule(ctx, CGPointMake(6.5, -10.5), 9.0, 3.6, -1.02, mane);

    // 头 + 长脸
    IPFillEllipseRect(ctx, CGRectMake(8, -15.5, 12.5, 11.5), base);
    IPDrawCapsule(ctx, CGPointMake(17.5, -9.0), 11.0, 6.6, 0.22, light);
    IPFillEllipseRect(ctx, CGRectMake(20.0, -10.0, 5.0, 4.6), light);
    // 耳
    IPDrawTri(ctx, CGPointMake(9.4, -15.0), CGPointMake(10.6, -19.4), CGPointMake(13.2, -15.6), base);
    IPDrawEyeDot(ctx, 13.6, -11.4, 1.6, ink);
    IPFillEllipseRect(ctx, CGRectMake(23.2, -8.2, 1.8, 1.6), ink);
    IPStrokeSegment(ctx, CGPointMake(20.5, -5.0), CGPointMake(24.5, -5.4), ink, 0.7);
}

// 11 羊
static void IPDrawZodiacSheep(CGContextRef ctx, BOOL legPhase) {
    UIColor *wool = IPColor(0.98, 0.97, 0.95, 1.0);
    UIColor *woolShade = IPColor(0.88, 0.87, 0.89, 1.0);
    UIColor *face = IPColor(0.93, 0.86, 0.83, 1.0);
    UIColor *horn = IPColor(0.74, 0.66, 0.58, 1.0);
    UIColor *ink = IPColor(0.16, 0.13, 0.12, 1.0);
    CGFloat swing = legPhase ? 1.4 : -1.4;
    CGContextTranslateCTM(ctx, 0, legPhase ? -0.6 : 0.6);

    IPDrawContactShadow(ctx);
    CGFloat xs[4] = { -8.0, -2.5, 4.0, 9.5 };
    IPDrawLegSet(ctx, woolShade, swing, xs, 4, 7.0, 9.0, 3.4);
    // 小尾巴
    IPFillEllipseRect(ctx, CGRectMake(-19, -1, 8, 8), wool);

    // 羊毛：一小团一小团
    IPFillEllipseRect(ctx, CGRectMake(-15, -8, 20, 18), wool);
    IPFillEllipseRect(ctx, CGRectMake(-9, -12, 20, 18), wool);
    IPFillEllipseRect(ctx, CGRectMake(-3, -7, 18, 16), wool);
    IPFillEllipseRect(ctx, CGRectMake(-11, 1, 18, 12), wool);
    // 毛的暗面
    IPStrokeEllipseRect(ctx, CGRectMake(-11, 1, 18, 12), woolShade, 0.8);

    // 角：两段弧卷
    CGContextSaveGState(ctx);
    CGContextSetStrokeColorWithColor(ctx, horn.CGColor);
    CGContextSetLineWidth(ctx, 2.6);
    CGContextSetLineCap(ctx, kCGLineCapRound);
    CGContextBeginPath(ctx);
    CGContextAddArc(ctx, 7.0, -9.5, 5.2, M_PI * 0.85, M_PI * 1.95, 0);
    CGContextStrokePath(ctx);
    CGContextBeginPath(ctx);
    CGContextAddArc(ctx, 13.0, -10.2, 4.6, M_PI * 0.75, M_PI * 1.85, 0);
    CGContextStrokePath(ctx);
    CGContextRestoreGState(ctx);

    // 脸
    IPFillEllipseRect(ctx, CGRectMake(7, -12, 14, 15), face);
    // 耳朵
    IPDrawCapsule(ctx, CGPointMake(6.5, -6.0), 6.0, 3.4, 0.30, face);
    IPDrawCapsule(ctx, CGPointMake(17.5, -6.6), 6.0, 3.4, 0.10, face);
    // 额头一小撮毛
    IPFillEllipseRect(ctx, CGRectMake(8.0, -13.5, 7.0, 5.0), wool);
    IPDrawEyeDot(ctx, 13.6, -7.4, 1.5, ink);
    IPFillEllipseRect(ctx, CGRectMake(17.4, -4.4, 3.4, 2.6), ink);
    IPStrokeSegment(ctx, CGPointMake(15.5, -1.2), CGPointMake(19.0, -1.2), ink, 0.7);
}

// 12 猴
static void IPDrawZodiacMonkey(CGContextRef ctx, BOOL legPhase) {
    UIColor *base = IPColor(0.64, 0.47, 0.33, 1.0);
    UIColor *light = IPColor(0.96, 0.86, 0.73, 1.0);
    UIColor *dark = IPColor(0.44, 0.30, 0.20, 1.0);
    UIColor *ink = IPColor(0.14, 0.09, 0.06, 1.0);
    CGFloat swing = legPhase ? 1.5 : -1.5;
    CGContextTranslateCTM(ctx, 0, legPhase ? -0.7 : 0.7);

    IPDrawContactShadow(ctx);
    // 长尾巴带卷
    IPStrokeQuadCurve(ctx, CGPointMake(-13, 2), CGPointMake(-22, -3), CGPointMake(-21, -10), dark, 2.4);
    CGContextSaveGState(ctx);
    CGContextSetStrokeColorWithColor(ctx, dark.CGColor);
    CGContextSetLineWidth(ctx, 2.2);
    CGContextSetLineCap(ctx, kCGLineCapRound);
    CGContextBeginPath(ctx);
    CGContextAddArc(ctx, -18.6, -12.4, 3.2, -M_PI * 0.2, M_PI * 1.3, 0);
    CGContextStrokePath(ctx);
    CGContextRestoreGState(ctx);

    IPDrawFourLegs(ctx, dark, swing);

    IPFillEllipseRect(ctx, CGRectMake(-14, -8, 26, 19), base);
    IPFillEllipseRect(ctx, CGRectMake(-7, 1, 15, 9), light);

    // 耳朵（两侧圆）
    IPFillEllipseRect(ctx, CGRectMake(0.5, -9.5, 6.4, 6.4), base);
    IPFillEllipseRect(ctx, CGRectMake(2.0, -8.2, 3.4, 3.4), light);
    IPFillEllipseRect(ctx, CGRectMake(15.0, -10.0, 6.4, 6.4), base);
    IPFillEllipseRect(ctx, CGRectMake(16.4, -8.6, 3.4, 3.4), light);

    // 头 + 浅色脸盘
    IPFillEllipseRect(ctx, CGRectMake(3, -12.5, 17, 16), base);
    IPFillEllipseRect(ctx, CGRectMake(6.5, -10.0, 14.0, 13.0), light);
    // 头顶一撮
    IPDrawCapsule(ctx, CGPointMake(10.5, -13.6), 5.0, 3.0, -0.3, dark);

    IPDrawEyeDot(ctx, 10.6, -6.6, 1.5, ink);
    IPDrawEyeDot(ctx, 16.4, -6.6, 1.5, ink);
    IPFillEllipseRect(ctx, CGRectMake(12.6, -2.6, 1.6, 1.4), ink);
    IPFillEllipseRect(ctx, CGRectMake(15.6, -2.6, 1.6, 1.4), ink);
    IPStrokeQuadCurve(ctx, CGPointMake(12.4, 1.0), CGPointMake(14.8, 3.0), CGPointMake(17.2, 0.9), ink, 0.8);
    // 长手臂
    IPDrawCapsule(ctx, CGPointMake(6, 4), 12.0, 3.6, 0.45, base);
    IPDrawCapsule(ctx, CGPointMake(-6, 4), 11.0, 3.4, -0.55, base);
}

// 13 鸡
static void IPDrawZodiacRooster(CGContextRef ctx, BOOL legPhase) {
    UIColor *base = IPColor(1.00, 0.74, 0.28, 1.0);
    UIColor *light = IPColor(1.00, 0.91, 0.62, 1.0);
    UIColor *dark = IPColor(0.85, 0.52, 0.10, 1.0);
    UIColor *red = IPColor(0.90, 0.16, 0.14, 1.0);
    UIColor *beak = IPColor(1.00, 0.72, 0.12, 1.0);
    UIColor *teal = IPColor(0.20, 0.58, 0.62, 1.0);
    UIColor *ink = IPColor(0.14, 0.08, 0.04, 1.0);
    CGFloat swing = legPhase ? 1.6 : -1.6;
    CGContextTranslateCTM(ctx, 0, legPhase ? -0.7 : 0.7);

    IPDrawContactShadow(ctx);
    // 尾羽
    IPDrawCapsule(ctx, CGPointMake(-17, -6), 18.0, 4.4, -0.85, red);
    IPDrawCapsule(ctx, CGPointMake(-18, -3), 20.0, 4.0, -0.35, teal);
    IPDrawCapsule(ctx, CGPointMake(-17, 0.5), 16.0, 3.4, 0.15, dark);

    // 细腿
    IPStrokeSegment(ctx, CGPointMake(2, 8), CGPointMake(2 + swing, 16.5), dark, 1.8);
    IPStrokeSegment(ctx, CGPointMake(8, 8), CGPointMake(8 - swing, 16.5), dark, 1.8);
    IPStrokeSegment(ctx, CGPointMake(2 + swing, 16.5), CGPointMake(5 + swing, 16.5), dark, 1.6);
    IPStrokeSegment(ctx, CGPointMake(8 - swing, 16.5), CGPointMake(11 - swing, 16.5), dark, 1.6);

    IPFillEllipseRect(ctx, CGRectMake(-14, -8, 27, 19), base);
    IPFillEllipseRect(ctx, CGRectMake(-9, -3, 14, 10), light);   // 翅膀

    // 头 + 冠
    IPFillEllipseRect(ctx, CGRectMake(6, -15, 14, 13), base);
    IPFillEllipseRect(ctx, CGRectMake(7.4, -19.6, 4.4, 4.6), red);
    IPFillEllipseRect(ctx, CGRectMake(11.2, -19.0, 4.4, 4.4), red);
    IPFillEllipseRect(ctx, CGRectMake(14.6, -17.4, 3.6, 3.6), red);
    // 喙
    IPDrawTri(ctx, CGPointMake(18.6, -9.6), CGPointMake(24.6, -7.6), CGPointMake(18.6, -6.0), beak);
    // 肉髯
    IPFillEllipseRect(ctx, CGRectMake(18.0, -5.4, 3.4, 4.4), red);
    IPDrawEyeDot(ctx, 15.4, -10.4, 1.4, ink);
}

// 14 狗
static void IPDrawZodiacDog(CGContextRef ctx, BOOL legPhase) {
    UIColor *base = IPColor(0.86, 0.66, 0.42, 1.0);
    UIColor *light = IPColor(0.98, 0.92, 0.82, 1.0);
    UIColor *dark = IPColor(0.58, 0.40, 0.22, 1.0);
    UIColor *collar = IPColor(0.26, 0.56, 0.92, 1.0);
    UIColor *tag = IPColor(0.99, 0.84, 0.30, 1.0);
    UIColor *ink = IPColor(0.12, 0.08, 0.05, 1.0);
    UIColor *pink = IPColor(1.00, 0.58, 0.62, 1.0);
    CGFloat swing = legPhase ? 1.6 : -1.6;
    CGContextTranslateCTM(ctx, 0, legPhase ? -0.7 : 0.7);

    IPDrawContactShadow(ctx);

    // 尾巴：上翘、末端一团白
    CGContextSaveGState(ctx);
    CGContextSetStrokeColorWithColor(ctx, dark.CGColor);
    CGContextSetLineWidth(ctx, 3.6);
    CGContextSetLineCap(ctx, kCGLineCapRound);
    CGContextBeginPath(ctx);
    CGContextMoveToPoint(ctx, -12.5, -1.0);
    CGContextAddQuadCurveToPoint(ctx, -20.5, -5.5, -19.5, -12.5);
    CGContextStrokePath(ctx);
    CGContextRestoreGState(ctx);
    IPFillEllipseRect(ctx, CGRectMake(-22.4, -16.4, 6.4, 6.4), light);

    // 四条腿，爪子是白的
    IPFillRoundRect(ctx, CGRectMake(-11.6 + swing, 4.0, 5.2, 11.0), 2.6, dark);
    IPFillRoundRect(ctx, CGRectMake(-6.0 - swing, 4.0, 5.0, 11.0), 2.5, base);
    IPFillRoundRect(ctx, CGRectMake(2.6 + swing, 4.0, 4.8, 11.0), 2.4, dark);
    IPFillRoundRect(ctx, CGRectMake(8.2 - swing, 4.0, 4.8, 11.0), 2.4, base);
    IPFillEllipseRect(ctx, CGRectMake(-11.6 + swing, 12.4, 5.2, 4.2), light);
    IPFillEllipseRect(ctx, CGRectMake(-6.0 - swing, 12.4, 5.0, 4.2), light);
    IPFillEllipseRect(ctx, CGRectMake(2.6 + swing, 12.4, 4.8, 4.2), light);
    IPFillEllipseRect(ctx, CGRectMake(8.2 - swing, 12.4, 4.8, 4.2), light);

    // 身子 + 白胸脯
    IPFillEllipseRect(ctx, CGRectMake(-16.0, -10.0, 29.0, 21.0), base);
    IPFillEllipseRect(ctx, CGRectMake(1.0, -2.0, 14.0, 14.0), light);

    // 项圈 + 铃铛牌
    IPDrawCapsule(ctx, CGPointMake(4.0, 0.0), 12.5, 3.4, 1.34, collar);
    IPFillEllipseRect(ctx, CGRectMake(4.4, 3.4, 4.4, 4.4), tag);

    // 头
    IPFillEllipseRect(ctx, CGRectMake(2.0, -14.5, 19.0, 18.0), base);
    // 大垂耳（贴在头后侧，一眼看出是狗）
    IPDrawCapsule(ctx, CGPointMake(5.0, -7.5), 14.0, 6.2, 1.24, dark);
    // 白吻部
    IPFillEllipseRect(ctx, CGRectMake(12.6, -6.0, 13.0, 10.0), light);
    // 黑鼻子 + 高光
    IPFillRoundRect(ctx, CGRectMake(20.6, -5.0, 5.4, 4.2), 2.1, ink);
    IPFillEllipseRect(ctx, CGRectMake(21.6, -4.4, 1.6, 1.3), IPColor(1, 1, 1, 0.75));
    // 嘴 + 伸出的小舌头
    IPStrokeSegment(ctx, CGPointMake(21.6, 0.2), CGPointMake(25.6, 0.2), ink, 0.8);
    IPFillRoundRect(ctx, CGRectMake(22.4, 0.8, 3.8, 4.6), 1.9, pink);

    // 眼睛 + 眉点
    IPDrawEyeDot(ctx, 10.4, -8.6, 1.9, ink);
    IPFillEllipseRect(ctx, CGRectMake(8.2, -12.6, 3.4, 2.4), light);
    IPFillEllipseRect(ctx, CGRectMake(15.4, -12.2, 3.0, 2.2), light);
    // 头顶白毛
    IPFillEllipseRect(ctx, CGRectMake(5.0, -15.6, 7.0, 4.6), light);
}

// 15 生肖猪（奶油色，和开心猪区分）
static void IPDrawZodiacPig(CGContextRef ctx, BOOL legPhase) {
    IPDrawPigWithPalette(ctx, legPhase,
                         IPColor(1.00, 0.90, 0.86, 1.0),
                         IPColor(0.86, 0.66, 0.62, 1.0),
                         IPColor(1.00, 0.80, 0.78, 1.0),
                         IPColor(0.32, 0.16, 0.14, 1.0));
}

#pragma mark - 热门宠物（16..21）

// 16 卡皮巴拉（水豚）：方块身子 + 大方头 + 下垂方吻 + 头顶柚子
static void IPDrawCapybara(CGContextRef ctx, BOOL legPhase) {
    UIColor *base = IPColor(0.64, 0.48, 0.33, 1.0);
    UIColor *light = IPColor(0.82, 0.69, 0.54, 1.0);
    UIColor *dark = IPColor(0.43, 0.29, 0.18, 1.0);
    UIColor *orange = IPColor(0.98, 0.60, 0.16, 1.0);
    UIColor *leaf = IPColor(0.31, 0.63, 0.29, 1.0);
    UIColor *ink = IPColor(0.15, 0.09, 0.05, 1.0);
    CGContextTranslateCTM(ctx, 0, legPhase ? -0.4 : 0.4);

    IPDrawContactShadow(ctx);

    // 四条短圆柱腿
    IPFillRoundRect(ctx, CGRectMake(-15.6, 7.0, 5.2, 8.5), 2.6, dark);
    IPFillRoundRect(ctx, CGRectMake(-6.6, 7.0, 5.2, 8.5), 2.6, base);
    IPFillRoundRect(ctx, CGRectMake(0.4, 7.0, 5.2, 8.5), 2.6, dark);
    IPFillRoundRect(ctx, CGRectMake(6.4, 7.0, 5.2, 8.5), 2.6, base);

    // 长条身子，几乎没有脖子
    IPFillRoundRect(ctx, CGRectMake(-18.0, -7.0, 32.0, 15.5), 6.5, base);
    IPFillEllipseRect(ctx, CGRectMake(-15.0, 0.5, 23.0, 7.5), light);

    // 大方头，只比身子高一点点
    IPFillRoundRect(ctx, CGRectMake(7.0, -12.0, 18.0, 13.0), 6.5, base);
    // 往下垂的方吻
    IPFillRoundRect(ctx, CGRectMake(16.5, -8.5, 11.0, 10.0), 4.2, light);
    // 两个鼻孔
    IPFillEllipseRect(ctx, CGRectMake(22.6, -5.4, 1.4, 1.4), ink);
    IPFillEllipseRect(ctx, CGRectMake(25.2, -5.4, 1.4, 1.4), ink);
    // 抿着的嘴
    IPStrokeSegment(ctx, CGPointMake(18.6, -1.0), CGPointMake(25.6, -1.4), ink, 0.45);
    // 小耳朵
    IPFillEllipseRect(ctx, CGRectMake(8.0, -14.2, 3.6, 4.4), dark);
    IPFillEllipseRect(ctx, CGRectMake(18.6, -15.0, 3.6, 4.4), dark);
    // 小眼睛
    IPFillEllipseRect(ctx, CGRectMake(12.6, -7.4, 1.8, 2.0), ink);
    IPFillEllipseRect(ctx, CGRectMake(13.1, -6.9, 0.9, 0.9), IPColor(1, 1, 1, 0.8));

    // 头顶柚子（水豚泡温泉的招牌）
    IPFillEllipseRect(ctx, CGRectMake(12.2, -21.0, 9.2, 9.2), orange);
    IPStrokeSegment(ctx, CGPointMake(16.8, -20.8), CGPointMake(16.8, -19.0),
                    IPColor(1, 1, 1, 0.45), 0.35);
    IPFillEllipseRect(ctx, CGRectMake(15.4, -22.8, 3.6, 2.6), leaf);
}

// 17 线条小狗：简笔白狗，白填充黑描边
static void IPDrawLineDog(CGContextRef ctx, BOOL legPhase) {
    UIColor *white = IPColor(1.00, 1.00, 1.00, 1.0);
    UIColor *ink = IPColor(0.16, 0.16, 0.18, 1.0);
    UIColor *pink = IPColor(1.00, 0.72, 0.76, 1.0);
    CGContextTranslateCTM(ctx, 0, legPhase ? -0.5 : 0.5);

    IPDrawContactShadow(ctx);

    // 卷尾巴
    IPStrokeQuadCurve(ctx, CGPointMake(-18.9, -7.4), CGPointMake(-17.0, -1.6),
                      CGPointMake(-11.2, -6.3), ink, 1.4);

    // 两条腿（描边用“外深内白”两层）
    for (int i = 0; i < 2; i++) {
        CGFloat x = (i == 0) ? -7.0 : 0.0;
        IPFillRoundRect(ctx, CGRectMake(x - 2.6, 4.6, 5.2, 10.8), 2.6, ink);
        IPFillRoundRect(ctx, CGRectMake(x - 2.2, 5.0, 4.4, 10.0), 2.2, white);
    }

    // 身体
    IPFillEllipseRect(ctx, CGRectMake(-16.6, -8.6, 30.2, 18.2), ink);
    IPFillEllipseRect(ctx, CGRectMake(-16.0, -8.0, 29.0, 17.0), white);

    // 头
    IPFillEllipseRect(ctx, CGRectMake(1.0, -17.4, 20.4, 18.8), ink);
    IPFillEllipseRect(ctx, CGRectMake(1.6, -16.8, 19.2, 18.2), white);
    // 垂耳
    IPFillEllipseRect(ctx, CGRectMake(0.2, -15.2, 7.8, 13.6), ink);
    IPFillEllipseRect(ctx, CGRectMake(0.6, -14.8, 7.0, 13.2), white);

    // 眼睛
    IPFillEllipseRect(ctx, CGRectMake(10.0, -6.0, 2.4, 2.6), ink);
    IPFillEllipseRect(ctx, CGRectMake(10.5, -5.5, 1.1, 1.1), white);
    // 鼻子
    IPFillEllipseRect(ctx, CGRectMake(15.6, -3.4, 4.0, 2.8), ink);
    IPStrokeSegment(ctx, CGPointMake(17.4, -3.2), CGPointMake(17.4, -1.8), ink, 0.6);
    // w 嘴
    IPStrokeQuadCurve(ctx, CGPointMake(17.2, -1.4), CGPointMake(15.6, 1.2),
                      CGPointMake(13.6, -0.6), ink, 0.55);
    IPStrokeQuadCurve(ctx, CGPointMake(17.2, -1.4), CGPointMake(19.6, 1.4),
                      CGPointMake(22.0, -0.4), ink, 0.55);
    // 腮红
    IPFillEllipseRect(ctx, CGRectMake(4.2, -3.0, 4.2, 2.6), pink);
}

// 18 柴犬
static void IPDrawShiba(CGContextRef ctx, BOOL legPhase) {
    UIColor *base = IPColor(0.92, 0.65, 0.34, 1.0);
    UIColor *cream = IPColor(1.00, 0.97, 0.93, 1.0);
    UIColor *dark = IPColor(0.75, 0.46, 0.17, 1.0);
    UIColor *ink = IPColor(0.14, 0.09, 0.04, 1.0);
    UIColor *pink = IPColor(1.00, 0.58, 0.60, 1.0);
    CGFloat swing = legPhase ? 1.5 : -1.5;
    CGContextTranslateCTM(ctx, 0, legPhase ? -0.7 : 0.7);

    IPDrawContactShadow(ctx);

    // 柴犬卷尾
    IPStrokeQuadCurve(ctx, CGPointMake(-16.8, -5.9), CGPointMake(-14.0, -16.5),
                      CGPointMake(-6.1, -9.8), dark, 3.4);

    // 四条腿 + 白爪
    IPFillRoundRect(ctx, CGRectMake(-12.4 + swing, 5.0, 4.8, 10.0), 2.4, base);
    IPFillRoundRect(ctx, CGRectMake(-5.4 - swing, 5.0, 4.8, 10.0), 2.4, base);
    IPFillRoundRect(ctx, CGRectMake(0.6 + swing, 5.0, 4.8, 10.0), 2.4, base);
    IPFillRoundRect(ctx, CGRectMake(6.6 - swing, 5.0, 4.8, 10.0), 2.4, base);
    IPFillEllipseRect(ctx, CGRectMake(-12.2 + swing, 13.0, 4.1, 3.4), cream);
    IPFillEllipseRect(ctx, CGRectMake(-5.2 - swing, 13.0, 4.1, 3.4), cream);
    IPFillEllipseRect(ctx, CGRectMake(0.8 + swing, 13.0, 4.1, 3.4), cream);
    IPFillEllipseRect(ctx, CGRectMake(6.8 - swing, 13.0, 4.1, 3.4), cream);

    // 身子 + 白胸
    IPFillEllipseRect(ctx, CGRectMake(-15.0, -9.0, 26.0, 19.0), base);
    IPFillEllipseRect(ctx, CGRectMake(0.5, -3.5, 9.5, 11.0), cream);

    // 头
    IPFillEllipseRect(ctx, CGRectMake(2.5, -16.5, 19.0, 17.0), base);
    // 立耳（压在头顶）
    IPDrawTri(ctx, CGPointMake(2.0, -14.4), CGPointMake(3.4, -22.6),
              CGPointMake(11.6, -13.0), base);
    IPDrawTri(ctx, CGPointMake(4.4, -15.6), CGPointMake(5.2, -20.0),
              CGPointMake(9.2, -14.8), cream);
    IPDrawTri(ctx, CGPointMake(12.0, -14.6), CGPointMake(15.6, -23.4),
              CGPointMake(22.4, -12.8), base);
    IPDrawTri(ctx, CGPointMake(14.6, -16.0), CGPointMake(16.0, -21.0),
              CGPointMake(19.8, -14.6), cream);

    // 白吻部 + 白脸颊 + 白眉点
    IPFillEllipseRect(ctx, CGRectMake(13.0, -7.0, 11.4, 8.8), cream);
    IPFillEllipseRect(ctx, CGRectMake(4.0, -5.0, 6.6, 5.6), cream);
    IPFillEllipseRect(ctx, CGRectMake(6.8, -13.4, 3.2, 2.6), cream);
    IPFillEllipseRect(ctx, CGRectMake(14.6, -12.8, 2.8, 2.4), cream);

    // 眼睛
    IPFillEllipseRect(ctx, CGRectMake(9.8, -10.2, 2.1, 2.2), ink);
    IPFillEllipseRect(ctx, CGRectMake(10.3, -9.8, 1.1, 1.1), IPColor(1, 1, 1, 0.8));
    // 黑鼻头 + 笑嘴 + 舌头
    IPFillRoundRect(ctx, CGRectMake(19.8, -5.4, 4.6, 3.6), 1.7, ink);
    IPStrokeSegment(ctx, CGPointMake(22.0, -2.0), CGPointMake(21.8, -1.0), ink, 0.55);
    IPStrokeQuadCurve(ctx, CGPointMake(21.8, -1.0), CGPointMake(19.4, 2.0),
                      CGPointMake(16.6, -0.6), ink, 0.55);
    IPStrokeQuadCurve(ctx, CGPointMake(21.8, -1.0), CGPointMake(23.8, 1.6),
                      CGPointMake(25.4, -0.8), ink, 0.55);
    IPFillRoundRect(ctx, CGRectMake(21.4, 1.4, 3.4, 4.2), 1.7, pink);
}

// 19 胖橘猫
static void IPDrawOrangeCat(CGContextRef ctx, BOOL legPhase) {
    UIColor *base = IPColor(1.00, 0.67, 0.31, 1.0);
    UIColor *light = IPColor(1.00, 0.89, 0.71, 1.0);
    UIColor *dark = IPColor(0.85, 0.46, 0.14, 1.0);
    UIColor *ink = IPColor(0.16, 0.09, 0.04, 1.0);
    UIColor *pink = IPColor(1.00, 0.65, 0.67, 1.0);
    CGFloat swing = legPhase ? 1.4 : -1.4;
    CGContextTranslateCTM(ctx, 0, legPhase ? -0.6 : 0.6);

    IPDrawContactShadow(ctx);

    // 竖着翘的粗尾巴
    IPStrokeQuadCurve(ctx, CGPointMake(-13.7, -4.9), CGPointMake(-9.0, -13.8),
                      CGPointMake(-5.2, -9.0), dark, 3.8);

    // 四条腿
    IPFillRoundRect(ctx, CGRectMake(-12.5 + swing, 5.0, 5.0, 10.0), 2.5, dark);
    IPFillRoundRect(ctx, CGRectMake(-5.5 - swing, 5.0, 5.0, 10.0), 2.5, dark);
    IPFillRoundRect(ctx, CGRectMake(0.5 + swing, 5.0, 5.0, 10.0), 2.5, dark);
    IPFillRoundRect(ctx, CGRectMake(6.5 - swing, 5.0, 5.0, 10.0), 2.5, dark);
    IPFillEllipseRect(ctx, CGRectMake(-12.3 + swing, 12.6, 4.3, 3.6), base);
    IPFillEllipseRect(ctx, CGRectMake(-5.3 - swing, 12.6, 4.3, 3.6), base);
    IPFillEllipseRect(ctx, CGRectMake(0.7 + swing, 12.6, 4.3, 3.6), base);
    IPFillEllipseRect(ctx, CGRectMake(6.7 - swing, 12.6, 4.3, 3.6), base);

    // 圆滚滚身子 + 浅肚 + 虎斑
    IPFillEllipseRect(ctx, CGRectMake(-16.0, -10.0, 29.0, 21.0), base);
    IPFillEllipseRect(ctx, CGRectMake(-10.0, 1.0, 15.0, 9.0), light);
    IPStrokeSegment(ctx, CGPointMake(-12.0, -9.4), CGPointMake(-13.3, -3.2), dark, 0.9);
    IPStrokeSegment(ctx, CGPointMake(-7.5, -9.4), CGPointMake(-8.8, -3.2), dark, 0.9);
    IPStrokeSegment(ctx, CGPointMake(-3.0, -9.4), CGPointMake(-4.3, -3.2), dark, 0.9);

    // 头
    IPFillEllipseRect(ctx, CGRectMake(2.0, -16.0, 19.0, 18.0), base);
    // 尖耳
    IPDrawTri(ctx, CGPointMake(2.6, -13.6), CGPointMake(4.2, -22.4),
              CGPointMake(9.4, -13.6), base);
    IPDrawTri(ctx, CGPointMake(3.9, -14.4), CGPointMake(5.2, -19.6),
              CGPointMake(7.6, -14.2), pink);
    IPDrawTri(ctx, CGPointMake(12.8, -14.6), CGPointMake(16.2, -23.0),
              CGPointMake(20.4, -12.6), base);
    IPDrawTri(ctx, CGPointMake(14.4, -15.0), CGPointMake(16.0, -20.2),
              CGPointMake(18.8, -13.4), pink);

    // 浅色吻部
    IPFillEllipseRect(ctx, CGRectMake(12.2, -5.6, 11.2, 7.8), light);

    // 眯着的笑眼
    IPStrokeQuadCurve(ctx, CGPointMake(7.9, -8.8), CGPointMake(10.5, -12.2),
                      CGPointMake(13.1, -8.8), ink, 0.75);
    IPStrokeQuadCurve(ctx, CGPointMake(14.7, -9.0), CGPointMake(16.8, -12.4),
                      CGPointMake(18.9, -9.2), ink, 0.75);

    // 粉鼻 + w 嘴 + 胡须 + 腮红
    IPDrawTri(ctx, CGPointMake(18.2, -4.0), CGPointMake(21.4, -4.0),
              CGPointMake(19.8, -1.7), pink);
    IPStrokeQuadCurve(ctx, CGPointMake(19.8, -1.7), CGPointMake(17.8, 1.8),
                      CGPointMake(15.8, -0.4), ink, 0.55);
    IPStrokeQuadCurve(ctx, CGPointMake(19.8, -1.7), CGPointMake(21.8, 1.8),
                      CGPointMake(23.8, -0.4), ink, 0.55);
    IPStrokeSegment(ctx, CGPointMake(23.0, -2.6), CGPointMake(28.2, -4.2), ink, 0.35);
    IPStrokeSegment(ctx, CGPointMake(23.4, -1.2), CGPointMake(28.8, 0.2), ink, 0.35);
    IPFillEllipseRect(ctx, CGRectMake(4.4, -2.6, 4.2, 2.8), IPColor(1.0, 0.59, 0.59, 0.35));
}

// 20 大熊猫（正面坐姿 + 手里一根竹子）
static void IPDrawPanda(CGContextRef ctx, BOOL legPhase) {
    UIColor *white = IPColor(1.00, 1.00, 1.00, 1.0);
    UIColor *black = IPColor(0.13, 0.13, 0.16, 1.0);
    UIColor *grey = IPColor(0.73, 0.73, 0.78, 1.0);
    UIColor *bamboo = IPColor(0.41, 0.71, 0.35, 1.0);
    UIColor *bambooDark = IPColor(0.24, 0.53, 0.24, 1.0);
    CGContextTranslateCTM(ctx, 0, legPhase ? -0.4 : 0.4);

    IPDrawContactShadow(ctx);

    // 黑腿（正面坐着）
    IPFillRoundRect(ctx, CGRectMake(-11.0, 8.0, 6.0, 8.0), 3.0, black);
    IPFillRoundRect(ctx, CGRectMake(5.0, 8.0, 6.0, 8.0), 3.0, black);

    // 白身子（淡灰描边，白底上要看得见）
    IPFillEllipseRect(ctx, CGRectMake(-12.35, -2.35, 24.7, 15.7), grey);
    IPFillEllipseRect(ctx, CGRectMake(-12.0, -2.0, 24.0, 15.0), white);

    // 黑手臂
    IPFillRoundRect(ctx, CGRectMake(-13.0, -1.0, 7.0, 11.0), 3.2, black);
    IPFillRoundRect(ctx, CGRectMake(6.5, -1.5, 6.5, 11.0), 3.2, black);

    // 竹子
    IPFillRoundRect(ctx, CGRectMake(3.0, -6.0, 2.4, 16.0), 1.1, bamboo);
    IPFillEllipseRect(ctx, CGRectMake(5.0, -8.6, 4.4, 3.2), bamboo);
    IPStrokeSegment(ctx, CGPointMake(3.4, -2.0), CGPointMake(5.0, -1.8), bambooDark, 0.4);

    // 黑耳朵
    IPFillEllipseRect(ctx, CGRectMake(-0.6, -23.0, 7.0, 7.4), black);
    IPFillEllipseRect(ctx, CGRectMake(13.6, -23.4, 7.0, 7.4), black);

    // 白头
    IPFillEllipseRect(ctx, CGRectMake(-1.35, -20.35, 22.7, 24.7), grey);
    IPFillEllipseRect(ctx, CGRectMake(-1.0, -20.0, 22.0, 24.0), white);

    // 黑眼圈 + 眼珠
    IPFillEllipseRect(ctx, CGRectMake(2.0, -15.0, 7.6, 8.4), black);
    IPFillEllipseRect(ctx, CGRectMake(4.6, -12.4, 3.0, 3.2), white);
    IPFillEllipseRect(ctx, CGRectMake(5.2, -11.8, 1.4, 1.6), black);
    IPFillEllipseRect(ctx, CGRectMake(10.6, -15.4, 7.6, 8.2), black);
    IPFillEllipseRect(ctx, CGRectMake(12.8, -12.8, 2.8, 3.2), white);
    IPFillEllipseRect(ctx, CGRectMake(13.4, -12.2, 1.2, 1.4), black);

    // 鼻子 + 嘴
    IPFillRoundRect(ctx, CGRectMake(7.4, -4.6, 4.8, 3.6), 1.4, black);
    IPStrokeSegment(ctx, CGPointMake(9.8, -1.0), CGPointMake(9.8, 0.4), black, 0.45);
    IPStrokeQuadCurve(ctx, CGPointMake(9.8, 0.2), CGPointMake(8.0, 3.2),
                      CGPointMake(5.6, 0.6), black, 0.5);
    IPStrokeQuadCurve(ctx, CGPointMake(9.8, 0.2), CGPointMake(11.8, 3.2),
                      CGPointMake(14.0, 0.6), black, 0.5);
}

// 21 小黄鸭
static void IPDrawDuck(CGContextRef ctx, BOOL legPhase) {
    UIColor *base = IPColor(1.00, 0.83, 0.21, 1.0);
    UIColor *light = IPColor(1.00, 0.94, 0.62, 1.0);
    UIColor *deep = IPColor(0.91, 0.65, 0.09, 1.0);
    UIColor *beak = IPColor(0.98, 0.57, 0.15, 1.0);
    UIColor *ink = IPColor(0.18, 0.11, 0.04, 1.0);
    CGFloat swing = legPhase ? 1.5 : -1.5;
    CGContextTranslateCTM(ctx, 0, legPhase ? -0.6 : 0.6);

    IPDrawContactShadow(ctx);

    // 小脚丫
    IPStrokeSegment(ctx, CGPointMake(-3.0, 9.0), CGPointMake(-3.0 + swing, 16.0), beak, 0.85);
    IPStrokeSegment(ctx, CGPointMake(3.0, 9.0), CGPointMake(3.0 - swing, 16.0), beak, 0.85);
    IPDrawTri(ctx, CGPointMake(-3.0 + swing - 3.2, 16.4), CGPointMake(-3.0 + swing + 3.2, 16.4),
              CGPointMake(-3.0 + swing, 13.2), beak);
    IPDrawTri(ctx, CGPointMake(3.0 - swing - 3.2, 16.4), CGPointMake(3.0 - swing + 3.2, 16.4),
              CGPointMake(3.0 - swing, 13.2), beak);

    // 身子 + 翘尾 + 翅膀
    IPFillEllipseRect(ctx, CGRectMake(-15.0, -8.0, 30.0, 19.0), base);
    IPDrawTri(ctx, CGPointMake(-14.0, -6.0), CGPointMake(-21.0, -11.0),
              CGPointMake(-12.0, 0.0), deep);
    IPFillEllipseRect(ctx, CGRectMake(-9.0, -3.0, 16.0, 11.0), light);

    // 头
    IPFillEllipseRect(ctx, CGRectMake(3.0, -17.0, 16.0, 16.0), base);
    // 嘴：上下两片，短一点才像鸭
    IPDrawTri(ctx, CGPointMake(16.8, -9.4), CGPointMake(24.0, -7.6),
              CGPointMake(16.8, -4.6), beak);
    IPDrawTri(ctx, CGPointMake(16.8, -4.8), CGPointMake(23.6, -6.2),
              CGPointMake(16.8, -3.0), deep);
    IPStrokeSegment(ctx, CGPointMake(18.4, -6.6), CGPointMake(22.6, -6.6),
                    IPColor(1, 1, 1, 0.35), 0.3);
    // 眼 + 腮红
    IPFillEllipseRect(ctx, CGRectMake(12.2, -11.4, 2.2, 2.4), ink);
    IPFillEllipseRect(ctx, CGRectMake(12.7, -10.9, 1.1, 1.1), IPColor(1, 1, 1, 0.8));
    IPFillEllipseRect(ctx, CGRectMake(8.0, -6.4, 4.0, 3.0), IPColor(1.0, 0.62, 0.52, 0.43));
    // 头顶呆毛
    IPStrokeQuadCurve(ctx, CGPointMake(7.4, -18.4), CGPointMake(10.6, -22.6),
                      CGPointMake(13.4, -18.6), deep, 0.7);
}

static void IPDrawPhotoPlaceholder(CGContextRef ctx) {
    UIColor *frame = IPColor(0.86, 0.87, 0.90, 1.0);
    UIColor *sky = IPColor(0.72, 0.84, 0.94, 1.0);
    IPFillRoundRect(ctx, CGRectMake(-14, -11, 28, 23), 4.0, frame);
    IPFillRoundRect(ctx, CGRectMake(-11, -8, 22, 17), 3.0, sky);
    IPFillEllipseRect(ctx, CGRectMake(-6.5, -5.5, 5.0, 5.0), IPColor(1.0, 0.90, 0.42, 1.0));
    IPDrawTri(ctx, CGPointMake(-10, 8), CGPointMake(-1.5, -1.5), CGPointMake(6.0, 8),
              IPColor(0.36, 0.66, 0.44, 1.0));
    IPDrawTri(ctx, CGPointMake(2.0, 8), CGPointMake(8.0, 2.0), CGPointMake(11, 8),
              IPColor(0.28, 0.55, 0.36, 1.0));
}


// 乌萨奇（吉伊卡哇里的兔子）：米白身子 + 一圈粗描边、长耳朵、小豆眼、腮红、ω 嘴
static void IPDrawUsagi(CGContextRef ctx, BOOL legPhase) {
    UIColor *cream = IPColor(0.988, 0.953, 0.847, 1.0);
    UIColor *ink = IPColor(0.290, 0.204, 0.173, 1.0);
    UIColor *pink = IPColor(0.969, 0.694, 0.745, 1.0);
    UIColor *blush = IPColor(0.980, 0.667, 0.714, 0.85);
    CGContextTranslateCTM(ctx, 0, legPhase ? -0.6 : 0.6);

    IPDrawContactShadow(ctx);

    // 两只长耳朵：深色打底再叠米白和粉色内耳，做出吉伊卡哇那圈粗描边
    const CGFloat earCx[2] = { -7.0, 5.6 };
    const CGFloat earCy[2] = { -22.2, -22.6 };
    const CGFloat earAng[2] = { 1.40, 1.68 };
    for (int i = 0; i < 2; i++) {
        IPDrawCapsule(ctx, CGPointMake(earCx[i], earCy[i]), 11.8, 6.6, earAng[i], ink);
        IPDrawCapsule(ctx, CGPointMake(earCx[i], earCy[i]), 10.2, 5.0, earAng[i], cream);
        IPDrawCapsule(ctx, CGPointMake(earCx[i], earCy[i]), 7.4, 2.6, earAng[i], pink);
    }

    // 头身一颗：两块都先描深色边再填米白，接缝被后填的那块盖掉
    IPFillEllipseRect(ctx, CGRectMake(-14.9, -22.5, 29.8, 22.6), ink);
    IPFillEllipseRect(ctx, CGRectMake(-15.7, -7.1, 31.4, 24.8), ink);
    IPFillEllipseRect(ctx, CGRectMake(-13.8, -21.4, 27.6, 20.4), cream);
    IPFillEllipseRect(ctx, CGRectMake(-14.6, -6.0, 29.2, 22.6), cream);

    // 小脚
    IPFillEllipseRect(ctx, CGRectMake(-9.5, 12.5, 8.2, 5.5), ink);
    IPFillEllipseRect(ctx, CGRectMake(1.3, 12.5, 8.2, 5.5), ink);
    IPFillEllipseRect(ctx, CGRectMake(-8.6, 13.4, 6.4, 3.6), cream);
    IPFillEllipseRect(ctx, CGRectMake(2.2, 13.4, 6.4, 3.6), cream);

    // 小豆眼 + 高光
    for (int i = 0; i < 2; i++) {
        CGFloat ex = i == 0 ? -5.2 : 5.4;
        IPFillEllipseRect(ctx, CGRectMake(ex - 2.0, -9.4, 4.0, 4.8), ink);
        IPFillEllipseRect(ctx, CGRectMake(ex - 1.1, -8.6, 1.4, 1.4), IPColor(1, 1, 1, 0.92));
    }

    // 腮红
    IPFillEllipseRect(ctx, CGRectMake(-12.0, -4.6, 5.4, 3.0), blush);
    IPFillEllipseRect(ctx, CGRectMake(6.6, -4.6, 5.4, 3.0), blush);

    // ω 嘴：两个小下弯拼起来
    IPStrokeQuadCurve(ctx, CGPointMake(-3.0, -3.2), CGPointMake(-1.5, -0.4),
                      CGPointMake(0.0, -3.2), ink, 0.75);
    IPStrokeQuadCurve(ctx, CGPointMake(0.0, -3.2), CGPointMake(1.5, -0.4),
                      CGPointMake(3.0, -3.2), ink, 0.75);

    // 两只小手
    IPFillEllipseRect(ctx, CGRectMake(-16.2, 1.0, 3.8, 4.2), ink);
    IPFillEllipseRect(ctx, CGRectMake(-15.6, 1.6, 2.6, 3.0), cream);
    IPFillEllipseRect(ctx, CGRectMake(12.6, 1.2, 3.8, 4.2), ink);
    IPFillEllipseRect(ctx, CGRectMake(13.2, 1.8, 2.6, 3.0), cream);
}

// 奶龙：奶黄圆脑袋（没有耳朵）+ 奶油大肚皮 + 圆绿眼 + 橙爪尖
static void IPDrawNaiLong(CGContextRef ctx, BOOL legPhase) {
    UIColor *base = IPColor(0.99, 0.80, 0.26, 1.0);
    UIColor *cream = IPColor(1.00, 0.94, 0.76, 1.0);
    UIColor *deep = IPColor(0.88, 0.62, 0.12, 1.0);
    UIColor *claw = IPColor(0.86, 0.55, 0.28, 1.0);
    UIColor *ink = IPColor(0.13, 0.10, 0.05, 1.0);
    UIColor *iris = IPColor(0.25, 0.60, 0.36, 1.0);
    CGFloat swing = legPhase ? 1.3 : -1.3;
    CGContextTranslateCTM(ctx, 0, legPhase ? -0.7 : 0.7);

    IPDrawContactShadow(ctx);

    // 短尾巴
    IPDrawCapsule(ctx, CGPointMake(-13.0, 2.0), 7.0, 4.4, 0.9, base);

    // 两条小短腿 + 橙色爪尖
    IPStrokeSegment(ctx, CGPointMake(-5.0, 10.0), CGPointMake(-5.0 + swing, 15.4), deep, 1.6);
    IPStrokeSegment(ctx, CGPointMake(5.0, 10.0), CGPointMake(5.0 - swing, 15.4), deep, 1.6);
    IPFillEllipseRect(ctx, CGRectMake(-5.0 + swing - 3.0, 14.2, 6.6, 3.2), base);
    IPFillEllipseRect(ctx, CGRectMake(5.0 - swing - 3.0, 14.2, 6.6, 3.2), base);
    IPDrawEyeDot(ctx, -5.0 + swing - 1.6, 16.4, 0.6, claw);
    IPDrawEyeDot(ctx, 5.0 - swing - 1.6, 16.4, 0.6, claw);

    // 圆肚子 + 奶油色大肚皮
    IPFillEllipseRect(ctx, CGRectMake(-12.0, -4.0, 24.0, 20.0), base);
    IPFillEllipseRect(ctx, CGRectMake(-8.2, -2.0, 17.0, 16.0), cream);

    // 圆大脑袋（奶龙没有耳朵，头和身子连成一颗）
    IPFillEllipseRect(ctx, CGRectMake(-11.0, -18.0, 24.0, 22.0), base);
    // 下巴那圈奶油色，跟肚皮连起来
    IPFillEllipseRect(ctx, CGRectMake(-2.0, -4.0, 13.0, 6.0), cream);

    // 眼睛：白眼球 + 圆绿虹膜 + 黑瞳 + 高光（奶龙的眼睛是整张脸的重点）
    IPFillEllipseRect(ctx, CGRectMake(0.6, -13.4, 7.2, 8.2), IPColor(1, 1, 1, 1.0));
    IPFillEllipseRect(ctx, CGRectMake(1.6, -12.4, 5.2, 6.2), iris);
    IPFillEllipseRect(ctx, CGRectMake(2.6, -11.4, 3.2, 3.8), ink);
    IPFillEllipseRect(ctx, CGRectMake(2.9, -11.0, 1.4, 1.5), IPColor(1, 1, 1, 0.95));
    IPFillEllipseRect(ctx, CGRectMake(8.4, -13.0, 6.2, 7.2), IPColor(1, 1, 1, 1.0));
    IPFillEllipseRect(ctx, CGRectMake(9.2, -12.2, 4.6, 5.6), iris);
    IPFillEllipseRect(ctx, CGRectMake(10.0, -11.4, 2.8, 3.4), ink);
    IPFillEllipseRect(ctx, CGRectMake(10.2, -11.0, 1.2, 1.4), IPColor(1, 1, 1, 0.95));

    // 小嘴
    IPStrokeQuadCurve(ctx, CGPointMake(3.6, -2.2), CGPointMake(6.0, -0.4),
                      CGPointMake(8.6, -2.4), ink, 0.75);

    // 小爪爪：一前一后，指尖橙色
    IPDrawCapsule(ctx, CGPointMake(9.4, 3.4), 8.6, 4.4, 0.85, base);
    IPDrawEyeDot(ctx, 12.4, 6.0, 0.7, claw);
    IPDrawEyeDot(ctx, 13.4, 4.8, 0.7, claw);
    IPDrawCapsule(ctx, CGPointMake(-10.6, 3.0), 8.0, 4.2, -0.85, base);
    IPDrawEyeDot(ctx, -13.4, 5.6, 0.7, claw);
}

// 奶蛋：一颗黄色蛋形小伙伴，两只大圆眼 + 小嘴，没有手脚
static void IPDrawNaiDan(CGContextRef ctx, BOOL legPhase) {
    UIColor *base = IPColor(0.99, 0.82, 0.30, 1.0);
    UIColor *deep = IPColor(0.90, 0.66, 0.16, 1.0);
    UIColor *ink = IPColor(0.12, 0.10, 0.05, 1.0);
    UIColor *iris = IPColor(0.30, 0.58, 0.44, 1.0);
    CGContextTranslateCTM(ctx, 0, legPhase ? -0.8 : 0.8);

    IPDrawContactShadow(ctx);

    // 上窄下宽的蛋形（下半颗大椭圆 + 上半颗小椭圆叠出来）
    IPFillEllipseRect(ctx, CGRectMake(-11.0, -12.0, 22.0, 28.0), base);
    IPFillEllipseRect(ctx, CGRectMake(-8.4, -18.0, 16.8, 18.0), base);
    IPStrokeEllipseRect(ctx, CGRectMake(-11.0, -12.0, 22.0, 28.0), deep, 0.5);

    // 两只大眼睛：灰绿虹膜 + 黑瞳 + 高光
    IPFillEllipseRect(ctx, CGRectMake(-7.4, -4.2, 4.6, 8.2), IPColor(0.90, 0.92, 0.80, 1.0));
    IPFillEllipseRect(ctx, CGRectMake(-6.8, -3.6, 3.4, 6.4), iris);
    IPFillEllipseRect(ctx, CGRectMake(-6.4, -2.4, 2.6, 4.4), ink);
    IPFillEllipseRect(ctx, CGRectMake(-6.2, -2.0, 1.1, 1.3), IPColor(1, 1, 1, 0.95));
    IPFillEllipseRect(ctx, CGRectMake(2.6, -4.2, 4.6, 8.2), IPColor(0.90, 0.92, 0.80, 1.0));
    IPFillEllipseRect(ctx, CGRectMake(3.2, -3.6, 3.4, 6.4), iris);
    IPFillEllipseRect(ctx, CGRectMake(3.6, -2.4, 2.6, 4.4), ink);
    IPFillEllipseRect(ctx, CGRectMake(3.8, -2.0, 1.1, 1.3), IPColor(1, 1, 1, 0.95));

    // 小嘴
    IPStrokeQuadCurve(ctx, CGPointMake(-2.6, 4.4), CGPointMake(0.0, 6.4),
                      CGPointMake(2.6, 4.4), ink, 0.8);
}

#pragma mark - 对外接口

void IPPetArtDraw(CGContextRef ctx, NSInteger style, BOOL legPhase) {
    if (!ctx) return;
    CGContextSaveGState(ctx);
    CGContextSetLineCap(ctx, kCGLineCapRound);
    CGContextSetLineJoin(ctx, kCGLineJoinRound);

    switch (style) {
        case IPPetStylePikachu: IPDrawPikachu(ctx, legPhase); break;
        case IPPetStylePig: IPDrawHappyPig(ctx, legPhase); break;
        case IPPetStyleCustom: IPDrawPhotoPlaceholder(ctx); break;
        case IPPetStyleDino: IPDrawDino(ctx, legPhase); break;
        default:
            if (style >= IPPetStyleHotBase && style < IPPetStyleCount) {
                switch (style - IPPetStyleHotBase) {
                    case 0: IPDrawCapybara(ctx, legPhase); break;
                    case 1: IPDrawLineDog(ctx, legPhase); break;
                    case 2: IPDrawShiba(ctx, legPhase); break;
                    case 3: IPDrawOrangeCat(ctx, legPhase); break;
                    case 4: IPDrawPanda(ctx, legPhase); break;
                    case 5: IPDrawDuck(ctx, legPhase); break;
                    case 6: IPDrawUsagi(ctx, legPhase); break;
                    case 7: IPDrawNaiLong(ctx, legPhase); break;
                    case 8: IPDrawNaiDan(ctx, legPhase); break;
                    default: break;
                }
                break;
            }
            switch (style - IPPetStyleZodiacBase) {
                case 0: IPDrawZodiacMouse(ctx, legPhase); break;
                case 1: IPDrawZodiacOx(ctx, legPhase); break;
                case 2: IPDrawZodiacTiger(ctx, legPhase); break;
                case 3: IPDrawZodiacRabbit(ctx, legPhase); break;
                case 4: IPDrawZodiacDragon(ctx, legPhase); break;
                case 5: IPDrawZodiacSnake(ctx, legPhase); break;
                case 6: IPDrawZodiacHorse(ctx, legPhase); break;
                case 7: IPDrawZodiacSheep(ctx, legPhase); break;
                case 8: IPDrawZodiacMonkey(ctx, legPhase); break;
                case 9: IPDrawZodiacRooster(ctx, legPhase); break;
                case 10: IPDrawZodiacDog(ctx, legPhase); break;
                case 11: IPDrawZodiacPig(ctx, legPhase); break;
                default: IPDrawPikachu(ctx, legPhase); break;
            }
            break;
    }
    CGContextRestoreGState(ctx);
}

UIImage *IPPetArtPreview(NSInteger style, CGFloat side) {
    if (side < 8.0) side = 44.0;
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(side, side), NO, 0.0);
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    if (ctx) {
        CGContextTranslateCTM(ctx, side * 0.5, side * 0.55);
        CGFloat scale = side / 52.0;
        CGContextScaleCTM(ctx, scale, scale);
        IPPetArtDraw(ctx, style, NO);
    }
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}
