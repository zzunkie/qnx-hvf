/* A process asks its child, the child asks back, and the thread that gets
 * the question needs a mutex the first thread holds.
 * expect: the waits form a cycle: {P}/1 -> {C}/1 -> {P}/2 -> {P}/1
 */
#include <errno.h>
#include <pthread.h>
#include <spawn.h>
#include <stdint.h>
#include <string.h>
#include <sys/dispatch.h>
#include <sys/iomsg.h>
#include <sys/neutrino.h>
#include <unistd.h>

extern char **environ;

struct msg { uint16_t type; uint16_t pad; int value; };
#define MSG_TYPE (_IO_MAX + 1)

static pthread_mutex_t table = PTHREAD_MUTEX_INITIALIZER;
static name_attach_t *att;

/* The next message of ours on the name, answering name_open's connect. */
static int receive(struct msg *m)
{
	for (;;) {
		int rcvid = MsgReceive(att->chid, m, sizeof *m, NULL);
		if (rcvid <= 0)
			continue;
		if (m->type == _IO_CONNECT)
			MsgReply(rcvid, EOK, NULL, 0);
		else if (m->type != MSG_TYPE)
			MsgError(rcvid, ENOSYS);
		else
			return rcvid;
	}
}

static int open_name(const char *name)
{
	int coid;
	while ((coid = name_open(name, 0)) == -1)
		usleep(10000);
	return coid;
}

static void *server(void *arg)
{
	(void)arg;
	struct msg m;
	for (;;) {
		int rcvid = receive(&m);
		pthread_mutex_lock(&table);   /* stuck */
		m.value = 1;
		pthread_mutex_unlock(&table);
		MsgReply(rcvid, 0, &m, sizeof m);
	}
	return NULL;
}

static int child(void)
{
	struct msg m;
	att = name_attach(NULL, "qnx-hvf-k02-child", 0);
	int rcvid = receive(&m);
	int coid = open_name("qnx-hvf-k02-parent");
	m.type = MSG_TYPE;
	MsgSend(coid, &m, sizeof m, &m, sizeof m);   /* stuck */
	MsgReply(rcvid, 0, &m, sizeof m);
	return 0;
}

int main(int argc, char **argv)
{
	if (argc > 1 && strcmp(argv[1], "child") == 0)
		return child();
	pthread_t t;
	pid_t pid;
	char *args[] = { argv[0], "child", NULL };
	att = name_attach(NULL, "qnx-hvf-k02-parent", 0);
	pthread_create(&t, NULL, server, NULL);
	pthread_setname_np(t, "server");
	posix_spawn(&pid, argv[0], NULL, NULL, args, environ);
	int coid = open_name("qnx-hvf-k02-child");
	struct msg m = { .type = MSG_TYPE };
	pthread_mutex_lock(&table);
	MsgSend(coid, &m, sizeof m, &m, sizeof m);   /* stuck */
	pthread_mutex_unlock(&table);
	return 0;
}
