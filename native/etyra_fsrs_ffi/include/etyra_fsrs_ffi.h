#ifndef ETYRA_FSRS_FFI_H
#define ETYRA_FSRS_FFI_H

#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

// Returns a newly allocated UTF-8 JSON string describing engine metadata and
// official FSRS-6 default weights. Caller must free with etyra_fsrs_free_string.
char* etyra_fsrs_version_json(void);

// Evaluates FSRS-6 weights against review history JSON and returns a newly
// allocated UTF-8 JSON string. Caller must free with etyra_fsrs_free_string.
char* etyra_fsrs_evaluate_json(const char* request_json);

// Optimizes FSRS-6 21 parameters offline from review history JSON and returns
// a newly allocated UTF-8 JSON string containing optimized weights and
// baseline vs optimized metrics. Caller must free with etyra_fsrs_free_string.
char* etyra_fsrs_optimize_json(const char* request_json);

// Computes FSRS-6 next states for all 4 ratings (used for cross-engine
// equivalence tests against dart-fsrs). Caller must free with etyra_fsrs_free_string.
char* etyra_fsrs_next_states_json(const char* request_json);

// Frees a string returned by any etyra_fsrs_*_json function. Safe on NULL.
void etyra_fsrs_free_string(char* ptr);

// Non-zero symbol anchor invoked by iOS AppDelegate so Xcode dead-code
// stripping never removes exported FFI functions from the final binary.
uintptr_t etyra_fsrs_keep_symbols(void);

#ifdef __cplusplus
}
#endif

#endif // ETYRA_FSRS_FFI_H
