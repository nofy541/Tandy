#import "PosterBoardLauncher.h"
#import <objc/message.h>
#import <string.h>

BOOL TandyOpenPosterBoard(void) {
    if (![NSThread isMainThread]) return NO;
    @try {
        Class workspaceClass = NSClassFromString(@"LSApplicationWorkspace");
        SEL defaultSelector = NSSelectorFromString(@"defaultWorkspace");
        if (![workspaceClass respondsToSelector:defaultSelector]) return NO;
        NSMethodSignature *factory = [workspaceClass methodSignatureForSelector:defaultSelector];
        if (factory.numberOfArguments != 2 || factory.methodReturnType[0] != '@') return NO;
        id workspace = ((id (*)(id, SEL))objc_msgSend)(workspaceClass, defaultSelector);
        SEL openSelector = NSSelectorFromString(@"openApplicationWithBundleID:");
        if (![workspace respondsToSelector:openSelector]) return NO;
        NSMethodSignature *open = [workspace methodSignatureForSelector:openSelector];
        if (open.numberOfArguments != 3 || [open getArgumentTypeAtIndex:2][0] != '@') return NO;
        // Read the real scalar BOOL result rather than treating it as an object.
        if (strcmp(open.methodReturnType, @encode(BOOL)) != 0) return NO;
        return ((BOOL (*)(id, SEL, id))objc_msgSend)(workspace, openSelector, @"com.apple.PosterBoard");
    } @catch (NSException *exception) {
        return NO;
    }
}
