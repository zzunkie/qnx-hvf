/* A server thread answers 1,000 messages and then waits in MsgReceive while
 * the test returns: done within the limit.
 * passes
 */
#include <pthread.h>
#include <sys/neutrino.h>

static int chid, coid;

static void *server(void *arg)
{
	(void)arg;
	for (;;) {
		int req, rcvid = MsgReceive(chid, &req, sizeof req, NULL);
		if (rcvid > 0) {
			req += 1;
			MsgReply(rcvid, 0, &req, sizeof req);
		}
	}
	return NULL;
}

int main(void)
{
	pthread_t t;
	int n = 0;
	chid = ChannelCreate(0);
	coid = ConnectAttach(0, 0, chid, _NTO_SIDE_CHANNEL, 0);
	pthread_create(&t, NULL, server, NULL);
	for (int i = 0; i < 1000; i++)
		MsgSend(coid, &n, sizeof n, &n, sizeof n);
	return n == 1000 ? 0 : 1;
}
