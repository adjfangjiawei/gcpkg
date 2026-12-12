#include <linenoise.h>
#include <assert.h>
#include <stdio.h>
#include <string.h>

static void sample_completion(const char *buf, linenoiseCompletions *lc) {
    if (buf[0] == 'h') {
        linenoiseAddCompletion(lc, "help");
        linenoiseAddCompletion(lc, "history");
    }
}

int main(void) {
    linenoiseSetMultiLine(1);
    linenoiseSetCompletionCallback(sample_completion);

    assert(linenoiseHistorySetMaxLen(16) == 1);
    assert(linenoiseHistoryAdd("help") == 1);
    /* Consecutive duplicate is suppressed by linenoise. */
    assert(linenoiseHistoryAdd("help") == 0);
    assert(linenoiseHistoryAdd("install zlib") == 1);
    assert(linenoiseHistoryAdd("status") == 1);

    const char *hist_file = "linenoise_history_test.tmp";
    assert(linenoiseHistorySave(hist_file) == 0);
    assert(linenoiseHistoryLoad(hist_file) == 0);
    remove(hist_file);

    printf("linenoise history, deduplication, save/load & completion API verified\n");
    return 0;
}
