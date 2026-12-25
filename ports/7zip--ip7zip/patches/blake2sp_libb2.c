/* The functions of 7-Zip's C/Blake2.h on top of libb2, which takes the place of C/Blake2s.c. */
#include <blake2.h>
#include "C/Blake2.h"

/* patches/Blake2_h.yaml makes CBlake2sp large enough to hold the state of libb2 */
typedef char state_fits_into_CBlake2sp[sizeof(blake2sp_state) <= sizeof(((CBlake2sp *)0)->state) ? 1 : -1];

#define STATE(p) ((blake2sp_state *)(void *)(p)->state)

/* `algo` names one of upstream's implementations (0 = automatic); libb2 has a single entry point. */
BoolInt Blake2sp_SetFunction(CBlake2sp *p, unsigned algo)
{
  (void)p;
  return algo == 0;
}

void z7_Black2sp_Prepare(void)
{
}

void Blake2sp_InitState(CBlake2sp *p)
{
  blake2sp_init(STATE(p), Z7_BLAKE2S_DIGEST_SIZE);
}

void Blake2sp_Init(CBlake2sp *p)
{
  Blake2sp_InitState(p);
}

void Blake2sp_Update(CBlake2sp *p, const Byte *data, size_t size)
{
  if (size != 0)
    blake2sp_update(STATE(p), data, size);
}

void Blake2sp_Final(CBlake2sp *p, Byte *digest)
{
  blake2sp_final(STATE(p), digest, Z7_BLAKE2S_DIGEST_SIZE);
}
