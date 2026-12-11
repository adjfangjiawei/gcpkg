#define VK_NO_PROTOTYPES
#include <vk_mem_alloc.h>
#include <cstdio>

int main() {
    VmaAllocatorCreateInfo ci{};
    ci.vulkanApiVersion = VK_API_VERSION_1_2;
    VmaAllocationCreateInfo ai{};
    ai.usage = VMA_MEMORY_USAGE_AUTO;
    std::printf("vma header ok version=%u usage=%d\n", ci.vulkanApiVersion, static_cast<int>(ai.usage));
    return ci.vulkanApiVersion == VK_API_VERSION_1_2 ? 0 : 1;
}
