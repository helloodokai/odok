# odok

The Odokai command line, written in [Vow](https://helloodokai.github.io/vow/).
Ask an agent, read a workspace file, search your knowledge base — from a
terminal, through one small gateway app, and to nothing else.

The whole program is one review card:

```
$ vowc review main.vow
needs_key(cmd) -> bool | pure | 2 examples
join_args(start) -> str | terminal input and output | 1 requires
finish(a) | terminal input and output
print_usage() | terminal input and output
main() | reads environment variables; terminal input and output; network only to app.odok.ai; secret ODOKAI_KEY only to app.odok.ai
api(path) -> str | reads environment variables | 1 ensures
auth_headers() -> List[str] | secret ODOKAI_KEY only to app.odok.ai
why_failed(r) -> Answer | allocates; otherwise pure | 2 examples
parse_answer(r) -> Answer | allocates; otherwise pure | 1 ensures, 2 examples
parse_file(r) -> Answer | allocates; otherwise pure | 1 ensures, 1 example
parse_search(r) -> Answer | allocates; otherwise pure | 1 ensures, 1 example
parse_agents(r) -> Answer | allocates; otherwise pure | 1 ensures, 1 example
ask(question, agent) -> Answer | reads environment variables; network only to app.odok.ai; secret ODOKAI_KEY only to app.odok.ai; gives up after 120s | 1 requires, 1 ensures
read_workspace_file(path) -> Answer | reads environment variables; network only to app.odok.ai; secret ODOKAI_KEY only to app.odok.ai | 1 requires, 1 ensures
search(query) -> Answer | reads environment variables; network only to app.odok.ai; secret ODOKAI_KEY only to app.odok.ai | 1 requires, 1 ensures
agents() -> Answer | reads environment variables; network only to app.odok.ai; secret ODOKAI_KEY only to app.odok.ai | 1 ensures
status() -> Answer | reads environment variables; network only to app.odok.ai | 1 ensures
```

You read the headers. The agent wrote the bodies. The compiler holds every
body to its header, and `vow.policy` caps the whole program: the built
binary can only talk to `app.odok.ai`, and the key only ever goes there.
That is not a convention — try to point the code anywhere else and the
binary stops itself:

```
panic: URL not permitted by this function's uses Net(...) allow-list
```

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

**1. The gateway app (one-time, ~2 minutes).** In Odokai:

- Create an app. Give it the handler from [`gateway/handler.ts`](gateway/handler.ts)
  and the contract from [`gateway/contract.json`](gateway/contract.json).
- In both files, replace the example agent ids with the agents you want to
  allow (each agent's id is in its settings).
- In the app's environment settings, answer `ODOKAI_GATEWAY_KEY` with a
  long random string.
- Publish the app (a slug like `odok-gateway` reads well). Its public path
  looks like `/apps/<you>/odok-gateway` — the installer asks for it next.

The key's holder can ask your agents, read your workspace files and search
your knowledge base — exactly what the review card says, and nothing more —
so keep it to yourself.

**2. The CLI — one command, two answers:**

```
curl -fsSL https://raw.githubusercontent.com/helloodokai/odok/main/install.sh | sh
```

It builds the CLI (installing Vow first if you don't have it), asks for
your gateway key and your gateway app's path, saves both to
`~/.config/odok/env` — readable only by you, loaded in new terminals — and
checks the gateway. Then:

```
odok status
odok ask "what is on my plate today?"
```

If the terminal was already open: `source ~/.config/odok/env` once.

For scripts and dotfiles, preset both and it asks nothing:

```
curl -fsSL https://raw.githubusercontent.com/helloodokai/odok/main/install.sh \
  | ODOKAI_KEY=... ODOKAI_APP=... sh
```

By hand instead: install [Vow](https://github.com/helloodokai/vow), clone
this repo, `vowc build main.vow -o odok --release`, and export
`ODOKAI_KEY` and `ODOKAI_APP` yourself.

`ODOKAI_AGENT` names the agent `odok ask` uses; run `odok agents` to see the
ones your gateway allows.

## The trust

- `uses Net("app.odok.ai")` — every network function is pinned to that one
  host, at compile time and at run time, redirects included. Point the CLI
  anywhere else and it stops.
- `secret("ODOKAI_KEY", "app.odok.ai")` — the key is a stand-in in logs,
  output and error messages; it only becomes real when a request sends it
  to that host, and nowhere else, ever.
- `vow.policy` — a person's cap on the whole program. Every function's
  `uses` must fit inside it, and the built binary sandboxes itself to it.
- `example` clauses run as tests (`vowc test main.vow` — 9 of them at
  present, one for each gateway response shape and failure path) and the
  pure helpers are fuzzed against their `ensures` on every build.

Change what the program may do, and the change is in a header you can read:
`vowc review main.vow --base main` shows only the changes in power.
