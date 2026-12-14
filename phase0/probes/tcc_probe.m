// Reports whether this process (or its responsible parent app) already has
// Screen Recording and Accessibility access. Preflight only: it never shows a
// prompt and never changes anything.
#import <CoreGraphics/CoreGraphics.h>
#import <ApplicationServices/ApplicationServices.h>
#include <stdio.h>

int main(void) {
    printf("CGPreflightScreenCaptureAccess: %s\n",
           CGPreflightScreenCaptureAccess() ? "granted" : "not granted");
    printf("AXIsProcessTrusted:             %s\n",
           AXIsProcessTrusted() ? "granted" : "not granted");
    printf("note: TCC attributes a CLI tool to its responsible app "
           "(Terminal, Claude, ...), so this reports that app's access.\n");
    return 0;
}
