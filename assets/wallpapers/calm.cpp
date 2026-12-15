// Renders the two logo-free Nova wallpapers as a binary PPM on stdout.
//   g++ -O3 calm.cpp -o calm
//   ./calm onyx 3840 2160 | magick ppm:- -strip PNG24:nova-onyx-3840x2160.png
//   ./calm midnight 3840 2160 | magick ppm:- -strip PNG24:nova-midnight-3840x2160.png
// Edges are one output pixel wide at any size; the fixed seeds keep renders repeatable.
#include <algorithm>
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <random>

static double sq(double v) { return v * v; }

static double curve(double x, double a, double b, double c, double d) {
    double t = 1 - x;
    return t * t * t * a + 3 * t * t * x * b + 3 * t * x * x * c + x * x * x * d;
}

static void put(double v) { putchar(std::clamp(int(v + .5), 0, 255)); }

static void onyx(int w, int h) {
    std::mt19937 rng(152);
    std::normal_distribution<> grain;
    for (int j = 0; j < h; j++) for (int i = 0; i < w; i++) {
        double x = (i + .5) / w, y = (j + .5) / h, k = 0;
        auto layer = [&](double top, double light) {
            double d = y - top;
            if (d * h < -.72) return;
            double t = std::clamp(.5 + h * d, 0., 1.);
            d = std::max(0., d);
            double v = 3 + 6 * exp(-d * 6) + light * (10 * exp(-d * 32) + 10 * exp(-d * 570)) + grain(rng) * .85;
            k += t * (v - k);
        };
        layer(.684 + .207 * cos(2.627 * x + .27), .78 + .22 * x);
        layer(.872 - .132 * cos(4.3 * (x - .713)), .85);
        layer(.946 - .087 * cos(4.83 * (x - .324)), 1.);
        for (int c = 0; c < 3; c++) put(k);
    }
}

static void midnight(int w, int h) {
    std::mt19937 rng(752);
    std::normal_distribution<> noise;
    for (int j = 0; j < h; j++) for (int i = 0; i < w; i++) {
        double x = (i + .5) / w, y = (j + .5) / h;
        double front = x < .53 ? curve(x / .53, .477, .528, .765, .765)
                               : curve((x - .53) / .47, .765, .765, .604, .564);
        double back = curve(std::max(0., x - .36) / .64, .728, .728, .483, .451);
        double f = y - front, b = y - back;
        double v = .8 * exp(-sq((x - .56) / .35) - sq((y - .75) / .19));
        double c[] = {2 + 2 * v, 7 + 5 * v, 15 + 8 * v};
        auto plane = [&](double d, double strength) {
            if (d * h < -.72) return;
            double t = std::clamp(d * h + .5, 0., 1.);
            double z = strength * (.72 * exp(-fmax(0, d) * 8.5) + .28 * exp(-fmax(0, d) * 46) + .42 * exp(-sq(d * 1300)));
            double p[] = {3 + 13 * z, 9 + 22 * z, 18 + 32 * z};
            for (int k = 0; k < 3; k++) c[k] += t * (p[k] - c[k]);
        };
        plane(b, .15 + .8 * exp(-sq((x - .765) / .22)));
        plane(f, .28 + .72 * exp(-sq((x - .32) / .29)) + .21 * exp(-sq((x - .82) / .22)));
        double g = noise(rng) * (f >= 0 || b >= 0 ? .98 : .48);
        for (double k : c) put(k + g);
    }
}

int main(int argc, char **argv) {
    int w = argc == 4 ? atoi(argv[2]) : 0, h = argc == 4 ? atoi(argv[3]) : 0;
    bool dark = argc == 4 && !strcmp(argv[1], "onyx");
    if (w < 1 || h < 1 || (!dark && strcmp(argv[1], "midnight"))) {
        fputs("usage: calm onyx|midnight WIDTH HEIGHT > image.ppm\n", stderr);
        return 2;
    }
    printf("P6\n%d %d\n255\n", w, h);
    dark ? onyx(w, h) : midnight(w, h);
}
