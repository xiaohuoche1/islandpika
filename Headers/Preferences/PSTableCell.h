#import <UIKit/UIKit.h>

// 编译期桩头：PSTableCell 由系统 Preferences 框架在运行时提供。
@interface PSTableCell : UITableViewCell
- (id)specifier;
- (id)initWithStyle:(UITableViewCellStyle)style
    reuseIdentifier:(NSString *)reuseIdentifier
          specifier:(id)specifier;
@end
