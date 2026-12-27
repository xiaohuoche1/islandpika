#import "IslandPikaPrefsListController.h"
#import "Preferences/PSSpecifier.h"
#import <UIKit/UIKit.h>
#import <notify.h>
#import <PhotosUI/PhotosUI.h>
#import <ImageIO/ImageIO.h>

static NSString * const kIPDomain = @"com.jiboteng.islandpika";
static NSString * const kIPNotification = @"com.jiboteng.islandpika/preferences.changed";
static NSString * const kIPVersion = @"1.6.0";
static NSString * const kIPSeenVersionKey = @"seenVersion";
static NSString * const kIPRepoURLString = @"https://xiaohuoche1.github.io/jibo-repo/";

// 两个候选目录都试一遍：设置 App 沙盒里 /var/mobile/Library/IslandPika 可能写不进去，
// 退回 /var/mobile/Library/Preferences/IslandPika（这个目录设置进程基本都能写）。
static NSString * const kIPCustomImageDirectories[] = {
    @"/var/mobile/Library/IslandPika",
    @"/var/mobile/Library/Preferences/IslandPika",
};
static const int kIPCustomImageDirectoryCount = 2;

@interface IslandPikaPrefsListController () <UIImagePickerControllerDelegate,
                                             UINavigationControllerDelegate,
                                             PHPickerViewControllerDelegate>
@end

@implementation IslandPikaPrefsListController

- (NSArray *)specifiers {
    if (!_specifiers) {
        _specifiers = [self loadSpecifiersFromPlistName:@"Root" target:self];
    }
    return _specifiers;
}

- (void)postPreferencesChanged {
    CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                         (__bridge CFStringRef)kIPNotification,
                                         NULL, NULL, YES);
}

- (void)setPreferenceValue:(id)value forKey:(NSString *)key {
    CFPreferencesSetAppValue((__bridge CFStringRef)key,
                             (__bridge CFPropertyListRef)value,
                             (__bridge CFStringRef)kIPDomain);
    CFPreferencesAppSynchronize((__bridge CFStringRef)kIPDomain);
    [self postPreferencesChanged];
    [self reloadSpecifiers];
}

- (NSArray<NSString *> *)changelogForVersion:(NSString *)version {
    if ([version isEqualToString:@"1.6.0"]) {
        return @[ @"无灵动岛机型上的模拟岛改成真的胶囊圆角了，不再是黑方块",
                  @"新增「自动避让」：横屏、游戏里自动收起宠物和边框，退出立刻回来，不动你的开关",
                  @"横屏（相机、视频、横屏游戏）和前台是游戏都算，判断不出应用时按横屏走",
                  @"新增「恢复模式」：一键把全部玩法藏起来、动画停掉，图片和数值都保留，桌面立马干净",
                  @"连续三次异常启动会自动进恢复模式，先保住桌面",
                  @"新增「恢复默认设置」按钮，开关和数值一键回默认，自定义图片保留" ];
    }
    if ([version isEqualToString:@"1.5.0"]) {
        return @[ @"四个新玩法做进这一个插件里，开关都在本页：锁屏充电宠物、灵动岛律动边框、桌面乱跑宠物、通知叼信",
                  @"锁屏充电宠物：插线从锁屏底部游上来，头顶显示电量，拔线跑走",
                  @"灵动岛律动边框：放音乐时沿岛边框流光 + 波形条，暂停自动熄灭",
                  @"桌面乱跑宠物：桌面随机走动、点它跳、拖它跟手，其他区域触摸穿透",
                  @"通知叼信：来通知时叼着信封跑一趟，不挡通知点击",
                  @"互动组：点一下跳、连点两下冲刺、长按停住；充电睡觉、低电量走慢、音乐加速、通知探头" ];
    }
    if ([version isEqualToString:@"1.4.0"]) {
        return @[ @"宠物能点了：点一下跳一下，连点两下加速冲刺，长按让它停一会儿",
                  @"插上充电线，宠物会跑到岛下面睡觉，头顶冒 Zzz",
                  @"电量低于 20% 会走得慢一点，冒个电量低的提示",
                  @"放音乐的时候宠物跟着节奏颠，速度也快一些",
                  @"来通知时宠物会探头冒个铃铛，不挡通知本身的点击",
                  @"新增「互动」开关组，四项都能单独关掉" ];
    }
    if ([version isEqualToString:@"1.3.1"]) {
        return @[ @"修自定义图片导致安全模式：图片改用缩略图方式解码，最大只解 256px",
                  @"绘制加了异常保护，坏图/超大图不会再让桌面崩溃",
                  @"选完图会回读校验，存的图打不开就直接删掉并提示失败" ];
    }
    if ([version isEqualToString:@"1.3.0"]) {
        return @[ @"皮卡丘、开心猪各自独立开关，可以同时出现，也能只留一只",
                  @"新宠物「开心猪」上线：粉粉的小猪，卷尾巴、会甩腿",
                  @"自定义图片也变成独立开关，不再顶掉皮卡丘",
                  @"更新提示改到设置页里弹，不再盖在桌面上" ];
    }
    if ([version isEqualToString:@"1.2.0"]) {
        return @[ @"设置里的开关、速度、大小改完立刻生效",
                  @"相册选图改用系统相册选择器，另加「从剪贴板使用图片」",
                  @"换了新图标" ];
    }
    return @[ @"修复与优化若干细节" ];
}

- (void)showUpdateNoticeIfNeeded {
    CFPropertyListRef copied = CFPreferencesCopyAppValue(
        (__bridge CFStringRef)kIPSeenVersionKey, (__bridge CFStringRef)kIPDomain);
    NSString *seen = copied ? (__bridge_transfer NSString *)copied : nil;
    if (![seen isKindOfClass:[NSString class]]) seen = nil;
    if ([seen isEqualToString:kIPVersion]) return;

    CFPreferencesSetAppValue((__bridge CFStringRef)kIPSeenVersionKey,
                             (__bridge CFStringRef)kIPVersion,
                             (__bridge CFStringRef)kIPDomain);
    CFPreferencesAppSynchronize((__bridge CFStringRef)kIPDomain);

    NSArray<NSString *> *lines = [self changelogForVersion:kIPVersion];
    NSMutableString *message = [NSMutableString string];
    for (NSString *line in lines) {
        if (message.length > 0) [message appendString:@"\n"];
        [message appendFormat:@"· %@", line];
    }

    UIAlertController *alert = [UIAlertController
        alertControllerWithTitle:[NSString stringWithFormat:@"灵动岛宠物 %@ 更新内容", kIPVersion]
                         message:message
                  preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"知道了"
                                              style:UIAlertActionStyleDefault
                                            handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    [self showUpdateNoticeIfNeeded];
    [self showAutoRecoveredNoticeIfNeeded];
}

- (void)showAutoRecoveredNoticeIfNeeded {
    CFPropertyListRef copied = CFPreferencesCopyAppValue(
        (__bridge CFStringRef)@"autoRecovered", (__bridge CFStringRef)kIPDomain);
    NSNumber *flag = copied ? (__bridge_transfer NSNumber *)copied : nil;
    if (![flag isKindOfClass:[NSNumber class]] || !flag.boolValue) return;

    CFPreferencesSetAppValue((__bridge CFStringRef)@"autoRecovered",
                             (__bridge CFBooleanRef)kCFBooleanFalse,
                             (__bridge CFStringRef)kIPDomain);
    CFPreferencesAppSynchronize((__bridge CFStringRef)kIPDomain);
    [self reloadSpecifiers];

    // 更新提示可能正在弹，隔一会儿再弹，别抢同一个 present
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.2 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        [self showMessage:@"检测到连续几次启动都没撑住，插件已自动切到恢复模式，所有宠物先停下，桌面可以正常用。\n确认没问题后，把「恢复模式」关掉就能继续玩。"
                     title:@"已自动进入恢复模式"];
    });
}

- (void)showMessage:(NSString *)message title:(NSString *)title {
    UIAlertController *alert = [UIAlertController
        alertControllerWithTitle:title
                         message:message
                  preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"好"
                                              style:UIAlertActionStyleDefault
                                            handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

#pragma mark - 自定义图片

- (UIImage *)resizedImage:(UIImage *)image maxDimension:(CGFloat)maxDimension {
    CGSize size = image.size;
    if (size.width <= 0 || size.height <= 0) return image;
    CGFloat scale = MIN(1.0, maxDimension / MAX(size.width, size.height));
    if (scale >= 1.0) return image;

    CGSize targetSize = CGSizeMake(MAX(1.0, floor(size.width * scale)),
                                   MAX(1.0, floor(size.height * scale)));
    UIGraphicsBeginImageContextWithOptions(targetSize, NO, 1.0);
    [image drawInRect:CGRectMake(0, 0, targetSize.width, targetSize.height)];
    UIImage *resized = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return resized ?: image;
}

- (void)applyCustomImage:(UIImage *)image {
    if (!image) {
        [self showMessage:@"没有读到这张图片，换一张试试。" title:@"设置失败"];
        return;
    }

    UIImage *resized = [self resizedImage:image maxDimension:512.0];
    NSData *pngData = UIImagePNGRepresentation(resized);
    if (!pngData) {
        [self showMessage:@"这张图片转不了 PNG，换一张试试。" title:@"设置失败"];
        return;
    }

    NSFileManager *fileManager = [NSFileManager defaultManager];
    NSError *error = nil;
    BOOL saved = NO;
    for (int i = 0; i < kIPCustomImageDirectoryCount && !saved; i++) {
        NSString *directory = kIPCustomImageDirectories[i];
        [fileManager createDirectoryAtPath:directory
               withIntermediateDirectories:YES
                                attributes:nil
                                     error:NULL];
        NSString *path = [directory stringByAppendingPathComponent:@"custom.png"];
        saved = [pngData writeToFile:path options:NSDataWritingAtomic error:&error];
        if (saved) {
            // 回读校验：解码不了说明文件坏了（或不是合法 PNG），删掉重来，
            // 否则 SpringBoard 侧解码会直接崩进安全模式。
            CGImageSourceRef source = CGImageSourceCreateWithURL(
                (__bridge CFURLRef)[NSURL fileURLWithPath:path], NULL);
            if (source) {
                CGImageRef imageRef = CGImageSourceCreateImageAtIndex(source, 0, NULL);
                CFRelease(source);
                if (imageRef) {
                    CGImageRelease(imageRef);
                } else {
                    [fileManager removeItemAtPath:path error:nil];
                    saved = NO;
                }
            } else {
                [fileManager removeItemAtPath:path error:nil];
                saved = NO;
            }
        }
    }

    if (!saved) {
        NSString *message = error.localizedDescription ?: @"图片没存进去，请检查存储空间后重试。";
        [self showMessage:message title:@"设置失败"];
        return;
    }

    [self setPreferenceValue:@YES forKey:@"useCustomImage"];
    [self showMessage:@"已经换成你的图片了。回桌面看灵动岛，宠物会绕着边框跑。"
                title:@"设置成功"];
}

- (void)chooseCustomImage:(PSSpecifier *)specifier {
    // 设置 App 进程里 UIImagePickerController 常被沙盒/TCC 拦住，优先用
    // 跨进程的 PHPicker（系统相册选择器跑在独立进程里，不需要相册权限）。
    Class phpickerClass = NSClassFromString(@"PHPickerViewController");
    if (phpickerClass) {
        @try {
            PHPickerConfiguration *configuration = [[PHPickerConfiguration alloc] init];
            configuration.filter = [PHPickerFilter imagesFilter];
            configuration.selectionLimit = 1;
            PHPickerViewController *picker =
                [[phpickerClass alloc] initWithConfiguration:configuration];
            picker.delegate = self;
            [self presentViewController:picker animated:YES completion:nil];
            return;
        } @catch (__unused NSException *exception) {
            // 落到下面的老选择器
        }
    }

    if (![UIImagePickerController isSourceTypeAvailable:
            UIImagePickerControllerSourceTypePhotoLibrary]) {
        [self showMessage:@"这台设备现在打不开相册，可以用下面的「从剪贴板使用图片」。"
                    title:@"无法选择图片"];
        return;
    }

    @try {
        UIImagePickerController *picker = [[UIImagePickerController alloc] init];
        picker.sourceType = UIImagePickerControllerSourceTypePhotoLibrary;
        picker.allowsEditing = YES;
        picker.delegate = self;
        [self presentViewController:picker animated:YES completion:nil];
    } @catch (__unused NSException *exception) {
        [self showMessage:@"系统相册在这个界面打不开，请用下面的「从剪贴板使用图片」。"
                    title:@"无法选择图片"];
    }
}

- (void)picker:(PHPickerViewController *)picker
    didFinishPicking:(NSArray<PHPickerResult *> *)results {
    [picker dismissViewControllerAnimated:YES completion:nil];
    PHPickerResult *result = results.firstObject;
    if (!result) return;

    NSItemProvider *provider = result.itemProvider;
    [provider loadObjectOfClass:[UIImage class]
              completionHandler:^(__kindof id<NSItemProviderReading> object, NSError *error) {
        UIImage *image = [object isKindOfClass:[UIImage class]] ? (UIImage *)object : nil;
        dispatch_async(dispatch_get_main_queue(), ^{
            [self applyCustomImage:image];
        });
    }];
}

- (void)usePastedImage:(PSSpecifier *)specifier {
    UIImage *image = [UIPasteboard generalPasteboard].image;
    if (!image) {
        [self showMessage:@"剪贴板里没有图片。先在「照片」里长按图片选「拷贝」，再回来点这一行。"
                    title:@"剪贴板是空的"];
        return;
    }
    [self applyCustomImage:image];
}

- (void)imagePickerController:(UIImagePickerController *)picker
didFinishPickingMediaWithInfo:(NSDictionary<UIImagePickerControllerInfoKey, id> *)info {
    UIImage *image = info[UIImagePickerControllerEditedImage]
        ?: info[UIImagePickerControllerOriginalImage];
    [picker dismissViewControllerAnimated:YES completion:^{
        [self applyCustomImage:image];
    }];
}

- (void)imagePickerControllerDidCancel:(UIImagePickerController *)picker {
    [picker dismissViewControllerAnimated:YES completion:nil];
}

- (void)clearCustomImage:(PSSpecifier *)specifier {
    NSFileManager *fileManager = [NSFileManager defaultManager];
    for (int i = 0; i < kIPCustomImageDirectoryCount; i++) {
        NSString *path = [kIPCustomImageDirectories[i] stringByAppendingPathComponent:@"custom.png"];
        [fileManager removeItemAtPath:path error:nil];
    }
    [self setPreferenceValue:@NO forKey:@"useCustomImage"];
    [self showMessage:@"自定义图片已清除，恢复默认皮卡丘。" title:@"已清除"];
}

#pragma mark - 测试

- (void)testNotifyPet:(PSSpecifier *)specifier {
    // 发一条 Darwin 通知给 SpringBoard，让「通知叼信」立刻跑一趟，
    // 不用等真通知也能验证动画。
    CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                         (__bridge CFStringRef)@"com.jiboteng.islandpika/test",
                                         NULL, NULL, YES);
}

#pragma mark - 底部入口

- (void)resetAllSettings:(PSSpecifier *)specifier {
    NSDictionary *defaults = @{
        @"enabled": @YES,
        @"pikachuEnabled": @YES,
        @"pigEnabled": @NO,
        @"useCustomImage": @NO,
        @"lapsPerSecond": @0.3,
        @"sizeMultiplier": @1.0,
        @"interactive": @YES,
        @"chargingSleep": @YES,
        @"musicBoost": @YES,
        @"notificationPeek": @YES,
        @"chargePet": @NO,
        @"chargePetSize": @1.0,
        @"chargePetPercent": @YES,
        @"islandGlow": @NO,
        @"glowFlow": @YES,
        @"glowBars": @YES,
        @"glowWidth": @3.0,
        @"glowIntensity": @1.0,
        @"glowSpeed": @1.0,
        @"desktopPet": @NO,
        @"desktopPetSize": @1.0,
        @"desktopPetSpeed": @1.0,
        @"desktopPetTap": @YES,
        @"notifyPet": @NO,
        @"notifyPetSize": @1.0,
        @"notifyPetFromRight": @NO,
        @"simulatedIsland": @YES,
        @"avoidLandscape": @YES,
        @"avoidGame": @YES,
        @"recoveryMode": @NO,
        @"bootStreak": @0,
    };
    for (NSString *key in defaults) {
        CFPreferencesSetAppValue((__bridge CFStringRef)key,
                                 (__bridge CFPropertyListRef)defaults[key],
                                 (__bridge CFStringRef)kIPDomain);
    }
    CFPreferencesAppSynchronize((__bridge CFStringRef)kIPDomain);
    [self postPreferencesChanged];
    [self reloadSpecifiers];
    [self showMessage:@"开关和数值都回到默认了，自定义图片还留着（想清掉用上面的「清除自定义图片」）。"
                 title:@"已恢复默认设置"];
}

- (void)addSource:(PSSpecifier *)specifier {
    NSString *encoded = [kIPRepoURLString stringByAddingPercentEncodingWithAllowedCharacters:
                         [NSCharacterSet URLQueryAllowedCharacterSet]];
    NSURL *sileo = [NSURL URLWithString:[@"sileo://source/" stringByAppendingString:encoded]];
    UIPasteboard *pasteboard = [UIPasteboard generalPasteboard];
    pasteboard.string = kIPRepoURLString;

    [[UIApplication sharedApplication] openURL:sileo options:@{} completionHandler:^(BOOL ok) {
        if (ok) return;
        UIAlertController *alert =
            [UIAlertController alertControllerWithTitle:@"季伯源地址"
                                                message:[kIPRepoURLString stringByAppendingString:@"\n\n已复制到剪贴板，可在 Sileo 里添加。"]
                                         preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:@"好" style:UIAlertActionStyleDefault handler:nil]];
        [self presentViewController:alert animated:YES completion:nil];
    }];
}

- (void)joinQQGroup:(PSSpecifier *)specifier {
    NSURL *qq = [NSURL URLWithString:@"mqqapi://card/show_pslcard?src_type=internal"
                                    @"&version=1&uin=934601686&card_type=group&source=qrcode"];
    [[UIApplication sharedApplication] openURL:qq options:@{} completionHandler:^(BOOL ok) {
        if (ok) return;
        NSURL *web = [NSURL URLWithString:@"https://qun.qq.com/"];
        [[UIApplication sharedApplication] openURL:web options:@{} completionHandler:nil];
    }];
}

- (void)showSponsor:(PSSpecifier *)specifier {
    UIViewController *vc = [[UIViewController alloc] init];
    vc.modalPresentationStyle = UIModalPresentationOverFullScreen;
    vc.view.backgroundColor = [UIColor colorWithWhite:0 alpha:0.55];

    UIControl *backdrop = [[UIControl alloc] initWithFrame:vc.view.bounds];
    backdrop.backgroundColor = [UIColor clearColor];
    [backdrop addTarget:self action:@selector(closeSponsorPanel)
       forControlEvents:UIControlEventTouchUpInside];
    backdrop.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [vc.view addSubview:backdrop];

    UIView *card = [[UIView alloc] init];
    card.backgroundColor = [UIColor secondarySystemBackgroundColor];
    card.layer.cornerRadius = 16.0;
    card.layer.masksToBounds = YES;
    card.translatesAutoresizingMaskIntoConstraints = NO;
    [vc.view addSubview:card];

    UILabel *title = [[UILabel alloc] init];
    title.text = @"赞助一下（喝杯饮料）";
    title.font = [UIFont boldSystemFontOfSize:17];
    title.textAlignment = NSTextAlignmentCenter;
    title.translatesAutoresizingMaskIntoConstraints = NO;
    [card addSubview:title];

    UIImage *qrImage = [UIImage imageNamed:@"SponsorQR.png"
                                  inBundle:[NSBundle bundleForClass:[self class]]
             compatibleWithTraitCollection:nil];
    UIImageView *qr = [[UIImageView alloc] initWithImage:qrImage];
    qr.contentMode = UIViewContentModeScaleAspectFit;
    qr.layer.cornerRadius = 8.0;
    qr.layer.masksToBounds = YES;
    qr.translatesAutoresizingMaskIntoConstraints = NO;
    [card addSubview:qr];

    UILabel *hint = [[UILabel alloc] init];
    hint.text = @"微信扫一扫上面的二维码即可赞助，也可以截图后从相册选图付款";
    hint.font = [UIFont systemFontOfSize:13];
    hint.textColor = [UIColor secondaryLabelColor];
    hint.textAlignment = NSTextAlignmentCenter;
    hint.numberOfLines = 0;
    hint.translatesAutoresizingMaskIntoConstraints = NO;
    [card addSubview:hint];

    UIButton *close = [UIButton buttonWithType:UIButtonTypeSystem];
    [close setTitle:@"关闭" forState:UIControlStateNormal];
    close.titleLabel.font = [UIFont systemFontOfSize:15];
    [close addTarget:self action:@selector(closeSponsorPanel)
    forControlEvents:UIControlEventTouchUpInside];
    close.translatesAutoresizingMaskIntoConstraints = NO;
    [card addSubview:close];

    [NSLayoutConstraint activateConstraints:@[
        [card.centerXAnchor constraintEqualToAnchor:vc.view.centerXAnchor],
        [card.centerYAnchor constraintEqualToAnchor:vc.view.centerYAnchor],
        [card.widthAnchor constraintEqualToConstant:300.0],

        [title.topAnchor constraintEqualToAnchor:card.topAnchor constant:16.0],
        [title.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:16.0],
        [title.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-16.0],

        [qr.topAnchor constraintEqualToAnchor:title.bottomAnchor constant:12.0],
        [qr.centerXAnchor constraintEqualToAnchor:card.centerXAnchor],
        [qr.widthAnchor constraintEqualToConstant:200.0],
        [qr.heightAnchor constraintEqualToConstant:272.0],

        [hint.topAnchor constraintEqualToAnchor:qr.bottomAnchor constant:10.0],
        [hint.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:20.0],
        [hint.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-20.0],

        [close.topAnchor constraintEqualToAnchor:hint.bottomAnchor constant:6.0],
        [close.centerXAnchor constraintEqualToAnchor:card.centerXAnchor],
        [close.heightAnchor constraintEqualToConstant:40.0],
        [close.bottomAnchor constraintEqualToAnchor:card.bottomAnchor constant:-10.0],
    ]];

    [self presentViewController:vc animated:YES completion:nil];
}

- (void)closeSponsorPanel {
    [self dismissViewControllerAnimated:YES completion:nil];
}

@end
