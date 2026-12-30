#import <Foundation/Foundation.h>

@class SBFolderView;
@class SBIconScrollView;

NS_ASSUME_NONNULL_BEGIN

/// Runs the effect on the folder's visible pages. Returns NO once every script has failed.
BOOL CylinderHandleFolderScroll(SBFolderView *folderView, SBIconScrollView *scrollView);
/// Restores the pages belonging to the foreground folder's current scroll session.
void CylinderFinishActiveFolderScroll(void);
/// SpringBoard laid out or changed the icon views of a page in the active session, which undid its effect.
/// With the finger held still no scroll frame follows, so the effect runs again before the change is committed.
void CylinderActiveFolderScrollNeedsReapply(void);

NS_ASSUME_NONNULL_END
