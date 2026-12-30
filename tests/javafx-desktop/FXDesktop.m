// Observe only the disposable guest's test windows and pasteboard type identifiers.
#import <AppKit/AppKit.h>
#include "jni.h"

JNIEXPORT jboolean JNICALL Java_FXDesktop_hasType(JNIEnv *env, jclass type, jboolean drag, jboolean file) {
    if (![NSThread isMainThread]) return JNI_FALSE;
    NSPasteboard *board = drag ? [NSPasteboard pasteboardWithName:NSDragPboard]
                              : [NSPasteboard generalPasteboard];
    NSArray *types = [board types];
    NSLog(@"FXDesktop %@ types %@", drag ? @"drag" : @"clipboard", types);
    return [types containsObject:file ? @"public.file-url" : @"public.url"];
}

JNIEXPORT jdouble JNICALL Java_FXDesktop_backingScale(JNIEnv *env, jclass type, jboolean unified) {
    if (![NSThread isMainThread]) return 0;
    for (NSWindow *window in [NSApp windows]) {
        if (![window isVisible] || ![[window title] hasPrefix:@"JavaFX "]) continue;
        NSLog(@"FXDesktop %@ styleMask=%#lx backing=%g frame=%@ content=%@",
              [window title], (unsigned long)[window styleMask], [window backingScaleFactor],
              NSStringFromRect([window frame]), NSStringFromRect([[window contentView] frame]));
        // spec: docs/JAVAFX.md — 10.9 headers omit the 0x8000 EXTENDED style bit.
        NSUInteger expected = unified ? NSTexturedBackgroundWindowMask : 0x8000;
        if (!([window styleMask] & expected)) return 0;
        return [window backingScaleFactor];
    }
    return 0;
}
