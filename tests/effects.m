// Runs every effect, and every pair of effects, against a stand-in Home Screen page and checks that none fails, leaves a
// position that is not a number, or keeps an icon from returning to its place. Built and run by tests/run.sh.

#import <UIKit/UIKit.h>
#import "../Defines.h"
// Errors go to a file the test can read.
#undef CYLINDER_LOG_DIR
#define CYLINDER_LOG_DIR "/tmp/cylinder-effects"
#import "../tweak/tweak.h"
#import "../tweak/luastuff.m"

// Simulator builds expect these from tweak/CylinderSimHarness.m.
BOOL CylinderHarnessAuditIcons, CylinderHarnessKeepOffRangePages;
void CylinderHarnessLogLine(NSString *line) {}

#pragma mark - SpringBoard's classes

@implementation SBIcon {
@public
    SBIconCoordinate _coordinate;
}
- (NSString *)displayName { return @"Icon"; }
@end

@implementation SBIconView
- (void)prepareToCrossfadeImageWithView:(UIView *)view anchorPoint:(CGPoint)anchorPoint options:(SBIconViewCrossfadeOptions)options {}
- (void)cleanupAfterCrossfade {}
@end

static const NSUInteger Rows = 6, Columns = 4;

@implementation SBIconListView {
@public
    NSMutableArray<SBIconView *> *_iconViews;
}
- (NSUInteger)maximumIconCount { return Rows * Columns; }
- (NSUInteger)maxIcons { return Rows * Columns; }
- (NSUInteger)iconColumnsForCurrentOrientation { return Columns; }
- (NSUInteger)iconRowsForCurrentOrientation { return Rows; }
- (SBIconCoordinate)coordinateForIcon:(SBIcon *)icon { return icon->_coordinate; }
- (CGPoint)originForIconAtCoordinate:(SBIconCoordinate)coordinate { return CGPointZero; }
- (void)setIconsNeedLayout {}
- (SBIconView *)displayedIconViewForIcon:(SBIcon *)icon { return nil; }
- (void)enumerateIconViewsUsingBlock:(void (^)(SBIconView *, NSUInteger, BOOL *))block
{
    BOOL stop = NO;
    for (NSUInteger i = 0; i < _iconViews.count && !stop; i++) block(_iconViews[i], i, &stop);
}
@end

#pragma mark - Pages

static const CGSize ScreenSize = {390, 844};

static void AddIcon(SBIconListView *page, CGRect frame, NSUInteger row, NSUInteger column)
{
    SBIconView *iconView = [[SBIconView alloc] initWithFrame:frame];
    iconView.icon = [SBIcon new];
    iconView.icon->_coordinate = (SBIconCoordinate){row + 1, column + 1};
    [page addSubview:iconView];
    [page->_iconViews addObject:iconView];
}

/// A page of `count` icons. A widget takes the place of the first four.
static SBIconListView *MakePage(NSUInteger count, BOOL widget)
{
    SBIconListView *page = [[SBIconListView alloc] initWithFrame:CGRectMake(ScreenSize.width, 0, ScreenSize.width, 668)];
    page->_iconViews = [NSMutableArray array];
    if (widget) AddIcon(page, CGRectMake(27, 20, 152, 165), 0, 0);
    for (NSUInteger cell = 0; cell < Rows * Columns && page->_iconViews.count < count; cell++) {
        NSUInteger row = cell / Columns, column = cell % Columns;
        if (widget && row < 2 && column < 2) continue;
        AddIcon(page, CGRectMake(27 + column * 92, 20 + row * 105, 60, 60), row, column);
    }
    return page;
}

static BOOL IsFinite(UIView *view)
{
    CATransform3D transform = view.layer.transform;
    CGFloat sum = view.layer.position.x + view.layer.position.y + view.alpha;
    for (int i = 0; i < 16; i++) sum += (&transform.m11)[i];
    return isfinite(sum);
}

static BOOL IsAtRest(UIView *view, CGPoint position)
{
    return CATransform3DIsIdentity(view.layer.transform) && view.alpha == 1 && CGPointEqualToPoint(view.layer.position, position);
}

#pragma mark - Running

static NSArray<NSString *> *Scripts(void)
{
    NSString *root = [NSHomeDirectory() stringByAppendingPathComponent:@"Library/Cylinder"];
    NSMutableArray<NSString *> *scripts = [NSMutableArray array];
    for (NSString *folder in [NSFileManager.defaultManager contentsOfDirectoryAtPath:root error:nil]) {
        for (NSString *file in [NSFileManager.defaultManager contentsOfDirectoryAtPath:[root stringByAppendingPathComponent:folder] error:nil]) {
            if ([file.pathExtension isEqualToString:@"lua"]) [scripts addObject:[folder stringByAppendingPathComponent:file.stringByDeletingPathExtension]];
        }
    }
    return [scripts sortedArrayUsingSelector:@selector(compare:)];
}

static BOOL Load(NSArray<NSString *> *scripts)
{
    NSMutableArray<NSDictionary *> *dictionaries = [NSMutableArray array];
    for (NSString *script in scripts) {
        [dictionaries addObject:@{PrefsEffectDirKey: script.stringByDeletingLastPathComponent, PrefsEffectKey: script.lastPathComponent}];
    }
    BOOL loaded = init_lua(dictionaries, NO);
    CylinderScreenSize = ScreenSize;
    CylinderPerspectiveDistance = (ScreenSize.width + ScreenSize.height) / 2;
    return loaded && functionCount == scripts.count;
}

static void RunFrame(SBIconListView *page, CGFloat offset)
{
    CylinderPageContext *context = [CylinderPageContext contextForPage:page];
    [context prepareForFrame];
    manipulate(context, offset, 0);
    [context finishFrame];
}

/// Moves the page across the screen in steps of a twentieth of its width, a little past both edges. Returns what went wrong.
static NSString *Check(NSArray<NSString *> *scripts, SBIconListView *page)
{
    if (!Load(scripts)) return @"does not load";
    NSArray<UIView *> *views = [page->_iconViews arrayByAddingObject:(id)page];
    NSMutableArray<NSValue *> *positions = [NSMutableArray array];
    for (UIView *view in views) [positions addObject:[NSValue valueWithCGPoint:view.layer.position]];

    NSString *problem = nil;
    for (int step = -21; step <= 21 && !problem; step++) {
        RunFrame(page, ScreenSize.width * step / 20);
        if (functionCount < scripts.count) problem = [NSString stringWithFormat:@"fails at %.2f pages", step / 20.0];
        for (UIView *view in views) {
            if (!IsFinite(view)) problem = [NSString stringWithFormat:@"leaves a position that is not a number at %.2f pages", step / 20.0];
        }
    }

    [CylinderPageContext restoreAllContexts:nil];
    for (NSUInteger i = 0; i < views.count && !problem; i++) {
        if (!IsAtRest(views[i], positions[i].CGPointValue)) problem = @"does not return to rest";
    }
    return problem;
}

static int CheckAll(NSArray<NSString *> *scripts)
{
    int problems = 0;
    for (NSString *script in scripts) {
        for (NSNumber *count in @[@24, @21, @7, @1, @0]) @autoreleasepool {
            NSString *problem = Check(@[script], MakePage(count.unsignedIntegerValue, count.intValue == 21));
            if (problem) printf("%s with %d icons %s\n", script.UTF8String, count.intValue, problem.UTF8String), problems++;
        }
        for (NSString *second in scripts) @autoreleasepool {
            NSString *problem = Check(@[script, second], MakePage(21, YES));
            if (problem) printf("%s, then %s %s\n", script.UTF8String, second.UTF8String, problem.UTF8String), problems++;
        }
    }
    return problems;
}

/// Settings entries without a name or folder, and an iterator called without its page, are errors and must not crash.
static int CheckBrokenInput(void)
{
    BOOL runs = init_lua(@[@{}, @{PrefsEffectKey: @"Snake"}, @{PrefsEffectDirKey: @"Beta382"}, @{PrefsEffectKey: @"Snake", PrefsEffectDirKey: @"Beta382"}], NO);
    int problems = !runs || functionCount != 1;
    if (problems) printf("broken settings entries stop the effects that work\n");

    SBIconListView *page = MakePage(4, NO);
    CylinderPageContext *context = [CylinderPageContext contextForPage:page];
    luaL_loadstring(state, "subviews(...)(nil, 0)");
    l_push_handle(state, &context->_page.viewHandle);
    if (lua_pcall(state, 1, 0, 0) == LUA_OK) printf("subviews' iterator accepts nil\n"), problems++;
    close_lua();
    [CylinderPageContext restoreAllContexts:nil];
    remove(CYLINDER_LOG_DIR "/errors.log");
    return problems;
}

/// The time one frame takes for two full pages, as in the middle of a swipe.
static void Measure(NSArray<NSString *> *scripts)
{
    double total = 0;
    for (NSString *script in scripts) @autoreleasepool {
        SBIconListView *leaving = MakePage(24, NO), *arriving = MakePage(24, NO);
        Load(@[script]);
        double best = INFINITY;
        for (int round = 0; round < 7; round++) {
            CFTimeInterval start = CACurrentMediaTime();
            for (int i = 1; i <= 200; i++) {
                CGFloat offset = ScreenSize.width * i / 201;
                RunFrame(leaving, offset);
                RunFrame(arriving, offset - ScreenSize.width);
            }
            best = MIN(best, (CACurrentMediaTime() - start) / 200 * 1e6);
        }
        [CylinderPageContext restoreAllContexts:nil];
        total += best;
        printf("%6.1f us  %s\n", best, script.UTF8String);
    }
    printf("%6.1f us  mean\n", total / scripts.count);
}

int main(int argc, char **argv)
{
    @autoreleasepool {
        NSArray<NSString *> *scripts = Scripts();
        if (argc > 1 && !strcmp(argv[1], "bench")) {
            Measure(scripts);
            return 0;
        }
        remove(CYLINDER_LOG_DIR "/errors.log");
        int problems = CheckBrokenInput() + CheckAll(scripts);
        NSString *errors = [NSString stringWithContentsOfFile:@CYLINDER_LOG_DIR "/errors.log" encoding:NSUTF8StringEncoding error:nil];
        for (NSString *line in [NSOrderedSet orderedSetWithArray:[errors componentsSeparatedByString:@"\n"]]) printf("%s\n", line.UTF8String);
        printf("%lu effects alone and in pairs: %d problems\n", (unsigned long)scripts.count, problems);
        return scripts.count == 0 || problems;
    }
}
