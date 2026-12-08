#include <stdio.h>
#include "config.h"

int main(void)
{
	if (config_start() != 0)
		return 2;
	config_reload(3);
	int level = config_level();
	config_stop();
	printf("log level %d after reload\n", level);
	return level == 3 ? 0 : 1;
}
