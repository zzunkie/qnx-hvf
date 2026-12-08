# A Linux machine with Ubuntu's own QEMU, as a QNX target that qnx-hvf did not
# start: tests/target/run.sh boots a QNX 8.0 aarch64 image in it with
# software emulation (TCG) and reaches it over ssh.
FROM ubuntu:24.04
RUN apt-get update && apt-get install -y --no-install-recommends qemu-system-arm && rm -rf /var/lib/apt/lists/*
