#import "IslandPikaPrefsListController.h"
#import "Preferences/PSSpecifier.h"
#import <notify.h>

static NSString *const kIPPrefsDomain = @"com.jiboteng.islandpika";
static NSString *const kIPPrefsNotification = @"com.jiboteng.islandpika/preferences.changed";
static NSString *const kIPRepoURLString = @"https://xiaohuoche1.github.io/jibo-repo/";

static NSInteger IPReadLevel(NSString *key) {
    CFPropertyListRef value = CFPreferencesCopyAppValue((__bridge CFStringRef)key,
                                                        (__bridge CFStringRef)kIPPrefsDomain);
    NSInteger level = value ? [(__bridge NSNumber *)value integerValue] : 1;
    if (value) CFRelease(value);
    if (level < 0 || level > 3) level = 1;
    return level;
}

static void IPWriteLevel(NSString *key, NSInteger level) {
    CFPreferencesSetAppValue((__bridge CFStringRef)key,
                             (__bridge CFPropertyListRef)@(level),
                             (__bridge CFStringRef)kIPPrefsDomain);
    CFPreferencesAppSynchronize((__bridge CFStringRef)kIPPrefsDomain);
    notify_post(kIPPrefsNotification.UTF8String);
}

@implementation IslandPikaPrefsListController

- (id)specifiers {
    if (_specifiers == nil) {
        _specifiers = [[self loadSpecifiersFromPlistName:@"Root" target:self] retain];
    }
    return _specifiers;
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self refreshCheckmarks];
}

- (void)refreshCheckmarks {
    NSArray *speedTitles = @[@"慢悠悠", @"正常", @"快跑", @"闪电冲刺"];
    NSArray *sizeTitles = @[@"小", @"正常", @"大", @"特大"];
    NSInteger speed = IPReadLevel(@"speedLevel");
    NSInteger size = IPReadLevel(@"sizeLevel");

    for (NSInteger i = 0; i < 4; i++) {
        PSSpecifier *row = [self specifierForID:[NSString stringWithFormat:@"speed-%ld", (long)i]];
        if (row) {
            NSString *title = speedTitles[i];
            [row setProperty:(i == speed ? [@"✓ " stringByAppendingString:title] : title)
                      forKey:@"label"];
        }
        row = [self specifierForID:[NSString stringWithFormat:@"size-%ld", (long)i]];
        if (row) {
            NSString *title = sizeTitles[i];
            [row setProperty:(i == size ? [@"✓ " stringByAppendingString:title] : title)
                      forKey:@"label"];
        }
    }
    [self reloadSpecifiers];
}

- (void)setSpeedLevel:(PSSpecifier *)specifier {
    NSNumber *level = [specifier propertyForKey:@"level"];
    if (![level isKindOfClass:[NSNumber class]]) return;
    IPWriteLevel(@"speedLevel", level.integerValue);
    [self refreshCheckmarks];
}

- (void)setSizeLevel:(PSSpecifier *)specifier {
    NSNumber *level = [specifier propertyForKey:@"level"];
    if (![level isKindOfClass:[NSNumber class]]) return;
    IPWriteLevel(@"sizeLevel", level.integerValue);
    [self refreshCheckmarks];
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
