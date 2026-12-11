#include <perfetto.h>
#include <cstdio>

int main() {
    perfetto::TracingInitArgs args;
    args.backends = perfetto::kInProcessBackend;
    perfetto::Tracing::Initialize(args);
    std::printf("perfetto-sdk in-process backend initialized=%d\n", (int)perfetto::Tracing::IsInitialized());
    return perfetto::Tracing::IsInitialized() ? 0 : 1;
}
