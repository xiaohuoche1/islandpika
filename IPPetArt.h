#import <UIKit/UIKit.h>
#import <CoreGraphics/CoreGraphics.h>

// 宠物编号约定（SpringBoard 跑道和设置页预览共用同一套编号）：
//   0 皮卡丘  1 开心猪  2 自定义图片  3 小恐龙  4..15 十二生肖（鼠牛虎兔龙蛇马羊猴鸡狗猪）
static const NSInteger IPPetStylePikachu = 0;
static const NSInteger IPPetStylePig = 1;
static const NSInteger IPPetStyleCustom = 2;
static const NSInteger IPPetStyleDino = 3;
static const NSInteger IPPetStyleZodiacBase = 4;   // 4..15 十二生肖
static const NSInteger IPPetStyleHotBase = 16;    // 16..24 热门宠物（9 只）
static const NSInteger IPPetStyleHotCount = 9;
static const NSInteger IPPetStyleCount = 25;

NS_INLINE UIColor *IPPetColor(CGFloat r, CGFloat g, CGFloat b, CGFloat a) {
    return [UIColor colorWithRed:r green:g blue:b alpha:a];
}

NS_INLINE NSInteger IPPetStyleForZodiac(NSInteger zodiacIndex) {
    return IPPetStyleZodiacBase + zodiacIndex;
}

NS_INLINE NSInteger IPPetStyleForHot(NSInteger hotIndex) {
    return IPPetStyleHotBase + hotIndex;
}

// 在已经平移到宠物中心的上下文里画一只宠物，脚底大约落在 y = +17。
// 这里只用 CoreGraphics / UIBezierPath，不用字符串也不用 block，
// 所以同一份代码可以进 SpringBoard 插件，也能进设置包画预览图。
#ifdef __cplusplus
extern "C" {
#endif

void IPPetArtDraw(CGContextRef ctx, NSInteger style, BOOL legPhase);

// 生成设置页用的预览小图（仅设置包进程调用）。
UIImage *IPPetArtPreview(NSInteger style, CGFloat side);

#ifdef __cplusplus
}
#endif
