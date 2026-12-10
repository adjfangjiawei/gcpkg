#include <acl/acl.h>
#include <iostream>
int main() {
    aclError ret = aclInit(nullptr);
    std::cout << "Huawei Ascend CANN aclInit returned " << ret << "\n";
    if (ret == ACL_SUCCESS) aclFinalize();
    return 0;
}
