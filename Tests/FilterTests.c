#include "../Sources/Filter.h"
#include <assert.h>
#include <stdio.h>

static void check(int rate, int band, int gain) {
    Filter f;
    prepare(&f, rate);
    atomic_store(&f.target[band], gain);
    double input = 0, output = 0;
    for (int i = 0; i < rate; ++i) {
        if (i % 128 == 0) update(&f, 128);
        double x = .01 * sin(2 * M_PI * (band == bands ? 440 : hz[band]) * i / rate);
        double y = sample(&f, 0, x);
        assert(sample(&f, 1, 0) == 0);
        if (!gain) assert(fabs(y - x) < 1e-6);
        if (i >= rate / 2) {
            input += x * x;
            output += y * y;
        }
    }
    assert(fabs(10 * log10(output / input) - gain) < 0.01);
}

int main(void) {
    int rates[] = {32000, 44100, 48000, 96000};
    for (int i = 0; i < 4; ++i)
        for (int b = 0; b <= bands; ++b)
            for (int g = -24; g <= 24; g += 6)
                check(rates[i], b, g);
    puts("396 gain, flat response and channel isolation checks passed");
}
