#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>

@class SBFolderView;
@class SBIconListView;

NS_ASSUME_NONNULL_BEGIN

/// Logging for tracking down issues like #23, built only with `make package CYLINDER_DEBUG=1`. Everything goes to
/// /var/mobile/Library/Logs/Cylinder/debug.log. It formats several strings on every scroll frame and scans the pages
/// every few seconds, so other builds leave all of it out: the calls below compile to nothing and their arguments
/// are never evaluated.
#ifdef CYLINDER_DEBUG
#define CYLINDER_DEBUG_ENABLED 1
#else
#define CYLINDER_DEBUG_ENABLED 0
#endif


void CylinderDebugWriteLog(NSString *format, ...) NS_FORMAT_FUNCTION(1, 2);
#define CylinderDebugLog(...) do { if (CYLINDER_DEBUG_ENABLED) CylinderDebugWriteLog(__VA_ARGS__); } while (0)

/// The calling stack without this function, trimmed to `depth` frames.
NSString *CylinderDebugBacktrace(NSUInteger depth);
NSString *CylinderDebugDescribeTransform(CATransform3D t);
NSString *CylinderDebugDescribeView(UIView *_Nullable view);
NSString *CylinderDebugDescribeFolderScrollState(SBFolderView *_Nullable folderView);

#if CYLINDER_DEBUG_ENABLED

/// Logs the environment, dumps SpringBoard's runtime and installs the logging-only hooks.
void CylinderDebugInstall(void);
/// Starts the watchdog once SpringBoard has launched.
void CylinderDebugDidFinishLaunching(void);

/// Pages seen by SpringBoard layout, scanned for icons left in a modified state.
void CylinderDebugRegisterPage(SBIconListView *page);
/// Logs every icon on visible pages whose transform, alpha, opacity, superview or highlight is unusual.
/// Only logs when the result differs from the previous scan unless `force` is set.
void CylinderDebugScanPages(NSString *reason, BOOL force);
#else
static inline void CylinderDebugInstall(void) {}
static inline void CylinderDebugDidFinishLaunching(void) {}
#define CylinderDebugScanPages(...) do {} while (0)
#endif

NS_ASSUME_NONNULL_END
