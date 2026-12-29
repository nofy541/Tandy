#ifndef TANDY_CLOCK_CORE_H
#define TANDY_CLOCK_CORE_H
#include <math.h>
#include <stdbool.h>
#include <stddef.h>

/* No device privileges or UIKit: these calculations are tested on the host. */
static inline bool TCWallDigits(int hour, int minute, int second, unsigned char out[6]) {
    if (!out || hour < 0 || hour > 23 || minute < 0 || minute > 59 || second < 0 || second > 59) return false;
    out[0] = (unsigned char)(hour / 10); out[1] = (unsigned char)(hour % 10);
    out[2] = (unsigned char)(minute / 10); out[3] = (unsigned char)(minute % 10);
    out[4] = (unsigned char)(second / 10); out[5] = (unsigned char)(second % 10);
    return true;
}

typedef struct { double height, width, digitWidth, colonWidth, gap; unsigned count; } TCLayout;
static inline TCLayout TCMakeLayout(double height, double availableWidth, double digitAspect, double colonAspect, bool seconds) {
    TCLayout empty = {0, 0, 0, 0, 0, 0};
    if (!isfinite(height) || !isfinite(availableWidth) || !isfinite(digitAspect) || !isfinite(colonAspect) ||
        height <= 0 || availableWidth <= 0 || digitAspect <= 0 || colonAspect <= 0) return empty;
    unsigned digits = seconds ? 6 : 4, colons = seconds ? 2 : 1;
    double gap = height * 0.045;
    double width = height * (digits * digitAspect + colons * colonAspect) + (digits + colons - 1) * gap;
    if (!isfinite(width) || width <= 0) return empty;
    double scale = fmin(1.0, availableWidth / width);
    TCLayout result = {height * scale, width * scale, height * digitAspect * scale, height * colonAspect * scale, gap * scale, digits + colons};
    return result;
}

/* Short polling is only for detecting a wall-clock boundary. It never counts
   elapsed ticks as seconds, so sleep, time-zone changes and clock corrections
   cannot accumulate clock drift. */
static inline double TCFrameDelay(double value) {
    return isfinite(value) && value >= 0.02 && value <= 10.0 ? value : 0.1;
}
#endif
