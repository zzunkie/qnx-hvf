/* A unit test for qnx-hvf test: count_to() from hello.c against the closed
 * form n(n+1)/2. Exit status 0 means every case passed. */
#include <stdio.h>

static long count_to(int n)
{
	long sum = 0;
	for (int i = 1; i <= n; i++)
		sum += i;
	return sum;
}

int main(void)
{
	int failed = 0;
	for (int n = 0; n <= 1000; n++)
		if (count_to(n) != (long)n * (n + 1) / 2)
			failed++;
	printf("count_to: %d of 1001 cases failed\n", failed);
	return failed != 0;
}
