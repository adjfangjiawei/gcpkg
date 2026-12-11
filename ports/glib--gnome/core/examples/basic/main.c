#include <stdio.h>
#include <glib.h>

int main(void) {
    GString *s = g_string_new("hello");
    g_string_append(s, " glib");
    printf("glib %u.%u.%u: %s\n", glib_major_version, glib_minor_version, glib_micro_version, s->str);
    g_string_free(s, TRUE);
    return 0;
}
