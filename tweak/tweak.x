#import "tweak.h"
#import "luastuff.h"
#import "../Defines.h"
#import "CylinderPageContext.h"
#import "CylinderPageCoordinator.h"
#import "CylinderTransitionCoordinator.h"
#import "CylinderDebug.h"

#import <objc/runtime.h>

static BOOL _enabled;

#ifdef CYLINDER_SIMJECT
extern BOOL CylinderHarnessDisableChurn;
#endif

/// Each change below undoes part of the page's effect, which the next commit would otherwise show unanimated
/// for as long as no scroll frame arrives, such as when a fly-in ends under a finger held still.
%hook SBIconListView
- (void)willRemoveSubview:(UIView *)subview
{
#ifdef CYLINDER_SIMJECT
    if (CylinderHarnessDisableChurn) {
        %orig;
        return;
    }
#endif
    CylinderPageContext *context = [CylinderPageContext existingContextForPage:self];
    [context subviewWillLeave:subview];
    if (context) CylinderActiveFolderScrollNeedsReapply();
    %orig;
}

- (void)didAddSubview:(UIView *)subview
{
    %orig;
#ifdef CYLINDER_SIMJECT
    if (CylinderHarnessDisableChurn) return;
#endif
    CylinderPageContext *context = [CylinderPageContext existingContextForPage:self];
    [context subviewDidJoin];
    if (context) CylinderActiveFolderScrollNeedsReapply();
}

- (void)setIconsNeedLayout
{
    if ([CylinderPageContext pageWillLayOutIcons:self]) CylinderActiveFolderScrollNeedsReapply();
    %orig;
}
%end

%hook SBIconView
- (void)willMoveToSuperview:(UIView *)superview
{
    if (superview != self.superview) [CylinderPageContext iconViewWillMove:self];
    %orig;
}
%end

/// The App Library and Control Center show their icons in folder views too, but scroll them down, where no effect applies.
static BOOL CylinderPagesSideways(UIScrollView *scrollView)
{
    return scrollView.contentSize.height <= CGRectGetHeight(scrollView.bounds);
}

%hook SBFolderView
- (void)scrollViewDidScroll:(SBIconScrollView *)scrollView
{
    %orig;
    if (!_enabled || !CylinderPagesSideways(scrollView)) return;

    _enabled = CylinderHandleFolderScroll(self, scrollView);
    if (!_enabled) {
        CylinderDebugLog(@"[prefs] every script failed, Cylinder disabled until settings change");
        CylinderFinishActiveFolderScroll("every script failed");
    }
}
%end

#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wunguarded-availability-new"

/// Keeps the icon or folder that flies back to the Home Screen on its icon while the page scrolls.
%group TransitionHooks
%hook SBIconView
- (void)prepareToCrossfadeImageWithView:(UIView *)view
                            anchorPoint:(CGPoint)anchorPoint
                                options:(SBIconViewCrossfadeOptions)options
{
    %orig;
    CylinderDebugLog(@"[transition] prepareToCrossfadeImageWithView options=0x%lx icon=%@ crossfadeView=%@ %@",
                     (unsigned long)options, CylinderDebugDescribeView(self), NSStringFromClass(view.class), CylinderDebugSessionDescription());
    if (options & SBIconViewCrossfadeOptionMasksCorners) CylinderTransitionPrepared(self);
}

- (void)cleanupAfterCrossfade
{
    CylinderDebugLog(@"[transition] cleanupAfterCrossfade %@", CylinderDebugDescribeView(self));
    CylinderTransitionWillCleanup(self);
    %orig;
}
%end

%hook SBFluidSwitcherViewController
- (void)_temporarilyHideMatchMovedZoomDownAnimationViewAnimated:(BOOL)animated
{
    CylinderDebugLog(@"[transition] _temporarilyHideMatchMovedZoomDownAnimationViewAnimated:%d", animated);
    CylinderTransitionWillBeHiddenBySpringBoard();
    %orig;
}
%end

%hook SBFolderIconZoomAnimator
- (void)_setupMatchMoveAnimation
{
    %orig;
    CylinderTransitionFolderPrepared(self);
}

- (void)_cleanupAnimation
{
    CylinderTransitionFolderWillCleanup(self);
    %orig;
}
%end
%end

/// SpringBoard only builds the icons on screen, but an effect can show any icon of a page in view. The extra width
/// counts the next page as in view once a swipe has settled, so its icons are built then instead of in the first
/// frame of the next swipe, which took more than one frame's time.
%group VisibilityHooks
%hook SBFolderView
- (SBIconVisibilityHandling)iconVisibilityHandling
{
    return _enabled && CylinderPagesSideways(self.scrollView) ? SBIconVisibilityHandlingNone : %orig;
}

- (CGFloat)additionalScrollWidthToKeepVisibleInOneDirection
{
    CGFloat width = %orig;
    return _enabled && CylinderPagesSideways(self.scrollView) ? width + 1 : width;
}
%end
%end

#pragma clang diagnostic pop

static void loadPrefs(void)
{
    CylinderFinishActiveFolderScroll("preferences loaded");
    NSUserDefaults *settings = [[NSUserDefaults alloc] initWithSuiteName:@"com.ryannair05.cylinder"];
    [settings registerDefaults:@{
        PrefsEnabledKey: @YES,
        PrefsRandomizedKey: @NO,
        PrefsEffectKey: DEFAULT_EFFECTS,
    }];

    if (![settings boolForKey:PrefsEnabledKey])
    {
        close_lua();
        _enabled = NO;
    }
    else
    {
        BOOL random = [settings boolForKey:PrefsRandomizedKey];
        NSArray *effects = [settings arrayForKey:PrefsEffectKey];
#ifdef CYLINDER_SIMJECT
        NSLog(@"[CylinderSimject] initializing Lua with effects: %@; randomized: %@", effects, random ? @"YES" : @"NO");
#endif
        _enabled = init_lua(effects, random);
    }
    CylinderDebugLog(@"[prefs] enabled=%d randomized=%d effects=%@ -> running=%d",
                     [settings boolForKey:PrefsEnabledKey], [settings boolForKey:PrefsRandomizedKey],
                     [[settings arrayForKey:PrefsEffectKey] valueForKey:PrefsEffectKey], _enabled);
}

static void CylinderPreferencesChanged(__unused CFNotificationCenterRef center,
                                       __unused void *observer,
                                       __unused CFStringRef name,
                                       __unused const void *object,
                                       __unused CFDictionaryRef userInfo)
{
    loadPrefs();
}

/// Defers Lua initialization because create_state() reads UIScreen through PERSPECTIVE_DISTANCE;
/// doing that from the tweak constructor causes SpringBoard to bootloop.
%hook SpringBoard
-(void)applicationDidFinishLaunching:(id)application 
{
    %orig;
    CylinderDebugDidFinishLaunching();
    loadPrefs();
#ifdef CYLINDER_SIMJECT
    NSLog(@"[CylinderSimject] SpringBoard finished launching; Cylinder is enabled: %@", _enabled ? @"YES" : @"NO");
#endif
    CylinderDebugScanPages(@"after launch", YES);
}
%end

%ctor{
    CylinderDebugInstall();
    %init;

    if (@available(iOS 13, *)) {
        %init(VisibilityHooks);
    }
    if (@available(iOS 14, *)) {
        %init(TransitionHooks);
    }

    CFNotificationCenterRef r = CFNotificationCenterGetDarwinNotifyCenter();
    CFNotificationCenterAddObserver(r, NULL, CylinderPreferencesChanged, (CFStringRef)kCylinderSettingsChanged, NULL, CFNotificationSuspensionBehaviorCoalesce);
}
