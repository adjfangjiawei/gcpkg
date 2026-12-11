#include <libmnl/libmnl.h>
#include <stdio.h>
#include <string.h>

static int attr_cb(const struct nlattr *attr, void *data) {
    int *seen = (int *)data;
    if (mnl_attr_get_type(attr) == 1 && mnl_attr_get_u32(attr) == 77) *seen |= 1;
    if (mnl_attr_get_type(attr) == 2 && strcmp(mnl_attr_get_str(attr), "eth0") == 0) *seen |= 2;
    return MNL_CB_OK;
}

int main(void) {
    char buf[512];
    struct nlmsghdr *nlh = mnl_nlmsg_put_header(buf);
    nlh->nlmsg_type = 16;
    nlh->nlmsg_flags = NLM_F_REQUEST;
    nlh->nlmsg_seq = 1;
    mnl_attr_put_u32(nlh, 1, 77);
    mnl_attr_put_strz(nlh, 2, "eth0");
    int seen = 0;
    mnl_attr_parse(nlh, 0, attr_cb, &seen);
    printf("nlmsg len=%u seen=0x%x\n", nlh->nlmsg_len, seen);
    return seen == 3 ? 0 : 1;
}
