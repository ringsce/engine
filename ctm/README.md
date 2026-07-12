# CTM Interpreter

> A lightweight, extensible scripting interpreter written in Free Pascal — with an embedded Scheme VM, a plugin-based DSL system, and built-in `ctm pull` for live server updates from [Codeberg](https://codeberg.org/ringsce).

---

## Table of Contents

- [Overview](#overview)
- [Features](#features)
- [Quick Install](#quick-install)
- [Building from Source](#building-from-source)
- [CTM Language](#ctm-language)
  - [Built-in Keywords](#built-in-keywords)
  - [Types and Expressions](#types-and-expressions)
- [Plugin DSL System](#plugin-dsl-system)
  - [Math DSL](#math-dsl-mathpas)
  - [String DSL](#string-dsl-stringpluginpas)
  - [File DSL](#file-dsl-filepluginpas)
  - [Network DSL](#network-dsl-netpluginpas)
  - [Scheme VM DSL](#scheme-vm-dsl-schemevmpas)
- [Embedded Scheme VM](#embedded-scheme-vm)
  - [Supported Forms](#supported-scheme-forms)
  - [Built-in Procedures](#built-in-procedures)
  - [CTM ↔ Scheme Bridge](#ctm--scheme-bridge)
- [CTM Pull — Live Updates](#ctm-pull--live-updates)
- [Dynamic Library FFI (JIT)](#dynamic-library-ffi-jit)
  - [Calling Native Libraries](#calling-native-libraries)
  - [Exporting Kayte Built-ins (KayteHost)](#exporting-kayte-built-ins-kaytehost)
- [Threading — Pre-emptive M:N](#threading--pre-emptive-mn)
- [Writing Your Own Plugin](#writing-your-own-plugin)
- [Project Structure](#project-structure)
- [License](#license)

---

## Overview

CTM Interpreter is a small but capable scripting runtime for `.ctm` and `.kayte` source files. Its core design goal is **extensibility**: every non-trivial capability is implemented as a self-registering plugin unit that adds its own namespace and keywords to the language. The interpreter itself stays thin — it provides the lexer, expression evaluator, symbol table, and plugin dispatch loop.

A built-in `ctm pull` command keeps plugins in sync with the upstream Codeberg repository, working exactly like `git pull` for server-side deployments.

---

## Features

- **Simple, readable syntax** — `let`, `print`, `if`/`end`, and namespaced plugin keywords
- **Full arithmetic expressions** — `+`, `-`, `*`, `/`, parentheses, operator precedence
- **Plugin DSL architecture** — add any capability by dropping in a new `.pas` unit
- **Four built-in DSL namespaces** — `math.*`, `str.*`, `file.*`, `net.*`
- **Embedded R5RS Scheme VM** — full evaluator with TCO, closures, quasiquote, `do`, 65+ builtins
- **Two-way CTM ↔ Scheme variable bridge** — share data between both runtimes
- **Interactive Scheme REPL** — drop into a Scheme prompt from within any CTM script
- **`ctm pull`** — clones or updates the plugins repository from Codeberg
- **Dynamic library FFI** — `dllopen`/`dllcall`/`dllclose` (and `soopen`/`socall`/`soclose`) load `.dll`/`.so`/`.dylib` files at runtime and call their exported functions
- **KayteHost export library** — kayte's own built-ins can be built as a shared library (`make kaytehost`) and called from other kayte scripts or any C-ABI host
- **Pre-emptive M:N threading** — `spawn`/`threadjoin` run kayte tasks on real, OS-scheduled threads (Windows, Linux, macOS), with `shareset`/`shareget`/`mutexnew` for cross-task data sharing
- **`sub ... end sub`** — BASIC-style alternative to `function name(...) { ... }`, same semantics (including `return`)
- **`option explicit on|off`** — opt into requiring `let`/`var` before assignment; catches typos in undeclared variable names
- **One-line installer** — `ctm-install.sh` handles dependencies, build, and install on Debian, Fedora, Arch, and macOS

---

## Quick Install

```bash
cd /tmp
wget https://codeberg.org/ringsce/ctm/raw/branch/main/ctm-install.sh
chmod a+x ctm-install.sh
./ctm-install.sh
```

The installer detects your OS, installs `fpc` and `git`, clones the source, builds the binary, installs it to `/usr/local/bin`, and fetches the plugins repository.

---

## Building from Source

**Requirements**

| Tool | Version |
|---|---|
| Free Pascal Compiler | ≥ 3.2.0 |
| git | any |
| libssl-dev / openssl-devel | for HTTPS in the net plugin |

```bash
git clone https://codeberg.org/ringsce/ctm-interpreter.git
cd ctm-interpreter
make              # build
make run          # build and run example.ctm
make plugins      # list all registered DSL keywords
make pull         # update plugins from Codeberg
make clean        # remove compiled output
```

To build manually without Make:

```bash
fpc -O2 -g -gl -Fu. -octminterpreter ctminterpreter.lpr
```

---

## CTM Language

CTM is a line-oriented scripting language. Each statement begins with a keyword. Comments start with `#`.

```ctm
# This is a comment
let x = 10
let y = x + 5
print y              # prints 15
print "hello world"  # prints hello world
```

### Built-in Keywords

| Keyword | Syntax | Description |
|---|---|---|
| `let` | `let <var> = <expr>` | Assign a variable |
| `print` | `print <expr\|"string">` | Print a value to stdout |
| `if` | `if <expr> ... end` | Conditional block — skipped if expr is 0 |
| `end` | `end` | Close an `if` block |
| `function` | `function name(p1, p2) { ... }` | Define a function — `return <expr>` to give a value |
| `sub` | `sub name(p1, p2) ... end sub` | BASIC-style alternative to `function` — identical semantics, also supports `return` |
| `option explicit` | `option explicit on \| off` | When `on`, bare `name = expr` to an undeclared name raises an error instead of auto-declaring it (default: `off`) |
| `pull` | `pull` | Git-pull the plugins repo from Codeberg |
| `update` | `update` | Alias for `pull` |

```ctm
sub greet(name)
  return "Hello, " + name
end sub

print greet("World")   # Hello, World

option explicit on
let count = 0
count = count + 1       # ok — count was declared with let
print count              # 1
typo = 5                 # error: "typo" is not declared
```

### Types and Expressions

CTM has three value types:

| Type | Example | Notes |
|---|---|---|
| Integer | `42`, `-7` | 64-bit signed |
| Float | `3.14`, `2.0` | IEEE 754 double |
| String | `"hello"` | UTF-8, escape `\"` and `\\` |

Expressions support the four arithmetic operators with standard precedence and parentheses:

```ctm
let result = (x + 3) * 2 - y / 4
```

The `+` operator concatenates strings when either operand is a string:

```ctm
let greeting = "Hello, " + name
```

---

## Plugin DSL System

Every plugin lives in its own `.pas` unit, inherits from `TCTMPlugin`, and self-registers via its `initialization` section. No changes to the interpreter core are needed — just add the unit to the `uses` clause of `ctminterpreter.lpr`.

Plugin keywords use a `namespace.keyword` syntax:

```ctm
math.sqrt 144 result
str.upper "hello" loud
file.write "out.txt" "data"
net.get "https://example.com" body
scheme.eval "(+ 1 2 3)" total
```

### Math DSL (`mathplugin.pas`)

Namespace: `math`

| Keyword | Syntax | Description |
|---|---|---|
| `sqrt` | `math.sqrt <n> [dest]` | Square root |
| `pow` | `math.pow <base> <exp> [dest]` | Exponentiation |
| `abs` | `math.abs <n> [dest]` | Absolute value |
| `floor` | `math.floor <n> [dest]` | Floor |
| `ceil` | `math.ceil <n> [dest]` | Ceiling |
| `max` | `math.max <a> <b> [dest]` | Maximum of two values |
| `min` | `math.min <a> <b> [dest]` | Minimum of two values |
| `pi` | `math.pi [dest]` | π ≈ 3.14159… |
| `rand` | `math.rand <lo> <hi> [dest]` | Random integer in [lo, hi] |
| `clamp` | `math.clamp <v> <lo> <hi> [dest]` | Clamp value to range |

```ctm
math.pi piVal
math.rand 1 100 dice
math.clamp dice 10 90 safe
print safe
```

### String DSL (`stringplugin.pas`)

Namespace: `str`

| Keyword | Syntax | Description |
|---|---|---|
| `upper` | `str.upper <s> [dest]` | Uppercase |
| `lower` | `str.lower <s> [dest]` | Lowercase |
| `len` | `str.len <s> [dest]` | String length |
| `concat` | `str.concat <a> <b> [dest]` | Concatenate two strings |
| `substr` | `str.substr <s> <start> <len> [dest]` | Substring (1-based) |
| `trim` | `str.trim <s> [dest]` | Strip whitespace |
| `replace` | `str.replace <s> <old> <new> [dest]` | Replace all occurrences |
| `find` | `str.find <haystack> <needle> [dest]` | 1-based position, 0 if not found |
| `repeat` | `str.repeat <s> <n> [dest]` | Repeat string n times |
| `reverse` | `str.reverse <s> [dest]` | Reverse characters |

### File DSL (`fileplugin.pas`)

Namespace: `file`

| Keyword | Syntax | Description |
|---|---|---|
| `read` | `file.read <path> [dest]` | Read entire file into variable |
| `write` | `file.write <path> <content>` | Write / overwrite a file |
| `append` | `file.append <path> <content>` | Append a line to a file |
| `exists` | `file.exists <path> [dest]` | 1 if exists, 0 otherwise |
| `delete` | `file.delete <path>` | Delete a file |
| `copy` | `file.copy <src> <dst>` | Copy a file |
| `lines` | `file.lines <path> [dest]` | Count lines in file |
| `mkdir` | `file.mkdir <path>` | Create directory (recursive) |

### Network DSL (`netplugin.pas`)

Namespace: `net`

Requires OpenSSL for HTTPS. Uses `fphttpclient` from the FPC standard library.

| Keyword | Syntax | Description |
|---|---|---|
| `get` | `net.get <url> [dest]` | HTTP GET, store body |
| `post` | `net.post <url> <body> [dest]` | HTTP POST with body |
| `download` | `net.download <url> <local-path>` | Download file to disk |
| `status` | `net.status [dest]` | Last HTTP status code |

```ctm
net.get "https://httpbin.org/get" body
net.status code
print code        # 200
```

### Scheme VM DSL (`schemevm.pas`)

Namespace: `scheme`

See [Embedded Scheme VM](#embedded-scheme-vm) for full details.

| Keyword | Syntax | Description |
|---|---|---|
| `eval` | `scheme.eval "<src>" [dest]` | Evaluate Scheme source inline |
| `load` | `scheme.load "<file.scm>"` | Load and execute a `.scm` file |
| `define` | `scheme.define "<name>" <expr>` | Push a CTM value into Scheme |
| `get` | `scheme.get "<name>" <dest>` | Pull a Scheme variable into CTM |
| `call` | `scheme.call "<proc>" args... [dest]` | Call a Scheme procedure |
| `repl` | `scheme.repl` | Start an interactive Scheme REPL |
| `reset` | `scheme.reset` | Fresh VM environment |
| `version` | `scheme.version` | Print VM version |

---

## Embedded Scheme VM

`schemevm.pas` is a standalone, zero-dependency R5RS-subset Scheme interpreter written entirely in Free Pascal. It runs inside the CTM process — no external Scheme runtime needed.

### Supported Scheme Forms

| Category | Forms |
|---|---|
| **Core** | `quote` `if` `cond` `begin` `define` `set!` `lambda` |
| **Binding** | `let` `let*` `letrec` named-`let` |
| **Logic** | `and` `or` `when` `unless` |
| **Iteration** | `do` |
| **Templates** | `quasiquote` `` ` `` `,` `,@` |

Proper **tail-call optimisation** is implemented via an iterative trampoline — recursive Scheme programs do not overflow the Pascal call stack.

### Built-in Procedures

**Arithmetic** — `+` `-` `*` `/` `abs` `quotient` `remainder` `modulo` `expt` `sqrt` `floor` `ceiling` `truncate` `round` `max` `min` `gcd` `lcm` `exact->inexact` `inexact->exact`

**Comparison** — `=` `<` `>` `<=` `>=` (all variadic, e.g. `(< 1 2 3 4)`)

**Pairs & Lists** — `cons` `car` `cdr` `caar` `cadr` `cdar` `cddr` `list` `length` `append` `reverse` `list-tail` `list-ref` `assoc` `assq` `member` `memq` `map` `for-each` `apply`

**Predicates** — `number?` `string?` `symbol?` `boolean?` `null?` `pair?` `procedure?` `integer?` `zero?` `positive?` `negative?` `even?` `odd?` `eq?` `equal?`

**Strings** — `string-length` `string-append` `substring` `string->number` `number->string` `string->symbol` `symbol->string` `string=?` `string<?` `string>?` `string-ref` `string-upcase` `string-downcase` `make-string`

**Boolean** — `not`

**I/O** — `display` `write` `newline` `read-line` `error`

### CTM ↔ Scheme Bridge

Variables flow freely in both directions:

```ctm
# CTM → Scheme
let radius = 7
scheme.define "r" radius
scheme.eval "(* 3.14159 r r)" area
print area                     # 153.938...

# Scheme → CTM
scheme.eval "(define (fib n) (if (< n 2) n (+ (fib (- n 1)) (fib (- n 2)))))"
scheme.call "fib" 20 result
print result                   # 6765

# Inline Scheme with quasiquote
scheme.eval "
  (let ((x 10) (y 20))
    (list 'sum (+ x y) 'product (* x y)))
" report
print report                   # (sum 30 product 200)
```

---

## CTM Pull — Live Updates

`ctm pull` keeps your plugins in sync with the upstream Codeberg repository. It works exactly like `git pull`:

- **First run** — clones `https://codeberg.org/ringsce/plugins.git` into `./plugins/`
- **Subsequent runs** — runs `git pull --rebase` in the existing clone

Use it from the command line:

```bash
ctminterpreter pull
# or the short alias:
ctm pull
```

Or embed it in a CTM script to auto-update on startup:

```ctm
# myscript.ctm
pull          # fetch latest plugins before running
let x = 42
math.sqrt x root
print root
```

---

## Dynamic Library FFI (JIT)

CTM/kayte can load native shared libraries at runtime and call their exported
functions directly from script — a lightweight "just in time" linking
mechanism. This works in both directions:

- **Calling out** — a kayte script loads any `.dll` / `.so` / `.dylib` built
  with the `TBuiltinFnC` C ABI and calls its exported functions.
- **Calling in** — kayte's own built-in functions can be compiled as
  `libkaytehost`, a shared library that any kayte script (or any C-ABI host:
  C, C++, Rust, ...) can load and call.

Both directions use the same six built-ins:

| Built-in | Description |
| --- | --- |
| `dllopen(path)` / `soopen(path)` | Load a shared library, returns a handle (integer) or an error value |
| `dllcall(handle, name, ...args)` / `socall(handle, name, ...args)` | Call an exported function by name with up to N arguments |
| `dllclose(handle)` / `soclose(handle)` | Unload the library, returns `1` on success or `0` on failure |

`dll*` and `so*` are aliases for the same cross-platform loader — FPC's
`DynLibs` unit handles `.dll`, `.so`, and `.dylib` transparently. Use whichever
name matches your platform's convention.

### Calling Native Libraries

Any function exported with the following signature can be called via
`dllcall`/`socall`:

```pascal
function MyFunc(Args: PCTMValue; ArgCount: LongInt): TCTMValue; cdecl;
```

`PCTMValue` and `TBuiltinFnC` are declared in `ctmpluginapi.pas`. Because
`cdecl` routines can't take open-array parameters, arguments are passed as a
pointer + explicit count — a real C ABI. The library project must put `cmem`
first in its `uses` clause (see [KayteHost](#exporting-kayte-built-ins-kaytehost)
below) so that `TCTMValue`'s ansistring field can safely cross the library
boundary and be freed after `dllclose`/`soclose`.

```kayte
let lib = soopen("./mylib.so")
print socall(lib, "MyFunc", "hello", 42)
soclose(lib)
```

### Exporting Kayte Built-ins (KayteHost)

`kaytehost.lpr` is a `library` project that exports ~19 of kayte's built-in
functions (string, math, and conversion helpers) plus `Kayte_Call(name, ...)`,
a generic dispatcher that reaches all of them through a single symbol.

Build it with:

```bash
make kaytehost        # builds for the host platform:
                       #   libkaytehost.dylib (macOS)
                       #   libkaytehost.so    (Linux)
                       #   kaytehost.dll      (Windows)

make kaytehost-all    # cross-builds for Linux/macOS/Windows, amd64+arm64,
                       # output goes to dist/
```

Then load it from kayte like any other native library — see
[`ffi_demo.kayte`](ffi_demo.kayte) for a full example:

```kayte
let lib = soopen("./libkaytehost.dylib")
print socall(lib, "Kayte_ToUpper", "hello world")
print socall(lib, "Kayte_Call", "clamp", 250, 0, 100)
soclose(lib)
```

A non-kayte host (C, C++, Rust, ...) can `dlopen`/`LoadLibrary` the same
library and call `Kayte_Call` directly to reuse kayte's built-ins.

---

## Threading — Pre-emptive M:N

kayte scripts can run code concurrently on real, pre-emptively-scheduled OS
threads — identically on Windows, Linux, and macOS (built on FPC's
`Classes.TThread` + `cthreads`/`SyncObjs`).

"M:N" means **M** kayte tasks (each `spawn()` call) run across **N** native
OS threads — one OS thread per task, scheduled by the kernel across all
available cores, the same model used by Go's goroutines or Erlang processes.

| Built-in | Description |
| --- | --- |
| `spawn(fnName, ...args)` | Runs `fnName` on a new OS thread, returns a task handle (int) |
| `threadjoin(handle)` | Blocks until the task finishes, returns its result (or an error value if it threw) |
| `threadsleep(ms)` | Pauses the *current* task for `ms` milliseconds |
| `threadcount()` | Number of logical CPUs — the "N" |
| `shareset(key, value)` | Stores a value in a shared, mutex-protected table, visible to every task |
| `shareget(key)` | Reads a value back by key from any task |
| `mutexnew()` | Creates a mutex, returns a handle (int) |
| `mutexlock(handle)` / `mutexunlock(handle)` | Acquires / releases a mutex |

Each task gets its own private symbol table, call stack, array heap, and FFI
handles — local variables are never shared between tasks. Use
`shareset`/`shareget` (guarded by `mutexnew`/`mutexlock`/`mutexunlock` for
compound read-modify-write operations) to pass data between tasks.

```kayte
function worker(id, n) {
  let total = 0
  let i = 1
  while i <= n {
    total = total + i
    i = i + 1
  }
  shareset("result_" + toString(id), total)
  return total
}

let t1 = spawn("worker", 1, 1000000)
let t2 = spawn("worker", 2, 2000000)

print threadjoin(t1)
print threadjoin(t2)
print shareget("result_1")
print shareget("result_2")
```

> **Note:** array values (`IsArray`) are indexes into the *creating task's*
> own array heap and are meaningless in another task — only pass/share
> scalars (int, float, string, error) between tasks.

> **Note:** the function-call built-ins (`len`, `sqrt`, `spawn`,
> `shareset`, ...) are safe to call from spawned tasks — they're
> stateless. The namespaced plugin DSL keywords (`math.*`, `str.*`,
> `file.*`, `net.*`, ...) are implemented as stateless dispatchers too,
> but third-party plugins should avoid mutable instance fields if they
> may be reached from more than one task.

See [`threading_demo.kayte`](threading_demo.kayte) for a full example,
including a `mutexnew`/`mutexlock`/`mutexunlock`-protected shared counter.

---

## Writing Your Own Plugin

Creating a new DSL takes three steps.

**1. Create `myplugin.pas`**

```pascal
unit MyPlugin;
{$mode objfpc}{$H+}

interface
uses CTMPluginAPI, PluginManager;

type
  TMyPlugin = class(TCTMPlugin)
  public
    function  Name: string; override;
    function  Namespace: string; override;       // e.g. 'io'
    function  Keywords: TStringArray; override;  // e.g. ['read','write']
    procedure Execute(const KW: string; Ctx: ICTMContext); override;
  end;

implementation

function TMyPlugin.Name: string;      begin Result := 'My Plugin'; end;
function TMyPlugin.Namespace: string; begin Result := 'io'; end;

function TMyPlugin.Keywords: TStringArray;
begin
  Result := TStringArray.Create('read', 'write');
end;

procedure TMyPlugin.Execute(const KW: string; Ctx: ICTMContext);
var V: TCTMValue;
begin
  if KW = 'read' then
  begin
    V := Ctx.EvalExpr;           // consume one expression
    Ctx.Print('read: ' + V.SVal);
  end;
end;

initialization
  PluginMgr.Register(TMyPlugin.Create);  // auto-registers at start-up

end.
```

**2. Add it to `ctminterpreter.lpr`**

```pascal
uses
  ..., MathPlugin, StringPlugin, FilePlugin, NetPlugin,
  SchemePlugin,
  MyPlugin;  // ← add here
```

**3. Build**

```bash
make
```

Your new keywords are now live:

```ctm
io.read "prompt"
io.write "output.txt"
```

---

## Project Structure

```
ctm-interpreter/
├── ctminterpreter.lpr   — main program: lexer, parser, context, entry point
├── ctmpluginapi.pas     — shared types: TToken, TCTMValue, ICTMContext, TCTMPlugin
├── pluginmanager.pas    — plugin registry and keyword dispatch
├── mathplugin.pas       — math.* DSL
├── stringplugin.pas     — str.* DSL
├── fileplugin.pas       — file.* DSL
├── netplugin.pas        — net.* DSL (requires OpenSSL)
├── schemevm.pas         — embedded R5RS Scheme VM
├── schemeplugin.pas     — scheme.* DSL bridge
├── kaytehost.lpr        — kayte built-ins exported as a shared library (FFI)
├── example.ctm          — demonstration script for all built-in plugins
├── scheme_demo.ctm      — demonstration script for the Scheme VM
├── ffi_demo.kayte       — demonstration script for dllopen/dllcall (FFI)
├── threading_demo.kayte — demonstration script for spawn/threadjoin (M:N threading)
├── ctm-install.sh       — one-shot installer (Debian, Fedora, Arch, macOS)
└── Makefile             — build, run, pull, clean targets
```

---

## License

CTM Interpreter is developed by the [ringsce](https://codeberg.org/ringsce) team and released under the **MIT License**. See `LICENSE` for the full text.

Contributions, bug reports, and plugin submissions are welcome via the Codeberg repository.

```
https://codeberg.org/ringsce/ctm-interpreter
```
