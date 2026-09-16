#ifndef MF_SMALL_WINDOW_PRESENTATION_METRICS_H
#define MF_SMALL_WINDOW_PRESENTATION_METRICS_H

#define MF_SMALL_WINDOW_LIGHTWEIGHT_MAXIMUM_SCALE 1.12

// Photo reference: content width ~= 60% of a portrait display, slightly above center.
#define MF_SMALL_WINDOW_CONTENT_CORNER_RADIUS 18.0
#define MF_SMALL_WINDOW_DEFAULT_SCALE 0.915
#define MF_SMALL_WINDOW_DEFAULT_CENTER_X_RATIO 0.515
#define MF_SMALL_WINDOW_DEFAULT_CENTER_Y_RATIO 0.475
#define MF_SMALL_WINDOW_DEFAULT_PANDA_Y_RATIO 0.16
#define MF_SMALL_WINDOW_LANDSCAPE_MINI_SCALE 0.38
#define MF_SMALL_WINDOW_LIGHTWEIGHT_INDICATOR_TOP_SPACING 10.0
#define MF_SMALL_WINDOW_LIGHTWEIGHT_INDICATOR_HEIGHT 4.0
#define MF_SMALL_WINDOW_LIGHTWEIGHT_INDICATOR_BOTTOM_SPACING 10.0

// A native landscape Scene displayed on a portrait workspace needs a larger
// Mini affordance than the generic 0.34 role. It remains a uniform scale of
// the same aspect-fit Shell; only the product role size and initial height
// differ for this exact display/target combination.
#define MF_SMALL_WINDOW_PORTRAIT_LANDSCAPE_MINI_SCALE 0.45
#define MF_SMALL_WINDOW_PORTRAIT_LANDSCAPE_MINI_DEFAULT_CENTER_Y_RATIO 0.12

#endif
