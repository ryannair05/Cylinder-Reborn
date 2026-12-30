#import "CylinderSettings.h"
#import "../Defines.h"

static NSString *const EffectSpecifierID = @"effect";

UITableView *CLSettingsTableView(id<UITableViewDataSource, UITableViewDelegate> controller)
{
    UITableViewStyle style = UITableViewStyleGrouped;
    if (@available(iOS 13, *)) style = UITableViewStyleInsetGrouped;
    UITableView *tableView = [[UITableView alloc] initWithFrame:CGRectZero style:style];
    tableView.dataSource = controller;
    tableView.delegate = controller;
    return tableView;
}

@implementation CylinderSettingsListController {
    NSUserDefaults *_settings;
}

- (instancetype)init
{
    if (self = [super init]) {
        _settings = [[NSUserDefaults alloc] initWithSuiteName:@"com.ryannair05.cylinder"];
        [_settings registerDefaults:@{PrefsEffectKey: DEFAULT_EFFECTS}];
    }
    return self;
}

- (NSArray *)specifiers
{
    if (!_specifiers) _specifiers = [self loadSpecifiersFromPlistName:@"CylinderSettings" target:self];
    return _specifiers;
}

- (void)viewWillAppear:(BOOL)animated
{
    [super viewWillAppear:animated];
    [self reloadSpecifierID:EffectSpecifierID];
}

/// The effects in use, which the page shows next to "Effects".
- (NSString *)effectNames:(PSSpecifier *)specifier
{
    return [[self.effects valueForKey:PrefsEffectKey] componentsJoinedByString:@", "];
}

/// Not every translation has the footer, so it falls back to the English one.
- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section
{
    if (section != 1) return [super tableView:tableView titleForFooterInSection:section];
    NSBundle *bundle = [NSBundle bundleForClass:self.class];
    NSString *english = [bundle pathForResource:@"CylinderSettings" ofType:@"strings" inDirectory:nil forLocalization:@"en"];
    return LOCALIZE(@"FOOTER_TEXT", [NSDictionary dictionaryWithContentsOfFile:english][@"FOOTER_TEXT"]);
}

#pragma mark - Settings

- (NSArray<NSDictionary *> *)effects
{
    return [_settings arrayForKey:PrefsEffectKey];
}

- (void)setEffects:(NSArray<NSDictionary *> *)effects
{
    [_settings setObject:effects forKey:PrefsEffectKey];
    [_settings removeObjectForKey:PrefsSelectedFormulaKey];
    CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(), (CFStringRef)kCylinderSettingsChanged, NULL, NULL, YES);
}

- (NSDictionary *)formulas
{
    return [_settings dictionaryForKey:PrefsFormulaKey] ?: @{};
}

- (void)setFormulas:(NSDictionary *)formulas
{
    [_settings setObject:formulas forKey:PrefsFormulaKey];
}

- (NSString *)selectedFormula
{
    return [_settings stringForKey:PrefsSelectedFormulaKey];
}

- (void)setSelectedFormula:(NSString *)formula
{
    if (!formula) {
        // The effects in use stay as they are; they just no longer belong to a saved formula.
        [_settings removeObjectForKey:PrefsSelectedFormulaKey];
        return;
    }
    self.effects = self.formulas[formula];
    [_settings setObject:formula forKey:PrefsSelectedFormulaKey];
}

#pragma mark - Links

static void CLOpenURL(NSString *url)
{
    [UIApplication.sharedApplication openURL:[NSURL URLWithString:url] options:@{} completionHandler:nil];
}

- (void)visitBarrel:(id)sender
{
    CLOpenURL(@"cydia://package/com.aaronash.barrel");
}

- (void)visitRyan:(id)sender
{
    CLOpenURL(@"https://twitter.com/ryannair05");
}

- (void)visitTwitter:(id)sender
{
    CLOpenURL(@"https://twitter.com/rweichler");
}

- (void)visitGithub:(id)sender
{
    CLOpenURL(@"https://github.com/ryannair05/Cylinder-Reborn");
}

- (void)visitReddit:(id)sender
{
    BOOL apollo = [UIApplication.sharedApplication canOpenURL:[NSURL URLWithString:@"apollo://"]];
    CLOpenURL(apollo ? @"apollo://reddit.com/r/cylinder" : @"https://reddit.com/r/cylinder");
}

@end
