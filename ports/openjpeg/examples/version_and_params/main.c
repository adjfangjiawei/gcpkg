#include <openjpeg.h>
#include <stdio.h>

int main(void) {
    opj_cparameters_t params;
    opj_set_default_encoder_parameters(&params);
    printf("openjpeg %s default_numresolution=%d\n", opj_version(), params.numresolution);
    return (opj_version() != NULL && params.numresolution > 0) ? 0 : 1;
}
