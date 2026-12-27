#import "IslandPikaPrefsListController.h"
#import "Preferences/PSSpecifier.h"
#import <notify.h>

static NSString *const kIPPrefsDomain = @"com.jiboteng.islandpika";
static NSString *const kIPPrefsNotification = @"com.jiboteng.islandpika/preferences.changed";

// PSButtonCell 是系统 Preferences 里的标准行类型，这里按名字声明常量。
static NSString *const kIPButtonCell = @"PSButtonCell";

#pragma mark - 主页面

static NSString *const kIPRepoURLString = @"https://xiaohuoche1.github.io/jibo-repo/";

@implementation IslandPikaPrefsListController

- (id)specifiers {
    if (_specifiers == nil) {
        _specifiers = [[self loadSpecifiersFromPlistName:@"Root" target:self] retain];
    }
    return _specifiers;
}

#pragma mark - 底部入口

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
    hint.text = @"微信扫一扫上面的二维码即可赞助";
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
        [qr.heightAnchor constraintEqualToConstant:240.0],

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

#pragma mark - 档位选择页（用系统 PSButtonCell 行，点一行就写入）

@interface IPLevelController : PSListController
- (NSString *)prefsKey;
- (NSArray<NSString *> *)levelTitles;
@end

@implementation IPLevelController

- (NSInteger)currentLevel {
    CFPropertyListRef value = CFPreferencesCopyAppValue((__bridge CFStringRef)[self prefsKey],
                                                        (__bridge CFStringRef)kIPPrefsDomain);
    NSInteger level = value ? [(__bridge NSNumber *)value integerValue] : 1;
    if (value) CFRelease(value);
    if (level < 0 || level >= (NSInteger)[self levelTitles].count) level = 1;
    return level;
}

- (void)writeLevel:(NSInteger)level {
    CFPreferencesSetAppValue((__bridge CFStringRef)[self prefsKey],
                             (__bridge CFPropertyListRef)@(level),
                             (__bridge CFStringRef)kIPPrefsDomain);
    CFPreferencesAppSynchronize((__bridge CFStringRef)kIPPrefsDomain);
    notify_post(kIPPrefsNotification.UTF8String);
}

- (id)specifiers {
    if (_specifiers != nil) return _specifiers;

    NSMutableArray *list = [NSMutableArray array];
    PSSpecifier *group = [PSSpecifier groupSpecifierWithName:nil];
    if (group) [list addObject:group];

    NSArray<NSString *> *titles = [self levelTitles];
    NSInteger current = [self currentLevel];
    for (NSUInteger i = 0; i < titles.count; i++) {
        NSString *title = titles[i];
        if ((NSInteger)i == current) {
            title = [@"✓ " stringByAppendingString:title];
        }
        PSSpecifier *row = [PSSpecifier preferenceSpecifierNamed:title
                                                         target:self
                                                            set:NULL
                                                            get:NULL
                                                         detail:nil
                                                           cell:kIPButtonCell
                                                           edit:nil];
        [row setProperty:@(i) forKey:@"level"];
        [row setProperty:@YES forKey:@"enabled"];
        [row setButtonAction:@selector(rowTapped:)];
        [list addObject:row];
    }

    _specifiers = [list retain];
    return _specifiers;
}

- (void)rowTapped:(PSSpecifier *)specifier {
    NSNumber *level = [specifier propertyForKey:@"level"];
    if (![level isKindOfClass:[NSNumber class]]) return;
    [self writeLevel:level.integerValue];
    [self reloadSpecifiers];
}

- (NSString *)prefsKey { return @"speedLevel"; }
- (NSArray<NSString *> *)levelTitles { return @[]; }

@end

@implementation IPSpeedController

- (NSString *)prefsKey { return @"speedLevel"; }

- (NSArray<NSString *> *)levelTitles {
    return @[@"慢悠悠", @"正常", @"快跑", @"闪电冲刺"];
}

@end

@implementation IPSizeController

- (NSString *)prefsKey { return @"sizeLevel"; }

- (NSArray<NSString *> *)levelTitles {
    return @[@"小", @"正常", @"大", @"特大"];
}

@end

// 防止两个 detail 控制器类被链接器当死代码裁掉
__attribute__((used)) static void IPKeepDetailControllers(void) {
    (void)[IPSpeedController class];
    (void)[IPSizeController class];
}
