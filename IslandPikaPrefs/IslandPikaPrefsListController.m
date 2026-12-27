#import "IslandPikaPrefsListController.h"
#import "Preferences/PSTableCell.h"
#import <notify.h>

static NSString *const kIPPrefsDomain = @"com.jiboteng.islandpika";
static NSString *const kIPPrefsNotification = @"com.jiboteng.islandpika/preferences.changed";

@implementation IslandPikaPrefsListController

- (id)specifiers {
    if (_specifiers == nil) {
        _specifiers = [[self loadSpecifiersFromPlistName:@"Root" target:self] retain];
    }
    return _specifiers;
}

@end

#pragma mark - 分段选择单元

@interface IPSegmentCell : PSTableCell
@end

@implementation IPSegmentCell {
    UILabel *_titleLabel;
    UISegmentedControl *_segment;
    NSString *_prefsKey;
}

- (instancetype)initWithStyle:(UITableViewCellStyle)style
              reuseIdentifier:(NSString *)reuseIdentifier
                    specifier:(id)specifier {
    self = [super initWithStyle:style reuseIdentifier:reuseIdentifier specifier:specifier];
    if (self) {
        self.selectionStyle = UITableViewCellSelectionStyleNone;

        id label = [specifier propertyForKey:@"label"];
        id key = [specifier propertyForKey:@"key"];
        id options = [specifier propertyForKey:@"options"];
        _prefsKey = [key isKindOfClass:[NSString class]] ? [key copy] : nil;

        _titleLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        _titleLabel.text = [label isKindOfClass:[NSString class]] ? label : @"";
        _titleLabel.font = [UIFont systemFontOfSize:17.0];
        [self.contentView addSubview:_titleLabel];

        NSArray *titles = [options isKindOfClass:[NSArray class]] ? options : @[];
        _segment = [[UISegmentedControl alloc] initWithItems:titles];
        _segment.selectedSegmentIndex = [self currentIndexWithCount:titles.count];
        [_segment addTarget:self
                     action:@selector(segmentChanged:)
           forControlEvents:UIControlEventValueChanged];
        [self.contentView addSubview:_segment];
    }
    return self;
}

- (NSInteger)currentIndexWithCount:(NSUInteger)count {
    if (_prefsKey.length == 0 || count == 0) return 0;
    CFPropertyListRef value = CFPreferencesCopyAppValue((__bridge CFStringRef)_prefsKey,
                                                        (__bridge CFStringRef)kIPPrefsDomain);
    NSInteger index = value ? [(__bridge NSNumber *)value integerValue] : 1;
    if (value) CFRelease(value);
    if (index < 0 || index >= (NSInteger)count) index = 0;
    return index;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGRect bounds = self.contentView.bounds;
    CGFloat padding = 16.0;
    CGFloat segmentWidth = MIN(CGRectGetWidth(bounds) * 0.56, 232.0);
    _titleLabel.frame = CGRectMake(padding, 0.0,
                                   CGRectGetWidth(bounds) - segmentWidth - padding * 2.0,
                                   CGRectGetHeight(bounds));
    _segment.frame = CGRectMake(CGRectGetWidth(bounds) - segmentWidth - padding,
                                (CGRectGetHeight(bounds) - 32.0) / 2.0,
                                segmentWidth, 32.0);
}

- (void)segmentChanged:(UISegmentedControl *)sender {
    if (_prefsKey.length == 0) return;
    NSInteger index = sender.selectedSegmentIndex;
    CFPreferencesSetAppValue((__bridge CFStringRef)_prefsKey,
                             (__bridge CFPropertyListRef)@(index),
                             (__bridge CFStringRef)kIPPrefsDomain);
    CFPreferencesAppSynchronize((__bridge CFStringRef)kIPPrefsDomain);
    notify_post(kIPPrefsNotification.UTF8String);
}

@end
