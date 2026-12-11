#include <curses.h>
#include <stdio.h>

int main(void) {
    const char *v = curses_version();
    printf("ncurses-tinfo version=%s\n", v);
    return v != NULL ? 0 : 1;
}
