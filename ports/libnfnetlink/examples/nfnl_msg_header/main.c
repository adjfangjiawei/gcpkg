#include <libnfnetlink/libnfnetlink.h>
#include <stdio.h>
#include <string.h>

int main(void) {
    char buf[256];
    memset(buf, 0, sizeof(buf));
    nfnl_fill_hdr(NULL, (struct nlmsghdr *)buf, sizeof(buf), AF_INET, 0, 1, NLM_F_REQUEST);
    struct nlmsghdr *nlh = (struct nlmsghdr *)buf;
    nfnl_addattr32(nlh, sizeof(buf), 1, 0x12345678u);
    printf("nfnl nlmsg_len=%u\n", nlh->nlmsg_len);
    return nlh->nlmsg_len > sizeof(struct nlmsghdr) ? 0 : 1;
}
