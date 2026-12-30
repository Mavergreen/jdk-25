// spec: PORT.md R61. Query our own AppKit window, without requesting accessibility permissions.
#import <AppKit/AppKit.h>
#import <dispatch/dispatch.h>
#include "jni.h"

static id attr(id element, NSString *key) {
    if ([[element accessibilityAttributeNames] containsObject:key])
        return [element accessibilityAttributeValue:key];
    return nil;
}

static id findControl(id element, NSString *role, NSString *name, int depth) {
    if (depth > 12) return nil;
    if ([attr(element, NSAccessibilityRoleAttribute) isEqual:role] &&
        ([attr(element, NSAccessibilityTitleAttribute) isEqual:name] ||
         [attr(element, NSAccessibilityValueAttribute) isEqual:name] ||
         [attr(element, NSAccessibilitySubroleAttribute) isEqual:name])) {
        return element;
    }
    for (id child in attr(element, NSAccessibilityChildrenAttribute)) {
        id match = findControl(child, role, name, depth + 1);
        if (match) return match;
    }
    return nil;
}

static const char *checkSwingAX(int phase) {
    NSWindow *window = nil;
    for (NSWindow *w in [NSApp windows]) {
        if ([[w title] isEqual:@"SwingAX"]) window = w;
    }
    if (!window) return "no SwingAX window";
    if (!findControl(window, NSAccessibilityStaticTextRole, @"Your name:", 0)) return "missing label";
    id password = findControl(window, NSAccessibilityTextFieldRole, NSAccessibilitySecureTextFieldSubrole, 0);
    if (!password || [attr(password, NSAccessibilityValueAttribute) isEqual:@"hidden"])
        return "secure field missing or unmasked";
    id field = findControl(window, NSAccessibilityTextFieldRole, @"Your name:", 0);
    if (![attr(field, NSAccessibilityValueAttribute) isEqual:@"Mavericks"])
        return "missing field or value";
    id button = findControl(window, NSAccessibilityButtonRole, @"Say hello", 0);
    if (!button) return "missing button";
    if (phase == 0) {
        if (![attr(field, NSAccessibilityFocusedAttribute) boolValue])
            return "field not focused";
        if (![button accessibilityIsAttributeSettable:NSAccessibilityFocusedAttribute])
            return "button focus is not settable";
        [button accessibilitySetValue:@YES forAttribute:NSAccessibilityFocusedAttribute];
    } else if (phase == 1 || phase == 3) {
        if (phase == 1 && ![attr(button, NSAccessibilityFocusedAttribute) boolValue])
            return "button not focused";
        if (![[button accessibilityActionNames] containsObject:NSAccessibilityPressAction])
            return "button does not offer AXPress";
        [button accessibilityPerformAction:NSAccessibilityPressAction];
    } else if (!findControl(window, NSAccessibilityStaticTextRole, @"Hello, Mavericks", 0)) {
        return "AXPress did not change the label";
    }
    return NULL;
}

JNIEXPORT jstring JNICALL Java_SwingAX_probe(JNIEnv *env, jclass type, jint phase) {
    __block const char *problem;
    dispatch_sync(dispatch_get_main_queue(), ^{
        @try {
            problem = checkSwingAX(phase);
        } @catch (NSException *e) {
            NSLog(@"SwingAX: %@", e);
            problem = "AppKit exception";
        }
    });
    return problem == NULL ? NULL : (*env)->NewStringUTF(env, problem);
}
