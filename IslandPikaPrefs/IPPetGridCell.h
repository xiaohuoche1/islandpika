#import <UIKit/UIKit.h>

// 设置页里的「一排三格」宠物卡：一张预览图 + 名字 + 一个小开关。
// 只用 UITableViewCell + UIImageView + UILabel + UISwitch，
// 不碰 PSTableCell / PSListItemsCell 那些容易崩的控件。
@interface IPPetGridCell : UITableViewCell

// items 里每项是字典：style（NSNumber）、key（NSString）、title（NSString）、
// image（UIImage）、on（NSNumber）
- (void)configureWithItems:(NSArray<NSDictionary *> *)items;

@property (nonatomic, copy) void (^onToggle)(NSString *key, BOOL on);

@end
