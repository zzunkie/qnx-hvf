/* A sample service in one process on CPU 0: a server thread at priority 10
 * answers "the latest sample" on a QNX channel, and a log compressor runs at
 * priority 20. The caller asks at priority 30, like a control loop. */
int sample_start(void);   /* start the server and the compressor */
int sample_read(void);    /* ask the server for the latest sample */
