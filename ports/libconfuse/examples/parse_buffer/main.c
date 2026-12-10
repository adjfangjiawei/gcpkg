#include <confuse.h>
#include <stdio.h>
#include <string.h>

int main(void) {
    cfg_opt_t opts[] = {
        CFG_STR("target", "default", CFGF_NONE),
        CFG_INT("retries", 3, CFGF_NONE),
        CFG_BOOL("verbose", cfg_false, CFGF_NONE),
        CFG_END()
    };
    cfg_t *cfg = cfg_init(opts, CFGF_NONE);
    const char *buf = "target = \"linux-x64\"\nretries = 5\nverbose = true\n";
    if (cfg_parse_buf(cfg, buf) != CFG_SUCCESS) return 1;
    printf("target=%s retries=%ld verbose=%d\n", cfg_getstr(cfg, "target"), cfg_getint(cfg, "retries"), (int)cfg_getbool(cfg, "verbose"));
    int ok = (strcmp(cfg_getstr(cfg, "target"), "linux-x64") == 0 && cfg_getint(cfg, "retries") == 5 && cfg_getbool(cfg, "verbose"));
    cfg_free(cfg);
    return ok ? 0 : 2;
}
