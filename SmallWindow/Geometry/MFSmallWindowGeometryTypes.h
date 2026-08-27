#ifndef MF_SMALL_WINDOW_GEOMETRY_TYPES_H
#define MF_SMALL_WINDOW_GEOMETRY_TYPES_H

#include <stdbool.h>

typedef struct {
    double x;
    double y;
    double width;
    double height;
} MFSmallWindowGeometryRect;

typedef struct {
    double width;
    double height;
} MFSmallWindowGeometrySize;

typedef struct {
    double x;
    double y;
} MFSmallWindowGeometryPoint;

typedef struct {
    double top;
    double left;
    double bottom;
    double right;
} MFSmallWindowGeometryInsets;

#endif
