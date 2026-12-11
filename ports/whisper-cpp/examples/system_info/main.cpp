#include <whisper.h>
#include <cstdio>

int main() {
    const char *info = whisper_print_system_info();
    if (!info || !info[0]) return 1;
    std::printf("whisper-cpp sysinfo=%s\n", info);
    return 0;
}
