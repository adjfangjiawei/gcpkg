#include <llama.h>
#include <cstdio>
#include <cstring>

int main() {
    llama_backend_init();
    const char *info = llama_print_system_info();
    llama_model_params mp = llama_model_default_params();
    std::printf("llama-cpp n_gpu_layers=%d sysinfo_len=%zu\n", mp.n_gpu_layers, info ? std::strlen(info) : 0);
    llama_backend_free();
    return info != nullptr ? 0 : 1;
}
