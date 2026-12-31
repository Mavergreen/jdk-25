// spec: docs/JAVAFX-AX.md — inspect this process's window using the informal AppKit API.
#import <AppKit/AppKit.h>
#include "jni.h"

static id attr(id element, NSString *key) {
    if ([[element accessibilityAttributeNames] containsObject:key])
        return [element accessibilityAttributeValue:key];
    return nil;
}

static const char *checkFXAX(NSWindow *window, jint phase) {
    id field = nil, password = nil, button = nil;
    NSString *label = phase == 2 ? @"Hello, Mavericks" : @"Your name";
    BOOL foundLabel = NO;
    for (id child in attr(window, NSAccessibilityChildrenAttribute)) {
        id role = attr(child, NSAccessibilityRoleAttribute);
        id value = attr(child, NSAccessibilityValueAttribute);
        if ([role isEqual:NSAccessibilityStaticTextRole] && [value isEqual:label])
            foundLabel = YES;
        if ([role isEqual:NSAccessibilityTextFieldRole]) {
            if ([value isEqual:@"Mavericks"]) field = child;
            else password = child;
        }
        if ([role isEqual:NSAccessibilityButtonRole] &&
            [attr(child, NSAccessibilityTitleAttribute) isEqual:@"Say hello"]) button = child;
    }
    if (!foundLabel) return phase == 2 ? "AXPress did not update label" : "missing label";
    if (!field || !password || !button) return "missing text field, password field or button";
    if (phase == 0) {
        if ([password accessibilityAttributeValue:NSAccessibilityValueAttribute])
            return "unexpected password value";
        BOOL masked = NO;
        for (id child in attr(password, NSAccessibilityChildrenAttribute)) {
            id text = attr(child, NSAccessibilityValueAttribute);
            if ([text isEqual:@"●●●●●●●●"]) masked = YES;
            else if (text) return "unexpected password child value";
        }
        if (!masked) return "password mask missing";
        if (![[password accessibilityAttributeValue:NSAccessibilitySubroleAttribute]
                isEqual:NSAccessibilitySecureTextFieldSubrole]) return "missing secure subrole";
        if (![[password accessibilityAttributeNames] containsObject:NSAccessibilitySubroleAttribute])
            puts("LIMIT FXAX password answers AXSubrole but omits it from accessibilityAttributeNames");
        if (![attr(field, NSAccessibilityFocusedAttribute) boolValue]) return "field not focused";
        if (![button accessibilityIsAttributeSettable:NSAccessibilityFocusedAttribute])
            return "button does not allow focus";
        [button accessibilitySetValue:@YES forAttribute:NSAccessibilityFocusedAttribute];
    } else if (phase == 1) {
        if (![attr(button, NSAccessibilityFocusedAttribute) boolValue]) return "button not focused";
        if (![[button accessibilityActionNames] containsObject:NSAccessibilityPressAction])
            return "missing AXPress action";
        [button accessibilityPerformAction:NSAccessibilityPressAction];
    }
    return NULL;
}

JNIEXPORT jstring JNICALL Java_FXAX_probe(JNIEnv *env, jclass type, jint phase) {
    const char *error = "FXAX window missing";
    if (![NSThread isMainThread]) return (*env)->NewStringUTF(env, "not on AppKit thread");
    @try {
        for (NSWindow *window in [NSApp windows]) {
            if ([[window title] isEqual:@"FXAX"]) error = checkFXAX(window, phase);
        }
    } @catch (NSException *e) {
        NSLog(@"FXAX: %@", e);
        error = "AppKit exception";
    }
    return error ? (*env)->NewStringUTF(env, error) : NULL;
}
