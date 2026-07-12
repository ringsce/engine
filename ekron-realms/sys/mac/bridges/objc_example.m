// Objective-C example bridge - see bridges.md. Demonstrates calling a real
// Foundation API (NSProcessInfo) from Pascal through a flat extern "C" ABI.
#import <Foundation/Foundation.h>
#include <string.h>
#include <stdlib.h>

const char *objc_bridge_os_version(void) {
    @autoreleasepool {
        NSString *version = [[NSProcessInfo processInfo] operatingSystemVersionString];
        return strdup([version UTF8String]);
    }
}

void objc_bridge_free_string(const char *s) {
    free((void *)s);
}
