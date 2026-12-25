// What only AppKit knows or does: whether a process is an app with a place in the Dock, asking one
// to quit, and the shortcut that opens Manette. Called from Manette's Blood code (apps.blood).

#import <AppKit/AppKit.h>
#import <Carbon/Carbon.h>
#import <ServiceManagement/ServiceManagement.h>
#include <fcntl.h>
#include <stdint.h>
#include <string.h>
#include <unistd.h>

// Copies a string's UTF-8 into `out`; false if it has none or `room` is too short for it.
static bool copy_utf8(NSString *string, uint8_t *out, size_t room, uint64_t *length) {
    const char *utf8 = string.UTF8String;
    if (utf8 == NULL) {
        return false;
    }
    size_t size = strlen(utf8);
    if (size > room) {
        return false;
    }
    memcpy(out, utf8, size);
    *length = size;
    return true;
}

// What the process `pid` is: -1 no application, 0 an application without a place in the Dock (or
// one that has ended), 1 one with a place in the Dock. For that last one: its bundle's path, its
// name as the Dock shows it (empty when macOS gives none), and when it was launched, in seconds
// since 2001.
int32_t manette_regular_app(int32_t pid, uint8_t *bundle, size_t bundle_room, uint64_t *bundle_length, uint8_t *name, size_t name_room, uint64_t *name_length, double *launched) {
    @autoreleasepool {
        NSRunningApplication *app = [NSRunningApplication runningApplicationWithProcessIdentifier:pid];
        if (app == nil) {
            return -1;
        }
        if (app.activationPolicy != NSApplicationActivationPolicyRegular || app.terminated) {
            return 0;
        }
        NSString *path = app.bundleURL.path;
        if (path == nil || !copy_utf8(path, bundle, bundle_room, bundle_length)) {
            return 0;
        }
        NSString *shown = app.localizedName;
        if (shown == nil || !copy_utf8(shown, name, name_room, name_length)) {
            *name_length = 0;
        }
        NSDate *date = app.launchDate;
        *launched = date == nil ? 0 : date.timeIntervalSinceReferenceDate;
        return 1;
    }
}

// Asks an app to quit, as the Dock's Quit does: it may ask to save first. `force`: at once, as
// Force Quit does. -1 when `pid` is no application, else whether the request was sent.
int32_t manette_quit_app(int32_t pid, int32_t force) {
    @autoreleasepool {
        NSRunningApplication *app = [NSRunningApplication runningApplicationWithProcessIdentifier:pid];
        if (app == nil) {
            return -1;
        }
        return (force ? [app forceTerminate] : [app terminate]) ? 1 : 0;
    }
}

// Whether the system's appearance is dark.
int32_t manette_dark(void) {
    @autoreleasepool {
        NSString *style = [NSUserDefaults.standardUserDefaults stringForKey:@"AppleInterfaceStyle"];
        return [style isEqualToString:@"Dark"] ? 1 : 0;
    }
}

// Manette's window, when it is open and shows its three buttons: not in full screen.
static NSWindow *manette_window(void) {
    for (NSWindow *window in NSApp.windows) {
        BOOL titled = (window.styleMask & NSWindowStyleMaskTitled) != 0;
        BOOL full_screen = (window.styleMask & NSWindowStyleMaskFullScreen) != 0;
        NSButton *last = [window standardWindowButton:NSWindowZoomButton];
        if (window.visible && titled && !full_screen && last != nil && last.superview != nil && !last.hidden) {
            return window;
        }
    }
    return nil;
}

// Where the three buttons of Manette's window are: the right edge of the last one and their
// middle, in points from the window's top left corner. 0 when the window shows none (full screen)
// or is not open yet; 1 when measured.
int32_t manette_window_buttons(double *right, double *middle) {
    @autoreleasepool {
        NSWindow *window = manette_window();
        if (window == nil) {
            return 0;
        }
        NSButton *last = [window standardWindowButton:NSWindowZoomButton];
        NSRect frame = [last convertRect:last.bounds toView:nil];
        *right = NSMaxX(frame);
        *middle = window.frame.size.height - NSMidY(frame);
        return 1;
    }
}

// Draws the window's three buttons, as AppKit shows them now and where it shows them, over a
// picture of the window's own drawing: that picture holds what Manette draws, and macOS draws the
// buttons over it. Returns how many buttons were drawn, -1 when the picture cannot be read or
// written.
int32_t manette_picture_with_buttons(const uint8_t *path, size_t length) {
    @autoreleasepool {
        NSString *file = [[NSString alloc] initWithBytes:path length:length encoding:NSUTF8StringEncoding];
        NSData *data = file == nil ? nil : [NSData dataWithContentsOfFile:file];
        NSBitmapImageRep *picture = data == nil ? nil : [NSBitmapImageRep imageRepWithData:data];
        if (picture == nil) {
            return -1;
        }
        NSWindow *window = manette_window();
        if (window == nil) {
            return 0;
        }
        // A picture of the same size to draw on, the window's own drawing first. The picture is in
        // pixels, the window in points: drawn in points from here on.
        NSBitmapImageRep *whole = [[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL pixelsWide:picture.pixelsWide pixelsHigh:picture.pixelsHigh bitsPerSample:8 samplesPerPixel:4 hasAlpha:YES isPlanar:NO colorSpaceName:NSDeviceRGBColorSpace bytesPerRow:0 bitsPerPixel:0];
        whole.size = window.frame.size;
        NSGraphicsContext *context = whole == nil ? nil : [NSGraphicsContext graphicsContextWithBitmapImageRep:whole];
        if (context == nil) {
            return -1;
        }
        int32_t drawn = 0;
        [NSGraphicsContext saveGraphicsState];
        NSGraphicsContext.currentContext = context;
        [picture drawInRect:NSMakeRect(0, 0, whole.size.width, whole.size.height)];
        NSWindowButton kinds[] = {NSWindowCloseButton, NSWindowMiniaturizeButton, NSWindowZoomButton};
        for (size_t at = 0; at < 3; at++) {
            NSButton *button = [window standardWindowButton:kinds[at]];
            if (button == nil || button.hidden) {
                continue;
            }
            NSBitmapImageRep *shown = [button bitmapImageRepForCachingDisplayInRect:button.bounds];
            [button cacheDisplayInRect:button.bounds toBitmapImageRep:shown];
            [shown drawInRect:[button convertRect:button.bounds toView:nil] fromRect:NSZeroRect operation:NSCompositingOperationSourceOver fraction:1.0 respectFlipped:YES hints:nil];
            drawn += 1;
        }
        [NSGraphicsContext restoreGraphicsState];
        NSData *written = [whole representationUsingType:NSBitmapImageFileTypePNG properties:@{}];
        return [written writeToFile:file atomically:YES] ? drawn : -1;
    }
}

// How long macOS waits for the second click of a double click, in seconds: the user's own setting.
double manette_double_click(void) {
    return NSEvent.doubleClickInterval;
}

// The ends of a pipe: a byte is written to it to wake the window's thread up.
static int manette_waker[2] = {-1, -1};

// Wakes the window's thread up, from any thread.
void manette_wake(void) {
    if (manette_waker[1] >= 0) {
        // A full pipe already has what to wake up for.
        (void)!write(manette_waker[1], "", 1);
    }
}

// A descriptor that becomes readable after `manette_wake`, and each time macOS says that a window
// of Manette's can be seen again or no more: covered, minimized, hidden, left on another Space or
// on a display gone to sleep. -1 when it cannot be had.
int32_t manette_watch(void) {
    if (manette_waker[0] >= 0) {
        return manette_waker[0];
    }
    if (pipe(manette_waker) != 0) {
        manette_waker[0] = -1;
        return -1;
    }
    for (size_t end = 0; end < 2; end++) {
        fcntl(manette_waker[end], F_SETFL, O_NONBLOCK);
        fcntl(manette_waker[end], F_SETFD, FD_CLOEXEC);
    }
    // Opened by macOS as the user logs in, Manette waits for the shortcut without showing itself.
    [NSNotificationCenter.defaultCenter addObserverForName:NSApplicationDidFinishLaunchingNotification object:nil queue:nil usingBlock:^(NSNotification *launch) {
        (void)launch;
        NSAppleEventDescriptor *opening = NSAppleEventManager.sharedAppleEventManager.currentAppleEvent;
        if ([opening paramDescriptorForKeyword:keyAEPropData].enumCodeValue == keyAELaunchedAsLogInItem) {
            [NSApp hide:nil];
        }
    }];
    [NSNotificationCenter.defaultCenter addObserverForName:NSWindowDidChangeOcclusionStateNotification object:nil queue:nil usingBlock:^(NSNotification *change) {
        (void)change;
        manette_wake();
    }];
    return manette_waker[0];
}

// Whether any part of Manette's window can be seen; 1 while it is not open yet. Empties the pipe
// above.
int32_t manette_seen(void) {
    @autoreleasepool {
        char bytes[64];
        while (manette_waker[0] >= 0 && read(manette_waker[0], bytes, sizeof bytes) > 0) {
        }
        for (NSWindow *window in NSApp.windows) {
            if ((window.styleMask & NSWindowStyleMaskTitled) != 0) {
                return (window.occlusionState & NSWindowOcclusionStateVisible) != 0 ? 1 : 0;
            }
        }
        return 1;
    }
}

// A part of the title bar where a press does not move the window. Manette draws its search field
// there, in the window's own drawing under the title bar: text is selected in it by dragging, and
// the title bar would take that drag for the window's.
@interface ManetteStill : NSView
@end

@implementation ManetteStill
- (BOOL)mouseDownCanMoveWindow {
    return NO;
}
- (void)mouseDown:(NSEvent *)event {
    (void)event;
}
- (void)mouseDragged:(NSEvent *)event {
    (void)event;
}
- (void)mouseUp:(NSEvent *)event {
    (void)event;
}
@end

// Keeps the window still under presses in the last `width` points of its title bar; in none of it
// with a width of 0. Returns 1 when that part is in place, with where it is: its left edge and its
// top, in points from the window's top left corner, and its height.
int32_t manette_keep_still(double width, double *left, double *top, double *height) {
    @autoreleasepool {
        NSWindow *window = manette_window();
        if (window == nil) {
            return 0;
        }
        NSTitlebarAccessoryViewController *kept = nil;
        for (NSTitlebarAccessoryViewController *accessory in window.titlebarAccessoryViewControllers) {
            if ([accessory.view isKindOfClass:ManetteStill.class]) {
                kept = accessory;
            }
        }
        if (kept == nil) {
            kept = [[NSTitlebarAccessoryViewController alloc] init];
            kept.view = [[ManetteStill alloc] initWithFrame:NSMakeRect(0, 0, width, 1)];
            kept.layoutAttribute = NSLayoutAttributeTrailing;
            [window addTitlebarAccessoryViewController:kept];
        }
        kept.hidden = width <= 0;
        if (kept.hidden) {
            *left = window.frame.size.width;
            *top = 0;
            *height = 0;
            return 1;
        }
        NSView *still = kept.view;
        if (still.frame.size.width != width) {
            [still setFrameSize:NSMakeSize(width, still.frame.size.height)];
        }
        [window layoutIfNeeded];
        NSRect frame = [still convertRect:still.bounds toView:nil];
        *left = NSMinX(frame);
        *top = window.frame.size.height - NSMaxY(frame);
        *height = frame.size.height;
        return still.window == window ? 1 : 0;
    }
}

// Manette's window, open or put away.
static NSWindow *manette_any_window(void) {
    for (NSWindow *window in NSApp.windows) {
        if ((window.styleMask & NSWindowStyleMaskTitled) != 0) {
            return window;
        }
    }
    return nil;
}

// Control-Shift-Escape, from any app: Manette comes in front, wherever it was left.
static OSStatus manette_called(EventHandlerCallRef next, EventRef event, void *context) {
    (void)next;
    (void)event;
    (void)context;
    @autoreleasepool {
        NSWindow *window = manette_any_window();
        [NSApp unhide:nil];
        if (window.miniaturized) {
            [window deminiaturize:nil];
        }
        [window makeKeyAndOrderFront:nil];
        // In front even if macOS leaves the keyboard to the app the user was in.
        [window orderFrontRegardless];
        [NSApp activateIgnoringOtherApps:YES];
    }
    return noErr;
}

// Takes Control-Shift-Escape, the shortcut of the Task Manager of Windows, for as long as Manette
// runs. 0 when macOS does not give it.
int32_t manette_take_shortcut(void) {
    EventTypeSpec pressed = {.eventClass = kEventClassKeyboard, .eventKind = kEventHotKeyPressed};
    EventHotKeyID name = {.signature = 'Mnte', .id = 1};
    EventHotKeyRef key = NULL;
    if (InstallApplicationEventHandler(manette_called, 1, &pressed, NULL, NULL) != noErr) {
        return 0;
    }
    return RegisterEventHotKey(kVK_Escape, controlKey | shiftKey, name, GetApplicationEventTarget(), 0, &key) == noErr ? 1 : 0;
}

// Closing the window puts Manette away instead of quitting it, for the shortcut to bring it back:
// hidden, it reads nothing. Its close button, Close and Close All in the menu do what Hide does.
// 1 once done, 0 while the window is not open.
int32_t manette_close_hides(void) {
    @autoreleasepool {
        NSButton *close = [manette_window() standardWindowButton:NSWindowCloseButton];
        if (close == nil) {
            return 0;
        }
        close.target = NSApp;
        close.action = @selector(hide:);
        for (NSMenuItem *item in NSApp.windowsMenu.itemArray) {
            if (item.action == @selector(performClose:) || item.action == NSSelectorFromString(@"closeAll:")) {
                item.target = NSApp;
                item.action = @selector(hide:);
            }
        }
        return 1;
    }
}

// Whether macOS opens Manette when the user logs in.
int32_t manette_opens_at_login(void) {
    @autoreleasepool {
        return SMAppService.mainAppService.status == SMAppServiceStatusEnabled ? 1 : 0;
    }
}

// Asks macOS to open Manette when the user logs in, or no more. Returns what it does from now on.
int32_t manette_open_at_login(int32_t open) {
    @autoreleasepool {
        SMAppService *service = SMAppService.mainAppService;
        if (open) {
            [service registerAndReturnError:nil];
        } else {
            [service unregisterAndReturnError:nil];
        }
        return manette_opens_at_login();
    }
}

// Opens a page of the site in the user's browser. Returns whether macOS found one to open it.
int32_t manette_open_page(const uint8_t *address, size_t length) {
    @autoreleasepool {
        NSString *text = [[NSString alloc] initWithBytes:address length:length encoding:NSUTF8StringEncoding];
        NSURL *page = text == nil ? nil : [NSURL URLWithString:text];
        return page != nil && [NSWorkspace.sharedWorkspace openURL:page] ? 1 : 0;
    }
}
