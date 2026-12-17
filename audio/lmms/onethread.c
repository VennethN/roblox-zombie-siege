/* Preloaded into LMMS while rendering (LD_PRELOAD). LMMS mixes notes on as many worker threads as Qt
 * reports CPUs, and its noise oscillators share one random generator, so with several threads the
 * noise differs from render to render. Reporting one CPU makes LMMS mix on a single thread, which
 * makes every render bit-identical. */
int _ZN7QThread16idealThreadCountEv(void) { return 1; }
