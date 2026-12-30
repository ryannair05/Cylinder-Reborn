#import "luastuff.h"
#import <os/log.h>
#import <sys/stat.h>
#import "../lua/lualib.h"
#import "lua_UIView.h"
#import "CylinderDebug.h"
#if !TARGET_OS_SIMULATOR
#import <libroot.h>
#endif

static lua_State *state;

/// Registry references to each loaded script's function, read on every frame, and the settings' entry for it.
static int *functions;
static NSUInteger functionCount;
static NSMutableArray<NSDictionary *> *functionScripts;
static BOOL randomized;

#pragma mark - Logs

static void write_log(const char *file, const char *message)
{
    os_log(OS_LOG_DEFAULT, "Cylinder %{public}s: %{public}s", file, message);
    CylinderDebugLog(@"[lua %s] %s", file, message);

    mkdir(CYLINDER_LOG_DIR, 0755);
    char path[PATH_MAX];
    snprintf(path, sizeof(path), CYLINDER_LOG_DIR "/%s", file);
    FILE *log = fopen(path, "a");
    if (!log) return;

    char date[32];
    time_t now = time(NULL);
    strftime(date, sizeof(date), "[%Y-%m-%d %H:%M:%S]", localtime(&now));
    fprintf(log, "%s %s\n", date, message);
    fclose(log);
}

static void write_error(const char *message)
{
    write_log("errors.log", message);
}

/// Settings marks the scripts that failed.
static void report_scripts(NSArray<NSDictionary *> *scripts)
{
    [scripts writeToFile:CYLINDER_ERROR_FILE atomically:YES];
    CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(), (CFStringRef)kCylinderScriptErrors, NULL, NULL, YES);
}

static NSDictionary *script_result(NSDictionary *script, BOOL broken)
{
    NSMutableDictionary *result = [script mutableCopy];
    result[ErrorBrokenKey] = @(broken);
    return result;
}

#pragma mark - Lua functions

/// Joins its arguments with tabs, as Lua's own print does.
static int l_print(lua_State *L)
{
    const int count = lua_gettop(L);
    luaL_Buffer line;
    luaL_buffinit(L, &line);
    for (int i = 1; i <= count; i++) {
        if (i > 1) luaL_addchar(&line, '\t');
        luaL_tolstring(L, i, NULL);
        luaL_addvalue(&line);
    }
    luaL_pushresult(&line);
    write_log("print.log", lua_tostring(L, -1));
    return 0;
}

/// Writes the path of a file in one of /Library/Cylinder's folders into `out`, which holds PATH_MAX bytes. libroot resolves the jailbreak root on rootful, rootless and roothide; simulator
/// builds read the copy in the simulator's data directory.
static const char *script_path(char *out, const char *folder, const char *file)
{
    char relative[PATH_MAX];
    snprintf(relative, sizeof(relative), "/Library/Cylinder/%s/%s", folder, file);
#if TARGET_OS_SIMULATOR
    snprintf(out, PATH_MAX, "%s%s", NSHomeDirectory().fileSystemRepresentation, relative);
    return out;
#else
    return libroot_dyn_jbrootpath(relative, out);
#endif
}

/// `dofile` and `loadfile` for one script: paths start at its folder. The upvalues are Lua's own function and the folder.
static int l_load_relative(lua_State *L)
{
    char path[PATH_MAX];
    lua_pushstring(L, script_path(path, lua_tostring(L, lua_upvalueindex(2)), luaL_checkstring(L, 1)));
    lua_replace(L, 1);
    lua_pushvalue(L, lua_upvalueindex(1));
    lua_insert(L, 1);
    lua_call(L, lua_gettop(L) - 1, LUA_MULTRET);
    return lua_gettop(L);
}

/// Steps through a page's icons directly instead of indexing the page through its metamethod.
static int l_next_icon(lua_State *L)
{
    CylinderHandle *page = l_check_handle(L, 1);
    const lua_Integer index = luaL_checkinteger(L, 2);

    NSUInteger count;
    CylinderEntry **icons = CylinderContextIconEntries(page->entry->context, &count);
    if ((lua_Unsigned)index >= count) return 0;
    lua_pushinteger(L, index + 1);
    l_push_handle(L, &icons[index]->viewHandle);
    return 2;
}

/// `for i, icon in subviews(page)`. A table works too, as with ipairs.
static int l_subviews(lua_State *L)
{
    if (lua_istable(L, 1)) {
        lua_getglobal(L, "ipairs");
        lua_pushvalue(L, 1);
        lua_call(L, 1, 3);
        return 3;
    }
    CylinderHandle *page = l_check_handle(L, 1);
    if (page->entry != &page->entry->context->_page) return luaL_error(L, "subviews needs a page");
    lua_pushcfunction(L, l_next_icon);
    lua_pushvalue(L, 1);
    lua_pushinteger(L, 0);
    return 3;
}

/// Showed an alert before iOS 8. It does nothing now, so that old scripts which still call it keep running.
static int l_popup(__unused lua_State *L)
{
    return 0;
}

#pragma mark - Loading

void close_lua(void)
{
    if (state) lua_close(state);
    state = NULL;
    free(functions);
    functions = NULL;
    functionCount = 0;
    functionScripts = nil;
}

static lua_State *create_state(void)
{
    lua_State *L = luaL_newstate();

    // Scripts run inside SpringBoard, so they get no io or package library (which can load native code)
    // and none of these os functions.
    luaL_openselectedlibs(L, ~(LUA_IOLIBK | LUA_LOADLIBK), 0);
    lua_getglobal(L, LUA_OSLIBNAME);
    for (const char **name = (const char *[]){"exit", "setlocale", "remove", "tmpname", "rename", "execute", NULL}; *name; name++) {
        lua_pushnil(L);
        lua_setfield(L, -2, *name);
    }
    lua_pop(L, 1);

    // Scripts allocate short-lived tables and handles on every frame and keep little else, which is
    // the pattern generational collection is built for. Lua 5.5 also runs its major collections
    // incrementally, so a full collection cannot stall one frame.
    lua_gc(L, LUA_GCGEN);

#ifdef CYLINDER_SIMJECT
    // Deterministic randomness lets the simulator harness compare renders across builds.
    luaL_dostring(L, "math.randomseed(1)");
#endif

    lua_pushcfunction(L, l_print);
    lua_setglobal(L, "print");
    lua_pushcfunction(L, l_popup);
    lua_setglobal(L, "popup");
    lua_pushcfunction(L, l_subviews);
    lua_setglobal(L, "subviews");
    l_push_base_transform(L);
    lua_setglobal(L, "BASE_TRANSFORM");
    CylinderUpdateScreenMetrics();
    lua_pushnumber(L, CylinderPerspectiveDistance);
    lua_setglobal(L, "PERSPECTIVE_DISTANCE");
    l_create_uiview_metatable(L);
    return L;
}

/// Gives the chunk on top of the stack its own globals, so scripts cannot disturb each other, and paths relative to `folder`.
static void set_environment(lua_State *L, const char *folder)
{
    lua_newtable(L);
    lua_createtable(L, 0, 1);
    lua_pushglobaltable(L);
    lua_setfield(L, -2, "__index");
    lua_setmetatable(L, -2);
    for (const char **name = (const char *[]){"dofile", "loadfile", NULL}; *name; name++) {
        lua_getglobal(L, *name);
        lua_pushstring(L, folder);
        lua_pushcclosure(L, l_load_relative, 2);
        lua_setfield(L, -2, *name);
    }
    lua_setupvalue(L, -2, 1);
}

/// Runs a script's file, which returns the function to call on every frame. Returns a reference to it or LUA_NOREF.
static int open_script(lua_State *L, NSDictionary *script)
{
    const char *folder = [script[PrefsEffectDirKey] UTF8String];
    char path[PATH_MAX];
    script_path(path, folder, [script[PrefsEffectKey] stringByAppendingString:@".lua"].UTF8String);

    if (luaL_loadfile(L, path) == LUA_OK) {
        set_environment(L, folder);
        if (lua_pcall(L, 0, 1, 0) == LUA_OK) {
            if (lua_isfunction(L, -1)) return luaL_ref(L, LUA_REGISTRYINDEX);
            lua_pushfstring(L, "%s: result must be a function", path);
        }
    }
    write_error(lua_tostring(L, -1));
    lua_settop(L, 0);
    return LUA_NOREF;
}

BOOL init_lua(NSArray<NSDictionary *> *scripts, BOOL random)
{
    close_lua();
    if (scripts.count == 0) return NO;

    randomized = random;
    state = create_state();
    functions = calloc(scripts.count, sizeof(int));
    functionScripts = [NSMutableArray arrayWithCapacity:scripts.count];

    NSMutableArray<NSDictionary *> *results = [NSMutableArray arrayWithCapacity:scripts.count];
    for (NSDictionary *script in scripts) {
        int function = open_script(state, script);
        [results addObject:script_result(script, function == LUA_NOREF)];
        if (function == LUA_NOREF) continue;
        functions[functionCount++] = function;
        [functionScripts addObject:script];
    }
    report_scripts(results);

    if (functionCount == 0) close_lua();
    return functionCount > 0;
}

#pragma mark - Running

/// Runs one script on the page. A failing script is removed and reported so later frames skip it.
static BOOL run_script(CylinderPageContext *context, CGFloat offset, NSUInteger index)
{
    lua_State *L = state;
    lua_rawgeti(L, LUA_REGISTRYINDEX, functions[index]);
    l_push_handle(L, &context->_page.viewHandle);
    lua_pushnumber(L, offset);
    lua_pushnumber(L, CylinderScreenSize.width);
    lua_pushnumber(L, CylinderScreenSize.height);
    if (lua_pcall(L, 4, 0, 0) == LUA_OK) return YES;

    write_error(lua_tostring(L, -1));
    lua_pop(L, 1);
    report_scripts(@[script_result(functionScripts[index], YES)]);

    luaL_unref(L, LUA_REGISTRYINDEX, functions[index]);
    functionCount--;
    memmove(&functions[index], &functions[index + 1], (functionCount - index) * sizeof(int));
    [functionScripts removeObjectAtIndex:index];
    return NO;
}

BOOL manipulate(CylinderPageContext *context, CGFloat offset, u_int32_t rand)
{
    if (randomized) {
        while (functionCount > 0 && !run_script(context, offset, rand % functionCount));
    } else {
        for (NSUInteger i = 0; i < functionCount;) {
            // A failed script is removed, which shifts the next script into index i.
            if (run_script(context, offset, i)) i++;
        }
    }
    return functionCount > 0;
}
