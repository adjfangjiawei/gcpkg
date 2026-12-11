#include <rpcsvc/rquota.h>
#include <stdio.h>

int main(void) {
    printf("rpcsvc RQUOTAPROG=%lu RQUOTAVERS=%lu\n",
           (unsigned long)RQUOTAPROG, (unsigned long)RQUOTAVERS);
    return RQUOTAPROG != 0 ? 0 : 1;
}
