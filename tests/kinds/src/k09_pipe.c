/* The main thread reads a pipe whose writer thread waits for a go-ahead the
 * reader was supposed to give first.
 * expect: {P} tid 1 .* for \d+(/\d+)? \(pipe\) to reply
 * expect: \d+/\d+ \(pipe\) received the message from {P}/1 and has not replied
 * expect: only another process could wake {P}/2
 * expect-not: cycle
 */
#include <pthread.h>
#include <unistd.h>

static int fds[2];
static pthread_mutex_t lock = PTHREAD_MUTEX_INITIALIZER;
static pthread_cond_t go = PTHREAD_COND_INITIALIZER;
static int started;

static void *producer(void *arg)
{
	(void)arg;
	pthread_mutex_lock(&lock);
	while (!started)
		pthread_cond_wait(&go, &lock);   /* stuck */
	pthread_mutex_unlock(&lock);
	write(fds[1], "x", 1);
	return NULL;
}

int main(void)
{
	pthread_t t;
	char c;
	pipe(fds);
	pthread_create(&t, NULL, producer, NULL);
	pthread_setname_np(t, "producer");
	read(fds[0], &c, 1);   /* stuck */
	pthread_mutex_lock(&lock);
	started = 1;
	pthread_cond_signal(&go);
	pthread_mutex_unlock(&lock);
	return c == 'x' ? 0 : 1;
}
