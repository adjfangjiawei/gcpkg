#include <nanobind/nb_defs.h>
#include <cstdio>

int main() {
    std::printf("nanobind %d.%d.%d\n", NB_VERSION_MAJOR, NB_VERSION_MINOR, NB_VERSION_PATCH);
    return NB_VERSION_MAJOR == 2 ? 0 : 1;
}
