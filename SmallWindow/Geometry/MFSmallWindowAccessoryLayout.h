#ifndef MF_SMALL_WINDOW_ACCESSORY_LAYOUT_H
#define MF_SMALL_WINDOW_ACCESSORY_LAYOUT_H
#include <math.h>
#include <stddef.h>
// Shared physical rail density. Slots target >=44pt; short inventories start
// at the top, and longer inventories scroll by this same pitch.
static inline size_t MFSmallWindowVerticalSlotCount(double width,double height) {
    if (!isfinite(width)||!isfinite(height)||width<=0||height<=0) return 1;
    return (size_t)fmax(1.0,floor(height/fmax(44.0,width)));
}
static inline double MFSmallWindowVerticalSlotPitch(double width,double height) {
    return isfinite(height)&&height>0 ? height/MFSmallWindowVerticalSlotCount(width,height):0;
}
// Landscape session Dock. Its avatars (<= 41.4pt, the portrait Dock size) sit
// on the 52pt launcher rail; counting slots by the rail width gave seven on the
// 383pt rail, 13pt between avatars. The Dock keeps the 44pt touch target and
// shows at most eight (450; nine would drop a slot under 44pt).
#define MF_SMALL_WINDOW_DOCK_VERTICAL_SLOT_MAXIMUM 8
static inline size_t MFSmallWindowDockVerticalSlotCount(double height) {
    if (!isfinite(height)||height<=0) return 1;
    return (size_t)fmax(1.0,fmin((double)MF_SMALL_WINDOW_DOCK_VERTICAL_SLOT_MAXIMUM,floor(height/44.0)));
}
#endif
