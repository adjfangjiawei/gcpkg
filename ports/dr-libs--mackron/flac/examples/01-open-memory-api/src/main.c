#define DR_FLAC_IMPLEMENTATION
#include <dr_flac.h>
#include <assert.h>
#include <stdio.h>
#include <string.h>

int main(void) {
    assert(drflac_version_string() != NULL && strlen(drflac_version_string()) > 0);
    const unsigned char bad[] = { 'N', 'O', 'P', 'E', 0, 1, 2, 3 };
    drflac *f = drflac_open_memory(bad, sizeof(bad), NULL);
    assert(f == NULL);
    printf("dr_flac %s verified (rejected invalid buffer cleanly)\n", drflac_version_string());
    return 0;
}
