# qnx-hvf: QNX 8.0 tests from a Mac, and what held them up

From a Mac, `qnx-hvf ctest` runs a CMake project's tests in QNX 8.0 for aarch64: in a guest on the Mac's CPU, or on another QNX 8.0 target, such as a Raspberry Pi 4, over ssh. From a Linux host with SDP 8.0 for Linux, it runs them on such a target the same way. When a test hangs, it reports what each thread waits for, down to the source line, and with `--inversions` a test that runs to its end still fails if a priority inversion held it up.

```sh
qnx-hvf setup ~/qnx/vm/a64      # once the SDP is installed: QEMU, the image and a first ctest (below)
qnx-hvf cmake ~/src/proj build  # configure and build a CMake project for QNX
qnx-hvf ctest ~/qnx/vm/a64 build -j4 --output-junit junit.xml   # its tests, in the guest
qnx-hvf ctest ~/qnx/vm/a64 build --coverage   # the same, plus gcov coverage as coverage.xml
qnx-hvf ctest ~/qnx/vm/a64 build --hang 30    # a test still running after 30 s: what each thread waits for
qnx-hvf ctest ~/qnx/vm/a64 build --inversions 50   # also fail a test that a priority inversion held up 50 ms
qnx-hvf ctest --target root@<board> build --hang 30   # the same on a QNX 8.0 aarch64 board over ssh
```

The guest is a QNX 8.0 aarch64 image that `qnx-hvf` builds with `mkqnximage` and boots in QEMU with Apple's Hypervisor framework (HVF), which runs the guest's instructions directly on the Mac's CPU. The QNX console is in your terminal, root can log in over ssh, and Mac directories mount in the guest at their own paths. The same steps one at a time, and one program at a time:

```sh
qnx-hvf doctor                  # checks this Mac, QEMU, Docker and the SDP
qnx-hvf qemu --download         # the patched QEMU, prebuilt (or: qnx-hvf qemu, to build it)
qnx-hvf image ~/qnx/vm/a64      # mkqnximage --type=qemu --arch=aarch64le, SDP in a Linux container
qnx-hvf run ~/qnx/vm/a64 --tpm  # boots under HVF; quit with Ctrl-a x
qnx-hvf run ~/qnx/vm/a64 --share ~/src/proj   # the guest mounts ~/src/proj at the same path
qnx-hvf ssh                     # root shell in the guest
qnx-hvf cc hello hello.c        # build with the SDP's qcc for the guest (-g)
qnx-hvf exec ./hello            # run it in the guest (in place when shared, else a copy)
qnx-hvf gdb ./hello             # debug it in the guest with the SDP's gdb
qnx-hvf test ~/qnx/vm/a64 test_sum.c   # boot if needed, build, run, PASS or FAIL
```

## Set up

`qnx-hvf setup [image dir]` checks the Mac for Docker and CMake, fetches the patched QEMU if it is missing, checks the SDP for its license and QEMU board packages, builds the image if the directory has none, and runs the tests of `examples/hang` there with `--hang 5`. A step that is already done is skipped. When something is missing that setup cannot install itself, such as Docker, the SDP with your license or its board packages, it stops with what to install, and you run it again afterwards. With QEMU already in place, building the image and running the first ctest took 33 s:

```
$ qnx-hvf setup ~/qnx/vm/a64
== 1/5 this Mac
ok
== 2/5 QEMU with the HVF patches
ok: ~/.qnx-hvf/install/bin/qemu-system-aarch64
== 3/5 QNX SDP 8.0 in qnx800-sdp, with its QEMU board support
ok
== 4/5 the QNX image in ~/qnx/vm/a64
building a QNX 8.0 aarch64 QEMU image in ~/qnx/vm/a64 (root ssh key: ~/.ssh/id_ed25519.pub)
done: qnx-hvf run ~/qnx/vm/a64
== 5/5 a first ctest: examples/hang, whose test_reload hangs on purpose
...
2/2 Test #2: test_reload ......................***Failed    7.44 sec
qnx-hvf: test_reload was still running after 5 s, so it was stopped. Its threads were waiting:
...
qnx-hvf: the waits form a cycle: 806933/1 -> 815127/1 -> 806933/2 -> 806933/1
...
qnx-hvf: setup done. test_reload failed as it should: its threads wait in a cycle, drawn in
  ~/.qnx-hvf/first-test/build/test_reload.hang/report.html
For your own CMake project:
  qnx-hvf cmake <src> <build>
  qnx-hvf ctest ~/qnx/vm/a64 <build> --hang 30
```

## Build, run and debug a program

`cc`, `exec` and `gdb` give the edit-build-debug loop of a QNX target, with the running guest as the target. `qnx-hvf cc` runs `qcc -Vgcc_ntoaarch64le -g` from the SDP in the container on sources in the current directory. `qnx-hvf exec` runs the program in the guest over ssh with your terminal attached: in place when it is in a shared directory (below), otherwise from a copy in `/tmp`. `qnx-hvf gdb` starts QNX's debug agent `pdebug` in the guest, tunnels it to a free port on the Mac over ssh, and starts the SDP's `ntoaarch64-gdb` against it with `target qnx`, `upload` and `set nto-executable` already done; gdb options after the program name are passed on. With `examples/hello.c` (gdb's output shortened):

```
$ cd examples
$ qnx-hvf cc hello hello.c
built hello for aarch64le QNX 8.0
$ qnx-hvf exec ./hello
hello from QNX on 4 CPUs, sum=55
$ qnx-hvf gdb ./hello -batch -ex 'break count_to' -ex run -ex bt -ex finish -ex continue
Breakpoint 1 at 0x81c: file hello.c, line 7.
Remote: /tmp/hello
Breakpoint 1, count_to (n=10) at hello.c:7
#0  count_to (n=10) at hello.c:7
#1  0x00000000100c088c in main () at hello.c:15
Value returned is $1 = 55
hello from QNX on 4 CPUs, sum=55
[Inferior 1 (pid 745491) exited normally]
```

When a signal ends the program, QNX's `dumper` leaves a core in the guest; `exec` fetches it next to the program and prints its backtrace with the SDP's gdb (`examples/crash.c`):

```
$ qnx-hvf exec ./crash
about to read through a null pointer
Memory fault (core dumped)
qnx-hvf: crash crashed; backtrace from its core (./crash.core):
#0  0x000000489b956860 in deref (p=0x0) at crash.c:6
#1  0x000000489b956898 in main () at crash.c:15
```

`qnx-hvf test <image dir> <src.c...>` does the whole loop in one command for scripts and CI: it boots the image if no guest answers, builds the sources, runs the program in the guest, prints PASS or FAIL from its exit status, and stops the guest it started.

```
$ qnx-hvf test ~/qnx/vm/a64-test test_sum.c
count_to: 0 of 1001 cases failed
PASS test_sum.c on QNX 8.0 aarch64 under HVF
```

## Share a Mac directory with the guest

`qnx-hvf run <image dir> --share DIR` (repeatable) mounts DIR in the guest at the same path it has on the Mac, read-write. The guest's side is QNX's own NFS client, `fs-nfs3`, which the default `mkqnximage` image includes. The Mac's side is `bin/qnx-hvf-nfsd`, an NFSv3 server in one Python file that runs as you and needs no root. One TCP port answers the port mapper, MOUNT and NFS; QEMU hands the guest's connections to 10.0.2.100 ports 111 and 2049 to it through `nc`. Programs built on the Mac then run in the guest without a copy, from the directory you are in, and the files they write appear in the Mac directory at once.

`tests/share/run.sh <image dir>` boots with a fresh shared directory and checks, from the guest, writing and appending, renaming into a new subdirectory, a symlink, `chmod`, setting a time, a 2.5 MB file, removing a tree, and running a program before and after it is rebuilt on the Mac (`tests/share/result-2026-12-02.txt`: 11 of 11). The tree removal check found one thing to change in the server: APFS counts every entry of a directory in its link count, and while the server passed that count on, a directory emptied a moment earlier could not be removed from the guest. The server now reports 1 for directories, the usual value for "not counted".

## Run a CMake project's tests in the guest

`qnx-hvf cmake <source dir> <build dir> [-D...]` configures and builds a CMake project in the SDP container with `cmake/qnx-aarch64le.cmake`, which sets `CMAKE_CROSSCOMPILING_EMULATOR` to `qnx-hvf exec`. The container sees both directories at their Mac paths, so the test files CMake writes are valid on the Mac. `qnx-hvf ctest <image dir> <build dir> [ctest options]` boots the image if no guest answers, with the source and build directories shared, runs ctest on the Mac, and stops the guest it started. Each test program runs in the guest from the build directory, in the working directory ctest gives it, so tests that read data files next to them find them; ctest's own options work as usual (`-j4`, `-R`, `--output-junit`), a crashing test's backtrace lands in its output and in the JUnit report, and the variables named in `QNX_HVF_PASS_ENV` reach the test programs.

`qnx-hvf ctest --target <user@host[:port]> <build dir>` runs the tests on another QNX 8.0 aarch64 system reached over ssh, such as a board (`QNX_HVF_TARGET` and `QNX_HVF_PORT` do the same for `exec`). Nothing is booted, and each test program runs from a copy in `/tmp` there. `--hang` works there too, with QNX's own `pidin`, `dumper`, `slay` and `tracelogger` on the target. `tests/target/run.sh <image dir> [rounds]` boots the same image with Ubuntu 24.04's QEMU 8.2 (software emulation, none of our patches) in a Linux container and runs `tests/kinds` there through `--target`, and `tests/board/run.sh <user@host> [rounds]` runs them on a board, such as a Raspberry Pi 4 with QNX's quick start target image.

`tests/ctest/run-cmocka.sh` does this for cmocka 2.0.3, the C unit-testing library, released on 2026-12-01, with its own 90 tests:

```
$ tests/ctest/run-cmocka.sh ~/qnx/vm/a64-test ~/tmp/cmocka
...
qnx-hvf: the guest runs the tests from /Users/me/tmp/cmocka/build (shared, no copies)
...
45/90 Test #46: test_stop_fail ....................***Failed  Required regular expression not found.
...
99% tests passed, 1 tests failed out of 90
Total Test time (real) =  18.49 sec
```

`test_stop_fail` died with SIGSEGV, and `qnx-hvf gdb ./test_stop_fail -batch -ex run -ex bt` stopped in `check_for_leftover_values()`, which prints where a leftover `will_return()` value was declared. Since 2023 cmocka's `SymbolValue` starts with the value's type name instead of its source location, so that note passes the name (NULL here) to printf as the file and a pointer as the line. On macOS the same test passes and prints `(null):4342826991: note: remaining item was declared here`. Moving the location to the front of the struct, as in cmocka's other event structs, fixes the note, and with that one-line change all 90 tests pass in the guest. `tests/ctest/README.md` has the backtrace, the macOS output, the patch and both JUnit reports.

With `--coverage` after the build directory, `qnx-hvf ctest` also collects test coverage. Build the project with `-fprofile-arcs -ftest-coverage` (qcc passes these to gcc; it has no `--coverage`) and `-fprofile-arcs` for linking. Each test program then writes its gcov counters through the mount, next to the objects in the build directory. (With a guest that does not share the build directory, they go under `/tmp/qnx-hvf-gcov` in the guest through `GCOV_PREFIX` and are copied back after the tests.) gcovr with the SDP's `ntoaarch64-gcov` then writes `coverage.xml` (Cobertura, the format CI systems read), `coverage.txt` and `coverage/index.html`. `run-cmocka.sh --fixed --coverage` does this for cmocka: its 90 tests in the guest run 1,734 of the 1,964 lines of `src/cmocka.c` (88%) and 4,500 of 4,809 lines with the tests and examples (93.6%).

## When a test hangs

With `--hang N` (or `QNX_HVF_HANG=N` for `exec`), a test program still running after N seconds is stopped, and `exec` prints what each of its threads was waiting for. While the tests run, QNX's `tracelogger` keeps a ring of thread-state and message-passing kernel events. When a test hangs, `qnx-hvf-hang` reads every thread's state, kernel call, blocked-on value, priority, CPU and runmask with `pidin` and follows each wait.

A thread in MUTEX waits for a mutex, and pidin gives the owner's pid and thread; a thread in JOIN waits for the thread it joins. A thread in REPLY sent a message that was received and not yet replied to, and pidin gives the receiving process; the SDP's `traceprinter` prints the saved trace, and the thread that received the message is the one running where the matching `REC_MESSAGE` appears, or else the server thread that runs next on the sender's CPU after its last `SND_MESSAGE` (a thread waiting in `MsgReceive` gets the message in the send itself). A server thread that cannot run yet is only made ready, and the report takes such a thread only while `pidin` still shows it ready to run.

`tests/kinds/receivers.py` checks these fallbacks against every message that has a `REC_MESSAGE` in the traces saved by the last round of `tests/kinds`. In the 24 traces from the guest and through `tests/target` (above), the server thread that ran next on the sender's CPU logged that `REC_MESSAGE` for 190,932 of 191,042 messages, and in the 12 traces from the Raspberry Pi 4 (`tests/board`) for 151,117 of 151,157.

If the receiving thread is back in `MsgReceive`, running when `pidin` looks, or gone, the report says it has not replied. A thread in SEND waits for a process to receive its message, and the report says so when no thread of that process waits in `MsgReceive`. For a thread waiting on a condition variable or a semaphore, the report says when every other thread of its process is blocked or gone, so that only another process could wake it.

`dumper -p` writes a core of each process of the test without stopping it, and the SDP's gdb reads from it the source line every thread waits at. Where gdb cannot unwind through a library, as with the libc in the Raspberry Pi's boot image, for which the SDP has no matching unwind information, `bin/qnx-hvf-bt.py` follows the AArch64 frame records (each `x29` points at the previous `x29` and the saved return address) back to the program's own frames.

If the waits come back to where they started, the cycle is printed. If a thread waits for one of lower priority that is ready to run while threads of higher priority hold every CPU it may use, the priority inversion is printed. Without the receiving thread in the trace (another `tracelogger` was already running, or the ring no longer holds the send), the report marks the threads of the receiving process it tried with `?` and says the waits may form a cycle. Then the test and its children are killed (exit status 124) and ctest goes on; the thread table, the trace and the cores stay in `<program>.hang/` next to the program.

`report.html` there draws the same report as a graph, with an arrow labelled with the wait from each thread to the thread it waits for, a cycle in red, and a priority inversion in amber with a dotted arrow from the thread holding the CPU; under each thread it shows the function, the source line and the text of that line. Above the graph it names the cause, such as a deadlock or a priority inversion, and below it draws each thread of the program over the traced time up to the stop: when it ran and when it was ready to run, from the trace's `THRUNNING` and `THREADY` events, and the last message each thread still waiting for a reply sent.

`examples/hang` is a service that answers "what is the log level?" on a QNX channel, with a logger process that asks it before it writes, and two tests. `tests/hang/run.sh <image dir>` runs them:

```
$ qnx-hvf ctest ~/qnx/vm/aarch64 build --hang 5
1/2 Test #1: test_level .......................   Passed    0.15 sec
2/2 Test #2: test_reload ......................***Failed    7.92 sec
qnx-hvf: test_reload was still running after 5 s, so it was stopped. Its threads were waiting:
  790549 tid 1              10r  REPLY  msg_sendv        for 798743/1 (its child) to reply  config_reload() config.c:77 < main() test_reload.c:8
  790549 tid 2 config       10r  MUTEX  sync_mutex_lock  for a mutex 790549/1 holds         config_thread() config.c:20
  798743 (its child) tid 1  10r  REPLY  msg_sendv        for 790549/2 to reply              logger() config.c:39 < config_start() config.c:54
qnx-hvf: the waits form a cycle: 790549/1 -> 798743/1 -> 790549/2 -> 790549/1
qnx-hvf: report.html, thread table and cores in build/test_reload.hang
```

`config_reload()` sends to the logger while it holds `config_lock`; the logger asks the config thread for the level, and the config thread waits for `config_lock`. With the lock released before the message, both tests pass (`tests/hang/result-2026-12-08.txt`). For the logger, pidin names only the test process; the kernel trace shows that its config thread, 790549/2, received the question.

`examples/priority` is a sample service in one process on CPU 0, as on a one-core board: a server thread at priority 10 answers on a channel created with `_NTO_CHF_FIXED_PRIORITY`, a log compressor runs at priority 20, and the test asks the server at priority 30. `tests/priority/run.sh <image dir>` runs it:

```
$ qnx-hvf ctest ~/qnx/vm/aarch64 build --hang 5
1/1 Test #1: test_sample ......................***Failed    6.91 sec
qnx-hvf: test_sample was still running after 5 s, so it was stopped. Its threads were waiting:
  757781 tid 1           30f  REPLY    msg_sendv  for 757781/2 to reply       sample_read() sample.c:63 < main() test_sample.c:8
  757781 tid 2 server    10f  READY               ready to run on CPU 0 only  sample_server() sample.c:23
  757781 tid 3 compress  20f  RUNNING             running on CPU 0            log_compressor() sample.c:37
qnx-hvf: priority inversion: 757781/1 (30f) waits for 757781/2 (10f), which is ready to run, but 757781/3 (20f) holds CPU 0, its only CPU
qnx-hvf: 757781/2 received the message and kept its own priority, as on a channel with _NTO_CHF_FIXED_PRIORITY
qnx-hvf: report.html, thread table and cores in build/test_sample.hang
```

The server never ran after the message arrived, so the trace has no `REC_MESSAGE` for it; the kernel made it ready in the send itself. On a channel created without the flag, the server runs at priority 30 for this message and the test passes (`tests/priority/result-2026-12-08.txt`). In this test, `kill -9` also took effect only once the thread holding CPU 0 was lowered with `slay -P`, so after `kill -9` `qnx-hvf-hang` lowers the priority of any thread of the test that is still running.

`tests/kinds/` holds 14 small tests: nine that hang in different ways and five that finish, or run long without a cycle. Each source says in its comments what the report must say about it and marks the line each of its threads must be shown waiting at. `tests/kinds/run.sh <image dir> [rounds]` runs them with `--hang 5`, one at a time, and `check.py` counts the runs in which the report said all of it (`tests/kinds/result-2026-12-08.txt`):

| Test | What it does | The report must say |
|---|---|---|
| `k01_mutex_order` | two threads take two mutexes in opposite order | the cycle through both owners |
| `k02_two_processes` | a process asks its child, the child asks back, and the thread that gets that question needs a mutex the first thread holds | the cycle across both processes |
| `k03_join` | the main thread joins a worker while it holds the mutex the worker needs | the join and the cycle |
| `k04_no_reply` | a server thread leaves one kind of request without a reply | the thread that received the message and has not replied |
| `k05_missed_signal` | a condition variable is signalled before the main thread waits on it | the wait, and that no other thread of the process can wake it |
| `k06_semaphore` | a worker returns on an error without posting the semaphore | the wait, and that no other thread of the process can wake it |
| `k07_priority` | the priority inversion above, in one file | the inversion and the thread that holds the CPU |
| `k08_no_receiver` | a server thread waits for a file before it ever calls `MsgReceive` | that no thread of the process receives the message |
| `k09_pipe` | main reads an empty pipe while the writer thread waits for main to go first | the thread of QNX's `pipe` manager that has the read, and that only another process could wake the writer |
| `n01_slow_pass`, `n05_server_pass` | finish within the limit | nothing: they pass |
| `n02_busy`, `n03_sleep`, `n04_slow_holder` | run past the limit busy, sleeping, or waiting for a mutex that a sleeping thread holds | each thread's state, and no cycle or inversion |

Over five rounds, the reports said what each test's source expects in 70 of 70 runs in the guest, in 70 of 70 on a QNX system that qnx-hvf did not start (`tests/target/`, see `ctest --target` above), in 70 of 70 on a Raspberry Pi 4 running QNX's quick start target image (`tests/board/result-2026-12-08.txt`), and in 70 of 70 on the same board from a Linux host (`tests/linux/`, below). For the inversion, a higher-priority thread that is ready to run and restricted to that CPU also counts as holding it: `pidin` can catch a spinning thread as ready while an interrupt thread has its CPU for a moment. When the check names the thread holding the CPU, it looks at the program's own threads first, since on a board `pidin`, run over ssh, can also catch a network-stack thread on that CPU.

## A priority inversion in a test that passes

`qnx-hvf ctest ... --inversions MS` also checks the tests that run to their end. The kernel trace then runs in wide mode, which adds each thread's priority to its state events. After each test, qnx-hvf saves the trace of its run and, for every message one of the test's threads sent, adds up the time between the send and the reply in which the receiving thread was ready to run at a lower priority than the sender's while a thread with a priority between the two ran on a CPU the receiver runs on. A test in which that comes to MS milliseconds or more for one message fails:

```console
$ qnx-hvf ctest --target root@<board> build --inversions 50
1/5 Test #1: i01_fixed_channel ................***Failed    1.46 sec
qnx-hvf: 198242348/1 (30f) waited 289 ms for 198242348/2 (10f), which was ready to run for 288 ms of it while 198242348/3 (20f) on CPU 0 ran
qnx-hvf: 198242348/2 kept its own priority for the message, as on a channel with _NTO_CHF_FIXED_PRIORITY
qnx-hvf: i01_fixed_channel ran to its end, but a priority inversion held it 50 ms or more (report.html and trace in build/i01_fixed_channel.inversions)
```

`report.html` there gives the longest such wait in one line and draws the test's threads over its run from the trace, as in the hang report, with the wait for the reply shaded: in `i01_fixed_channel`, the server stays ready to run while the thread at priority 20 runs on CPU 0.

`--inversions MS` sets the budget for every test. A test can set its own budget, or its own `--hang` limit, through its `ENVIRONMENT` property in CMake:

```cmake
set_tests_properties(i05_own_budget PROPERTIES ENVIRONMENT QNX_HVF_INVERSIONS=500)
```

`QNX_HVF_INVERSIONS=0` leaves a test unchecked, and `QNX_HVF_HANG=60` gives one test 60 s before it counts as hung.

`tests/inversions/` holds five tests that all exit 0 on their own. As in `examples/priority`, the server and the test's main thread run on CPU 0 only. `i01_fixed_channel` is the priority example above with a thread at priority 20 that stops after 300 ms, so the test passes late. `i02_inheriting_channel` is the same on a channel created without `_NTO_CHF_FIXED_PRIORITY`, where the server runs at priority 30 for the message; in `i03_no_spinner` nothing between priorities 10 and 30 wants CPU 0, and in `i04_other_cpu` the thread at priority 20 runs on CPU 1 only. `i05_own_budget` is `i01_fixed_channel` with the budget of 500 ms above. `tests/inversions/run.sh <image dir | user@host> [rounds]` runs them with `--inversions 50 -j4` (for the check qnx-hvf runs them one at a time, each with a trace of its own), and `check.py` counts the runs in which the check said what each source expects. Over five rounds that was 25 of 25 in the guest, on QNX under Ubuntu's QEMU (`QNX_HVF_TARGET_SUITE=inversions tests/target/run.sh`), on the Raspberry Pi 4 (`tests/inversions/result-2026-12-08.txt`) and on the same board from a Linux host (`tests/linux/`); `i01_fixed_channel` was held for 287 to 290 ms each time.

## For a coding agent

`bin/qnx-hvf-mcp` lets an AI coding agent call qnx-hvf's build and test commands as tools over the Model Context Protocol (MCP, which coding agents use to call local tools), with the Python standard library only:

```console
$ claude mcp add qnx-hvf --env QNX_HVF_IMAGE=$HOME/qnx/vm/aarch64 -- $PWD/bin/qnx-hvf-mcp
```

`build` runs `qnx-hvf cmake`; `test` runs `qnx-hvf ctest` in the guest (`QNX_HVF_IMAGE`, or `image` in the call) or on a target (`QNX_HVF_MCP_TARGET`, or `target`) with `--hang`, and with `--inversions` when the call gives `inversions`, and returns ctest's output with each hang report and the path of its `report.html`. `tests/agent/run.sh <user@host | image dir> hang|priority` gives Claude Code (Anthropic's command-line coding agent, run as `claude -p` with its shell tool disabled) these two tools and file reading and editing, on a copy of `examples/hang` or `examples/priority` without the comments that say what goes wrong, and asks it to make the tests pass in QNX. On the Raspberry Pi 4 (`tests/agent/result-2026-12-08.txt`) it built the copy, ran the tests, and from the report moved the unlock above the `MsgSend` in `examples/hang` (12 tool calls) and created the channel without `_NTO_CHF_FIXED_PRIORITY` in `examples/priority` (11), then rebuilt and ran the tests again, and both passed.

## On a Linux host

On a Linux x86_64 host with SDP 8.0 for Linux installed, qnx-hvf runs the SDP's tools there instead of in a container: `QNX_SDP` names the SDP's directory (default `~/qnx800`), and `cmake`, `cc`, `exec`, `gdb` and `ctest --target` work as on the Mac, `--hang` and `--inversions` included. The guest commands (`setup`, `image`, `run`, `qemu`, `test`) need the Mac. `qnx-hvf doctor` there checks the SDP, the license, CMake with Ninja, `python3` and `ssh`.

`tests/linux/run.sh <user@host>` checks this from an x86_64 Ubuntu 22.04 container with SDP 8.0 for Linux installed (built from `docker/Dockerfile`), in which qnx-hvf runs the SDP's tools directly, without Docker. It runs `tests/inversions` and the 14 tests of `tests/kinds` on the target through `ctest --target`; `relay.py` on the Mac forwards the container's ssh to a board that only the Mac's network interface reaches. On the Raspberry Pi 4 that was 25 of 25 and 70 of 70 over five rounds (`tests/linux/result-2026-12-08.txt`).

## What QEMU needed

QEMU 11.1.3 with `-accel hvf` stops early in QNX's startup program on an Apple Silicon Mac, and guest timer wake-ups from WFI arrive late. We traced three causes and fixed each in QEMU's HVF backend (`qemu/`, applied by `qnx-hvf qemu`):

| Patch | Problem | Fix |
|---|---|---|
| 0001, 0002 | `ID_AA64PFR0_EL1.GIC` reads as 0, so the startup code looks for a memory-mapped GIC CPU interface that a GICv3 does not have | upstream QEMU commits 92cb7e0 and e0c49c0 |
| 0003 | the same field stays 0 with QEMU's own GICv3 (`kernel-irqchip=off`), the GIC model used here | set the field once QEMU's GICv3 is connected to the vCPU, as QEMU already does for its own CPU emulation (TCG) |
| 0004 | the startup code programs the GIC with post-indexed `str` and with `ldp`/`stp`; their data aborts carry no instruction syndrome (ISV=0), and QEMU asserts | decode and emulate those loads and stores (`hvf-noisv.h`) |
| 0005 | a guest timer interrupt taken from WFI arrived up to 1 ms late, because the wake-up went through QEMU's main loop, whose waits are rounded up to whole milliseconds on macOS | the vCPU thread sleeps with `pselect()` until the guest timer deadline |
| 0006 | measuring guest timing | opt-in switches, off unless set: `QEMU_HVF_LATENCY_QOS`, `QEMU_HVF_WFI_SPIN_US` (`qnx-hvf run --timing`) |

The decoder in 0004 has its own unit test against encodings from the host assembler: 22 forms it must accept, 12 it must reject, and 5 address placements for pairs (`tests/noisv/run.sh`).

## Timer wake-ups

Our test program `tests/timer/timer_lateness.c`, a 1 kHz `SCHED_FIFO` loop on a QNX high-resolution timer, ran for 14 s in the same guest image (4 vCPUs) under each QEMU variant, five runs each, on an M5 Max with the host's 1-minute load between 2 and 5. Lateness is how long after its deadline the loop woke; a missed period is a wake-up more than one period late. The raw runs are in `tests/timer/results-2026-12-01/`, and `tests/timer/run.sh` repeats them.

| QEMU | Median lateness, per run | Missed periods of 14,000, per run | QEMU process CPU |
|---|---|---|---|
| 11.1.3 + 0001-0004, WFI as before | 671-809 µs | 6,369-6,779 | 4-7% |
| + 0005 | 345-359 µs | 2-138 | 3-7% |
| + 0005, `QEMU_HVF_LATENCY_QOS=1` | 216-232 µs | 13-160 | 4-7% |
| + 0005, `--timing` (latency tier, poll the last 200 µs) | 14-16 µs | 2-82 | 7-18% |
| WFI as a no-op (vCPUs never sleep), for comparison | 18-21 µs | 1-141 | 328-391% |

0005 is the default, and QEMU's CPU use stays where it was (3-7% of a host core against 4-7%). For runs where guest timing matters, `--timing` gets the latency of never sleeping at 7-18% of a host core instead of 328-391%.

## Requirements

- An Apple Silicon Mac with Homebrew's `glib`, `pixman` and `libslirp`, which the patched QEMU links against, and `swtpm` for `--tpm`. With `ctest --target`, the tests run on the other QNX system and no guest is needed. Building QEMU yourself (`qnx-hvf qemu`) also needs the Xcode command line tools and `ninja`; `qnx-hvf qemu --download` fetches the same build (6 MB), and its source is published next to it.
- Docker Desktop or Colima, for the x86_64 Linux container that runs the SDP host tools (`docker/Dockerfile`; `QNX_HVF_APT_MIRROR` picks an Ubuntu mirror for its first build).
- On a Linux x86_64 host instead of the Mac: SDP 8.0 for Linux installed there (`QNX_SDP`, default `~/qnx800`), CMake with Ninja, `python3` and `ssh`, and gcovr for `--coverage`. No Docker is needed, and the tests run on a target with `ctest --target`.
- CMake on the Mac for `qnx-hvf ctest` (`brew install cmake`), and `python3` and `nc` for `--share` and `ctest` (`nc` comes with macOS; `python3` with the Xcode command line tools or Homebrew).
- QNX SDP 8.0 for Linux with a QNX Everywhere license, installed into a Docker volume (default `qnx800-sdp`) or a host directory (`QNX_SDP=/path`), plus the packages `com.qnx.qnx800.target.qemuvirt` and `com.qnx.qnx800.target.driver.virtio`. No QNX files are in this repository; the image is built from your SDP.

## Layout

```
bin/qnx-hvf     the tool
bin/qnx-hvf-nfsd  the NFSv3 server for --share (Python standard library only)
bin/qnx-hvf-hang  the report for a test that hangs, as text and as report.html, and the inversion check for one that passes (Python standard library only)
bin/qnx-hvf-mcp  build and test as tools for a coding agent (MCP over stdio)
bin/qnx-hvf-bt.py the gdb command that lists each thread's frames in the program, through frame records where gdb cannot unwind
qemu/           patches on QEMU 11.1.3, build.sh, package.sh (the prebuilt download)
tests/noisv/    unit test for the decoder in patch 0004
examples/       hello.c for cc, exec and gdb; crash.c for exec's backtrace; test_sum.c for test;
                hang/ and priority/, CMake projects whose tests hang, for ctest --hang
cmake/          the CMake toolchain file qnx-hvf cmake uses
tests/ctest/    cmocka's own tests in the guest (run-cmocka.sh, results-2026-12-02/)
tests/share/    checks of a shared directory from the guest (run.sh, result-2026-12-02.txt)
tests/hang/     ctest --hang on examples/hang, before and after the fix (run.sh, result-2026-12-08.txt)
tests/priority/ ctest --hang on examples/priority, before and after the fix (run.sh, result-2026-12-08.txt)
tests/kinds/    14 tests that hang in different ways or not at all, and what each report must say (run.sh, check.py, receivers.py, result-2026-12-08.txt)
tests/target/   tests/kinds (or tests/inversions) through ctest --target on QNX under Ubuntu's QEMU in a Linux container (run.sh, Dockerfile, result-2026-12-08.txt)
tests/board/    tests/kinds through ctest --target on a board over ssh (run.sh, result-2026-12-08.txt from a Raspberry Pi 4)
tests/inversions/ ctest --inversions on five tests that pass, one of them late for a priority inversion (run.sh, check.py, result-2026-12-08.txt)
tests/linux/    the same tests through ctest --target from a Linux host: an x86_64 Ubuntu container with the SDP (run.sh, relay.py, result-2026-12-08.txt)
tests/agent/    Claude Code fixes examples/hang and examples/priority with qnx-hvf-mcp (run.sh, summary.py, result-2026-12-08.txt)
tests/timer/    the timer comparison above (run.sh, timer_lateness.c, results-2026-12-01/)
docker/         the Linux container for the SDP host tools
codelab/        step-by-step codelab
```

## License

The tool and tests: Apache-2.0. The patches in `qemu/` are changes to QEMU and are under QEMU's GPL-2.0-or-later, as is the prebuilt QEMU, whose source is published with it.
