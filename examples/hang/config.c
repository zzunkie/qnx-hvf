#include <pthread.h>
#include <signal.h>
#include <sys/neutrino.h>
#include <sys/wait.h>
#include <unistd.h>
#include "config.h"

static pthread_mutex_t config_lock = PTHREAD_MUTEX_INITIALIZER;
static int log_level = 2;
static int config_chid, config_coid, log_coid;
static pid_t log_pid;

static void *config_thread(void *arg)
{
	(void)arg;
	for (;;) {
		int req, rcvid = MsgReceive(config_chid, &req, sizeof req, NULL);
		if (rcvid <= 0)
			continue;
		pthread_mutex_lock(&config_lock);
		int level = log_level;
		pthread_mutex_unlock(&config_lock);
		MsgReply(rcvid, 0, &level, sizeof level);
	}
	return NULL;
}

static void logger(pid_t owner, int fd)
{
	int chid = ChannelCreate(0);
	write(fd, &chid, sizeof chid);
	int coid = ConnectAttach(0, owner, config_chid, _NTO_SIDE_CHANNEL, 0);
	for (;;) {
		char line[64];
		int rcvid = MsgReceive(chid, line, sizeof line, NULL);
		if (rcvid <= 0)
			continue;
		int req = 0, level;
		MsgSend(coid, &req, sizeof req, &level, sizeof level);   /* the level to log at */
		MsgReply(rcvid, 0, NULL, 0);
	}
}

int config_start(void)
{
	int fds[2], log_chid;
	pthread_t t;
	config_chid = ChannelCreate(0);
	if (config_chid < 0 || pipe(fds) < 0)
		return -1;
	pid_t owner = getpid();
	log_pid = fork();
	if (log_pid == 0) {
		logger(owner, fds[1]);
		_exit(0);
	}
	if (read(fds[0], &log_chid, sizeof log_chid) != sizeof log_chid)
		return -1;
	pthread_create(&t, NULL, config_thread, NULL);
	pthread_setname_np(t, "config");
	config_coid = ConnectAttach(0, 0, config_chid, _NTO_SIDE_CHANNEL, 0);
	log_coid = ConnectAttach(0, log_pid, log_chid, _NTO_SIDE_CHANNEL, 0);
	return 0;
}

int config_level(void)
{
	int req = 0, level = -1;
	MsgSend(config_coid, &req, sizeof req, &level, sizeof level);
	return level;
}

void config_reload(int level)
{
	pthread_mutex_lock(&config_lock);
	log_level = level;
	MsgSend(log_coid, "config reloaded", 16, NULL, 0);   /* still holding config_lock */
	pthread_mutex_unlock(&config_lock);
}

void config_stop(void)
{
	kill(log_pid, SIGTERM);
	waitpid(log_pid, NULL, 0);
}
