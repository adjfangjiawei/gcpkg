#include <gpiod.h>
#include <stdio.h>

int main(void) {
    struct gpiod_line_settings *ls = gpiod_line_settings_new();
    struct gpiod_line_config *lc = gpiod_line_config_new();
    if (!ls || !lc) return 1;
    gpiod_line_settings_set_direction(ls, GPIOD_LINE_DIRECTION_OUTPUT);
    gpiod_line_settings_set_output_value(ls, GPIOD_LINE_VALUE_ACTIVE);
    unsigned int offset = 17;
    int rc = gpiod_line_config_add_line_settings(lc, &offset, 1, ls);
    printf("libgpiod %s config_rc=%d num_lines=%zu\n",
           gpiod_api_version(), rc, gpiod_line_config_get_num_configured_offsets(lc));
    int ok = (rc == 0 && gpiod_line_config_get_num_configured_offsets(lc) == 1);
    gpiod_line_config_free(lc);
    gpiod_line_settings_free(ls);
    return ok ? 0 : 2;
}
