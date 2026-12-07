# port_marshal

One well-known port for local services. A marshaller listens on one port (9400
by default). A service listens on any free port and registers a name with it,
and a client that asks for the name is piped through to the service, both
ways, until either side closes. Only the marshaller's port is fixed, so
programs that each want a port of their own no longer collide.

The file_marshal package's service is reached this way, as `files`.

## Running the marshaller

```
self_hosting/build/v2_interp.exe packages/port_marshal/marshal.patlang [--port N] [--drain-ms MS]
```

It serves until a `QUIT` with its token, then lets the open pairs finish for at
most MS milliseconds (5000 by default). It answers `STATUS` on the same port at
any time, so a busy marshaller can be asked what it is doing. It exits 1 when
the port is taken.

## Services and clients

```patlang
include "../packages/port_marshal/port_marshal.patlang"

# a service: listen on a free port and register it as "echo"
let p = pm_serve_on("echo")
let c = tcp_accept_timeout(p, 5000)
let st = tcp_read_status(c, 5000)
tcp_write(c, "echo: " + st[0])
tcp_close(c)
```

```patlang
# a client, in another program
let got = pm_connect("echo")          # [conn, rest], or [-1, reason]
tcp_write(got[0], "hello")
let st = tcp_read_status(got[0], 5000)
print(got[1] + st[0])                 # echo: hello
```

Each function has a form that takes the marshaller's port first, for a
marshaller not on 9400: `pm_serve_on_at(port, name)`,
`pm_connect_at(port, name)` and so on.

- `pm_serve_on(name)` listens on a free port and registers it, giving the
  port, or -1 when the marshaller refuses.
- `pm_register(name, port)` and `pm_unregister(name)` register a port the
  program already listens on, or take a name away. Both need the
  marshaller's token, which `pm_token(port)` reads from the file
  `signal_token_path(port)` in the user's own profile, so only the same user
  can register.
- `pm_connect(name)` gives `[conn, rest]`, where `rest` is any of the
  service's bytes that came in with the marshaller's `OK`, or `[-1, reason]`
  (`ERR no service NAME`, or `ERR no marshaller`).
- `pm_list()` gives `[name, port]` for each service, `pm_status_at(port)` the
  status line, and `pm_quit_at(port)` stops the marshaller.

A service that has stopped is dropped from the table at the next `CONNECT` to
it, and a name a live service holds cannot be taken.

## The protocol

A client writes one line, ending in LF, to the marshaller's port:

| request | answer |
|---|---|
| `CONNECT name` | `OK`, then the piped bytes; or `ERR no service name` |
| `REGISTER name port token` | `OK`, or `ERR ...` |
| `UNREGISTER name token` | `OK`, or `ERR ...` |
| `LIST` | a line `name port` for each service, then an empty line |
| `STATUS` | one line: `services=N names=... open=N done=N up=N down=N` |
| `QUIT token` | `OK`; the marshaller takes no more clients, lets the open pairs finish, and ends |

`CONNECT`, `LIST` and `STATUS` need no token: a service on this machine could
be reached on its own port anyway.

One control thread owns the route table. It waits on the listener and on the
connections whose first line has not arrived yet, so a client that sends
nothing holds up no one, and one that sends no whole line within
`pm_line_ms()` is closed. Each successful `CONNECT` gets a pump thread of its
own, so a slow reader holds up only its own pair.

## Tests

`spec/port_marshal.feature`: bytes come back as sent, two clients at once get
their own bytes, a close reaches the other side, registering takes the token,
stopped services are dropped, a silent client holds up no one, and status is
answered while piping. From the repository root:

```
self_hosting/build/v2_interp.exe packages/port_marshal/spec/run_spec.patlang
```
