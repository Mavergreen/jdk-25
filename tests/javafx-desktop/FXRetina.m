#import <AppKit/AppKit.h>
#import <CoreGraphics/CoreGraphics.h>
#include "jni.h"

JNIEXPORT jboolean JNICALL Java_FXRetina_checkBacking(JNIEnv *env, jclass type) {
    if (![NSThread isMainThread]) return JNI_FALSE;
    for (NSWindow *window in [NSApp windows]) {
        if (![window isVisible] || ![[window title] isEqual:@"FXRetina"]) continue;
        NSScreen *screen = [window screen];
        CGDirectDisplayID display = [[[screen deviceDescription] objectForKey:@"NSScreenNumber"] unsignedIntValue];
        if (!display) return JNI_FALSE;
        NSView *view = [window contentView];
        NSRect bounds = [view bounds];
        NSRect backing = [view convertRectToBacking:bounds];
        BOOL builtin = CGDisplayIsBuiltin(display);
        NSLog(@"built-in=%d screen=%@ scale=%g bounds=%@ backing=%@", builtin,
              NSStringFromRect([screen frame]), [window backingScaleFactor],
              NSStringFromRect(bounds), NSStringFromRect(backing));
        return builtin && [window backingScaleFactor] == 2 &&
               NSEqualSizes(bounds.size, NSMakeSize(320, 120)) &&
               NSEqualSizes(backing.size, NSMakeSize(640, 240));
    }
    return JNI_FALSE;
}
