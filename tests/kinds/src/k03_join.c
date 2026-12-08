/* The main thread joins a worker while it still holds the mutex the worker
 * needs to finish.
 * expect: {P} tid 1 .* JOIN .* for {P}/2 to exit
 * expect: the waits form a cycle: {P}/1 -> {P}/2 -> {P}/1
 */
#include <pthread.h>
#include <unistd.h>

static pthread_mutex_t results = PTHREAD_MUTEX_INITIALIZER;
static int total;

static void *worker(void *arg)
{
	(void)arg;
	usleep(50000);
	pthread_mutex_lock(&results);   /* stuck */
	total += 1;
	pthread_mutex_unlock(&results);
	return NULL;
}

int main(void)
{
	pthread_t t;
	pthread_mutex_lock(&results);
	pthread_create(&t, NULL, worker, NULL);
	pthread_setname_np(t, "worker");
	pthread_join(t, NULL);   /* stuck */
	pthread_mutex_unlock(&results);
	return total == 1 ? 0 : 1;
}
