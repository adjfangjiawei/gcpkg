#include <pcap/pcap.h>
#include <stdio.h>

int main(void) {
    pcap_t *p = pcap_open_dead(DLT_EN10MB, 65535);
    if (!p) return 1;
    struct bpf_program fp;
    if (pcap_compile(p, &fp, "tcp and port 443", 1, PCAP_NETMASK_UNKNOWN) != 0) return 2;
    printf("%s bpf_insns=%u\n", pcap_lib_version(), fp.bf_len);
    int ok = fp.bf_len > 0;
    pcap_freecode(&fp);
    pcap_close(p);
    return ok ? 0 : 3;
}
