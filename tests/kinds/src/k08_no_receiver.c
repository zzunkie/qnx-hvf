/* The server thread waits for a file before it starts receiving, and the
 * file never appears, so the main thread's message is never received.
 * expect: {P} tid 1 .* SEND .* for {P} to receive
 * expect: no thread of {P} waits in MsgReceive
 * expect-not: cycle
 */
#include <pthread.h>
#include <sys/neutrino.h>
#include <unistd.h>

static int chid, coid;

static void *server(void *arg)
{
	(void)arg;
	while (access("/tmp/qnx-hvf-k08.ready", F_OK) != 0)
		usleep(100000);   /* stuck */
	for (;;) {
		int req, rcvid = MsgReceive(chid, &req, sizeof req, NULL);
		if (rcvid > 0)
			MsgReply(rcvid, 0, &req, sizeof req);
	}
	return NULL;
}

int main(void)
{
	pthread_t t;
	int req = 1, got = 0;
	chid = ChannelCreate(0);
	coid = ConnectAttach(0, 0, chid, _NTO_SIDE_CHANNEL, 0);
	pthread_create(&t, NULL, server, NULL);
	pthread_setname_np(t, "server");
	MsgSend(coid, &req, sizeof req, &got, sizeof got);   /* stuck */
	return got == 1 ? 0 : 1;
}
