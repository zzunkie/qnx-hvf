/* For qnx-hvf exec: dies on a null pointer, and exec prints the backtrace. */
#include <stdio.h>

static int deref(const int *p)
{
	return *p;
}

int main(void)
{
	const int *p = NULL;

	puts("about to read through a null pointer");
	fflush(stdout);
	return deref(p);
}
