/* A worker returns early on an error and never posts the semaphore the main
 * thread waits on.
 * expect: {P} tid 1 .* SEM .* on a semaphore
 * expect: only another process could wake {P}/1
 * expect-not: cycle
 */
#include <pthread.h>
#include <semaphore.h>
#include <stdio.h>

static sem_t done;

static void *writer(void *arg)
{
	(void)arg;
	FILE *f = fopen("/nonexistent/out.txt", "w");
	if (f == NULL)
		return NULL;   /* the error path forgets sem_post */
	fclose(f);
	sem_post(&done);
	return NULL;
}

int main(void)
{
	pthread_t t;
	sem_init(&done, 0, 0);
	pthread_create(&t, NULL, writer, NULL);
	pthread_setname_np(t, "writer");
	sem_wait(&done);   /* stuck */
	pthread_join(t, NULL);
	return 0;
}
