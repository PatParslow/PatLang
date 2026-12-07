# signals

Signals between programs on one machine. A running program claims a port and
answers named signals (`status`, `quit`, any it allows) with ordinary `when`
handlers. Another program, or a second run of the same one, sends it a signal
and can wait for the reply. This is how PatLang's long-running tools can be
asked what they are doing, and stopped cleanly.

```patlang
include "../packages/signals/signals.patlang"

let port_id = signal_claim(9417)
if port_id >= 0 then
  # the first run: hold the port and answer while working
  signal_allow(["status", "quit"])
  let st = vec_new()
  vec_push(st, 0)          # steps done
  vec_push(st, false)      # asked to stop
  when status do
    signal_reply("busy, step " + vec_get(st, 0))
  end
  when quit do
    vec_set(st, 1, true)
    signal_reply("stopping")
  end
  while not vec_get(st, 1) do
    vec_set(st, 0, vec_get(st, 0) + 1)     # a piece of the real work
    signal_poll(port_id, 20)
  end
  signal_release(port_id)
else
  # another run holds the port: ask it
  print(signal_query(9417, "status", ""))  # busy, step 108
  print(signal_query(9417, "quit", ""))    # stopping
end
```

## Functions

- `signal_claim(port)` gives a port id when this program now holds the port,
  and -1 when another program already does, which is how a second run knows
  a first is running. It listens on 127.0.0.1 only.
- `signal_allow(names)` names the signals a peer may send. A signal not
  allowed is ignored, whatever `when` handlers the program has for its own
  events.
- `signal_poll(port_id, timeout_ms)` waits up to `timeout_ms` for a signal
  and raises it as an event, so its `when` handler runs. It gives the
  signal's name, or `""` when none came. Call it often from the main loop
  with a short timeout, or wrap the work in
  `budgeted(ms) { ... }`, so a `status` query is answered while the work
  runs.
- `signal_reply(text)`, inside a handler, is the answer the sender gets.
- `signal_send(port, name, payload)` sends without waiting for an answer, and
  `signal_query(port, name, payload)` sends and gives the reply.
- `signal_release(port_id)` gives the port up: it is free at once for
  another run, and the run's token is removed.

## Who may send

Any process and any user on the machine can connect to a loopback port, so a
signal reaches a handler only when both of these hold:

- the program allowed its name with `signal_allow`;
- the message carries the run's token. `signal_claim` makes a token from the
  system's random source and writes it to a file in the user's own profile
  (`signal_token_path(port)`: under LOCALAPPDATA on Windows; on Linux under
  XDG_RUNTIME_DIR, or else `~/.cache`). `signal_send` and `signal_query` read
  it from there, so a process that cannot read that file cannot send a
  signal. A run that finds none of these places stops, since a token kept
  anywhere else could be read by another user.

A peer that connects and sends nothing, or half a message, is parked until its
message is whole, and holds up each `signal_poll` by at most
`signal_read_ms()`. At most `signal_parked_max()` peers are parked at once.

On the wire a message is `token\nname\nN\n` and then N bytes of payload. The
reply is everything the program writes before it closes the connection.

## Without TCP

Where the runtime has no TCP, as in the browser, or after
`signal_use_driver("vfs")`, signals travel as messages in mailboxes on the
in-memory file system (`mailbox.patlang`), with the same functions. There
are no other processes to reach there, so the sender and the receiver are
two parts of one program, or two isolates. `mailbox.patlang` can also be
used on its own: `mbox_put`, `mbox_peek`, `mbox_ack`, `mbox_take`,
`mbox_drain` and `mbox_count`. A message stays in its box until it is acked,
so a consumer that stops between peek and ack leaves it for the next one.

## See also

- `self_hosting/lib/signal_discovery.patlang`: `signal_announce`, so other
  programs can find this one and the signals it answers.
- `self_hosting/templates/budgeted_tool.patlang`: a starting point for a
  long-running tool with status, pause, resume and quit.
- `self_hosting/examples/signals_demo.patlang`: a worked example.

## Tests

The selftests `net_hostile_selftest.patlang` (signals not allowed or without
the token, silent and half-sent messages, a peer that leaves),
`queue_signals_vfs_selftest.patlang` and `signal_discovery_selftest.patlang`,
in `self_hosting/`, run as part of the gates.
