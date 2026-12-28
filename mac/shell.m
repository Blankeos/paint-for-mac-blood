// The parts of the Mac that `ui` has no door for: menus, file panels, dropped files, pictures from files and
// on the clipboard, the system's colours, letters on the canvas, pointers and hints. Everything runs on the
// main thread, except opening a picture (`paint_open`, `paint_pixels`), which works in a slot of its own.
#include <sys/resource.h>
#import <AppKit/AppKit.h>
#import <CoreText/CoreText.h>
#import <ImageIO/ImageIO.h>
#import <objc/runtime.h>

static NSString *text(const uint8_t *s, size_t n) {
    return [[NSString alloc] initWithBytes:s length:n encoding:NSUTF8StringEncoding] ?: @"";
}

// Copies all of `s`, or nothing when it does not fit.
static size_t put(NSString *s, uint8_t *out, size_t cap) {
    NSData *d = [s dataUsingEncoding:NSUTF8StringEncoding];
    if (!d || d.length > cap) return 0;
    if (d.length) memcpy(out, d.bytes, d.length);
    return d.length;
}

static NSWindow *window(void) {
    for (NSWindow *w in NSApp.windows)
        if ((w.styleMask & NSWindowStyleMaskTitled) && ![w isKindOfClass:NSPanel.class]) return w;
    return nil;
}

uint64_t paint_reduce_motion(void) { return NSWorkspace.sharedWorkspace.accessibilityDisplayShouldReduceMotion; }

// The appearance the person chose for the whole Mac, whatever this window wears.
uint64_t paint_system_dark(void) {
    return [[NSUserDefaults.standardUserDefaults stringForKey:@"AppleInterfaceStyle"] isEqualToString:@"Dark"];
}

uint64_t paint_visible(void) {
    NSWindow *w = window();
    return w && w.isVisible && !w.isMiniaturized && (w.occlusionState & NSWindowOcclusionStateVisible);
}

// The app's own folder, made when missing.
size_t paint_folder(uint8_t *out, size_t cap) {
    NSFileManager *fm = NSFileManager.defaultManager;
    NSString *path = [[fm URLsForDirectory:NSApplicationSupportDirectory inDomains:NSUserDomainMask].firstObject.path stringByAppendingPathComponent:@"Paint for Mac Blood"];
    [fm createDirectoryAtPath:path withIntermediateDirectories:YES attributes:nil error:nil];
    return put(path, out, cap);
}

// ---- The font of the interface, which travels inside the app.

#define EMBED(name, file) \
    __asm__(".const_data\n.globl _" #name "\n.p2align 4\n_" #name ":\n.incbin \"" file "\"\n.globl _" #name "_end\n_" #name "_end:\n.byte 0\n.text\n"); \
    extern const uint8_t name[], name##_end[]
EMBED(paint_font_400, "art/fonts/selawik-400.ttf");
EMBED(paint_font_600, "art/fonts/selawik-600.ttf");
EMBED(paint_font_700, "art/fonts/selawik-700.ttf");

uint64_t paint_fonts(void) {
    const uint8_t *from[] = { paint_font_400, paint_font_600, paint_font_700 }, *to[] = { paint_font_400_end, paint_font_600_end, paint_font_700_end };
    uint64_t n = 0;
    for (int i = 0; i < 3; i++) {
        CGDataProviderRef p = CGDataProviderCreateWithData(NULL, from[i], (size_t)(to[i] - from[i]), NULL);
        CGFontRef f = CGFontCreateWithDataProvider(p);
        CGDataProviderRelease(p);
        if (!f) continue;
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
        if (CTFontManagerRegisterGraphicsFont(f, NULL)) n++;
#pragma clang diagnostic pop
        CGFontRelease(f);
    }
    return n;
}

// ---- Panels. They stay in front until they are answered, so the answer is always there right away.

static size_t answer(NSSavePanel *p, uint8_t *out, size_t cap) { return [p runModal] == NSModalResponseOK ? put(p.URL.path, out, cap) : 0; }

#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
size_t paint_pick(uint8_t *out, size_t cap) {
    NSOpenPanel *p = [NSOpenPanel openPanel];
    p.message = @"Open image";
    p.allowedFileTypes = @[ @"png", @"jpg", @"jpeg", @"webp", @"gif", @"bmp", @"svg" ];
    return answer(p, out, cap);
}

size_t paint_save_as(const uint8_t *name, size_t n, uint8_t *out, size_t cap) {
    NSSavePanel *p = [NSSavePanel savePanel];
    p.message = @"Export PNG";
    p.nameFieldStringValue = text(name, n);
    p.allowedFileTypes = @[ @"png" ];
    p.canCreateDirectories = YES;
    return answer(p, out, cap);
}
#pragma clang diagnostic pop

// ---- Pictures. One is held in each slot between being opened and being drawn into pixels.

static CGImageRef held[2];
static NSImage *drawn[2];

static void let_go(uint64_t slot) { CGImageRelease(held[slot]); held[slot] = NULL; drawn[slot] = nil; }

// How many pixels the picture in `d` has, as width << 32 | height, or 0 when it cannot be read.
static uint64_t hold(uint64_t slot, NSData *d) {
    let_go(slot);
    if (!d.length) return 0;
    CGImageSourceRef src = CGImageSourceCreateWithData((CFDataRef)d, NULL);
    if (src && CGImageSourceGetCount(src) > 0) {
        NSDictionary *facts = CFBridgingRelease(CGImageSourceCopyPropertiesAtIndex(src, 0, NULL));
        int way = [facts[(id)kCGImagePropertyOrientation] intValue];
        if (way > 1) {
            // A photo that was taken on its side is stood up.
            NSNumber *w = facts[(id)kCGImagePropertyPixelWidth], *h = facts[(id)kCGImagePropertyPixelHeight];
            NSDictionary *how = @{ (id)kCGImageSourceCreateThumbnailFromImageAlways: @YES, (id)kCGImageSourceCreateThumbnailWithTransform: @YES, (id)kCGImageSourceThumbnailMaxPixelSize: @(MAX(w.intValue, h.intValue)) };
            held[slot] = CGImageSourceCreateThumbnailAtIndex(src, 0, (CFDictionaryRef)how);
        } else held[slot] = CGImageSourceCreateImageAtIndex(src, 0, NULL);
    }
    if (src) CFRelease(src);
    if (held[slot]) return (uint64_t)CGImageGetWidth(held[slot]) << 32 | CGImageGetHeight(held[slot]);
    // Drawings made of shapes.
    NSImage *im = [[NSImage alloc] initWithData:d];
    if (!im.isValid || im.size.width < 1 || im.size.height < 1) return 0;
    drawn[slot] = im;
    return (uint64_t)llround(im.size.width) << 32 | (uint64_t)llround(im.size.height);
}

uint64_t paint_open(uint64_t slot, const uint8_t *path, size_t n) {
    @autoreleasepool { return hold(slot & 1, [NSData dataWithContentsOfFile:text(path, n)]); }
}

static void straighten(uint8_t *p, size_t pixels) {
    for (size_t i = 0; i < pixels; i++, p += 4) {
        unsigned a = p[3];
        if (a == 255) continue;
        if (a == 0) { p[0] = p[1] = p[2] = 0; continue; }
        for (int k = 0; k < 3; k++) { unsigned c = (p[k] * 255u + a / 2) / a; p[k] = c > 255 ? 255 : (uint8_t)c; }
    }
}

static CGContextRef paper(uint8_t *out, size_t w, size_t h) {
    CGColorSpaceRef space = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    CGContextRef c = CGBitmapContextCreate(out, w, h, 8, w * 4, space, kCGImageAlphaPremultipliedLast | (uint32_t)kCGBitmapByteOrder32Big);
    CGColorSpaceRelease(space);
    return c;
}

// Draws the picture of a slot into `out` as RGBA, `w` by `h`, and lets go of it. 1 when it worked.
uint64_t paint_pixels(uint64_t slot, uint64_t w, uint64_t h, uint8_t *out, size_t cap) {
    slot &= 1;
    if (cap < w * h * 4) return 0;
    @autoreleasepool {
        memset(out, 0, w * h * 4);
        CGContextRef c = paper(out, w, h);
        if (!c) return 0;
        CGContextSetInterpolationQuality(c, kCGInterpolationHigh);
        CGRect all = CGRectMake(0, 0, w, h);
        if (held[slot]) CGContextDrawImage(c, all, held[slot]);
        else if (drawn[slot]) {
            NSGraphicsContext *was = NSGraphicsContext.currentContext;
            NSGraphicsContext.currentContext = [NSGraphicsContext graphicsContextWithCGContext:c flipped:NO];
            [drawn[slot] drawInRect:all];
            NSGraphicsContext.currentContext = was;
        }
        CGContextRelease(c);
        straighten(out, w * h);
        let_go(slot);
    }
    return 1;
}

// ---- The clipboard. A script has one of its own, so that trying things out never touches the person's.

static NSPasteboard *own_board;
static NSPasteboard *board(void) { return own_board ?: NSPasteboard.generalPasteboard; }
void paint_own_board(void) { own_board = [NSPasteboard pasteboardWithUniqueName]; }
void paint_drop_board(void) { [own_board releaseGlobally]; own_board = nil; }

uint64_t paint_copy(const uint8_t *png, size_t n) {
    [board() clearContents];
    return [board() setData:[NSData dataWithBytes:png length:n] forType:NSPasteboardTypePNG];
}

// Holds the picture on the clipboard in the second slot, and says how large it is.
uint64_t paint_paste(void) {
    NSPasteboard *b = board();
    for (NSPasteboardType t in @[ NSPasteboardTypePNG, @"public.jpeg", @"com.compuserve.gif", @"org.webmproject.webp", NSPasteboardTypeTIFF, @"public.heic", @"com.adobe.pdf" ]) {
        NSData *d = [b dataForType:t];
        if (d) { uint64_t got = hold(1, d); if (got) return got; }
    }
    // A file copied in the Finder.
    NSURL *u = [b readObjectsForClasses:@[ NSURL.class ] options:@{ NSPasteboardURLReadingFileURLsOnlyKey: @YES }].firstObject;
    return u ? hold(1, [NSData dataWithContentsOfURL:u]) : 0;
}

// ---- The system's colours

@interface PaintShell : NSObject
@end
static uint64_t chosen, quitting, mixed;
static NSMutableArray<NSString *> *hints;
@implementation PaintShell
- (void)choose:(NSMenuItem *)item { chosen = (uint64_t)item.tag; }
- (void)mix:(NSColorPanel *)p {
    NSColor *c = [p.color colorUsingColorSpace:NSColorSpace.sRGBColorSpace];
    if (!c) return;
    uint64_t v[] = { (uint64_t)lround(c.redComponent * 255), (uint64_t)lround(c.greenComponent * 255), (uint64_t)lround(c.blueComponent * 255) };
    for (int i = 0; i < 3; i++) if (v[i] > 255) v[i] = 255;
    mixed = 1ull << 24 | v[0] << 16 | v[1] << 8 | v[2];
}
- (NSString *)view:(NSView *)view stringForToolTip:(NSToolTipTag)tag point:(NSPoint)p userData:(void *)i {
    (void)view; (void)tag; (void)p;
    return (NSUInteger)i < hints.count ? hints[(NSUInteger)i] : @"";
}
@end

static PaintShell *shell(void) {
    static PaintShell *one;
    if (!one) one = [PaintShell new];
    return one;
}

void paint_mix(uint64_t rgb) {
    NSColorPanel *p = NSColorPanel.sharedColorPanel;
    [p setTarget:nil];
    p.showsAlpha = NO;
    p.continuous = YES;
    p.color = [NSColor colorWithSRGBRed:((rgb >> 16) & 255) / 255.0 green:((rgb >> 8) & 255) / 255.0 blue:(rgb & 255) / 255.0 alpha:1];
    [p setTarget:shell()];
    [p setAction:@selector(mix:)];
    mixed = 0;
    [p orderFront:nil];
}
// The colour that was chosen since the last time, with 1 << 24 added, or 0.
uint64_t paint_mixed(void) { uint64_t c = mixed; mixed = 0; return c; }

// ---- Hints that appear when the pointer rests on something

void paint_hints_clear(void) { [window().contentView removeAllToolTips]; hints = [NSMutableArray new]; }
void paint_hint(double x, double y, double w, double h, const uint8_t *s, size_t n) {
    NSView *v = window().contentView;
    if (!v) return;
    [hints addObject:text(s, n)];
    [v addToolTipRect:NSMakeRect(x, v.isFlipped ? y : NSHeight(v.bounds) - y - h, w, h) owner:shell() userData:(void *)(hints.count - 1)];
}

// ---- Pointers. The window keeps showing its own until the canvas asks for another.

static uint64_t pointer;

static NSCursor *from_drawing(NSString *svg, NSPoint hot) {
    NSImage *im = [[NSImage alloc] initWithData:[svg dataUsingEncoding:NSUTF8StringEncoding]];
    return im.isValid ? [[NSCursor alloc] initWithImage:im hotSpot:hot] : NSCursor.openHandCursor;
}
// The pointer for the corners of a frame. Macs before 15 have none to give.
static NSCursor *corner(bool rises) {
    if (@available(macOS 15.0, *)) return [NSCursor frameResizeCursorFromPosition:rises ? NSCursorFrameResizePositionTopRight : NSCursorFrameResizePositionTopLeft inDirections:NSCursorFrameResizeDirectionsAll];
    return NSCursor.crosshairCursor;
}

static NSCursor *cursor_for(uint64_t kind) {
    static NSCursor *nothing, *turn, *move;
    switch (kind) {
        case 2:
            if (!nothing) nothing = [[NSCursor alloc] initWithImage:[[NSImage alloc] initWithSize:NSMakeSize(16, 16)] hotSpot:NSZeroPoint];
            return nothing;
        case 3: return NSCursor.openHandCursor;
        case 4: return NSCursor.closedHandCursor;
        case 5:
            if (!move) move = from_drawing(@"<svg xmlns='http://www.w3.org/2000/svg' width='20' height='20' viewBox='0 0 20 20'><path d='M10 1l3.4 3.6h-2.2v4.2h4.2V6.6L19 10l-3.6 3.4v-2.2h-4.2v4.2h2.2L10 19l-3.4-3.6h2.2v-4.2H4.6v2.2L1 10l3.6-3.4v2.2h4.2V4.6H6.6z' fill='#000' stroke='#fff' stroke-width='1' stroke-linejoin='round'/></svg>", NSMakePoint(10, 10));
            return move;
        case 6: return NSCursor.IBeamCursor;
        case 7: return NSCursor.crosshairCursor;
        case 8: return NSCursor.resizeLeftRightCursor;
        case 9: return NSCursor.resizeUpDownCursor;
        case 10: return corner(true);
        case 11: return corner(false);
        case 12:
            if (!turn) turn = from_drawing(@"<svg xmlns='http://www.w3.org/2000/svg' width='22' height='22' viewBox='0 0 24 24'><path d='M12 4a8 8 0 1 1-7.6 10.5' fill='none' stroke='#000' stroke-width='4' stroke-linecap='round'/><path d='M12 4a8 8 0 1 1-7.6 10.5' fill='none' stroke='#fff' stroke-width='2' stroke-linecap='round'/><path d='M2 9.5l2.4 5.4 5-3.6z' fill='#fff' stroke='#000' stroke-width='1'/></svg>", NSMakePoint(11, 11));
            return turn;
        default: return NSCursor.arrowCursor;
    }
}

static void (*rects_before)(id, SEL);
static void rects(id self, SEL cmd) {
    if (pointer) [self addCursorRect:((NSView *)self).bounds cursor:cursor_for(pointer)];
    else if (rects_before) rects_before(self, cmd);
}

// 0 gives the pointer back to the window.
void paint_pointer(uint64_t kind) {
    if (kind == pointer) return;
    NSView *v = window().contentView;
    if (!v) return;
    if (!rects_before) {
        Method m = class_getInstanceMethod(object_getClass(v), @selector(resetCursorRects));
        rects_before = (void (*)(id, SEL))method_getImplementation(m);
        class_replaceMethod(object_getClass(v), @selector(resetCursorRects), (IMP)rects, "v@:");
    }
    pointer = kind;
    [v.window invalidateCursorRectsForView:v];
    [cursor_for(kind) set];
}

// ---- Dropped files, and two fingers that spread

static NSString *dropped;
static uint64_t hovering;
static double pinched = 1, pinch_x, pinch_y;

static NSDragOperation drop_on(id self, SEL _cmd, id<NSDraggingInfo> info) {
    (void)self; (void)_cmd;
    hovering = [info.draggingPasteboard canReadObjectForClasses:@[ NSURL.class ] options:@{ NSPasteboardURLReadingFileURLsOnlyKey: @YES }];
    return hovering ? NSDragOperationCopy : NSDragOperationNone;
}
static void drop_off(id self, SEL _cmd, id<NSDraggingInfo> info) { (void)self; (void)_cmd; (void)info; hovering = 0; }
static BOOL drop_yes(id self, SEL _cmd, id<NSDraggingInfo> info) { (void)self; (void)_cmd; (void)info; return YES; }
static BOOL drop_do(id self, SEL _cmd, id<NSDraggingInfo> info) {
    (void)self; (void)_cmd;
    hovering = 0;
    NSURL *u = [info.draggingPasteboard readObjectsForClasses:@[ NSURL.class ] options:@{ NSPasteboardURLReadingFileURLsOnlyKey: @YES }].firstObject;
    dropped = u.path;
    return dropped != nil;
}

uint64_t paint_hovering(void) { return hovering; }
size_t paint_drop_take(uint8_t *out, size_t cap) { size_t n = dropped ? put(dropped, out, cap) : 0; dropped = nil; return n; }
// How far the fingers spread since this was last asked, as a factor (0), and where (1 and 2).
double paint_pinch(uint64_t what) { double was = pinched; if (what == 0) { pinched = 1; return was; } return what == 1 ? pinch_x : pinch_y; }

// Files opened from the Finder arrive like dropped ones.
static void opened(id self, SEL _cmd, NSApplication *app, NSArray<NSURL *> *urls) {
    (void)self; (void)_cmd; (void)app;
    for (NSURL *u in urls) if (u.isFileURL) { dropped = u.path; break; }
}
static NSApplicationTerminateReply leaving(id self, SEL _cmd, NSApplication *app) {
    (void)self; (void)_cmd; (void)app;
    if ([NSAppleEventManager.sharedAppleEventManager.currentAppleEvent attributeDescriptorForKeyword:kAEQuitReason]) return NSTerminateNow;
    quitting = 1;
    return NSTerminateCancel;
}

// The window's framework owns the app, so it is taught this before the window opens.
void paint_early(void) {
    Class owner = objc_getClass("UiAppDelegate");
    if (!owner) return;
    class_addMethod(owner, @selector(application:openURLs:), (IMP)opened, "v@:@@");
    class_replaceMethod(owner, @selector(applicationShouldTerminate:), (IMP)leaving, "Q@:@");
}
uint64_t paint_quitting(void) { uint64_t was = quitting; quitting = 0; return was; }

// ---- The window and its menus. Every item of ours carries a number, and the app asks for the last one chosen.

static NSMenuItem *item(NSMenu *m, NSString *title, SEL action, NSString *key) { return [m addItemWithTitle:title action:action keyEquivalent:key]; }
static void own(NSMenu *m, NSString *title, NSInteger tag, NSString *key, NSEventModifierFlags mods) {
    NSMenuItem *i = item(m, title, @selector(choose:), key);
    i.target = shell();
    i.tag = tag;
    if (key.length) i.keyEquivalentModifierMask = mods;
}

static NSMenu *menu(NSMenu *bar, NSString *title) {
    NSMenu *m = [[NSMenu alloc] initWithTitle:title];
    item(bar, title, NULL, @"").submenu = m;
    return m;
}

// ---- The top row, which is the window's title bar as well

static double top_tall, hot[4];
static BOOL is_hot(NSWindow *w, NSPoint p) {
    const double y = NSHeight(w.contentView.frame) - p.y;
    return y >= 0 && y <= top_tall && ((p.x >= hot[0] && p.x < hot[1]) || (p.x >= hot[2] && p.x < hot[3]));
}

// The Mac starts moving a window before the app hears of the press, so the window is held still while the pointer is over a button.
static void hold_still(NSWindow *w) {
    const BOOL loose = !is_hot(w, w.mouseLocationOutsideOfEventStream);
    if (w && w.movable != loose) w.movable = loose;
}

void paint_top(double tall, double a, double b, double c, double d) {
    top_tall = tall; hot[0] = a; hot[1] = b; hot[2] = c; hot[3] = d;
    hold_still(window());
}

// What the person set for a double click on a title bar.
static void title_double(NSWindow *w) {
    NSString *want = [NSUserDefaults.standardUserDefaults stringForKey:@"AppleActionOnDoubleClick"];
    if ([want isEqualToString:@"None"]) return;
    if ([want isEqualToString:@"Minimize"]) [w performMiniaturize:nil]; else [w performZoom:nil];
}

// The Mac keeps clicks at the top of a window for moving it. The ones on a button go to the app instead.
static NSEvent *top_click(NSEvent *e) {
    static NSView *held;
    NSWindow *w = window();
    if (e.type == NSEventTypeMouseMoved) { if (w) hold_still(w); return e; }
    if (e.type == NSEventTypeLeftMouseDown) {
        held = nil;
        if (!w || e.window != w || !w.isKeyWindow || NSHeight(w.contentView.frame) - e.locationInWindow.y > top_tall) return e;
        if (!is_hot(w, e.locationInWindow)) {
            if (e.clickCount != 2) return e;
            title_double(w);
            return nil;
        }
        held = [w.contentView hitTest:[w.contentView.superview convertPoint:e.locationInWindow fromView:nil]] ?: w.contentView;
        [held mouseDown:e];
        return nil;
    }
    if (!held) return e;
    NSView *v = held;
    if (e.type == NSEventTypeLeftMouseUp) { held = nil; [v mouseUp:e]; hold_still(w); } else [v mouseDragged:e];
    return nil;
}

uint64_t paint_full(void) { return (window().styleMask & NSWindowStyleMaskFullScreen) != 0; }

void paint_setup(double wide, double tall) {
    NSWindow *w = window();
    if (!NSApp || !w) return;
    // The window comes with an empty toolbar, which makes room for its buttons. This one is as tall as the app's top row.
    w.toolbarStyle = NSWindowToolbarStyleUnifiedCompact;
    w.titlebarSeparatorStyle = NSTitlebarSeparatorStyleNone;
    [NSEvent addLocalMonitorForEventsMatchingMask:NSEventMaskMouseMoved | NSEventMaskLeftMouseDown | NSEventMaskLeftMouseUp | NSEventMaskLeftMouseDragged handler:^NSEvent *(NSEvent *e) { return top_click(e); }];
    const NSRect all = w.screen.frame;
    [w setFrame:NSMakeRect(round(NSMidX(all) - wide / 2), round(NSMidY(all) - tall / 2), wide, tall) display:NO];
    w.contentMinSize = NSMakeSize(960, 640);
    NSView *view = w.contentView;
    // The view is a plain one that has these already, so it becomes one of a kind that answers them.
    Class cls = objc_allocateClassPair(object_getClass(view), "PaintDropView", 0);
    class_addMethod(cls, @selector(draggingEntered:), (IMP)drop_on, "Q@:@");
    class_addMethod(cls, @selector(draggingUpdated:), (IMP)drop_on, "Q@:@");
    class_addMethod(cls, @selector(draggingExited:), (IMP)drop_off, "v@:@");
    class_addMethod(cls, @selector(prepareForDragOperation:), (IMP)drop_yes, "c@:@");
    class_addMethod(cls, @selector(performDragOperation:), (IMP)drop_do, "c@:@");
    objc_registerClassPair(cls);
    object_setClass(view, cls);
    [view registerForDraggedTypes:@[ NSPasteboardTypeFileURL ]];
    [NSEvent addLocalMonitorForEventsMatchingMask:NSEventMaskMagnify handler:^NSEvent *(NSEvent *e) {
        if (e.window != w) return e;
        pinched *= 1 + e.magnification;
        pinch_x = e.locationInWindow.x;
        pinch_y = NSHeight(e.window.contentView.frame) - e.locationInWindow.y;
        return e;
    }];

    [NSUserDefaults.standardUserDefaults registerDefaults:@{ @"NSDisabledDictationMenuItem": @YES, @"NSDisabledCharacterPaletteMenuItem": @YES }];
    NSWindow.allowsAutomaticWindowTabbing = NO;
    const NSEventModifierFlags cmd = NSEventModifierFlagCommand;
    NSMenu *bar = [NSMenu new];
    NSMenu *app = menu(bar, @"Paint for Mac");
    item(app, @"About Paint for Mac", @selector(orderFrontStandardAboutPanel:), @"");
    [app addItem:NSMenuItem.separatorItem];
    NSMenu *services = [[NSMenu alloc] initWithTitle:@"Services"];
    item(app, @"Services", NULL, @"").submenu = services;
    [app addItem:NSMenuItem.separatorItem];
    item(app, @"Hide Paint for Mac", @selector(hide:), @"h");
    item(app, @"Hide Others", @selector(hideOtherApplications:), @"h").keyEquivalentModifierMask = cmd | NSEventModifierFlagOption;
    item(app, @"Show All", @selector(unhideAllApplications:), @"");
    [app addItem:NSMenuItem.separatorItem];
    item(app, @"Quit Paint for Mac", @selector(terminate:), @"q");

    NSMenu *file = menu(bar, @"File");
    own(file, @"New Canvas", 1, @"n", cmd);
    own(file, @"Open Image…", 2, @"o", cmd);
    own(file, @"Export PNG…", 3, @"s", cmd);
    [file addItem:NSMenuItem.separatorItem];
    item(file, @"Close Window", @selector(performClose:), @"w");

    NSMenu *edit = menu(bar, @"Edit");
    item(edit, @"Undo", @selector(undo:), @"z");
    item(edit, @"Redo", @selector(redo:), @"Z");
    [edit addItem:NSMenuItem.separatorItem];
    item(edit, @"Cut", @selector(cut:), @"x");
    item(edit, @"Copy", @selector(copy:), @"c");
    item(edit, @"Paste", @selector(paste:), @"v");
    item(edit, @"Select All", @selector(selectAll:), @"a");
    [edit addItem:NSMenuItem.separatorItem];
    own(edit, @"Clear Canvas", 4, @"", 0);

    NSMenu *view_menu = menu(bar, @"View");
    own(view_menu, @"Zoom In", 5, @"=", cmd);
    own(view_menu, @"Zoom Out", 6, @"-", cmd);
    own(view_menu, @"Actual Size", 7, @"1", cmd);
    own(view_menu, @"Fit to Window", 8, @"0", cmd);
    [view_menu addItem:NSMenuItem.separatorItem];
    item(view_menu, @"Enter Full Screen", @selector(toggleFullScreen:), @"f").keyEquivalentModifierMask = cmd | NSEventModifierFlagControl;

    NSMenu *win = menu(bar, @"Window");
    item(win, @"Minimize", @selector(performMiniaturize:), @"m");
    item(win, @"Zoom", @selector(performZoom:), @"");
    NSApp.mainMenu = bar;
    NSApp.windowsMenu = win;
    NSApp.servicesMenu = services;
}

uint64_t paint_menu_take(void) { uint64_t c = chosen; chosen = 0; return c; }

// Presses the real window as a hand would: 0 moves, 1 presses, 2 drags, 3 lets go. Only scripts use it.
void paint_hand(uint64_t what, double x, double y) {
    NSWindow *w = window();
    NSEventType t = what == 0 ? NSEventTypeMouseMoved : what == 1 ? NSEventTypeLeftMouseDown : what == 2 ? NSEventTypeLeftMouseDragged : NSEventTypeLeftMouseUp;
    NSPoint p = NSMakePoint(x, NSHeight(w.contentView.frame) - y);
    [NSApp postEvent:[NSEvent mouseEventWithType:t location:p modifierFlags:0 timestamp:NSProcessInfo.processInfo.systemUptime windowNumber:w.windowNumber context:nil eventNumber:0 clickCount:1 pressure:1] atStart:NO];
}

// How long the processor worked for this app so far, on all of its threads, in nanoseconds.
uint64_t paint_worked(void) {
    struct rusage u;
    getrusage(RUSAGE_SELF, &u);
    return ((uint64_t)u.ru_utime.tv_sec + (uint64_t)u.ru_stime.tv_sec) * 1000000000 + ((uint64_t)u.ru_utime.tv_usec + (uint64_t)u.ru_stime.tv_usec) * 1000;
}

// A key as if it was pressed on the keyboard, for tests in a real window: `ch` as it is without shift, `held` with 1 for shift, 2 for control, 4 for option and 8 for command.
void paint_press(uint64_t ch, uint64_t code, uint64_t held) {
    NSEventModifierFlags f = (held & 1 ? NSEventModifierFlagShift : 0) | (held & 2 ? NSEventModifierFlagControl : 0) | (held & 4 ? NSEventModifierFlagOption : 0) | (held & 8 ? NSEventModifierFlagCommand : 0);
    NSString *plain = [NSString stringWithFormat:@"%C", (unichar)ch], *typed = held & 1 ? plain.uppercaseString : plain;
    for (int up = 0; up < 2; up++) [NSApp postEvent:[NSEvent keyEventWithType:up ? NSEventTypeKeyUp : NSEventTypeKeyDown location:NSZeroPoint modifierFlags:f timestamp:NSProcessInfo.processInfo.systemUptime windowNumber:window().windowNumber context:nil characters:typed charactersIgnoringModifiers:typed isARepeat:NO keyCode:(unsigned short)code] atStart:NO];
}

// ---- Letters on the canvas, laid out in lines and drawn into pixels

static NSMutableArray *lines;
static NSMutableArray<NSNumber *> *facts;
static double text_size, text_line, text_rise;
static CGSize ink;
static const double text_room = 2;

static CTFontRef letters(uint64_t face, double size, bool bold, bool italic) {
    NSFont *f = nil;
    NSFontWeight weight = bold ? NSFontWeightBold : NSFontWeightRegular;
    if (face == 1) f = [NSFont fontWithName:bold ? @"IowanOldStyle-Bold" : @"IowanOldStyle-Roman" size:size] ?: [NSFont fontWithName:bold ? @"Georgia-Bold" : @"Georgia" size:size];
    else if (face == 2) f = [NSFont monospacedSystemFontOfSize:size weight:weight];
    if (!f) f = [NSFont systemFontOfSize:size weight:weight];
    if (italic) {
        NSFontDescriptor *d = [f.fontDescriptor fontDescriptorWithSymbolicTraits:f.fontDescriptor.symbolicTraits | NSFontDescriptorTraitItalic];
        NSFont *slanted = [NSFont fontWithDescriptor:d size:size];
        if (slanted) f = slanted;
    }
    return (CTFontRef)CFBridgingRetain(f);
}

// Lays out `s`, with the caret at byte `at` and the other end of what is picked at `from`. `look` is the face, with 4 for bold and
// 8 for italic. Says how many pixels the ink takes, as width << 32 | height; paint_text_fact knows the rest.
uint64_t paint_text(const uint8_t *s, size_t n, uint64_t look, double size, double line, uint64_t at, uint64_t from) {
    @autoreleasepool {
        CTFontRef f = letters(look & 3, size, look & 4, look & 8);
        text_size = size;
        text_line = line;
        // The top of the letters is where the font says they rise to, in whole pixels, as in a web page.
        text_rise = round(CTFontGetAscent(f));
        lines = [NSMutableArray new];
        facts = [NSMutableArray new];
        NSMutableArray<NSNumber *> *picked = [NSMutableArray new];
        double wide = 0, caret_x = 0, caret_y = 0, left = 0, right = 0;
        uint64_t lo = MIN(at, from), hi = MAX(at, from);
        size_t start = 0, k = 0;
        for (size_t i = 0; i <= n; i++) {
            if (i < n && s[i] != '\n') continue;
            NSString *words = text(s + start, i - start);
            NSDictionary *how = @{ (id)kCTFontAttributeName: (__bridge id)f, (id)kCTForegroundColorFromContextAttributeName: @YES };
            CTLineRef l = CTLineCreateWithAttributedString((CFAttributedStringRef)[[NSAttributedString alloc] initWithString:words attributes:how]);
            double w = CTLineGetTypographicBounds(l, NULL, NULL, NULL);
            CGRect b = words.length ? CTLineGetBoundsWithOptions(l, kCTLineBoundsUseGlyphPathBounds) : CGRectZero;
            left = MIN(left, CGRectGetMinX(b));
            right = MAX(right, MAX(w, CGRectGetMaxX(b)));
            wide = MAX(wide, w);
            double (^x)(uint64_t) = ^double(uint64_t byte) { return CTLineGetOffsetForStringIndex(l, (CFIndex)text(s + start, byte - start).length, NULL); };
            if (at >= start && at <= i) { caret_x = x(at); caret_y = (double)k * line; }
            if (hi > lo && lo <= i && hi >= start) {
                double a = lo > start ? x(lo) : 0, z = hi > i ? w + size / 4 : x(hi);
                if (z > a) [picked addObjectsFromArray:@[ @(a), @((double)k * line), @(z - a), @(line) ]];
            }
            [lines addObject:CFBridgingRelease(l)];
            start = i + 1;
            k++;
        }
        left = floor(left) - text_room;
        // Letters may rise above their line, or hang below it.
        double down = ceil(CTFontGetDescent(f)) + text_rise + (line - size) / 2;
        ink = CGSizeMake(ceil(right) + text_room - left, ceil((double)(k - 1) * line + MAX(line, down)) + size * 0.25 + text_room * 2);
        ink.height = ceil(ink.height);
        CFRelease(f);
        [facts addObjectsFromArray:@[ @(wide), @(k), @(caret_x), @(caret_y), @(left), @(-text_room), @(picked.count / 4) ]];
        [facts addObjectsFromArray:picked];
        return (uint64_t)ink.width << 32 | (uint64_t)ink.height;
    }
}

// 0 the widest line, 1 how many, 2 and 3 the caret, 4 and 5 where the ink starts, 6 how many boxes are picked, then each as x, y, w, h.
double paint_text_fact(uint64_t i) { return i < facts.count ? facts[i].doubleValue : 0; }

// Draws the letters that were laid out last, in one colour, as RGBA.
uint64_t paint_text_ink(uint64_t rgb, uint8_t *out, size_t cap) {
    size_t w = (size_t)ink.width, h = (size_t)ink.height;
    if (cap < w * h * 4) return 0;
    memset(out, 0, w * h * 4);
    CGContextRef c = paper(out, w, h);
    if (!c) return 0;
    CGContextSetAllowsFontSmoothing(c, true);
    CGContextSetShouldSmoothFonts(c, true);
    CGContextSetRGBFillColor(c, ((rgb >> 16) & 255) / 255.0, ((rgb >> 8) & 255) / 255.0, (rgb & 255) / 255.0, 1);
    for (NSUInteger i = 0; i < lines.count; i++) {
        double base = text_room + (double)i * text_line + (text_line - text_size) / 2 + text_rise;
        CGContextSetTextPosition(c, -paint_text_fact(4), (double)h - base);
        CTLineDraw((__bridge CTLineRef)lines[i], c);
    }
    CGContextRelease(c);
    // One colour everywhere, and only how much of it differs.
    for (size_t i = 0; i < w * h; i++) { uint8_t *p = out + i * 4; if (p[3]) { p[0] = (uint8_t)(rgb >> 16); p[1] = (uint8_t)(rgb >> 8); p[2] = (uint8_t)rgb; } }
    return 1;
}
