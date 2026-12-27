#import "IslandPikaPrefsListController.h"
#import "Preferences/PSSpecifier.h"
#import <notify.h>

static NSString *const kIPPrefsDomain = @"com.jiboteng.islandpika";
static NSString *const kIPPrefsNotification = @"com.jiboteng.islandpika/preferences.changed";

// PSButtonCell 是系统 Preferences 里的标准行类型，这里按名字声明常量。
static NSString *const kIPButtonCell = @"PSButtonCell";

#pragma mark - 主页面

@implementation IslandPikaPrefsListController

- (id)specifiers {
    if (_specifiers == nil) {
        _specifiers = [[self loadSpecifiersFromPlistName:@"Root" target:self] retain];
    }
    return _specifiers;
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
