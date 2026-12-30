#import "CLFormulasController.h"
#import "../Defines.h"
#import "CylinderSettings.h"

enum {
    AddSection,
    FormulaSection,
    SectionCount,
};

@implementation CLFormulasController {
    UITableView *_tableView;
    NSArray<NSString *> *_names;
}

- (void)loadView
{
    self.view = _tableView = CLSettingsTableView(self);
}

- (void)viewDidLoad
{
    [super viewDidLoad];
    self.navigationItem.title = LOCALIZE(@"FORMULAS", @"Formulas");
    self.navigationItem.rightBarButtonItem = self.editButtonItem;
    [self loadNames];
}

- (void)setEditing:(BOOL)editing animated:(BOOL)animated
{
    [super setEditing:editing animated:animated];
    [_tableView setEditing:editing animated:animated];
}

- (CylinderSettingsListController *)settingsController
{
    return (CylinderSettingsListController *)self.parentController;
}

- (void)loadNames
{
    _names = [self.settingsController.formulas.allKeys sortedArrayUsingSelector:@selector(localizedStandardCompare:)];
}

#pragma mark - Creating

- (void)askForName
{
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:nil
        message:LOCALIZE(@"CREATE_FORMULA_INFO", @"The new formula will have whatever effects you have enabled right now.")
        preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *field) {
        field.placeholder = LOCALIZE(@"FORMULA_NAME", @"Formula name");
    }];

    __weak UIAlertController *weakAlert = alert;
    [alert addAction:[UIAlertAction actionWithTitle:LOCALIZE(@"CREATE_FORMULA", @"Create Formula") style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        NSString *name = weakAlert.textFields.firstObject.text;
        if (self.settingsController.formulas[name]) [self askToOverwrite:name];
        else if (name.length) [self createFormulaWithName:name];
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:LOCALIZE(@"CANCEL", @"Cancel") style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)askToOverwrite:(NSString *)name
{
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:nil
        message:LOCALIZE(@"FORMULA_ALREADY_EXISTS", @"A formula with that name already exists.") preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:LOCALIZE(@"OVERWRITE_IT", @"Overwrite it") style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action) {
        [self createFormulaWithName:name];
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:LOCALIZE(@"CANCEL", @"Cancel") style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)createFormulaWithName:(NSString *)name
{
    CylinderSettingsListController *controller = self.settingsController;
    NSMutableDictionary *formulas = [controller.formulas mutableCopy];
    formulas[name] = controller.effects;
    controller.formulas = formulas;
    controller.selectedFormula = name;
    [self loadNames];
    [_tableView reloadData];
}

- (void)explainNoEffects
{
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:LOCALIZE(@"NO_EFFECTS_ENABLED_TITLE", @"You have no effects enabled!")
        message:LOCALIZE(@"NO_EFFECTS_ENABLED_DESC", @"Go back to the effects list, enable some effects, then come back here and create a new formula.")
        preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:LOCALIZE(@"NO_EFFECTS_ENABLED_OK", @"Aight cool") style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

#pragma mark - Table

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView
{
    return SectionCount;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section
{
    return section == AddSection ? 1 : _names.count;
}

- (BOOL)tableView:(UITableView *)tableView canEditRowAtIndexPath:(NSIndexPath *)indexPath
{
    return indexPath.section == FormulaSection;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath
{
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"Formula"];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"Formula"];
        cell.textLabel.adjustsFontSizeToFitWidth = YES;
    }

    if (indexPath.section == AddSection) {
        cell.textLabel.text = LOCALIZE(@"CREATE_NEW_FORMULA", @"Create new formula");
        UIImage *plus = [UIImage imageNamed:@"plus" inBundle:[NSBundle bundleForClass:self.class] compatibleWithTraitCollection:nil];
        cell.imageView.image = [plus imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
        cell.accessoryType = UITableViewCellAccessoryNone;
    } else {
        NSString *name = _names[indexPath.row];
        BOOL selected = [name isEqualToString:self.settingsController.selectedFormula];
        cell.textLabel.text = name;
        cell.imageView.image = nil;
        cell.accessoryType = selected ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone;
    }
    return cell;
}

- (void)tableView:(UITableView *)tableView commitEditingStyle:(UITableViewCellEditingStyle)style forRowAtIndexPath:(NSIndexPath *)indexPath
{
    CylinderSettingsListController *controller = self.settingsController;
    NSString *name = _names[indexPath.row];
    NSMutableDictionary *formulas = [controller.formulas mutableCopy];
    [formulas removeObjectForKey:name];
    controller.formulas = formulas;
    if ([controller.selectedFormula isEqualToString:name]) controller.selectedFormula = nil;
    [self loadNames];
    [tableView deleteRowsAtIndexPaths:@[indexPath] withRowAnimation:UITableViewRowAnimationAutomatic];
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath
{
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.section == FormulaSection) {
        self.settingsController.selectedFormula = _names[indexPath.row];
        [tableView reloadData];
    } else if (self.settingsController.effects.count) {
        [self askForName];
    } else {
        [self explainNoEffects];
    }
}

@end
