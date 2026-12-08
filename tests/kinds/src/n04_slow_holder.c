/* The main thread waits for a mutex that another thread holds through slow
 * work: a long wait, with no cycle.
 * expect: {P} tid 1 .* MUTEX .* for a mutex {P}/2 holds
 * expect-not: cycle|priority inversion
 */
#include <pthread.h>
#include <unistd.h>

static pthread_mutex_t device = PTHREAD_MUTEX_INITIALIZER;

static void *calibrate(void *arg)
{
	(void)arg;
	pthread_mutex_lock(&device);
	sleep(60);   /* stuck */
	pthread_mutex_unlock(&device);
	return NULL;
}

int main(void)
{
	pthread_t t;
	pthread_create(&t, NULL, calibrate, NULL);
	pthread_setname_np(t, "calibrate");
	usleep(50000);
	pthread_mutex_lock(&device);   /* stuck */
	pthread_mutex_unlock(&device);
	pthread_join(t, NULL);
	return 0;
}
