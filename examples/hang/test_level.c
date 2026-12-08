#include <stdio.h>
#include "config.h"

int main(void)
{
	if (config_start() != 0)
		return 2;
	int level = config_level();
	config_stop();
	printf("log level %d\n", level);
	return level == 2 ? 0 : 1;
}
