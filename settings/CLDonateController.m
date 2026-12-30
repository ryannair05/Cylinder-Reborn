#import "CLDonateController.h"
#import <AVFoundation/AVFoundation.h>
#import "../Defines.h"
#import "CylinderSettings.h"

enum {
    ThankYouSection,
    PayPalSection,
    SectionCount,
};

@implementation CLDonateController {
    AVAudioPlayer *_player;
}

- (void)loadView
{
    self.view = CLSettingsTableView(self);
}

- (void)viewDidLoad
{
    [super viewDidLoad];
    self.navigationItem.title = LOCALIZE(@"DONATE", @"Donate");
}

- (void)playThankYou
{
    if (!_player) {
        [AVAudioSession.sharedInstance setCategory:AVAudioSessionCategoryAmbient error:nil];
        NSURL *sound = [[NSBundle bundleForClass:self.class] URLForResource:@"iloveyou" withExtension:@"mp3"];
        _player = [[AVAudioPlayer alloc] initWithContentsOfURL:sound error:nil];
    }
    _player.currentTime = 0;
    [_player play];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView
{
    return SectionCount;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section
{
    return section == PayPalSection ? @"PayPal" : nil;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section
{
    return 1;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath
{
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
    cell.textLabel.numberOfLines = 0;
    if (indexPath.section == PayPalSection) {
        cell.textLabel.text = LOCALIZE(@"PAYPAL", @"Tap here to go to Safari and donate via PayPal");
    } else {
        cell.textLabel.text = [NSString stringWithFormat:@"❤❤❤❤ %@ ❤❤❤❤", LOCALIZE(@"THANK_YOU", @"Thank you")];
    }
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath
{
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.section == PayPalSection) {
        [UIApplication.sharedApplication openURL:[NSURL URLWithString:@"https://www.paypal.com/paypalme/ryannair05"] options:@{} completionHandler:nil];
    } else {
        [self playThankYou];
    }
}

@end
