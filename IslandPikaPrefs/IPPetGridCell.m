#import "IPPetGridCell.h"

static const CGFloat kIPGridMargin = 10.0;
static const CGFloat kIPGridGap = 8.0;
static const NSInteger kIPGridColumns = 3;

#pragma mark - 单格

@interface IPPetTileView : UIView
@property (nonatomic, strong) UIImageView *iconView;
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UISwitch *switcher;
@property (nonatomic, copy) NSString *prefKey;
@property (nonatomic, copy) void (^onChange)(NSString *key, BOOL on);
@end

@implementation IPPetTileView

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.backgroundColor = [UIColor secondarySystemGroupedBackgroundColor];
        self.layer.cornerRadius = 12.0;
        self.layer.masksToBounds = YES;
        self.layer.borderWidth = 0.5;
        self.layer.borderColor = [UIColor separatorColor].CGColor;

        _iconView = [[UIImageView alloc] initWithFrame:CGRectZero];
        _iconView.contentMode = UIViewContentModeScaleAspectFit;
        [self addSubview:_iconView];

        _titleLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        _titleLabel.font = [UIFont systemFontOfSize:12.0 weight:UIFontWeightMedium];
        _titleLabel.textColor = [UIColor labelColor];
        _titleLabel.textAlignment = NSTextAlignmentCenter;
        _titleLabel.opaque = NO;
        _titleLabel.backgroundColor = [UIColor clearColor];
        [self addSubview:_titleLabel];

        _switcher = [[UISwitch alloc] initWithFrame:CGRectMake(0, 0, 51.0, 31.0)];
        _switcher.transform = CGAffineTransformMakeScale(0.62, 0.62);
        [_switcher addTarget:self
                       action:@selector(switchChanged:)
             forControlEvents:UIControlEventValueChanged];
        [self addSubview:_switcher];

        UITapGestureRecognizer *tap =
            [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(tileTapped)];
        [self addGestureRecognizer:tap];
    }
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = CGRectGetWidth(self.bounds);
    CGFloat height = CGRectGetHeight(self.bounds);
    CGFloat iconSide = MIN(42.0, width - 16.0);
    if (iconSide < 24.0) iconSide = 24.0;
    self.iconView.frame = CGRectMake((width - iconSide) / 2.0, 9.0, iconSide, iconSide);
    self.titleLabel.frame = CGRectMake(2.0, CGRectGetMaxY(self.iconView.frame) + 2.0,
                                       width - 4.0, 16.0);
    CGFloat switchY = MAX(CGRectGetMaxY(self.titleLabel.frame) + 2.0,
                          height - 26.0);
    self.switcher.center = CGPointMake(width / 2.0, switchY + 13.0);
}

- (void)switchChanged:(UISwitch *)sender {
    if (self.onChange) self.onChange(self.prefKey, sender.isOn);
}

- (void)tileTapped {
    BOOL newValue = !self.switcher.isOn;
    [self.switcher setOn:newValue animated:YES];
    if (self.onChange) self.onChange(self.prefKey, newValue);
}

@end

#pragma mark - 一排三格

@interface IPPetGridCell ()
@property (nonatomic, strong) NSMutableArray<IPPetTileView *> *tiles;
@end

@implementation IPPetGridCell

- (instancetype)initWithStyle:(UITableViewCellStyle)style
              reuseIdentifier:(NSString *)reuseIdentifier {
    self = [super initWithStyle:style reuseIdentifier:reuseIdentifier];
    if (self) {
        self.backgroundColor = [UIColor clearColor];
        self.contentView.backgroundColor = [UIColor clearColor];
        self.selectionStyle = UITableViewCellSelectionStyleNone;
        _tiles = [NSMutableArray array];
    }
    return self;
}

- (void)prepareForReuse {
    [super prepareForReuse];
    for (IPPetTileView *tile in self.tiles) {
        [tile removeFromSuperview];
    }
    [self.tiles removeAllObjects];
}

- (void)configureWithItems:(NSArray<NSDictionary *> *)items {
    for (IPPetTileView *tile in self.tiles) {
        [tile removeFromSuperview];
    }
    [self.tiles removeAllObjects];

    __weak typeof(self) weakSelf = self;
    NSInteger count = MIN((NSInteger)items.count, kIPGridColumns);
    for (NSInteger i = 0; i < count; i++) {
        NSDictionary *item = items[(NSUInteger)i];
        IPPetTileView *tile = [[IPPetTileView alloc] initWithFrame:CGRectZero];
        tile.prefKey = item[@"key"];
        tile.titleLabel.text = item[@"title"];
        tile.iconView.image = item[@"image"];
        NSNumber *on = item[@"on"];
        [tile.switcher setOn:(on ? on.boolValue : NO) animated:NO];
        tile.onChange = ^(NSString *key, BOOL value) {
            IPPetGridCell *strongSelf = weakSelf;
            if (strongSelf.onToggle) strongSelf.onToggle(key, value);
        };
        [self.contentView addSubview:tile];
        [self.tiles addObject:tile];
    }
    [self setNeedsLayout];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = CGRectGetWidth(self.bounds);
    CGFloat height = CGRectGetHeight(self.bounds);
    CGFloat usable = width - kIPGridMargin * 2.0 - kIPGridGap * (kIPGridColumns - 1);
    CGFloat tileWidth = floor(usable / kIPGridColumns);
    if (tileWidth < 60.0) tileWidth = 60.0;
    CGFloat tileHeight = MAX(height - 8.0, 60.0);

    for (NSInteger i = 0; i < (NSInteger)self.tiles.count; i++) {
        IPPetTileView *tile = self.tiles[(NSUInteger)i];
        CGFloat x = kIPGridMargin + i * (tileWidth + kIPGridGap);
        tile.frame = CGRectMake(x, 4.0, tileWidth, tileHeight);
    }
}

@end
