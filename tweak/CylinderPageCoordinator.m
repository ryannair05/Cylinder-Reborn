#import "CylinderPageCoordinator.h"

#import "CylinderDebug.h"
#import "CylinderPageContext.h"
#import "CylinderTransitionCoordinator.h"
#import "luastuff.h"
#import "tweak.h"

#import <objc/runtime.h>

/// Only one foreground folder can be swiped at a time. The session number rejects callbacks of an earlier session.
static __weak SBFolderView *CylinderActiveFolderView;
static __weak UIScrollView *CylinderActiveScrollView;
static NSUInteger CylinderSession;
static uint32_t CylinderRandomSeed;
static NSUInteger CylinderFrameGeneration;
/// Every effect pass, from a scroll frame or a re-apply. Scroll frames alone keep a session alive.
static NSUInteger CylinderPassGeneration;
/// SpringBoard undid part of the effect after the last pass.
static BOOL CylinderReapplyRequested;
/// The session that has a re-apply waiting for the end of the current transaction, or 0.
static NSUInteger CylinderReapplySession;

/// Debug build bookkeeping for the active session.
static CFTimeInterval CylinderSessionStartTime;
static CFTimeInterval CylinderLastFrameTime;
static NSUInteger CylinderSessionFrames;
static BOOL CylinderSessionLoggedNonUserFrame;
static CFTimeInterval CylinderSessionLastStuckLog;

#if CYLINDER_DEBUG_ENABLED
NSString *CylinderDebugSessionDescription(void)
{
    SBFolderView *folderView = CylinderActiveFolderView;
    if (!folderView) return @"no active session";
    CFTimeInterval now = CACurrentMediaTime();
    return [NSString stringWithFormat:@"session gen=%lu age=%.2fs frames=%lu lastFrame=%.2fs ago %@",
            (unsigned long)CylinderSession, now - CylinderSessionStartTime, (unsigned long)CylinderSessionFrames,
            now - CylinderLastFrameTime, CylinderDebugDescribeFolderScrollState(folderView)];
}

void CylinderDebugCoordinatorTick(void)
{
    if (!CylinderActiveFolderView) return;
    CFTimeInterval now = CACurrentMediaTime();
    if (now - CylinderLastFrameTime < 1.5) return;
    if (CylinderSessionLastStuckLog && now - CylinderSessionLastStuckLog < 10) return;
    CylinderSessionLastStuckLog = now;
    CylinderDebugLog(@"[session] STILL ACTIVE with no frames: %@", CylinderDebugSessionDescription());
    CylinderDebugScanPages(@"session still active", YES);
}
#endif

void CylinderFinishActiveFolderScroll(const char *reason)
{
    SBFolderView *folderView = CylinderActiveFolderView;
    CylinderSession += 1;
    CylinderActiveFolderView = nil;

    NSMutableArray<SBIconListView *> *pages = [NSMutableArray array];
    [CylinderPageContext restoreAllContexts:pages];
    for (SBIconListView *listView in pages) [listView setIconsNeedLayout];

    CylinderTransitionPagesRestored();

    if (folderView || pages.count) {
        CylinderDebugLog(@"[session] END reason=%s folder=%@<%p> age=%.2fs frames=%lu restoredPages=%lu newGen=%lu",
                         reason, NSStringFromClass(folderView.class), folderView, CACurrentMediaTime() - CylinderSessionStartTime,
                         (unsigned long)CylinderSessionFrames, (unsigned long)pages.count, (unsigned long)CylinderSession);
#if CYLINDER_DEBUG_ENABLED
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(400 * NSEC_PER_MSEC)), dispatch_get_main_queue(), ^{
            CylinderDebugScanPages([NSString stringWithFormat:@"400ms after session end (%s)", reason], YES);
        });
#endif
    }
}

/// Ends the session once no scroll frame arrived for 100 ms, unless SpringBoard still says it is scrolling.
static void CylinderScheduleIdleCheck(NSUInteger session)
{
    NSUInteger frame = CylinderFrameGeneration;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(100 * NSEC_PER_MSEC)), dispatch_get_main_queue(), ^{
        if (CylinderSession != session) return;
        if (CylinderFrameGeneration != frame || [CylinderActiveFolderView isScrolling]) {
            CylinderScheduleIdleCheck(session);
        } else {
            CylinderFinishActiveFolderScroll("idle check");
        }
    });
}

static void CylinderBeginFolderScroll(SBFolderView *folderView)
{
    CylinderFrameGeneration += 1;
    CylinderSessionFrames += 1;
    if (CYLINDER_DEBUG_ENABLED) CylinderLastFrameTime = CACurrentMediaTime();
    if (CylinderActiveFolderView == folderView) return;

    CylinderFinishActiveFolderScroll("new folder view began scrolling");
    CylinderActiveFolderView = folderView;
    CylinderRandomSeed = arc4random();
    CylinderUpdateScreenMetrics();
    NSUInteger session = CylinderSession;

    CylinderSessionStartTime = CylinderLastFrameTime;
    CylinderSessionFrames = 1;
    CylinderSessionLoggedNonUserFrame = NO;
    CylinderSessionLastStuckLog = 0;

    BOOL scrolling = [folderView isScrolling];
    CylinderDebugLog(@"[session] BEGIN gen=%lu end-path=%@ %@", (unsigned long)session,
                     scrolling ? @"SpringBoard completion block" : @"idle check", CylinderDebugDescribeFolderScrollState(folderView));

    // SpringBoard only calls completion blocks for a scroll it knows of, not when something else moves the page.
    if (!scrolling) {
        CylinderScheduleIdleCheck(session);
        return;
    }
    [folderView _addScrollingCompletionBlock:^{
        CylinderDebugLog(@"[session] completion block for gen=%lu fired%@", (unsigned long)session, CylinderSession == session ? @"" : @" (stale, ignored)");
        if (CylinderSession == session) CylinderFinishActiveFolderScroll("SpringBoard scrolling completion block");
    }];
}

/// Logs each frame on one line, and who moved the scroll view the first time a frame arrives without a finger or deceleration.
static void CylinderLogFrame(SBFolderView *folderView, UIScrollView *scrollView)
{
    BOOL user = scrollView.isTracking || scrollView.isDragging || scrollView.isDecelerating;
    CylinderDebugLog(@"[frame] gen=%lu n=%lu off=%.1f isScrolling=%d tracking=%d dragging=%d decel=%d%@",
                     (unsigned long)CylinderSession, (unsigned long)CylinderSessionFrames, scrollView.contentOffset.x,
                     [folderView isScrolling], scrollView.isTracking, scrollView.isDragging, scrollView.isDecelerating,
                     user ? @"" : @" NON-USER");
    if (!user && !CylinderSessionLoggedNonUserFrame) {
        CylinderSessionLoggedNonUserFrame = YES;
        CylinderDebugLog(@"[frame] first non-user frame this session, called from:%@", CylinderDebugBacktrace(16));
    }
}

/// Runs the effect on the legacy folder's visible pages for the scroll view's current offset.
static BOOL CylinderApplyLegacyFrame(UIScrollView *scrollView)
{
    CylinderReapplyRequested = NO;
    CGRect visibleRect = scrollView.bounds;
    Class iconListViewClass = objc_getClass("SBIconListView");

    for (UIView *subview in scrollView.subviews) {
        if (![subview isMemberOfClass:iconListViewClass]) continue;

        SBIconListView *listView = (SBIconListView *)subview;
        CGRect frame = listView.frame;
        if (!CGRectIntersectsRect(visibleRect, frame)) {
            // A page that scrolled out of view returns to its layout until it is visible again.
            [[CylinderPageContext existingContextForPage:listView] restoreLayout];
            continue;
        }
        if (CGRectGetWidth(frame) <= 0) continue;

        CylinderPageContext *context = [CylinderPageContext contextForPage:listView];
        [context prepareForFrame];
        BOOL succeeded = manipulate(context, scrollView.contentOffset.x - CGRectGetMinX(frame), CylinderRandomSeed);
        [context finishFrame];
        if (!succeeded) return NO;
    }

    return YES;
}

/// The pages SpringBoard reports as visible, limited to icon pages. The Today view and App Library are custom
/// pages whose icon lists SBRootFolderView also returns, and Cylinder never animated them before iOS 14. A range that
/// only covers a custom page becomes empty, and the frame still restores the icon page that left.
static void CylinderGetVisiblePageRange(SBFolderView *folderView, NSInteger *leading, NSInteger *trailing) API_AVAILABLE(ios(14.0))
{
    [folderView getLeadingVisiblePageIndex:leading trailingVisiblePageIndex:trailing];
    *leading = MAX(*leading, [folderView firstIconPageIndex]);
    *trailing = MIN(*trailing, [folderView lastIconPageIndex]);
}

/// Runs the effect on the modern folder's visible pages for the scroll view's current offset.
static BOOL CylinderApplyModernFrame(SBFolderView *folderView, UIScrollView *scrollView) API_AVAILABLE(ios(14.0))
{
    CylinderReapplyRequested = NO;
    NSInteger leading, trailing;
    CylinderGetVisiblePageRange(folderView, &leading, &trailing);
    NSUInteger pass = ++CylinderPassGeneration;
    CGFloat contentOffsetX = scrollView.contentOffset.x;

    for (NSInteger pageIndex = leading; pageIndex <= trailing; pageIndex++) {
        SBIconListView *listView = [folderView iconListViewForPageIndex:pageIndex];
        if (!listView || CGRectGetWidth(listView.bounds) <= 0) continue;

        CylinderPageContext *context = [CylinderPageContext contextForPage:listView];
        context.lastFrame = pass;
        [context prepareForFrame];

        CGPoint nativePageOffset = [folderView _scrollOffsetForPageAtIndex:pageIndex];
        SBIconView *transitionTarget = CylinderTransitionTargetOnPage(listView);
        if (transitionTarget) {
            CylinderDebugLog(@"[transition] page %ld holds transition target %@", (long)pageIndex, CylinderDebugDescribeView(transitionTarget));
            [context restoreLayout];
            CylinderTransitionCaptureBaseline(transitionTarget, nativePageOffset.x);
        }

        BOOL succeeded = manipulate(context, contentOffsetX - nativePageOffset.x, CylinderRandomSeed);
        [context finishFrame];
        if (!succeeded) return NO;

        if (transitionTarget) CylinderTransitionFollow(transitionTarget, [context effectAlphaOfView:transitionTarget]);
    }
    [CylinderPageContext restoreContextsOutsideFrame:pass];
    CylinderTransitionFinishFrame(contentOffsetX, CGRectGetWidth(scrollView.bounds));

    return YES;
}

static BOOL CylinderApplyFrame(SBFolderView *folderView, UIScrollView *scrollView)
{
    if (@available(iOS 14, *)) return CylinderApplyModernFrame(folderView, scrollView);
    return CylinderApplyLegacyFrame(scrollView);
}

BOOL CylinderHandleFolderScroll(SBFolderView *folderView, SBIconScrollView *scrollView)
{
    CylinderBeginFolderScroll(folderView);
    CylinderActiveScrollView = scrollView;
    if (CYLINDER_DEBUG_ENABLED) CylinderLogFrame(folderView, scrollView);
    return CylinderApplyFrame(folderView, scrollView);
}

@interface CATransaction (CylinderPrivate)
+ (void)addCommitHandler:(void (^)(void))handler forPhase:(int)phase;
@end

/// Runs after the transaction's layout pass and before it reaches the render server.
static const int CylinderTransactionPhasePreCommit = 1;

void CylinderActiveFolderScrollNeedsReapply(void)
{
    if (!CylinderActiveFolderView) return;
    CylinderReapplyRequested = YES;

    NSUInteger session = CylinderSession;
    if (CylinderReapplySession == session) return;
    CylinderReapplySession = session;

    [CATransaction addCommitHandler:^{
        if (CylinderSession != session) return;
        CylinderReapplySession = 0;
        // A scroll frame that ran after the request already put the effect back.
        SBFolderView *folderView = CylinderActiveFolderView;
        UIScrollView *scrollView = CylinderActiveScrollView;
        if (!CylinderReapplyRequested || !folderView || !scrollView) return;

        BOOL succeeded = CylinderApplyFrame(folderView, scrollView);
        CylinderDebugLog(@"[reapply] effect ran again between scroll frames (succeeded=%d) %@", succeeded, CylinderDebugSessionDescription());
        // The next scroll frame fails the same way and turns Cylinder off.
        if (!succeeded) CylinderFinishActiveFolderScroll("script failed while re-applying");
    } forPhase:CylinderTransactionPhasePreCommit];
}
