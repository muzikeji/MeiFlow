#ifndef MF_LAUNCHER_PANDA_INTERACTION_H
#define MF_LAUNCHER_PANDA_INTERACTION_H
#include <math.h>
#include <stdbool.h>
static inline bool MFLauncherPandaExpansionForTranslation(bool expanded,double dx,double dy) {
    if (!isfinite(dx)||!isfinite(dy)||fabs(dx)<12.0||fabs(dx)<fabs(dy)*1.2) return expanded;
    return dx>0.0;
}
#endif
