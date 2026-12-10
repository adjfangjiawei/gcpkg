#include <gflags/gflags.h>
#include <iostream>
#include <string>

DEFINE_string(host, "127.0.0.1", "Server hostname");
DEFINE_int32(port, 8080, "Server port");
DEFINE_bool(verbose, false, "Verbose logging");

int main(int argc, char **argv) {
    char arg0[] = "app";
    char arg1[] = "--host=localhost";
    char arg2[] = "--port=9090";
    char arg3[] = "--verbose";
    char *fake_argv[] = {arg0, arg1, arg2, arg3};
    int fake_argc = 4;
    char **ptr = fake_argv;
    (void)argc; (void)argv;
    gflags::ParseCommandLineFlags(&fake_argc, &ptr, true);
    if (FLAGS_host != "localhost" || FLAGS_port != 9090 || !FLAGS_verbose) return 1;
    std::cout << "gflags parse OK: " << FLAGS_host << ":" << FLAGS_port << "\n";
    gflags::ShutDownCommandLineFlags();
    return 0;
}
