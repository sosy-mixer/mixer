#pragma once
#include <stdint.h>
#ifdef __cplusplus
extern "C" {
#endif
// Return zero from progress to cancel the operation. No media paths or text are logged.
typedef int32_t (*sosy_progress)(void *, int32_t, int32_t);
int32_t sosy_generate(const char *model, const char *prompt, const char *grammar, int32_t gpu,
                      int32_t threads, int32_t limit, char *output, int32_t capacity,
                      void *observer, sosy_progress progress);
#ifdef __cplusplus
}
#endif
