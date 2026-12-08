/*
 * timer-lateness: how late a periodic SCHED_FIFO thread wakes up in the guest.
 *
 *   timer-lateness [-r hz] [-p prio] [-s seconds]
 *
 * Each cycle arms a QNX high-resolution timer (tolerance below the clock tick)
 * for the absolute start of the next period; the timer delivers a pulse to the
 * thread's channel at its priority. Lateness is how long after that start the
 * thread runs; a missed period is a wake-up more than one period late. Prints
 * one JSON line. Used by run.sh to compare QEMU's WFI handling under HVF.
 */
#define _QNX_SOURCE
#include <errno.h>
#include <pthread.h>
#include <sched.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <unistd.h>
#include <sys/neutrino.h>
#include <sys/siginfo.h>

static uint64_t ns(const struct timespec *t) { return (uint64_t)t->tv_sec * 1000000000ull + (uint64_t)t->tv_nsec; }

static void add_ns(struct timespec *t, uint64_t d)
{
	uint64_t v = ns(t) + d;
	t->tv_sec = (time_t)(v / 1000000000ull);
	t->tv_nsec = (long)(v % 1000000000ull);
}

static int cmp_u32(const void *a, const void *b)
{
	uint32_t x = *(const uint32_t *)a, y = *(const uint32_t *)b;
	return x < y ? -1 : x > y;
}

int main(int argc, char **argv)
{
	int hz = 1000, prio = 60, seconds = 14, opt, chid, coid;
	struct sched_param sp;
	struct sigevent ev;
	struct itimerspec its;
	struct timespec next, now;
	struct _pulse pulse;
	timer_t tid;
	uint64_t period, n, cycles, missed = 0;
	uint32_t *lat;

	while ((opt = getopt(argc, argv, "r:p:s:")) != -1) {
		switch (opt) {
		case 'r': hz = atoi(optarg); break;
		case 'p': prio = atoi(optarg); break;
		case 's': seconds = atoi(optarg); break;
		default:
			fprintf(stderr, "usage: %s [-r hz] [-p prio] [-s seconds]\n", argv[0]);
			return 2;
		}
	}
	period = 1000000000ull / (uint64_t)hz;
	cycles = (uint64_t)seconds * (uint64_t)hz;
	if ((lat = malloc(cycles * sizeof *lat)) == NULL)
		return 1;

	memset(&sp, 0, sizeof sp);
	sp.sched_priority = prio;
	if ((errno = pthread_setschedparam(pthread_self(), SCHED_FIFO, &sp)) != 0) {
		perror("timer-lateness: SCHED_FIFO");
		return 1;
	}
	if ((chid = ChannelCreate(_NTO_CHF_PRIVATE)) == -1 ||
	    (coid = ConnectAttach(0, 0, chid, _NTO_SIDE_CHANNEL, 0)) == -1) {
		perror("timer-lateness: channel");
		return 1;
	}
	SIGEV_PULSE_INIT(&ev, coid, prio, _PULSE_CODE_MINAVAIL, 0);
	memset(&its, 0, sizeof its);
	its.it_value.tv_nsec = 1;
	if (timer_create(CLOCK_MONOTONIC, &ev, &tid) == -1 ||
	    timer_settime(tid, TIMER_TOLERANCE, &its, NULL) == -1) {
		perror("timer-lateness: timer");
		return 1;
	}

	clock_gettime(CLOCK_MONOTONIC, &next);
	add_ns(&next, period);
	for (n = 0; n < cycles; n++) {
		uint64_t late;
		memset(&its, 0, sizeof its);
		its.it_value = next;
		timer_settime(tid, TIMER_ABSTIME, &its, NULL);
		while (MsgReceivePulse(chid, &pulse, sizeof pulse, NULL) == -1 && errno == EINTR)
			;
		clock_gettime(CLOCK_MONOTONIC, &now);
		late = ns(&now) > ns(&next) ? ns(&now) - ns(&next) : 0;
		lat[n] = late > UINT32_MAX ? UINT32_MAX : (uint32_t)late;
		if (late > period)
			missed++;
		add_ns(&next, period);
		if (ns(&now) > ns(&next)) /* fell behind: resynchronise instead of bursting */
			next = now, add_ns(&next, period);
	}

	qsort(lat, cycles, sizeof *lat, cmp_u32);
	printf("{\"hz\": %d, \"seconds\": %d, \"cycles\": %llu, \"missed\": %llu, "
	       "\"late_us_p50\": %.1f, \"late_us_p99\": %.1f, \"late_us_max\": %.1f}\n",
	       hz, seconds, (unsigned long long)cycles, (unsigned long long)missed,
	       lat[(cycles - 1) / 2] / 1000.0, lat[(cycles - 1) * 99 / 100] / 1000.0, lat[cycles - 1] / 1000.0);
	return 0;
}
