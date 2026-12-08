"""A TCP relay on this Mac's loopback for tests/linux/run.sh: a container
reaches the Mac at host.docker.internal, but not, for example, a board on a
link-local address that only the Mac's network interface reaches.

    python3 relay.py <to host> <to port>

Prints the port it listens on (127.0.0.1) and relays each connection there
until it is stopped."""
import asyncio
import sys

TH, TP = sys.argv[1], int(sys.argv[2])


async def pipe(r, w):
    try:
        while data := await r.read(65536):
            w.write(data)
            await w.drain()
    finally:
        w.close()


async def handle(cr, cw):
    try:
        tr, tw = await asyncio.open_connection(TH, TP)
    except OSError:
        cw.close()
        return
    await asyncio.gather(pipe(cr, tw), pipe(tr, cw), return_exceptions=True)


async def main():
    srv = await asyncio.start_server(handle, "127.0.0.1", 0)
    print(srv.sockets[0].getsockname()[1], flush=True)
    async with srv:
        await srv.serve_forever()

asyncio.run(main())
