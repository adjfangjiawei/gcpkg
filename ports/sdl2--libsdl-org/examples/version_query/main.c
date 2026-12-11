#include <SDL2/SDL.h>
#include <stdio.h>

int main(void) {
    SDL_version compiled, linked;
    SDL_VERSION(&compiled);
    SDL_GetVersion(&linked);
    printf("sdl2 compiled=%u.%u.%u linked=%u.%u.%u\n",
           compiled.major, compiled.minor, compiled.patch,
           linked.major, linked.minor, linked.patch);
    return linked.major == 2 ? 0 : 1;
}
