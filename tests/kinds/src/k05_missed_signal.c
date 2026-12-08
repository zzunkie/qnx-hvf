/* The worker signals the condition variable before the main thread waits on
 * it, and the main thread waits without checking a flag.
 * expect: {P} tid 1 .* CONDVAR .* on a condition variable
 * expect: only another process could wake {P}/1
 * expect-not: cycle
 */
#include <pthread.h>
#include <unistd.h>

static pthread_mutex_t lock = PTHREAD_MUTEX_INITIALIZER;
static pthread_cond_t ready = PTHREAD_COND_INITIALIZER;

static void *loader(void *arg)
{
	(void)arg;
	pthread_mutex_lock(&lock);
	pthread_cond_signal(&ready);
	pthread_mutex_unlock(&lock);
	return NULL;
}

int main(void)
{
	pthread_t t;
	pthread_create(&t, NULL, loader, NULL);
	pthread_setname_np(t, "loader");
	usleep(50000);
	pthread_mutex_lock(&lock);
	pthread_cond_wait(&ready, &lock);   /* stuck */
	pthread_mutex_unlock(&lock);
	pthread_join(t, NULL);
	return 0;
}
