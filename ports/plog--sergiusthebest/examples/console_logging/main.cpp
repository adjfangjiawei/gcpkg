#include <plog/Log.h>
#include <plog/Initializers/ConsoleInitializer.h>
#include <plog/Formatters/TxtFormatter.h>
#include <iostream>

int main() {
    plog::init<plog::TxtFormatter>(plog::debug, plog::streamStdOut);
    PLOG_INFO << "plog console example ready";
    PLOG_DEBUG << "value=" << 42;
    std::cout << "plog ok\n";
    return 0;
}
