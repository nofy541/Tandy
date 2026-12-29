#include "../ClockCore.h"
#include <assert.h>
#include <stdio.h>
#include <float.h>

int main(void) {
    unsigned char d[6]; unsigned tested = 0;
    /* Exhaust every real second of a 24-hour day, including all rollovers. */
    for (int h = 0; h < 24; h++) for (int m = 0; m < 60; m++) for (int s = 0; s < 60; s++) {
        assert(TCWallDigits(h, m, s, d));
        assert(d[0] * 10 + d[1] == h && d[2] * 10 + d[3] == m && d[4] * 10 + d[5] == s);
        for (int i = 0; i < 6; i++) assert(d[i] <= 9);
        tested++;
    }
    assert(!TCWallDigits(24, 0, 0, d)); assert(!TCWallDigits(-1, 0, 0, d));
    assert(!TCWallDigits(0, 60, 0, d)); assert(!TCWallDigits(0, 0, 60, d)); assert(!TCWallDigits(0, 0, 0, NULL));
    for (int w = 100; w <= 500; w++) for (int seconds = 0; seconds < 2; seconds++) {
        TCLayout l = TCMakeLayout(92, w, 0.72, 0.3, seconds);
        assert(l.height > 0 && l.height <= 92 && l.width <= w + 1e-8);
        unsigned digits = seconds ? 6 : 4, colons = seconds ? 2 : 1;
        double used = digits * l.digitWidth + colons * l.colonWidth + (l.count - 1) * l.gap;
        assert(fabs(used - l.width) < 1e-8);
    }
    assert(TCMakeLayout(NAN, 400, 1, 1, true).count == 0);
    assert(TCMakeLayout(92, 0, 1, 1, true).count == 0);
    assert(TCMakeLayout(92, 400, -1, 1, true).count == 0);
    assert(TCMakeLayout(DBL_MAX, 400, DBL_MAX, 1, true).count == 0);
    assert(TCFrameDelay(NAN) == 0.1 && TCFrameDelay(0) == 0.1 && TCFrameDelay(0.04) == 0.04);
    printf("PASS: %u wall-clock seconds, 802 layouts, invalid inputs and GIF timing\n", tested);
    return 0;
}
