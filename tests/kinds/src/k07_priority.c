/* On CPU 0 only: a thread at priority 30 asks a server at priority 10 on a
 * channel with _NTO_CHF_FIXED_PRIORITY, while a thread at priority 20 spins.
 * expect: priority inversion: {P}/1 \(30f\) waits for {P}/2 \(10f\), which is ready to run, but {P}/3 \(20f\) holds CPU 0
 * expect: _NTO_CHF_FIXED_PRIORITY
 */
#include <pthread.h>
#include <sched.h>
#include <sys/neutrino.h>
#include <time.h>
#include <unistd.h>

static int chid, coid;

static void on_cpu0_at(int prio)
{
	struct sched_param p = { .sched_priority = prio };
	ThreadCtl(_NTO_TCTL_RUNMASK, (void *)1);
	pthread_setschedparam(pthread_self(), SCHED_FIFO, &p);
}

static void *server(void *arg)
{
	(void)arg;
	on_cpu0_at(10);
	int value = 42;
	for (;;) {
		int req, rcvid = MsgReceive(chid, &req, sizeof req, NULL);   /* stuck */
		if (rcvid > 0)
			MsgReply(rcvid, 0, &value, sizeof value);
	}
	return NULL;
}

static void *spinner(void *arg)
{
	(void)arg;
	on_cpu0_at(20);
	struct timespec t0, t;
	clock_gettime(CLOCK_MONOTONIC, &t0);
	do clock_gettime(CLOCK_MONOTONIC, &t); while (t.tv_sec - t0.tv_sec < 60);   /* stuck */
	return NULL;
}

int main(void)
{
	pthread_t t;
	int req = 0, value = -1;
	on_cpu0_at(30);
	chid = ChannelCreate(_NTO_CHF_FIXED_PRIORITY);
	coid = ConnectAttach(0, 0, chid, _NTO_SIDE_CHANNEL, 0);
	pthread_create(&t, NULL, server, NULL);
	pthread_setname_np(t, "server");
	usleep(10000);
	pthread_create(&t, NULL, spinner, NULL);
	pthread_setname_np(t, "spinner");
	usleep(10000);
	MsgSend(coid, &req, sizeof req, &value, sizeof value);   /* stuck */
	return value == 42 ? 0 : 1;
}
