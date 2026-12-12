#include <assert.h>
#include <stdio.h>
#include <string.h>
#include <kpathsea/kpathsea.h>

int main(int argc, char **argv) {
    kpathsea kpse = kpathsea_new();
    assert(kpse != NULL);
    kpathsea_set_program_name(kpse, argc > 0 ? argv[0] : "kpse-demo", "kpse-demo");
    assert(kpse->program_name != NULL && strlen(kpse->program_name) > 0);
    printf("kpathsea initialized for program=%s (version=%s)\n",
           kpse->program_name, kpathsea_version_string);
    kpathsea_finish(kpse);
    return 0;
}
