/* Busy, not waiting: a loop that runs past the limit.
 * expect: {P} tid 1 .* RUNNING .* running on CPU
 * expect-not: cycle|priority inversion
 */
#include <time.h>

int main(void)
{
	struct timespec t0, t;
	clock_gettime(CLOCK_MONOTONIC, &t0);
	do clock_gettime(CLOCK_MONOTONIC, &t); while (t.tv_sec - t0.tv_sec < 60);   /* stuck */
	return 0;
}
