#import <UIKit/UIKit.h>
#if !TARGET_OS_SIMULATOR
#import <substrate.h>
#endif

#define PrefsEffectKey          @"effect"
#define PrefsEffectDirKey       @"effectFolder"
#define PrefsFormulaKey         @"formula"
#define PrefsSelectedFormulaKey @"selectedFormula"
#define PrefsEnabledKey         @"enabled"
#define PrefsRandomizedKey      @"randomized"
/// Added to a script's dictionary in the error file: whether it failed.
#define ErrorBrokenKey          @"broken"

#define DEFAULT_EFFECTS @[@{PrefsEffectKey: @"Cube (inside)", PrefsEffectDirKey: @"rweichler"}]

#define LOCALIZE(KEY, DEFAULT) [[NSBundle bundleForClass:CylinderSettingsListController.class] localizedStringForKey:KEY value:DEFAULT table:@"CylinderSettings"]

/// Settings tells SpringBoard to load the preferences again.
#define kCylinderSettingsChanged @"com.ryannair05.cylinder/settingsChanged"
/// SpringBoard tells Settings that it wrote which scripts failed to CYLINDER_ERROR_FILE.
#define kCylinderScriptErrors    @"com.ryannair05.cylinder/scriptErrors"

#define CYLINDER_LOG_DIR    "/var/mobile/Library/Logs/Cylinder"
#define CYLINDER_ERROR_FILE @CYLINDER_LOG_DIR "/.errornotify"
