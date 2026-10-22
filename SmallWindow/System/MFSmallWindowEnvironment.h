// Transitional umbrella (audit D2, 2026-10-22): MFSmallWindowEnvironment
// split into system adaptation, overlay state and preferences. Importers that
// still ask for the old name get all three; new code imports the unit it
// needs.
#import "MFSmallWindowSystemAdaptation.h"
#import "MFSmallWindowOverlayState.h"
#import "MFSmallWindowPreferences.h"
