#include <dragonbox/dragonbox_to_chars.h>
#include <cstring>
#include <iostream>

int main() {
    char buf[64] = {0};
    jkj::dragonbox::to_chars(3.141592653589793, buf);
    if (std::strlen(buf) == 0) return 1;
    char fbuf[64] = {0};
    jkj::dragonbox::to_chars(0.1f, fbuf);
    std::cout << "dragonbox to_chars OK: double=" << buf << " float=" << fbuf << "\n";
    return 0;
}
