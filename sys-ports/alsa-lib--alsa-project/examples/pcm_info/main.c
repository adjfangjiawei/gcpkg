#include <alsa/asoundlib.h>
#include <stdio.h>

int main(void) {
    const char *ver = snd_asoundlib_version();
    int w16 = snd_pcm_format_width(SND_PCM_FORMAT_S16_LE);
    snd_config_t *top = NULL;
    if (snd_config_top(&top) < 0 || !top) return 1;
    snd_config_delete(top);
    printf("alsa-lib %s s16_width=%d\n", ver ? ver : "?", w16);
    return (w16 == 16) ? 0 : 2;
}
