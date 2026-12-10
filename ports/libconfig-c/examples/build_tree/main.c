#include <libconfig.h>
#include <stdio.h>

int main(void) {
    config_t cfg;
    config_init(&cfg);
    config_setting_t *root = config_root_setting(&cfg);
    config_setting_t *arr = config_setting_add(root, "nums", CONFIG_TYPE_ARRAY);
    for (int i = 1; i <= 4; ++i) {
        config_setting_t *e = config_setting_add(arr, NULL, CONFIG_TYPE_INT);
        config_setting_set_int(e, i * 10);
    }
    int n = config_setting_length(arr);
    int v3 = config_setting_get_int_elem(arr, 2);
    printf("array len=%d elem[2]=%d\n", n, v3);
    config_destroy(&cfg);
    return (n == 4 && v3 == 30) ? 0 : 1;
}
