#import "CLLinkCell.h"
#import <Preferences/PSSpecifier.h>

@implementation CLLinkCell

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier specifier:(PSSpecifier *)specifier
{
    return [super initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:reuseIdentifier specifier:specifier];
}

/// The link rows share their cells, so each fills in its own account.
- (void)refreshCellContentsWithSpecifier:(PSSpecifier *)specifier
{
    [super refreshCellContentsWithSpecifier:specifier];
    self.detailTextLabel.text = specifier.properties[@"accountName"];
    self.detailTextLabel.textColor = UIColor.grayColor;
}

@end
