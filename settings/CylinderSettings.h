#import <Preferences/PSListController.h>
#import <Preferences/PSSpecifier.h>
#import "CLEffect.h"

/// A table that looks like the main page's.
UITableView *CLSettingsTableView(id<UITableViewDataSource, UITableViewDelegate> controller);

@interface CylinderSettingsListController : PSListController
/// The effects in use, as the settings store them.
@property (nonatomic, copy) NSArray<NSDictionary *> *effects;
/// Saved combinations of effects by name.
@property (nonatomic, copy) NSDictionary<NSString *, NSArray<NSDictionary *> *> *formulas;
/// The formula whose effects are in use. Setting it puts them into use.
@property (nonatomic, copy) NSString *selectedFormula;
@end
