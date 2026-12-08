/* A server thread leaves one kind of request without a reply and goes back
 * to MsgReceive.
 * expect: {P}/2 received the message from {P}/1 and has not replied
 * expect-not: cycle
 */
#include <pthread.h>
#include <sys/neutrino.h>

struct req { int op; int value; };
static int chid, coid, limit = 5;

static void *server(void *arg)
{
	(void)arg;
	struct req r;
	for (;;) {
		int rcvid = MsgReceive(chid, &r, sizeof r, NULL);   /* stuck */
		if (rcvid <= 0)
			continue;
		if (r.op == 1) {
			MsgReply(rcvid, 0, &limit, sizeof limit);
		} else if (r.op == 2) {
			if (r.value > limit)
				continue;   /* refuses the new limit, but never replies */
			limit = r.value;
			MsgReply(rcvid, 0, &limit, sizeof limit);
		}
	}
	return NULL;
}

int main(void)
{
	pthread_t t;
	int got = 0;
	chid = ChannelCreate(0);
	coid = ConnectAttach(0, 0, chid, _NTO_SIDE_CHANNEL, 0);
	pthread_create(&t, NULL, server, NULL);
	pthread_setname_np(t, "server");
	struct req get = { 1, 0 }, set = { 2, 9 };
	MsgSend(coid, &get, sizeof get, &got, sizeof got);
	MsgSend(coid, &set, sizeof set, &got, sizeof got);   /* stuck */
	return got == 9 ? 0 : 1;
}
