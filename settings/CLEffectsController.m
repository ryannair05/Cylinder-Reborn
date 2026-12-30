#import "CLEffectsController.h"
#import "../Defines.h"
#import "CylinderSettings.h"
#if !TARGET_OS_SIMULATOR
#import <libroot.h>
#endif

@implementation CLEffectsController {
    UITableView *_tableView;
    NSArray<CLEffect *> *_effects;
    NSMutableArray<CLEffect *> *_selectedEffects;
}

static void CLScriptErrorsChanged(__unused CFNotificationCenterRef center, void *observer, __unused CFStringRef name,
                                  __unused const void *object, __unused CFDictionaryRef userInfo)
{
    [(__bridge CLEffectsController *)observer loadErrors];
}

- (void)loadView
{
    self.view = _tableView = CLSettingsTableView(self);
}

- (void)viewDidLoad
{
    [super viewDidLoad];
    self.navigationItem.title = LOCALIZE(@"EFFECTS", @"Effects");
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:LOCALIZE(@"RESET_EFFECTS", @"Clear")
                                                                              style:UIBarButtonItemStylePlain target:self action:@selector(clear:)];
    [self loadEffects];
    [self loadErrors];
    CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), (__bridge const void *)self, CLScriptErrorsChanged,
                                    (CFStringRef)kCylinderScriptErrors, NULL, CFNotificationSuspensionBehaviorCoalesce);
}

- (void)dealloc
{
    CFNotificationCenterRemoveEveryObserver(CFNotificationCenterGetDarwinNotifyCenter(), (__bridge const void *)self);
}

- (CylinderSettingsListController *)settingsController
{
    return (CylinderSettingsListController *)self.parentController;
}

/// The tweak reads the scripts from the same place: script_path() in luastuff.m.
static NSString *CLScriptsDirectory(void)
{
#if TARGET_OS_SIMULATOR
    return [NSHomeDirectory() stringByAppendingPathComponent:@"Library/Cylinder"];
#else
    return JBROOT_PATH_NSSTRING(@"/Library/Cylinder");
#endif
}

- (void)loadEffects
{
    NSString *root = CLScriptsDirectory();
    NSFileManager *manager = NSFileManager.defaultManager;
    NSMutableArray<CLEffect *> *effects = [NSMutableArray array];
    for (NSString *directory in [manager contentsOfDirectoryAtPath:root error:nil]) {
        for (NSString *file in [manager contentsOfDirectoryAtPath:[root stringByAppendingPathComponent:directory] error:nil]) {
            if (![file.pathExtension isEqualToString:@"lua"]) continue;
            [effects addObject:[[CLEffect alloc] initWithName:file.stringByDeletingPathExtension directory:directory]];
        }
    }
    [effects sortUsingComparator:^NSComparisonResult(CLEffect *a, CLEffect *b) {
        return [a.name localizedStandardCompare:b.name];
    }];
    _effects = effects;

    _selectedEffects = [NSMutableArray array];
    for (NSDictionary *dictionary in self.settingsController.effects) {
        CLEffect *effect = [self effectForDictionary:dictionary];
        if (effect) [_selectedEffects addObject:effect];
    }
}

- (CLEffect *)effectForDictionary:(NSDictionary *)dictionary
{
    for (CLEffect *effect in _effects) {
        if ([effect matchesDictionary:dictionary]) return effect;
    }
    return nil;
}

/// Marks the effects the tweak could not run.
- (void)loadErrors
{
    for (NSDictionary *result in [NSArray arrayWithContentsOfFile:CYLINDER_ERROR_FILE]) {
        [self effectForDictionary:result].broken = [result[ErrorBrokenKey] boolValue];
    }
    [_tableView reloadData];
}

- (void)saveEffects
{
    NSMutableArray<NSDictionary *> *effects = [NSMutableArray arrayWithCapacity:_selectedEffects.count];
    for (CLEffect *effect in _selectedEffects) {
        [effects addObject:@{PrefsEffectKey: effect.name, PrefsEffectDirKey: effect.directory}];
    }
    self.settingsController.effects = effects;
}

- (void)clear:(id)sender
{
    [_selectedEffects removeAllObjects];
    [_tableView reloadData];
    [self saveEffects];
}

#pragma mark - Table

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section
{
    return _effects.count;
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section
{
    return @"WARNING: combining certain 3D effects may cause lag";
}

- (void)updateCell:(UITableViewCell *)cell forEffect:(CLEffect *)effect
{
    cell.textLabel.text = effect.name;
    cell.detailTextLabel.text = effect.directory;
    cell.imageView.image = effect.broken ? [UIImage imageNamed:@"error" inBundle:[NSBundle bundleForClass:self.class] compatibleWithTraitCollection:nil] : nil;

    NSUInteger index = [_selectedEffects indexOfObjectIdenticalTo:effect];
    UILabel *number = (UILabel *)cell.accessoryView;
    number.text = index == NSNotFound ? nil : [NSString stringWithFormat:@"%lu", (unsigned long)index + 1];
    [number sizeToFit];
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath
{
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"Effect"];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"Effect"];
        cell.textLabel.adjustsFontSizeToFitWidth = YES;
        UILabel *number = [UILabel new];
        number.font = [UIFont systemFontOfSize:17];
        number.textColor = UIColor.systemBlueColor;
        cell.accessoryView = number;
    }
    [self updateCell:cell forEffect:_effects[indexPath.row]];
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath
{
    [tableView deselectRowAtIndexPath:indexPath animated:YES];

    CLEffect *effect = _effects[indexPath.row];
    if ([_selectedEffects containsObject:effect]) [_selectedEffects removeObject:effect];
    else [_selectedEffects addObject:effect];

    // Removing one renumbers those after it.
    for (NSIndexPath *visible in tableView.indexPathsForVisibleRows) {
        [self updateCell:[tableView cellForRowAtIndexPath:visible] forEffect:_effects[visible.row]];
    }
    [self saveEffects];
}

@end
