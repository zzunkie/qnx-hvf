/* A config service: a thread in this process answers "what is the log
 * level?" on a QNX channel, and a logger process asks it before it writes. */
int config_start(void);        /* start the config thread and the logger */
int config_level(void);        /* ask the config thread, as the logger does */
void config_reload(int level); /* set the level and tell the logger */
void config_stop(void);
