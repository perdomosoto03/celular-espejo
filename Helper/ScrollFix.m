// Loaded into scrcpy when the app starts it. scrcpy sends a trackpad swipe as dozens of mouse wheel
// steps, and Android's home screen turns one page per step. Here the swipe becomes one finger that
// touches, moves and lifts, so Android treats it like a swipe on the phone. Mouse wheels are left alone.
#import <AppKit/AppKit.h>
#import <dlfcn.h>

// From SDL_events.h (SDL 3).
enum { FingerDown = 0x700, FingerUp, FingerMotion };
typedef union {
    struct {
        uint32_t type, reserved;
        uint64_t timestamp, touchID, fingerID;
        float x, y, dx, dy, pressure;
        uint32_t windowID;
    } finger;
    uint8_t padding[128];
} SDLEvent;

static bool (*pushEvent)(SDLEvent *);
static double factor = 1;
static NSPoint start, moved; // Points from the top left of the window.
static bool tracking, touching;

static void sendFinger(uint32_t type, NSPoint point, NSSize size) {
    SDLEvent event = {.finger = {.type = type, .touchID = 1, .fingerID = 1, .x = point.x / size.width, .y = point.y / size.height,
                                 .pressure = type == FingerUp ? 0 : 1}};
    pushEvent(&event);
}

static double clamp(double value, double low, double high) { return MIN(MAX(value, low), high); }

static NSEvent *handle(NSEvent *event) {
    NSWindow *window = event.window;
    if (!window || !event.hasPreciseScrollingDeltas) return event;
    if (event.momentumPhase != NSEventPhaseNone) return nil; // Android adds its own.
    if (event.phase == NSEventPhaseNone) return event;

    NSSize size = window.contentView.bounds.size;
    NSPoint last = {clamp(start.x + moved.x, 0, size.width - 1), clamp(start.y + moved.y, 0, size.height - 1)};
    if (event.phase & (NSEventPhaseBegan | NSEventPhaseMayBegin)) {
        if (touching) sendFinger(FingerUp, last, size);
        NSPoint mouse = [window convertPointFromScreen:NSEvent.mouseLocation];
        // Away from the edges, where Android would take the swipe as "back" or "home".
        start = NSMakePoint(clamp(mouse.x, size.width * 0.1, size.width * 0.9), clamp(size.height - mouse.y, size.height * 0.06, size.height * 0.94));
        moved = NSZeroPoint;
        touching = false;
        tracking = true;
    }
    if (!tracking) return nil;

    moved.x += event.scrollingDeltaX * factor;
    moved.y += event.scrollingDeltaY * factor;
    // Wait for a clear movement: a finger that stays still would be a long press.
    if (!touching && hypot(moved.x, moved.y) >= 6) {
        sendFinger(FingerDown, start, size);
        touching = true;
    }
    NSPoint wanted = {start.x + moved.x, start.y + moved.y};
    NSPoint point = {clamp(wanted.x, 0, size.width - 1), clamp(wanted.y, 0, size.height - 1)};
    bool ended = event.phase & (NSEventPhaseEnded | NSEventPhaseCancelled);
    if (touching && !ended) sendFinger(FingerMotion, point, size);
    // At the edge of the screen the finger lifts, and Android carries on with the speed it had.
    if (ended || !NSEqualPoints(wanted, point)) {
        if (touching) sendFinger(FingerUp, point, size);
        touching = tracking = false;
    }
    return nil;
}

__attribute__((constructor)) static void install(void) {
    unsetenv("DYLD_INSERT_LIBRARIES"); // Do not pass it on to adb.
    const char *value = getenv("SCROLL_FACTOR");
    if (value && atof(value) > 0) factor = atof(value);
    pushEvent = dlsym(RTLD_MAIN_ONLY, "SDL_PushEvent");
    if (!pushEvent) return; // Another scrcpy build: scrolling works as it always did.
    [NSNotificationCenter.defaultCenter addObserverForName:NSApplicationDidFinishLaunchingNotification object:nil queue:nil usingBlock:^(NSNotification *note) {
        [NSEvent addLocalMonitorForEventsMatchingMask:NSEventMaskScrollWheel handler:^(NSEvent *event) { return handle(event); }];
    }];
}
