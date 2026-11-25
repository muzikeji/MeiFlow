#import "MFSmallWindowRequest.h"

// Fixture helper (2026-11-25 audit D25): the admission controller's open queue
// holds MFSmallWindowPendingOpenRequest values. A scenario states the fields it
// cares about with the names the queue used to carry as dictionary keys; an
// absent key leaves the field unset, exactly like the dictionary did.
static inline __attribute__((unused)) MFSmallWindowPendingOpenRequest *MFTestPendingOpen(NSDictionary<NSString *, id> *fields) {
    MFSmallWindowPendingOpenRequest *request = [[MFSmallWindowPendingOpenRequest alloc]
        initWithBundleIdentifier:fields[@"bundleIdentifier"]
                          source:(MFSmallWindowRequestSource)[fields[@"source"] unsignedIntegerValue]];
    request.conversationIdentifier = fields[@"conversationIdentifier"];
    request.notificationRequestIdentifier = fields[@"notificationRequestIdentifier"];
    request.operationRequestIdentifier = fields[@"operationRequestIdentifier"];
    request.internalReplacementReplay = [fields[@"internalReplacementReplay"] boolValue];
    request.anchorSide = [fields[@"anchorSide"] integerValue];
    request.interactiveShrink = fields[@"interactiveShrink"];
    return request;
}
