#import "CylinderPageCoordinator.h"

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

void CylinderFinishActiveFolderScroll(void)
{
    CylinderSession += 1;
    CylinderActiveFolderView = nil;

    NSMutableArray<SBIconListView *> *pages = [NSMutableArray array];
    [CylinderPageContext restoreAllContexts:pages];
    for (SBIconListView *listView in pages) [listView setIconsNeedLayout];

    CylinderTransitionPagesRestored();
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
            CylinderFinishActiveFolderScroll();
        }
    });
}

static void CylinderBeginFolderScroll(SBFolderView *folderView)
{
    CylinderFrameGeneration += 1;
    if (CylinderActiveFolderView == folderView) return;

    CylinderFinishActiveFolderScroll();
    CylinderActiveFolderView = folderView;
    CylinderRandomSeed = arc4random();
    CylinderUpdateScreenMetrics();

    NSUInteger session = CylinderSession;
    // SpringBoard only calls completion blocks for a scroll it knows of, not when something else moves the page.
    if (![folderView isScrolling]) {
        CylinderScheduleIdleCheck(session);
        return;
    }
    [folderView _addScrollingCompletionBlock:^{
        if (CylinderSession == session) CylinderFinishActiveFolderScroll();
    }];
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
        // The next scroll frame fails the same way and turns Cylinder off.
        if (!succeeded) CylinderFinishActiveFolderScroll();
    } forPhase:CylinderTransactionPhasePreCommit];
}
