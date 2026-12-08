/* Polls for a file in a sleep loop past the limit: slow, with no other
 * thread involved.
 * expect: {P} tid 1 .* NANOSLEEP .* sleeping
 * expect-not: cycle|priority inversion
 */
#include <unistd.h>

int main(void)
{
	for (int i = 0; i < 600; i++) {
		if (access("/tmp/qnx-hvf-n03.ready", F_OK) == 0)
			return 0;
		usleep(100000);   /* stuck */
	}
	return 1;
}
