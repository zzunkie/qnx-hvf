#include <stdio.h>
#include <sys/neutrino.h>
#include <sys/syspage.h>

static int count_to(int n)
{
	int sum = 0;
	for (int i = 1; i <= n; i++)
		sum += i;
	return sum;
}

int main(void)
{
	printf("hello from QNX on %u CPUs, sum=%d\n", _syspage_ptr->num_cpu, count_to(10));
	return 0;
}
