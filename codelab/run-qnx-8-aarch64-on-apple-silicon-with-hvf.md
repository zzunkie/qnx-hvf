id: run-qnx-8-aarch64-on-apple-silicon-with-hvf
title: Run QNX 8.0 for aarch64 on an Apple Silicon Mac with hardware virtualization
summary: Build a QNX 8.0 aarch64 QEMU image with mkqnximage and boot it on QEMU's virt machine with Apple's Hypervisor framework (HVF). Covers the QEMU patches for booting and for timer wake-ups under HVF, networking, debugging, running a CMake project's tests in the guest with ctest, and finding where a hung test waits with pidin and dumper.
categories: Getting Started, Tools
tags: intermediate
platforms: QEMU, macOS
published: 2026-12-08
featured: false
status: published
authors: zzunkie
feedback_link: https://github.com/qnx/codelabs/issues

<!-- Every command below was run on an Apple M5 Max, macOS 27.2, QEMU 11.1.3,
     QNX SDP 8.0 with qemuvirt 0.2.1 and driver.virtio 0.1.0. -->

# Run QNX 8.0 for aarch64 on an Apple Silicon Mac with hardware virtualization

## Overview
Duration: 2:00

An Apple Silicon Mac has a 64-bit Arm CPU and a hypervisor built into macOS. QEMU uses it through the `hvf` accelerator, so an aarch64 guest runs its instructions directly on that CPU.

QNX SDP 8.0 can already build an aarch64 image for QEMU's `virt` machine. On QEMU 11.1.3 with `-accel hvf`, that image stops early in its startup program: QEMU's HVF support leaves out a CPU ID field and cannot decode some of the instructions the startup code uses on the interrupt controller. Guest timer interrupts taken from WFI also arrive up to a millisecond late. In this codelab you build QEMU with two upstream commits and three small patches that fix these, boot QNX 8.0 under HVF with disk and network, debug a program in the guest, run a CMake project's tests there with ctest, and find where a hung test waits.

### What you'll learn

- How to build a QNX 8.0 aarch64 QEMU image with `mkqnximage`
- Which QEMU `virt` options QNX needs under HVF, and why
- How to recognize the two startup failures and what fixes them
- How to add networking and a TPM 2.0 device
- How to build, run and debug a program in the guest, and run a CMake project's own tests there with ctest
- How to see what each thread of a hung test waits for, with `pidin` and `dumper`

### What you'll need

- An Apple Silicon Mac (any M-series)
- QNX SDP 8.0 for Linux with a QNX Everywhere license, installed in a Docker volume named `qnx800-sdp`, and the license in `~/.qnx`; the SDP's host tools run in an x86_64 Linux container (Docker Desktop or Colima)
- Homebrew, with `brew install qemu ninja` (the Homebrew QEMU pulls in the libraries our QEMU build needs), and `brew install cmake` for the ctest step
- About 2 GB of disk for the QEMU build

## Install the board packages
Duration: 5:00

The aarch64 QEMU image needs two packages that a default SDP 8.0 install does not have:

| Package | Gives you |
|---|---|
| `com.qnx.qnx800.target.qemuvirt` | `startup-qemu-virt`, the startup program for QEMU's `virt` machine |
| `com.qnx.qnx800.target.driver.virtio` | `devb-virtio` (disk) and the other virtio drivers |

In the QNX Software Center, search for `qemuvirt` and `driver.virtio` and install both into your SDP 8.0 installation. Or, from the command line, run `qnxsoftwarecenter_clt` in a container that mounts the `qnx800-sdp` volume, with the volume's mount point (such as `/root/qnx800`) as the destination:

```console
qnxsoftwarecenter_clt -installPackage com.qnx.qnx800.target.qemuvirt -destination /root/qnx800
qnxsoftwarecenter_clt -installPackage com.qnx.qnx800.target.driver.virtio -destination /root/qnx800
```

## Get qnx-hvf and the SDP container
Duration: 5:00

The qnx-hvf repository has the QEMU patches, the examples and a Dockerfile for the x86_64 Linux container that runs the SDP's host tools. Clone it and build the container image:

```console
$ git clone https://github.com/zzunkie/qnx-hvf.git ~/qnx-hvf
$ docker build --platform linux/amd64 -t qnx-hvf-host ~/qnx-hvf/docker
```

Every `docker run` below mounts the SDP volume at `/root/qnx800` and your license at `/root/.qnx`. Check that the board packages are there:

```console
$ docker run --rm --platform linux/amd64 -v qnx800-sdp:/root/qnx800 -v ~/.qnx:/root/.qnx qnx-hvf-host \
    bash -c 'source /root/qnx800/qnxsdp-env.sh && ls $QNX_TARGET/aarch64le/boot/sys/startup-qemu-virt $QNX_TARGET/aarch64le/sbin/devb-virtio'
```

## Build the QNX image
Duration: 3:00

Build the image into a Mac directory, with your ssh public key for root (here `~/.ssh/id_ed25519.pub`; create one with `ssh-keygen -t ed25519` if the file does not exist):

```console
$ mkdir -p ~/qnx/vm/aarch64
$ docker run --rm --platform linux/amd64 -v qnx800-sdp:/root/qnx800 -v ~/.qnx:/root/.qnx \
    -v ~/qnx/vm/aarch64:/img -v ~/.ssh/id_ed25519.pub:/id.pub:ro -w /img qnx-hvf-host \
    bash -c 'source /root/qnx800/qnxsdp-env.sh && mkqnximage --type=qemu --arch=aarch64le --noprompt --ip=dhcp --ssh-ident=/id.pub --build'
```

You get `output/ifs.bin` (the boot image, which QEMU loads with `-kernel`) and `output/disk-qemu` (a raw disk with the boot, system and data partitions). `mkqnximage` also writes a run script for Linux hosts; on macOS you start QEMU yourself, as shown below.

## Build QEMU with the HVF patches
Duration: 10:00

The repository's `qemu/` holds six patches on top of QEMU 11.1.3: two upstream commits, our three fixes, and one with opt-in switches for timing work. `qemu/build.sh` downloads QEMU, checks its SHA-256, applies the patches and builds only `qemu-system-aarch64`:

| Patch | What it does |
|---|---|
| 0001, 0002 | Upstream QEMU commits 92cb7e0 and e0c49c0 (on master since 2026-11-02, not yet in a release). They set the GIC field of `ID_AA64PFR0_EL1`, which tells the guest that the CPU can reach the GICv3 through system registers. |
| 0003 | Sets the same field with `kernel-irqchip=off`, the GIC mode used here (next step), once QEMU's GICv3 is connected to the vCPU. |
| 0004 | Decodes and emulates MMIO loads and stores that arrive without a syndrome: post- and pre-indexed `ldr`/`str`, and `ldp`/`stp`. |
| 0005 | Wakes a vCPU from WFI on time: the vCPU thread sleeps until the guest's timer deadline itself. |
| 0006 | Opt-in switches for timing work; nothing changes unless they are set. |

```console
$ cd ~/qnx-hvf
$ qemu/build.sh ~/qemu-hvf
...
QEMU emulator version 11.1.3
```

The build installs into `~/qemu-hvf/install` and does not touch the Homebrew QEMU. The binary is signed with the `com.apple.security.hypervisor` entitlement by QEMU's own build.

Positive
: To skip the build, `bin/qnx-hvf qemu --download` installs the same QEMU prebuilt (6 MB). It needs Homebrew's `glib`, `pixman` and `libslirp`; its source is published next to it.

## Boot QNX under HVF
Duration: 2:00

```console
$ I=~/qnx/vm/aarch64/output
$ ~/qemu-hvf/install/bin/qemu-system-aarch64 \
    -M virt,gic-version=3 -accel hvf,kernel-irqchip=off -cpu host -smp 4 -m 2G \
    -kernel $I/ifs.bin \
    -drive file=$I/disk-qemu,format=raw,if=none,id=drv0 -device virtio-blk-device,drive=drv0 \
    -netdev user,id=net0,hostfwd=tcp:127.0.0.1:2222-:22 -device virtio-net-device,netdev=net0 \
    -object rng-random,filename=/dev/urandom,id=rng0 -device virtio-rng-device,rng=rng0 \
    -nographic
```

What each option is for:

| Option | Why |
|---|---|
| `-accel hvf -cpu host` | run on the Mac's CPU; HVF only offers the host CPU model |
| `gic-version=3` | HVF supports only a GICv3 interrupt controller |
| `kernel-irqchip=off` | use QEMU's GICv3 model; with Apple's in-kernel GIC the boot did not get past the GIC redistributor setup (`ASSERT(gicr_index < gicr_index_limit)`, `CPU 1 start failure`) |
| `virtio-blk-device`, `virtio-net-device` | the `virt` machine's MMIO virtio devices, which the image's `devb-virtio` and `devs-vtnet_mmio.so` drive |
| `virtio-rng-device` | an entropy source, which `io-sock` needs before it brings up `vtnet0` (without it, `ifconfig` reports `interface vtnet0 does not exist`) |
| `hostfwd=tcp:127.0.0.1:2222-:22` | ssh to the guest's root from the Mac on port 2222, with the key the image was built with |

The default image starts a root shell on the console:

```console
Startup complete
QNX noname 8.0.0 2026/10/30-09:09:47EDT QEMU_virt aarch64le
# pidin info | head -2
CPU:AARCH64 Release:8.0.0  FreeMem:1932MB/2048MB BootTime:Nov 30 03:45:02 UTC 2026
Processes: 15, Threads: 74
```

`ping 10.0.2.2` reaches QEMU's user-mode network gateway.

To quit QEMU from `-nographic`, type `Ctrl-a x`.

## Recognize the two startup failures
Duration: 3:00

If you boot the same image with an unpatched QEMU 11.1.3, the serial console shows one of these.

Without patches 0001 and 0002:

```console
gic_v3_initialize(), setting 'use_memory_mapped_callouts'
gic_v3.c:966 -- ASSERT((use_memory_mapped_callouts == 0) || (gicc_paddr_base != (~(paddr_t)0))) failed!
```

The startup program chose the memory-mapped GIC CPU interface, which a GICv3 without legacy support does not have. With the GIC field of `ID_AA64PFR0_EL1` set, it uses the system-register interface and continues.

Without patch 0004, QEMU itself stops:

```console
Assertion failed: (isv), function hvf_handle_exception, file hvf.c
```

When a guest's MMIO access traps, the CPU normally reports which register and size it used (the ISV bit in the syndrome), and QEMU replays the access on the device model. Accesses that also update the base register, or move two registers at once, come with no such report. Patch 0004 prints the faulting instruction when it cannot decode one:

```console
hvf: MMIO abort without ISV: pc=0x40085978 ipa=0x8000420 write=1 insn=0xb8004403
```

`0xb8004403` is `str w3, [x0], #4`, a post-indexed store, and `0x08000420` is in the GIC distributor's priority registers. The patch decodes these forms, does the access on QEMU's GIC model and updates the base register.

## Add a TPM 2.0
Duration: 2:00

QEMU's `virt` machine takes a memory-mapped TPM (`tpm-tis-device`) backed by `swtpm`:

```console
$ brew install swtpm
$ mkdir -p /tmp/tpm && swtpm socket --tpm2 --tpmstate dir=/tmp/tpm --ctrl type=unixio,path=/tmp/tpm/sock &
$ ~/qemu-hvf/install/bin/qemu-system-aarch64 ... \
    -chardev socket,id=chrtpm,path=/tmp/tpm/sock \
    -tpmdev emulator,id=tpm0,chardev=chrtpm -device tpm-tis-device,tpmdev=tpm0,ppi=off
```

Use `ppi=off`. The TPM's physical-presence region is smaller than the Mac's 16 KB page, and HVF refuses to map it (`HV_BAD_ARGUMENT`).

## Timing measurements
Duration: 2:00

When a guest CPU has nothing to do it executes WFI, and QEMU stops running that vCPU until something wakes it. In QEMU 11.1.3 the wake-up for the guest's own timer goes through QEMU's main loop. On macOS the main loop's waits are rounded up to whole milliseconds, so a guest timer interrupt taken from WFI can arrive up to 1 ms late. A 1 kHz control loop in the guest then misses periods.

Patch 0005 lets the vCPU thread sleep until the timer deadline itself, with a nanosecond timeout. It is always on, and QEMU's host CPU use stays where it was.

For runs where guest timing matters, two opt-in settings from patch 0006 go further:

```console
$ QEMU_HVF_LATENCY_QOS=1 QEMU_HVF_WFI_SPIN_US=200 ~/qemu-hvf/install/bin/qemu-system-aarch64 ...
```

`QEMU_HVF_LATENCY_QOS=1` asks macOS for its strictest timer latency tier for the vCPU threads. `QEMU_HVF_WFI_SPIN_US=200` sleeps until 200 µs before each deadline and polls for the rest. We ran the same QNX image with a 1 kHz `SCHED_FIFO` test loop under each QEMU build on an M5 Max, changing only QEMU: the median lateness per run was 671-809 µs before patch 0005, 345-359 µs with it, and 14-16 µs with both settings as well (`tests/timer/run.sh` in the qnx-hvf repository repeats the measurement).

## Build, run and debug a program in the guest
Duration: 6:00

The guest is a QNX target like a board on your desk: build with the SDP's compiler, copy the program over, run it, and debug it with QNX's debug agent. The image has your ssh key, and the boot command forwards port 2222 to the guest's ssh.

Leave the guest from **Boot QNX under HVF** running in its terminal, and in a second terminal on the Mac build `hello.c` from the repository's `examples/` in the SDP container:

```console
$ cd ~/qnx-hvf/examples
$ docker run --rm --platform linux/amd64 -v qnx800-sdp:/root/qnx800 -v ~/.qnx:/root/.qnx \
    -v "$PWD":/w -w /w qnx-hvf-host \
    bash -c 'source /root/qnx800/qnxsdp-env.sh && qcc -Vgcc_ntoaarch64le -g -O0 -o hello hello.c'
$ scp -P 2222 hello root@127.0.0.1:/tmp/hello
$ ssh -p 2222 root@127.0.0.1 /tmp/hello
hello from QNX on 4 CPUs, sum=55
```

To debug it, start `pdebug` in the guest and bring its port to the Mac through ssh. The SDP's `ntoaarch64-gdb` runs in the container and reaches the Mac as `host.docker.internal`:

```console
$ ssh -p 2222 root@127.0.0.1 'pdebug 8000 >/dev/null 2>&1 &'
$ ssh -p 2222 -N -L 18000:127.0.0.1:8000 root@127.0.0.1 &
$ docker run --rm -it --platform linux/amd64 -v qnx800-sdp:/root/qnx800 -v ~/.qnx:/root/.qnx -v "$PWD":/w -w /w qnx-hvf-host \
    bash -c 'source /root/qnx800/qnxsdp-env.sh && ntoaarch64-gdb -q hello'
(gdb) target qnx host.docker.internal:18000
(gdb) upload hello /tmp/hello
(gdb) set nto-executable /tmp/hello
(gdb) break count_to
(gdb) run
Breakpoint 1, count_to (n=10) at hello.c:7
(gdb) finish
Value returned is $1 = 55
```

`target qnx` speaks pdebug's protocol, `upload` copies the program into the guest, and `set nto-executable` tells `run` which file to start there.

Positive
: `qnx-hvf cc`, `qnx-hvf exec` and `qnx-hvf gdb` do these steps with the image's key and a free port, and `qnx-hvf test <image> test.c` boots the image if needed, builds, runs and prints PASS or FAIL.

## Run a CMake project's tests in the guest
Duration: 8:00

CMake runs a cross-compiled project's tests through an emulator: ctest puts the command in `CMAKE_CROSSCOMPILING_EMULATOR` in front of each test program. When that command copies the program into the guest and runs it there, `ctest` on the Mac tests the QNX target. This step does it for cmocka, the C unit-testing library, and its own 90 tests. It needs CMake on the Mac (`brew install cmake`) and in the container (the qnx-hvf repository's `docker/Dockerfile` installs it).

Make a working directory (`mkdir -p ~/qnx/work && cd ~/qnx/work`), save this runner there as `qnx-guest-run` and make it executable (`chmod +x qnx-guest-run`):

```bash
#!/bin/bash
# ctest puts this in front of every test program: copy the program into the
# QNX guest, run it there with the variables named in PASS_ENV, and return its
# exit status.
prog=$1; shift
# The guest's host key changes with every image build; one shared connection
# keeps the guest's sshd from dropping logins that ctest -j starts together.
ssh=(-o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR
     -o ControlMaster=auto -o ControlPath=/tmp/qnx-%C -o ControlPersist=30)
remote=/tmp/t.$$.$(basename "$prog")
envs=
for v in ${PASS_ENV:-}; do [ -n "${!v+x}" ] && envs+=" $v=$(printf %q "${!v}")"; done
n=0
until scp -q -P 2222 "${ssh[@]}" "$prog" root@127.0.0.1:"$remote"; do
	n=$((n + 1)); [ $n -ge 3 ] && exit 1; sleep 1
done
exec ssh -p 2222 "${ssh[@]}" root@127.0.0.1 "$envs $remote $*; rc=\$?; rm -f $remote; exit \$rc"
```

`PASS_ENV` names variables that ctest sets for a test and the program in the guest needs; cmocka's output-format tests set `CMOCKA_MESSAGE_OUTPUT`, for example. Next to the runner, save the toolchain file `qnx-aarch64le.cmake`:

```cmake
set(CMAKE_SYSTEM_NAME QNX)
set(CMAKE_SYSTEM_PROCESSOR aarch64)
set(CMAKE_C_COMPILER qcc)
set(CMAKE_C_COMPILER_TARGET gcc_ntoaarch64le)
set(CMAKE_CXX_COMPILER q++)
set(CMAKE_CXX_COMPILER_TARGET gcc_ntoaarch64le_cxx)
set(CMAKE_CROSSCOMPILING_EMULATOR ${CMAKE_CURRENT_LIST_DIR}/qnx-guest-run)
```

Fetch cmocka 2.0.3 and build it with its tests in the SDP container. The container mounts the directory at its Mac path, so the test files CMake writes are valid on the Mac too, and `-DBUILD_SHARED_LIBS=OFF` links cmocka into each test program, so the runner copies one file per test:

```console
$ git clone --depth 1 --branch cmocka-2.0.3 https://gitlab.com/cmocka/cmocka.git
$ docker run --rm --platform linux/amd64 -v qnx800-sdp:/root/qnx800 -v ~/.qnx:/root/.qnx \
    -v "$PWD:$PWD" -w "$PWD" qnx-hvf-host bash -c 'source /root/qnx800/qnxsdp-env.sh &&
    cmake -S cmocka -B build -G Ninja -DCMAKE_TOOLCHAIN_FILE=$PWD/qnx-aarch64le.cmake \
      -DUNIT_TESTING=ON -DBUILD_SHARED_LIBS=OFF -DCMAKE_C_FLAGS=-D_QNX_SOURCE &&
    cmake --build build'
[157/157] Linking C executable example/expect_check_data_advanced
```

With the guest running, run the tests from the Mac:

```console
$ PASS_ENV='CMOCKA_MESSAGE_OUTPUT CMOCKA_TEST_FILTER CMOCKA_SKIP_FILTER' \
    ctest --test-dir build -j4 --output-junit junit.xml
...
 1/90 Test #46: test_stop_fail ....................***Failed  Required regular expression not found.
...
99% tests passed, 1 tests failed out of 90
Total Test time (real) =  19.36 sec
```

`build/junit.xml` is a JUnit report with all 90 test cases, the format CI systems read.

`test_stop_fail` dies with SIGSEGV in the guest. Debugged as in the previous step, it stops in cmocka's `check_for_leftover_values()`, which prints where a leftover `will_return()` value was declared. That function reads the start of each value as its source location, but since 2023 cmocka's `SymbolValue` begins with a type name, NULL here, so the note passes that name to printf as its file name. Built for macOS, the same test passes and prints `(null):` and a large number as the location. Move `SourceLocation location;` to the top of `struct SymbolValue` in `cmocka/src/cmocka.c`, rebuild, and all 90 tests pass.

Positive
: `qnx-hvf cmake` and `qnx-hvf ctest` do this with the toolchain file in the repository, and pass variables with `QNX_HVF_PASS_ENV`. `tests/ctest/run-cmocka.sh` repeats the run above.

## When a test hangs
Duration: 4:00

A test that never finishes leaves no core and no signal. While it still runs, QNX can say what each of its threads waits for.

The qnx-hvf repository's `examples/hang` is a small CMake project: a service that answers "what is the log level?" on a QNX channel, a logger process that asks it before it writes, and two tests. Copy it into the working directory and build it with the same toolchain file, with debug information for gdb:

```console
$ cp -R ~/qnx-hvf/examples/hang .
$ docker run --rm --platform linux/amd64 -v qnx800-sdp:/root/qnx800 -v ~/.qnx:/root/.qnx \
    -v "$PWD:$PWD" -w "$PWD" qnx-hvf-host bash -c 'source /root/qnx800/qnxsdp-env.sh &&
    cmake -S hang -B hang-build -G Ninja -DCMAKE_TOOLCHAIN_FILE=$PWD/qnx-aarch64le.cmake -DCMAKE_BUILD_TYPE=Debug &&
    cmake --build hang-build'
```

Copy `test_reload` to the guest, start it there in the background and list its threads, all from the Mac:

```console
$ scp -P 2222 hang-build/test_reload root@127.0.0.1:/tmp/
$ ssh -p 2222 root@127.0.0.1 '/tmp/test_reload </dev/null >/dev/null 2>&1 &'
$ ssh -p 2222 root@127.0.0.1 "pidin -p test_reload -F '%a %b %h %J %K %B'"
     pid tid thread name          STATE          kernel call       Blocked
  655383   1 1                    REPLY          msg_sendv 659480
  655383   2 config               MUTEX          sync_mutex_lock (0x320ec2a008) 655383-01 #0
  659480   1 1                    REPLY          msg_sendv 655383
```

`%J` is the thread's state, `%K` is the kernel call it is in, and `%B` is what it is blocked on. Thread 1 of the test (655383) is REPLY-blocked: it sent a message to 659480, the logger it forked, and the logger has received it but not replied. The logger is REPLY-blocked on the test process, whose `config` thread received its question, and that thread waits for a mutex that thread 1 of the same process (`655383-01`) holds. The waits form a cycle.

`dumper -p` writes a core of a running process without stopping it. Give it the test's pid from your `pidin` output (655383 here), copy the core to the Mac and ask the SDP's gdb where each thread is:

```console
$ ssh -p 2222 root@127.0.0.1 'dumper -d /tmp -p <pid>'
$ scp -P 2222 root@127.0.0.1:/tmp/test_reload.core hang-build/
$ docker run --rm --platform linux/amd64 -v qnx800-sdp:/root/qnx800 -v ~/.qnx:/root/.qnx \
    -v "$PWD:$PWD" -w "$PWD/hang-build" qnx-hvf-host \
    bash -c 'source /root/qnx800/qnxsdp-env.sh && ntoaarch64-gdb -batch -ex "thread apply all bt" test_reload test_reload.core'
Thread 2 (pid 655383 tid 2):
...
#3  0x000000320ec27e04 in config_thread (arg=0x0) at .../hang/config.c:20
Thread 1 (pid 655383 tid 1):
#0  MsgSend () at ...
#1  0x000000320ec28180 in config_reload (level=3) at .../hang/config.c:77
#2  0x000000320ec27d78 in main () at .../hang/test_reload.c:8
```

`config_reload()` sends to the logger at line 77 while it holds `config_lock`. Move `pthread_mutex_unlock(&config_lock);` above the `MsgSend()`, rebuild, and `test_reload` finishes. Stop the hung copy with `ssh -p 2222 root@127.0.0.1 slay test_reload`.

Positive
: `qnx-hvf ctest <image> <build> --hang 30` does this for every test that runs longer than 30 seconds: it follows the waits from `pidin`, finds the thread that received each message in a kernel trace that `tracelogger` keeps while the tests run, writes cores with `dumper -p`, prints one line per thread with its priority and source line, reports any cycle or priority inversion, and stops the test. The same report is saved as `report.html` next to the cores, with the waits drawn as a graph and the test's threads over time from the kernel trace. With `--inversions 50`, a test that runs to its end also fails when the thread that received one of its messages stayed ready to run at a lower priority for 50 ms or more while a thread between the two priorities had its CPU. `tests/hang/run.sh` runs it on `examples/hang`.

## What you learned
Duration: 1:00

- `mkqnximage --type=qemu --arch=aarch64le` builds a bootable QNX 8.0 image for QEMU's `virt` machine once the `qemuvirt` and `driver.virtio` packages are installed.
- Under HVF, QEMU has to set the GIC field of `ID_AA64PFR0_EL1` with its userspace GICv3 (`kernel-irqchip=off`) and decode MMIO accesses that carry no syndrome before the QNX image boots.
- Guest timer wake-ups from WFI need the vCPU thread to sleep to the deadline itself; the main loop's millisecond waits make them late.
- `virtio-rng-device` is required for networking, and `ppi=off` for a TPM under HVF.
- The guest is debugged like a QNX board: `pdebug` in the guest, `ntoaarch64-gdb` with `target qnx` on the host.
- `CMAKE_CROSSCOMPILING_EMULATOR` lets ctest on the Mac run a project's own tests in the guest, with a JUnit report; a test that passes on the desktop can still stop on the target.
- `pidin` shows each thread's state, kernel call and what it is blocked on, and `dumper -p` takes a core of a running process without stopping it; together they show where a hung test waits.

## The same with qnx-hvf
Duration: 1:00

The qnx-hvf repository wraps these steps in one script. `bin/qnx-hvf setup ~/qnx/vm/aarch64` does the first ones in one go: it checks the Mac for Docker and CMake and the SDP for its license and board packages, fetches the patched QEMU, builds the image and runs a first ctest in it. When something is missing, it says what to install and you run it again. One at a time:

```console
$ bin/qnx-hvf doctor                  # checks the Mac, QEMU, Docker and the SDP
$ bin/qnx-hvf qemu --download         # the patched QEMU, prebuilt (or build it: bin/qnx-hvf qemu)
$ bin/qnx-hvf image ~/qnx/vm/aarch64  # mkqnximage in the Linux container; adds your ssh key for root
$ bin/qnx-hvf run ~/qnx/vm/aarch64 --tpm
$ bin/qnx-hvf run ~/qnx/vm/aarch64 --share ~/src/proj   # the guest mounts ~/src/proj at the same path (NFS)
$ bin/qnx-hvf ssh                     # from another terminal
$ bin/qnx-hvf gdb ./hello             # after bin/qnx-hvf cc hello hello.c
$ bin/qnx-hvf cmake cmocka build -DUNIT_TESTING=ON -DBUILD_SHARED_LIBS=OFF -DCMAKE_C_FLAGS=-D_QNX_SOURCE
$ bin/qnx-hvf ctest ~/qnx/vm/aarch64 build -j4 --output-junit junit.xml   # tests run from the shared build directory
$ bin/qnx-hvf ctest ~/qnx/vm/aarch64 build --hang 30   # a test still running after 30 s: its threads' waits
$ bin/qnx-hvf ctest --target root@<board> build --hang 30   # the same tests on a board running QNX 8.0, over ssh
$ bin/qnx-hvf ctest ~/qnx/vm/aarch64 build --inversions 50   # also fail a test that a priority inversion held up
```

On a Linux x86_64 host with SDP 8.0 for Linux installed, `cmake`, `ctest --target` and `gdb` work the same way without Docker.
