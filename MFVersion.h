#ifndef MF_VERSION_H
#define MF_VERSION_H

// Report schema only. It changes when a report's shape changes and is
// independent of the package. The package identity (control Version, source
// SHA, git HEAD, loaded image UUID) is generated at build time; use
// MFCandidatePackageVersion / MFMeiFlowCandidateIdentity() from
// Runtime/MFCandidateIdentity.h.
#define MFMeiFlowReportSchema @68

#endif
