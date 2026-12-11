#include <quill/Backend.h>
#include <quill/Frontend.h>
#include <quill/LogMacros.h>
#include <quill/Logger.h>
#include <quill/sinks/ConsoleSink.h>
#include <cstdio>

int main() {
    quill::Backend::start();
    auto sink = quill::Frontend::create_or_get_sink<quill::ConsoleSink>("console");
    quill::Logger* logger = quill::Frontend::create_or_get_logger("demo", std::move(sink));
    LOG_INFO(logger, "quill async logger ready: value={}", 42);
    logger->flush_log();
    std::printf("quill ok\n");
    return 0;
}
