#include <xxhash.h>
#include <stdio.h>
#include <string.h>

int main(void) {
    const char *s = "gcpkg-xxhash";
    XXH32_hash_t h32 = XXH32(s, strlen(s), 0);
    XXH64_hash_t h64 = XXH64(s, strlen(s), 0);
    XXH64_hash_t h3 = XXH3_64bits(s, strlen(s));
    printf("xxhash ver=%u h32=%08x h64=%016llx h3=%016llx\n",
           XXH_versionNumber(), (unsigned)h32, (unsigned long long)h64, (unsigned long long)h3);
    return (h32 != 0 && h64 != 0 && h3 != 0) ? 0 : 1;
}
