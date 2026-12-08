#include <stdio.h>
#include "sample.h"

int main(void)
{
	if (sample_start() != 0)
		return 2;
	int sample = sample_read();
	printf("sample %d\n", sample);
	return sample == 42 ? 0 : 1;
}
