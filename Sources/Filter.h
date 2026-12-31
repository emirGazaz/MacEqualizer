#pragma once
#include <math.h>
#include <stdatomic.h>
#include <stdint.h>

enum { bands = 10 };
static const double hz[bands] = { 32, 80, 140, 250, 500, 1000, 2000, 4000, 8000, 12000 };
typedef struct {
    double b0, b1, b2, a2, z1[2], z2[2];
} Peak;
typedef struct {
    Peak peaks[bands];
    int active[bands], count;
    double rate, db[bands], trim;
    _Atomic int target[bands + 1];
} Filter;

static inline void prepare(Filter *f, double rate) {
    *f = (Filter){ .rate = rate, .trim = 1 };
}

// Update once per block. Limit changes to about 1 dB per 5 ms.
static inline void update(Filter *f, unsigned frames) {
    f->count = 0;
    double step = frames * 200.0 / f->rate;
    for (int i = 0; i <= bands; ++i) {
        double goal = atomic_load_explicit(&f->target[i], memory_order_relaxed);
        if (i == bands) {
            double gain = pow(10, goal / 20);
            f->trim += (gain - f->trim) * fmin(1, step / 4);
            break;
        }
        Peak *p = &f->peaks[i];
        if (goal == 0 && f->db[i] == 0) {
            if (p->b0) *p = (Peak){0};
            continue;
        }
        f->active[f->count++] = i;
        if (goal == f->db[i] && p->b0) continue;
        f->db[i] += fmax(-step, fmin(step, goal - f->db[i]));
        // Peaking biquad, Q = 0.9. Normalized a1 equals b1.
        double w = 2 * M_PI * hz[i] / f->rate;
        double alpha = sin(w) / 1.8, a = pow(10, f->db[i] / 40);
        double norm = 1 / (1 + alpha / a);
        p->b0 = (1 + alpha * a) * norm;
        p->b1 = -2 * cos(w) * norm;
        p->b2 = (1 - alpha * a) * norm;
        p->a2 = (1 - alpha / a) * norm;
    }
}

static inline float sample(Filter *f, int channel, double x) {
    x *= f->trim;
    for (int i = 0; i < f->count; ++i) {
        Peak *p = &f->peaks[f->active[i]];
        double y = p->b0 * x + p->z1[channel];
        p->z1[channel] = p->b1 * (x - y) + p->z2[channel];
        p->z2[channel] = p->b2 * x - p->a2 * y;
        x = y;
    }
    return fmax(-1, fmin(1, x));
}
