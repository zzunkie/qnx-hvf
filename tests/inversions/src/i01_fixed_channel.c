/* On CPU 0 only: a thread at priority 30 asks a server at priority 10 on a
 * channel with _NTO_CHF_FIXED_PRIORITY, while a thread at priority 20 runs
 * for 300 ms. The test passes, late.
 * expect: {P}/1 \(30f\) waited \d+ ms for {P}/2 \(10f\), which was ready to run for \d+ ms of it while {P}/3 \(20f\) on CPU 0 ran
 * expect: {P}/2 kept its own priority for the message, as on a channel with _NTO_CHF_FIXED_PRIORITY
 */
#include <pthread.h>
#include <stdint.h>
#include <sched.h>
#include <sys/neutrino.h>
#include <time.h>
#include <unistd.h>

static int chid, coid;

static void on_cpus_at(unsigned mask, int prio)
{
	struct sched_param p = { .sched_priority = prio };
	ThreadCtl(_NTO_TCTL_RUNMASK, (void *)(uintptr_t)mask);
	pthread_setschedparam(pthread_self(), SCHED_FIFO, &p);
}

static void *server(void *arg)
{
	(void)arg;
	on_cpus_at(1, 10);
	int value = 42;
	for (;;) {
		int req, rcvid = MsgReceive(chid, &req, sizeof req, NULL);
		if (rcvid > 0)
			MsgReply(rcvid, 0, &value, sizeof value);
	}
	return NULL;
}

static void *spinner(void *arg)
{
	on_cpus_at((unsigned)(uintptr_t)arg, 20);
	struct timespec t0, t;
	clock_gettime(CLOCK_MONOTONIC, &t0);
	do   /* 300 ms of work, then it is done */
		clock_gettime(CLOCK_MONOTONIC, &t);
	while ((t.tv_sec - t0.tv_sec) * 1000 + (t.tv_nsec - t0.tv_nsec) / 1000000 < 300);
	return NULL;
}

int main(void)
{
	pthread_t t;
	on_cpus_at(1, 30);
	chid = ChannelCreate(_NTO_CHF_FIXED_PRIORITY);
	coid = ConnectAttach(0, 0, chid, _NTO_SIDE_CHANNEL, 0);
	if (chid < 0 || coid < 0)
		return 2;
	pthread_create(&t, NULL, server, NULL);
	usleep(10000);   /* the server waits in MsgReceive */
	pthread_create(&t, NULL, spinner, (void *)1);   /* on CPU 0, with the server */
	usleep(10000);   /* the spinner has CPU 0 */
	int req = 0, value = -1;
	MsgSend(coid, &req, sizeof req, &value, sizeof value);
	return value == 42 ? 0 : 1;
}
