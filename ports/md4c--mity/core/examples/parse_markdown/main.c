#include <md4c.h>
#include <stdio.h>
#include <string.h>

static int enter_block(MD_BLOCKTYPE t, void *d, void *u) { (void)d; if (t == MD_BLOCK_H) (*(int *)u)++; return 0; }
static int leave_block(MD_BLOCKTYPE t, void *d, void *u) { (void)t; (void)d; (void)u; return 0; }
static int enter_span(MD_SPANTYPE t, void *d, void *u) { (void)t; (void)d; (void)u; return 0; }
static int leave_span(MD_SPANTYPE t, void *d, void *u) { (void)t; (void)d; (void)u; return 0; }
static int text_cb(MD_TEXTTYPE t, const MD_CHAR *s, MD_SIZE n, void *u) { (void)t; (void)s; (void)n; (void)u; return 0; }

int main(void) {
    MD_PARSER p = { 0, MD_DIALECT_COMMONMARK, enter_block, leave_block, enter_span, leave_span, text_cb, NULL, NULL };
    int headings = 0;
    const char *md = "# Title\n\n## Sub\n";
    int rc = md_parse(md, (MD_SIZE)strlen(md), &p, &headings);
    printf("md4c rc=%d headings=%d\n", rc, headings);
    return (rc == 0 && headings == 2) ? 0 : 1;
}
