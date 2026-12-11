#include <yaml.h>
#include <stdio.h>
#include <string.h>

int main(void) {
    const char *doc = "project: gcpkg\nversion: 1\n";
    yaml_parser_t parser;
    yaml_event_t event;
    yaml_parser_initialize(&parser);
    yaml_parser_set_input_string(&parser, (const unsigned char *)doc, strlen(doc));
    int scalars = 0;
    while (yaml_parser_parse(&parser, &event)) {
        int done = (event.type == YAML_STREAM_END_EVENT);
        if (event.type == YAML_SCALAR_EVENT) ++scalars;
        yaml_event_delete(&event);
        if (done) break;
    }
    yaml_parser_delete(&parser);
    printf("libyaml %s scalars=%d\n", yaml_get_version_string(), scalars);
    return scalars == 4 ? 0 : 1;
}
