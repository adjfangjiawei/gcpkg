#include <vulkan/vulkan.h>
#include <stdio.h>

int main(void) {
    uint32_t v = VK_MAKE_API_VERSION(0, 1, 3, 0);
    printf("vulkan-headers header_version=%u api=%u.%u.%u\n",
           VK_HEADER_VERSION, VK_API_VERSION_MAJOR(v), VK_API_VERSION_MINOR(v), VK_API_VERSION_PATCH(v));
    return (VK_API_VERSION_MAJOR(v) == 1 && VK_API_VERSION_MINOR(v) == 3) ? 0 : 1;
}
