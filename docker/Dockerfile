# x86_64 Linux container that runs the host tools of QNX SDP 8.0 for Linux.
# Runs under Rosetta on Apple Silicon:  docker build --platform linux/amd64 ...
# The SDP itself is mounted from the host at /root/qnx800 and is never baked in.
FROM --platform=linux/amd64 ubuntu:22.04
# APT_MIRROR=http://kr.archive.ubuntu.com/ubuntu (for example) when the default
# Ubuntu archive is slow or unreachable from here.
ARG APT_MIRROR=
RUN if [ -n "$APT_MIRROR" ]; then sed -i "s#http://\(archive\|security\).ubuntu.com/ubuntu/\?#$APT_MIRROR/#" /etc/apt/sources.list; fi && \
    apt-get update && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
        ca-certificates curl file cpio unzip xz-utils bzip2 make git python3 bash \
        autoconf automake autoconf-archive libtool pkg-config gettext \
        libgtk-3-0 libxtst6 libxi6 libnss3 libasound2 xvfb dbus-x11 \
        openssh-client sudo cmake ninja-build gcovr \
    && rm -rf /var/lib/apt/lists/*
WORKDIR /work
