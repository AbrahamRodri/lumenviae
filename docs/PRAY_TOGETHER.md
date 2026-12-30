# Praying a Rosary together

One iPhone leads a Rosary and up to twenty others follow it. Every phone
plays the same recordings itself; the server passes on only what the host
chose and where the host is. This is a contract with every installed build
that has it: add to it, never change or remove what is here.

## The connection

`wss://www.lumenviae.org/together/websocket?vsn=2.0.0`, a Phoenix channel in
the v2 JSON format: every message is `[join_ref, ref, topic, event,
payload]`. A heartbeat (`[null, ref, "phoenix", "heartbeat", {}]`) goes out
at least once a minute. The topic is `together:<code>`.

The host's phone makes a random key of 32 to 128 characters and keeps it.
The code is the first sixteen characters of the lowercase base 32 of the
key's SHA-256, so the key proves who leads. The link is an invitation's with
the code in its fragment, which no server receives:
`https://www.lumenviae.org/pray-together/<category>/<form>#live=<code>`.

## Joining

| Who | Payload | Answer |
| --- | --- | --- |
| Host | `key`, `rosary`, and `place` once begun | `rosary`, `place` or null, `people`, `host`, `now` |
| Guest | nothing | the same |

A host opens the Rosary by joining it, and opens the same one again after a
deploy or a lost connection by joining with its key. An error's `reason` is
`refused` (not the key for this code), `invalid`, `busy` (too many opened, or joined too often),
`full` (twenty guests) or `ended` (no such Rosary: ended, or not opened again
yet after a deploy, so a guest already praying tries again for a while).

`rosary`: `category`; `form` (`scriptural`, `aloud`, `app` or a set's id, as
in the link); `voice`; `rate`, the prayers' speed; `extras`, the prayers
after the Rosary.

Limits: `rate` 0.5 to 2; at most twelve `extras`; `step` 0 to 999, `mystery`
0 to 6, `bead` 0 to 11, `at` 0 to 7,200; `voice`, `kind` and each extra 1 to
64 of `A-Z a-z 0-9 _ : . -`. Anything outside refuses the whole message with
`invalid`; a field not named here is dropped. A message is at most 8 KB.

`place`, null until the host begins (and never null again): `step`, the index in the script, with
its `mystery`, `bead` and `kind`; `at`, seconds into that recording;
`playing`; `finished`; and `as_of`, milliseconds on the server's clock when
this was true. An `as_of` more than ten seconds from the server's clock is
replaced with the server's own.

## Messages

| From | Event | Payload |
| --- | --- | --- |
| any phone | `clock` | none; answered with `now`, in milliseconds |
| host | `place` | a place |
| host | `rosary` | the host's choices, changed |
| host | `end` | none; the Rosary ends for everyone |
| server, to guests | `place`, `rosary` | as the host sent them |
| server, to guests | `host` | `here`: whether the host is connected |
| server, to all | `ended` | none; a host that sent `end` has its answer instead |
| server, to all | `lost` | none: the Rosary's process failed; join again |
| server, to the host | `people` | `count`: how many guests are connected |

A phone finds the server's clock by asking `clock` a few times and taking
half of the shortest round trip, so its place and the host's are measured on
one clock. More than 40 messages in five seconds are answered with
`too_many` and dropped.

## When it ends

When the host ends it, when the host has been away for thirty minutes, or
after six hours. A deploy ends every one; the phones reconnect and the host
opens its own again.

## Privacy

A Rosary is held in memory: its code, the host's choices and place, and the
connections. There are no names, and the intention is never sent. Nothing is
written to the database or the logs, joins included. The privacy policy says
this; change both together. A
connection's address is held with it, for the limit on opening Rosaries (30
in ten minutes), and goes when it closes. A key may take the lead 120 times
in ten minutes. Past either limit a join is answered `busy`.
