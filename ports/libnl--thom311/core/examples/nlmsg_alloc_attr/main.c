#include <netlink/netlink.h>
#include <netlink/msg.h>
#include <netlink/attr.h>
#include <stdio.h>

int main(void) {
    struct nl_msg *msg = nlmsg_alloc();
    if (!msg) return 1;
    nlmsg_put(msg, 0, 1, 16, 0, 0);
    nla_put_u32(msg, 1, 42);
    nla_put_string(msg, 2, "gcpkg");
    struct nlmsghdr *hdr = nlmsg_hdr(msg);
    printf("libnl-core nlmsg_len=%u\n", hdr->nlmsg_len);
    int ok = hdr->nlmsg_len > NLMSG_HDRLEN;
    nlmsg_free(msg);
    return ok ? 0 : 2;
}
