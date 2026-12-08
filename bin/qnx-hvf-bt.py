"""gdb command qnx-hvf-bt: each thread's frames in the program's own sources,
innermost first, in the format of gdb's backtrace (qnx-hvf-hang reads them).

gdb's unwinder needs the call frame information of every library between the
kernel call a thread waits in and the program. On a board that information can
be missing: the libc in the board's boot image need not be the SDP's build,
and it is kept there without section headers. When the innermost frame is
in a library gdb has no symbols for, or gdb finds none of the program's frames,
this walks the AArch64 frame records instead: x29 points at the caller's saved
x29 and x30.

    ntoaarch64-gdb -batch -nx -x qnx-hvf-bt.py -ex qnx-hvf-bt <program> <core>
"""
import re

import gdb


def own_line(pc):
    """(function, file, line) if pc is in the program's own sources."""
    sal = gdb.find_pc_line(pc)
    if sal.symtab is None or sal.symtab.filename.startswith("/builds/"):
        return None
    try:
        b = gdb.block_for_pc(pc)
    except RuntimeError:
        b = None
    while b is not None and b.function is None:
        b = b.superblock
    return (b.function.name if b is not None else "??"), sal.symtab.filename, sal.line


def unwound():
    rows = []
    f = gdb.newest_frame()
    while f is not None:
        sal = f.find_sal()
        if f.name() and sal.symtab is not None and not sal.symtab.filename.startswith("/builds/"):
            rows.append((f.pc(), f.name(), sal.symtab.filename, sal.line))
        try:
            f = f.older()
        except gdb.error:
            break
    return rows


def walked():
    f = gdb.newest_frame()
    mem = gdb.selected_inferior()

    def reg(r):
        return int(f.read_register(r)) & 0xFFFFFFFFFFFFFFFF

    def u64(a):
        return int.from_bytes(bytes(mem.read_memory(a, 8)), "little")

    # pc, then x30 (the return address while the innermost function has not
    # called anything yet, as in a kernel call stub), then each frame record's.
    pcs = [reg("pc"), reg("x30")]
    fp = reg("x29")
    for _ in range(64):
        if not fp or fp % 8:
            break
        try:
            prev, ret = u64(fp), u64(fp + 8)
        except gdb.MemoryError:
            break
        if ret:
            pcs.append(ret)
        if prev <= fp:
            break
        fp = prev
    rows = []
    for i, pc in enumerate(pcs):
        line = own_line(pc if i == 0 else pc - 4)   # a return address: the call is before it
        if line and not any(r[0] == pc for r in rows):
            rows.append((pc,) + line)
    return rows


class QnxHvfBt(gdb.Command):
    def __init__(self):
        super().__init__("qnx-hvf-bt", gdb.COMMAND_STACK)

    def invoke(self, arg, from_tty):
        for t in sorted(gdb.selected_inferior().threads(), key=lambda t: -t.num):
            t.switch()
            m = re.search(r"\((pid \d+ tid \d+)\)", gdb.execute("thread", to_string=True))
            print(f"\nThread {t.num} ({m.group(1) if m else t.ptid}):")
            # Past a library gdb has no symbols for, its unwinder only guesses.
            try:
                rows = (unwound() if gdb.newest_frame().name() else []) or walked()
            except gdb.error:
                rows = walked()
            for i, (pc, fn, fl, ln) in enumerate(rows):
                print(f"#{i}  0x{pc:016x} in {fn} () at {fl}:{ln}")


QnxHvfBt()
