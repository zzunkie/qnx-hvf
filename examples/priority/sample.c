#include <pthread.h>
#include <sched.h>
#include <sys/neutrino.h>
#include <time.h>
#include <unistd.h>
#include "sample.h"

static int chid, coid;

static void on_cpu0_at(int prio)
{
	struct sched_param p = { .sched_priority = prio };
	ThreadCtl(_NTO_TCTL_RUNMASK, (void *)1);   /* CPU 0 only, as on a one-core board */
	pthread_setschedparam(pthread_self(), SCHED_FIFO, &p);
}

static void *sample_server(void *arg)
{
	(void)arg;
	on_cpu0_at(10);
	int sample = 42;
	for (;;) {
		int req, rcvid = MsgReceive(chid, &req, sizeof req, NULL);
		if (rcvid > 0)
			MsgReply(rcvid, 0, &sample, sizeof sample);
	}
	return NULL;
}

static void *log_compressor(void *arg)
{
	(void)arg;
	on_cpu0_at(20);
	struct timespec t0, t;
	clock_gettime(CLOCK_MONOTONIC, &t0);
	do   /* stands in for a minute of compression work */
		clock_gettime(CLOCK_MONOTONIC, &t);
	while (t.tv_sec - t0.tv_sec < 60);
	return NULL;
}

int sample_start(void)
{
	pthread_t t;
	on_cpu0_at(30);
	/* The server answers at its own priority, whoever asks. */
	chid = ChannelCreate(_NTO_CHF_FIXED_PRIORITY);
	coid = ConnectAttach(0, 0, chid, _NTO_SIDE_CHANNEL, 0);
	if (chid < 0 || coid < 0)
		return -1;
	pthread_create(&t, NULL, sample_server, NULL);
	pthread_setname_np(t, "server");
	usleep(10000);   /* the server waits in MsgReceive */
	pthread_create(&t, NULL, log_compressor, NULL);
	pthread_setname_np(t, "compress");
	usleep(10000);   /* the compressor has CPU 0 */
	return 0;
}

int sample_read(void)
{
	int req = 0, sample = -1;
	MsgSend(coid, &req, sizeof req, &sample, sizeof sample);
	return sample;
}
