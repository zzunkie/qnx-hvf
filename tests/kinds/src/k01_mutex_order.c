/* Two threads take two mutexes in opposite order.
 * expect: the waits form a cycle: {P}/1 -> {P}/2 -> {P}/1
 */
#include <pthread.h>
#include <unistd.h>

static pthread_mutex_t accounts = PTHREAD_MUTEX_INITIALIZER;
static pthread_mutex_t audit = PTHREAD_MUTEX_INITIALIZER;

static void *auditor(void *arg)
{
	(void)arg;
	pthread_mutex_lock(&audit);
	usleep(100000);
	pthread_mutex_lock(&accounts);   /* stuck */
	pthread_mutex_unlock(&accounts);
	pthread_mutex_unlock(&audit);
	return NULL;
}

int main(void)
{
	pthread_t t;
	pthread_mutex_lock(&accounts);
	pthread_create(&t, NULL, auditor, NULL);
	pthread_setname_np(t, "auditor");
	usleep(50000);
	pthread_mutex_lock(&audit);   /* stuck */
	pthread_mutex_unlock(&audit);
	pthread_mutex_unlock(&accounts);
	pthread_join(t, NULL);
	return 0;
}
