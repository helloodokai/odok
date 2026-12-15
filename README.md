# odok

The Odokai command line, written in [Vow](https://helloodokai.github.io/vow/).
Ask an agent, read a workspace file, search your knowledge base — from a
terminal, through one small gateway app, and to nothing else.

The whole program is one review card:

```
$ vowc review main.vow
needs_key(cmd) -> bool | pure | 2 examples
join_args(start) -> str | terminal input and output | 1 requires
main() | reads environment variables; terminal input and output; network only to app.odok.ai; secret ODOKAI_KEY only to app.odok.ai
api(path) -> str | reads environment variables | 1 ensures
auth_headers() -> List[str] | secret ODOKAI_KEY only to app.odok.ai
parse_answer(r) -> Answer | allocates; otherwise pure | 1 ensures, 2 examples
ask(question, agent) -> Answer | reads environment variables; network only to app.odok.ai; secret ODOKAI_KEY only to app.odok.ai; gives up after 120s | 1 requires, 1 ensures
read_workspace_file(path) -> Answer | reads environment variables; network only to app.odok.ai; secret ODOKAI_KEY only to app.odok.ai | 1 requires, 1 ensures
search(query) -> Answer | reads environment variables; network only to app.odok.ai; secret ODOKAI_KEY only to app.odok.ai | 1 requires, 1 ensures
agents() -> Answer | reads environment variables; network only to app.odok.ai; secret ODOKAI_KEY only to app.odok.ai | 1 ensures
status() -> Answer | reads environment variables; network only to app.odok.ai | 1 ensures
```

You read the headers. The agent wrote the bodies. The compiler holds every
body to its header, and `vow.policy` caps the whole program: the built
binary can only talk to `app.odok.ai`, and the key only ever goes there.

## Commands

```
odok ask <question>     ask an agent (ODOKAI_AGENT picks which)
odok file <path>        read one file from the workspace
odok search <words>     search the knowledge base
odok agents             list the agents the gateway can reach
odok status             check the gateway is up
```

## Setup

You need two things: the CLI, and a small gateway app in your Odokai that
it talks to.

**1. The gateway app.** In Odokai, create an app and paste in
[`gateway/handler.ts`](gateway/handler.ts) as its handler. In the app's
environment, set `ODOKAI_GATEWAY_KEY` to a long random string. Publish the
app and note its path, e.g. `/apps/you/odok-gateway`.

The key's holder can ask your agents, read your workspace files and search
your knowledge base — exactly what the review card says, and nothing more —
so keep it to yourself.

**2. The CLI.** [Install Vow](https://github.com/helloodokai/vow), then:

```
export ODOKAI_APP="/apps/you/odok-gateway"
export ODOKAI_KEY="the same long random string"
vowc build main.vow -o odok --release
./odok status
./odok ask "what is on my plate today?"
```

`ODOKAI_AGENT` names the agent `odok ask` uses; without it the gateway
picks the first one.

## The trust

- `uses Net("app.odok.ai")` — every network function is pinned to that one
  host, at compile time and at run time, redirects included. Point the CLI
  anywhere else and it stops.
- `secret("ODOKAI_KEY", "app.odok.ai")` — the key is a stand-in in logs,
  output and error messages; it only becomes real when a request sends it
  to that host, and nowhere else, ever.
- `vow.policy` — a person's cap on the whole program. Every function's
  `uses` must fit inside it, and the built binary sandboxes itself to it.
- `example` clauses run as tests (`vowc test main.vow`) and the pure
  helpers are fuzzed against their `ensures` on every build.

Change what the program may do, and the change is in a header you can read:
`vowc review main.vow --base main` shows only the changes in power.
