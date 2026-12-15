# Vow

A small language where what a program may touch - the network, the disk, secrets,
databases - is written in every function's header, checked at compile time, and
held by the binary at runtime. Writing is cheap, checking is slow: Vow puts
the checking in the language.

## Install

Mac: download `vow-mac.zip` from the releases, or build from source with
`sh install.sh` (needs a C compiler, Python 3 and SQLite headers; the build
takes about a minute). Linux: `sh install.sh` (no sandbox yet; it runs without
it for now). The compiler is `vowc`; it needs nothing at run time.

```
vowc check main.vow     read the program and every file it imports
vowc fix main.vow       apply the automatic fixes (always safe to run)
vowc test main.vow      run every `example` clause as a test
vowc review main.vow    one line per function, in plain English
vowc build main.vow -o NAME --release   a native binary that sandboxes itself
vowc run main.vow       build and run once (for quick tries)
vowc new NAME           a new project: main.vow, AGENTS.md, vow.policy
vowc map                a map of every service the program talks to
```

`vowc review main.vow --base main` shows only the changes in power between two
versions of a file - one line per function, only the functions that changed.

## The language

Values: `i64`, `f64`, `bool`, `str`, `bytes`, lists (`List[T]`), maps
(`Map[K, V]`), structs and unions. No `mut`: `let` for values that do not
change, `var` for those that do (`+=` and `+=` style updates make new values).
Statements end in `;`. `if` has no parentheses; it gives a value:
`let x = if c { a } else { b };` (one expression per branch, `else` required).
`while c { }` and `for x in xs { }` loop; `par for i in 0..n { }` runs on all
cores (`uses Par`). Functions: `fn name(a: T, b: T) -> R { ... }`; `return`
ends a function early; `main()` is the entry point and may use any effect.

Text: `len`, `trim`, `split`, `find`, `starts_with`, `contains`, `to_upper`,
`to_lower`, `replace`, `slice`, comparison with `==`. f-strings:
`f"total {t} of {n}"`; `{{` is one literal `{`; quotes and `\"` are fine
inside f-strings.

Lists: `list_of([1, 2, 3])`, `list(T)` for an empty list, `push`, `pop`,
`len`, indexing `xs[i]`, slices `xs[a..b]`. Maps: `map(K, V)`, `put`, `get`
(returns a union), `has`, `keys`, `values`, `len`.

Structs: `struct Item { name: str, pence: i64, }` (trailing comma). Build with
`Item { name: "tea", pence: 300 }`; fields with `.name`. Unions:
`union Shape { Circle { r: f64 }, Rect { w: f64, h: f64 }, }` - build with
`Shape.Circle { r: 2.0 }`; take apart only with `match`, which must cover
every variant; the compiler checks it. `match` is a statement, not an
expression.

Contracts: `requires` (what must hold on the way in), `ensures` (what holds on
the way out; `result` is the return value), `example f(2) == 4` (a test that
runs with `vowc test`; examples must be pure - no effects). All three are
optional, all three are checked. `vowc test` also tries 100 made-up inputs on
every pure function with an `ensures`, looking for a case that breaks it.

Effects, in the `uses` clause:

```
Io        terminal, arguments, clock, exit
Env       environment variables
Fs        files: Fs(read), Fs(write), Fs(read, "data"), Fs("data")
Net       network: Net("api.stripe.com"), Net("api.stripe.com/v1/refunds")
Db        databases: Db(write, "orders")
Secret    secrets, by name, bound to one host
Model     language models: Model("claude"), Model("claude", "gpt")
Mcp       tool servers: Mcp("stripe")
Proc      child processes: Proc("ffmpeg")
Ffi       foreign functions: Ffi("sqlite3")
Alloc     heap allocation (worked out by the compiler; you never write it)
Par       parallel loops
```

`uses` is checked, not advisory: a function without `uses Net` cannot make a
network call, and the built binary holds every function to its header at run
time. Effects are per-function and inherited by callers: a caller must name
every effect its callees use. `main` shows what the program actually does.

Secrets: `secret("STRIPE_KEY", "api.stripe.com")` reads a secret by name. The
name and the host are literals in the code. The value is a stand-in
everywhere - in logs, in output, in error messages - and goes in only when an
HTTP request or db_open sends it to the host named in `secret`. Sending it
anywhere else, even localhost, stops the program. Check every secret at
startup in `main` with `has_secret(name)`.

HTTP: `http_request(method, url, headers: List[str], body: str) ->
HttpResponse { status, ok, body, headers, error, ms }`. `http_get(url)`,
`http_post(url, body)` are the short forms. Redirects are followed; the host
in the effect must match every hop.

JSON: `json_str(body, "user.name", default)`, `json_i64(body, "count", 0)`,
`json_has(body, "path")`, `json_len(body, "items")`, `json_quote(text)` to
build request bodies, `json_valid(body)` to check one.

Files: `read(path) -> str`, `write(path, text)`, `exists(path)`,
`list(folder) -> List[str]`, `bytes_read`, `bytes_write`. Paths are relative
to the program's own folder; `Fs` says read or write and may name a folder.

Programs: `proc_run(["ffmpeg", "-i", in, out]) uses Proc("ffmpeg")` returns
the exit code; `proc_out` captures stdout. The effect names the binary.

Databases: `db_open("sqlite3", "file:app.db?mode=ro") uses Db("app.db")`;
`db_query(db, "select id, name from users where id = ?", [id])` returns
`List[Map[str, str]]`; `db_exec` for writes. The effect names the database.

Models: `model("claude") uses Model("claude")` returns a model value;
`m.messages([{ role: "user", text: "hello" }])` sends them and returns the
text (tools: pass `tools: [{ name, description, parameters }]` and read
`m.tool_calls`; answer with `m.tool_result`). Streaming: `m.stream(...)`
returns chunks as they come.

MCP: `mcp("stripe") uses Mcp("stripe")` connects to a tool server (stdio or
http; the config is in `mcp.json` beside main.vow); `s.tools()` lists its
tools, `s.call("create_refund", { payment: "pi_123" })` calls one. A Vow
program can also serve its own tools: `--mcp` turns every `pub fn` into a
tool (names and parameters follow the MCP rules; `pub` also works on struct,
union and const). Parameters and results must be JSON-able; no `mut`.

Ffi: `ffi("sqlite3", "sqlite3_open", ["path", "db"])` calls a C function from
a shared library (`uses Ffi("sqlite3")`); the runtime checks the argument
kinds at call time.

## Writing with agents

Put an `AGENTS.md` beside the code: the whole language on one page, so a
coding agent needs no other documentation. Keep functions small. Write the
`requires` / `ensures` / `example` clauses and the `uses` header first, then
let the agent fill the body; `vowc check` holds it to what you wrote. Review
with `vowc review main.vow` (one line per function) - or, between versions,
`vowc review main.vow --base main`, which shows only the changes in power.
A `vow.policy` file, written by a person, caps the whole program:

```
allow Io;
allow Fs(read, "data");
allow Db(write, "orders");
allow Net("api.stripe.com/v1") in "billing.vow";
allow link "sqlite3";
```

Every function's `uses` must fit inside the policy; the build fails otherwise
(E0560). The built binary sandboxes itself to the policy (macOS: sandbox-exec;
Linux: planned).

## vowc map

`vowc map` draws one page with every service the program talks to: hosts,
databases, models, tool servers, ffi libraries - and which functions reach
them, in both directions.

Failure behaviour goes in the header, after `uses`: `timeout 5` gives up on each network or model call
after 5 seconds (default 30, models 120), `retries 2` repeats a read (http_get) after a timeout, a refused
connection or a 408/429/5xx. Posts are never repeated. Review cards and the map show both; the map lists
calls with no timeout.

```
fn new_orders() -> List[Order] uses Net("orders.internal/v1/orders") timeout 5 retries 2 {
    return from_json(http_get("http://orders.internal/v1/orders"), no_orders());
}
```

Data rules: `system.policy` beside the service folders says where data may never go, and `vowc map`
checks it, following data along every call in both directions:

```
never table "cards" -> Model;
never files "secrets" -> host "*";
assume "orders" stops table "cards";    // a person vouches for this; shown on the map as unchecked
```

## Speed

- `vowc build --release` for anything timed. `par for i in 0..n { ... }` runs on all cores
  (`uses Par`); each iteration may only write to `out[i]`-style places it owns.
- Prefer slices (`make(f64, n)`) for numeric hot loops, lists/maps for general data.

## In the browser (WebAssembly)

```
vowc run main.vow --web          # build, serve on 127.0.0.1 and open the browser
vowc build main.vow --web        # the folder web/: index.html, app.wasm, vow.js; serve it anywhere
vowc check main.vow --web        # what a page cannot do is an error (E0550) with what to do instead
vowc new NAME --web              # a starter that runs the same in a terminal and a page
```

The same program runs unchanged: `println` and `eprintln` show on the page, `arg(i)` comes from
its arguments box, and files are the folder the user drops on the page (in memory: writes stay in
the page and appear as downloads; `node_modules` and `.git` are left out). Proc, Net, Db, Model,
Mcp and Ffi cannot exist in a page; `par for` runs on one core. Your own `index.html` next to
`main.vow` replaces the default page; it loads `vow.js` and calls
`(await Vow.load("app.wasm")).run({args, files})`, which returns `{code, stdout, stderr, files}`.
Needs `wasm-ld` once (Mac: `brew install lld`).

## Desktop apps (vowc --app: macOS, Windows, Linux)

```
vowc new NAME --app              # main.vow and its page in ui/index.html
vowc run main.vow --app          # opens the window; Cmd-R reloads the page after a ui/ edit
vowc build main.vow --app        # Mac: "Name.app", signed. Windows: "Name.exe". Linux: one executable.
                                 # --release turns off the inspector (and the console on Windows)
```

Each system's own window and engine: AppKit with WebKit on the Mac, Win32 with WebView2 (Edge, part of
Windows 10 and 11) on Windows, GTK with WebKitGTK on Linux (build needs `libwebkit2gtk-4.1-dev`). On
Windows and Linux the page is inside the program, so one file is the whole app.

A native window (menus, full screen, dark mode) around the page in `ui/`. Every `pub fn` of
main.vow is an async function on `vow` in the page's JavaScript: `await vow.describe(1280, 720, 30)`
returns the result (str as text, structs and lists as objects, no result as undefined); a panic,
a broken `requires` or a wrong argument type rejects that one promise and the app goes on.
Parameters and results follow the MCP tool rules (no `mut`, JSON-able types); `main` is not needed.
The page reaches only its own files: no network, no disk, no devices. Put that work in Vow.
An `icon.png` next to main.vow (square, 1024 pixels) becomes the app's icon. To install a built app,
copy it to /Applications (or ~/Applications); it is signed for this Mac only. The camera works on all three
(AVFoundation, Media Foundation, Video4Linux); on Linux the person needs to be in the `video` group.
Page URLs: use relative paths (`fetch("data.json")`), since the page's origin differs by system.
On macOS the page runs under the title bar; keep content clear of the window buttons with
`padding-top: var(--vow-titlebar, 0px)` (it is 0 on Windows, Linux and in full screen).

Devices are effects. `camera_start(width, height) -> bool uses Camera` opens the camera (macOS asks
the person the first time); the page draws it with `vowCamera.preview(canvas, {mirror, onFps})`,
which returns a stop function. Test the Vow side with `example` clauses; check the page with no one
clicking by running a debug build with `VOW_APP_PROBE='return await vow.describe(1, 2, 3)'`: it runs
that JavaScript once the page loads, prints the result as JSON and quits. See `examples/camera_app`.

## Examples to copy

`examples/` holds complete programs: a word-count CLI, a JSON fetch tool, a local web app, a webhook
receiver, a Postgres todo app, a CSV sales report, a Stripe charge, a site status checker, a WebSocket chat
room, a Lambda function, and three AI programs: a tool-using agent (`ai_agent`), search over notes with
embeddings (`ai_search`) and a streaming chat page (`ai_chat`), and two MCP programs: a notes tool server
(`mcp_notes`) and an agent that uses any MCP server's tools (`mcp_agent`), and a desktop app with a live
camera preview (`camera_app`).
`tests/ok/*.vow` show every feature with expected output.
