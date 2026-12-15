# cxxopts in Safe C++

cxxopts (upstream commit `f81e757`, tagged `upstream` here, the first commit of this repo) ported to Safe C++
(`-fsafe-cxx`). cxxopts is header-only; the port adds a way to compile its out-of-class definitions once
(`CXXOPTS_COMPILED`, `CXXOPTS_DECLARATIONS_ONLY`), and the checked build compiles that one file,
`safe-cxx/cxxopts.cpp`, with `-fsafe-cxx`. It also instantiates the value templates for the types upstream's
tests use, so their bodies are checked too.

## Results

| | |
|---|---|
| Checked lines of `include/cxxopts.hpp` | **2,269 of 2,791 code lines (81.3%)**, `bun safe-cxx/count.ts` |
| Not compiled in the checked build | 426 (15.3%): the `std::regex` parser, the ICU (`CXXOPTS_USE_UNICODE`) and no-exceptions branches, compiler-specific macros, `#` lines |
| In `CXXOPTS_UNSAFE` bodies | 85 lines (3.0%), 11 functions, listed below |
| Templates the checked file never instantiates | 11 lines (0.4%): `stringAppend(String&, Iterator, Iterator)` (now unused), `Options::parse_positional(Iterator, Iterator)` |
| Upstream tests (`test/options.cpp`, Catch, 56 cases, 415 assertions) | identical output (`-r compact -s`, every assertion) in all five builds: (a) upstream with and without `CXXOPTS_NO_REGEX`, (b) the port plain, both ways, (c) the port checked. All pass |
| `src/example.cpp`, 8 command lines (help, groups, errors, positionals, `--`) | identical output and exit codes in the same five builds |
| Upstream's no-exceptions test (`test/no_exceptions.cpp`, C++11, `-fno-exceptions`) | passes on upstream and the port, with and without regex (run by hand, not in the gate) |
| Planted bugs (`safe-cxx-gate.sh plant`) | 2 of 2 stop with SIGTRAP (exit 133, a bounds check) in the checked build. The same plants in a plain build segfault (exit 139) partway through the tests |
| Language levels | the port still builds at C++11, 14, 17 and 20 (plain) |
| Lines changed (`git diff --shortstat upstream -- include/cxxopts.hpp`) | 601 insertions, 336 deletions |
| Checker errors at the start | 388 in the checked file (no-regex, with the instantiations); 0 now (36 on the 2026-12-14 compiler, from the non-null smart pointer member and run-time global rules, fixed) |

## Choosing the library

Shallow clones in `~/git/ref`. Lines are non-blank, non-comment lines of the library's sources. Errors are from
`-fsafe-cxx -fsyntax-only` on a small file that uses the library's main API (or CLI11's `Precompile.cpp`), so
templates the file does not use are not counted.

| Library | Lines | Errors | Main kinds | Verdict |
|---|---|---|---|---|
| nlohmann/json | 42,388 | 2,500 | pointer arithmetic 351, unlisted library calls 305, temporaries holding borrows 226, raw indexing 168, `&x` 99 | skipped: a `json` value is a union of owning raw pointers (`object_t*`, `array_t*`, `string_t*`) built through allocator traits, and its iterators hold raw pointers into it. Checking it means replacing the core representation (a `std::variant` redesign and ABI change), not porting it |
| CLI11 | 9,739 | 701 | raw pointers to library calls 89, borrows in class fields 75, changing objects through `shared_ptr` 64 | skipped: `App` and `Option` (4,150 lines, 43%) are a raw pointer graph (`App *parent_`, `std::set<Option *>`, `std::vector<Option *>`, `Option *` returned to users) and `add_option(name, T &var)` keeps `std::function`s that capture the caller's variable by reference. Reaching 80% means indices instead of pointers, a redesign of its public API |
| tinyxml2 | 4,499 | 654 | fields without defaults 89, pointer arithmetic 75, raw pointer fields 55 | skipped: an intrusive DOM (raw parent and sibling pointers), a placement-new memory pool and in-place `char *` parsing; its public API hands out raw pointers |
| inja | 2,500 (+ json) | 4,160 | mostly nlohmann/json's | skipped: needs json, and its AST holds raw pointers |
| **cxxopts** | **2,613** | **253** | unlisted `std::regex` 44, temporaries holding borrows 26, borrows in class fields 18, map iterators 12, raw `argv` 9 | **chosen**: value-semantic (options in a map of `shared_ptr`s, results in maps of values), one of the most used C++ option parsers, has its own Catch test suite and a regex-free parser upstream already tests |
| rapidcsv | 1,511 | 109 | C casts 34, default arguments making temporaries 18 | a good fit, but smaller and less used than cxxopts |
| tinyobjloader | 10,998 | 1,810 | raw indexing 510, `&x` 339, pointer arithmetic 204 | skipped: a `char *` tokenizer throughout |

## Method

- Gate: `./safe-cxx-gate.sh` (about 10 s; 30 s the first time, for Catch's main). It refuses to run if `test/` or `src/example.cpp` differ from
  upstream, builds upstream's tests and the example five ways (above), requires 0 checker errors in
  `safe-cxx/cxxopts.cpp`, upstream's tests to pass, and byte-identical output across builds. A deliberate output
  change in the port (one help string) makes it fail. `./safe-cxx-gate.sh plant` plants each off-by-one alone
  and requires the checked build to refuse it or trap with SIGTRAP.
- The checked build (c): `safe-cxx/cxxopts.cpp` defines `CXXOPTS_COMPILED` and is compiled with `-fsafe-cxx`
  (which also selects the regex-free parser, below); the tests and example are compiled plain with
  `-DCXXOPTS_DECLARATIONS_ONLY` and `-include safe-cxx/abi.h` (the libc++ bounded-iterator and hardening macros
  `-fsafe-cxx` sets, so both sides agree on layouts) and link against it. All out-of-class code (option adding,
  the parser, help formatting, `wrap_text`) then runs only from the checked object. Inline class members and
  templates are compiled in both: the checked file proves them, but a plain test file may run its own copy, as
  in the yaml-cpp and RE2 ports.
- Compiler: Safe C at commit `b65c4839` (after v0.5.3); rechecked on 2026-12-14 Safe C++ main (`0a02d789`), `-std=c++20 -O1`, macOS SDK libc++. Run the gate with `CXX=<package>/bin/clang++ ./safe-cxx-gate.sh`.
- Counting (`safe-cxx/count.ts`): code lines are non-blank lines that are not only a comment. A line is checked
  when the checked file's preprocessor output contains it, it is not in a `CXXOPTS_UNSAFE` function body, and
  it is not one of the two uninstantiated templates. Lines like `public:` and `};` count as checked, as in the
  earlier ports.

## `CXXOPTS_UNSAFE` (`__unsafe` under `-fsafe-cxx`)

11 functions, 85 lines, plus one trusted class (`OptionAdder`) whose only unchecked members are two of them.

| Function | Why |
|---|---|
| `Value::self()` | `shared_from_this()` is not on the library list (ask 01); it returns an owner or throws |
| `detail::c_strto_float` | `strtof`/`strtod`/`strtold` report where they stopped through a `char **`; `safe::parse` would refuse inputs they accept (leading spaces, `inf`, hex floats) |
| `abstract_value(T *)` | `value(T &)` binds the caller's variable: the result `shared_ptr` aliases it without owning it |
| `abstract_value::store()` | parsing writes the result from `const` methods (`Value`'s interface) through a `shared_ptr`; the result is never in `*this` |
| `value(T &)` | takes the address of the caller's variable. The returned value holds a borrow its type does not show, so a checked caller is not protected here (upstream's contract: the variable outlives the parse) |
| `OptionDetails::make_const_storage()` | `clone()` returns a fresh object, but the checker refuses a const view of a mutable `shared_ptr` (ask 02) |
| `ParseResult::Iterator::operator->` | the address of the element `operator*` returns |
| `copy_args(argc, argv)` | `argv` is a raw array of C strings; copied once into `std::vector<std::string>` (argv[0] left empty, as upstream never reads it) |
| `Options::options_map()` | copies of an `Options` share its option map (upstream behaviour, kept), so adding an option changes an object another `shared_ptr` owns |
| `OptionAdder(Options &, std::string)`, `OptionAdder::options()` | the adder holds an `Options &` and owns its group name, which a view class may not do (ask 04), so it is a trusted class; `operator()` is checked |

## What changed

| Upstream | Port | Why |
|---|---|---|
| `std::regex` parser by default | under `-fsafe-cxx`, the regex-free parser (`CXXOPTS_NO_REGEX`, which upstream builds and tests); plain builds unchanged | `std::regex` is not on the library list |
| no-regex parser walks `const char *` with `strncmp` | reads a `std::string` copy of the C string by index (`c_str_at` gives `'\0'` past the end), same results up to the first NUL | pointer arithmetic |
| `OptionParser` keeps `const OptionMap &` and `const PositionalList &` | owns copies, and keeps the caller's map order for defaults (a copied `unordered_map` may iterate differently) | a view class may not own its parse state (ask 04) |
| `OptionParser::parse(int, const char *const *)` | copies argv, then `parse(const std::vector<std::string> &)` (new public overload, also on `Options`) | raw argv |
| `consume_positional(const std::string &, PositionalListIterator &)`, `checked_parse_arg(int, argv, int &, ...)` | an index into the positional list, the argument vector and a `std::size_t &` | a non-const reference to an iterator |
| `ParseResult::Iterator` holds a vector iterator; `operator++` returns `Iterator &` | holds an index; `operator++` returns a copy | a view class cannot return a reference to itself (ask 03); `++(++it)` now advances once |
| `OptionAdder::operator()` returns `OptionAdder &`, takes `const std::shared_ptr<const Value> &` | returns a copy, takes the pointer by value | same; chained calls behave the same |
| `using OptionMap = unordered_map<string, shared_ptr<OptionDetails>>` | `shared_ptr<const OptionDetails>`; parser methods take `shared_ptr<const OptionDetails>` | details never change once added, and checked code shares objects only as const |
| `OptionValue` keeps `const OptionNames *` into the details | keeps the `shared_ptr<const OptionDetails>` | a raw pointer field |
| `abstract_value` keeps `shared_ptr<T> m_result` and `T *m_store` | one `shared_ptr<T>` (owning, or aliasing the bound variable) and a `bool` | a raw pointer field |
| `help(const std::vector<std::string> &groups = {}, ...)`, `parse_option(..., const std::string &arg = "")` | `groups` by value; `parse_option` overload without `arg` | a default argument that makes a temporary bound to a reference |
| default flag value `::cxxopts::value<bool>()` | `values::flag_value()`, a `make_shared<const standard_value<bool>>` | a const view of a mutable `shared_ptr` |
| `wrap_text` and the help formatter use iterators and `std::stable_partition` | indices and two vectors (long names keep their order) | lambdas holding iterators by reference; `stable_partition` not listed |
| map lookups through `find` iterators | `count` then `at` | map iterators are not bounds-checked |
| `floating_point_parser(text, value, T (*)(const char *, char **))` | `floating_point_parser(text, value)` | a function pointer taking a `char **` |
| `LQUOTE`, `RQUOTE` `std::string` globals | a `quoted(s)` function | globals built at run time |
| `shared_ptr` members may be empty | `OptionValue`'s value and details and `Option::value_` are `_Nullable`; `OptionDetails::m_value` and `abstract_value::m_result` always hold an object. Adding an option whose value pointer is empty throws `option_has_no_value` (upstream crashed at the first `parse()` or `help()`); `ensure_value` returns the value it makes; `throw_or_mimic` is `[[noreturn]]` | non-null smart pointer members |
| GCC diagnostic pragmas | empty under `-fsafe-cxx` | a pragma may not lower a diagnostic |

## Asks (`safe-cxx/asks/`)

Each is a minimal file that builds plain and is refused under `-fsafe-cxx`, with why it is safe.

| Ask | Refused | Cost here |
|---|---|---|
| 01-shared-from-this | `shared_from_this()`, not on the library list | 1 `__unsafe` helper |
| 02-const-view-of-fresh-clone | storing a virtual `clone()`'s `shared_ptr<Base>` as `shared_ptr<const Base>`; the checker cannot know the object is fresh (a style cost, not a hole; asks for a way to state a fresh owner) | 1 `__unsafe` helper |
| 03-view-returns-self-reference | a view class's `operator++` (or builder) returning `*this` by reference | two return types changed |
| 04-view-with-owned-state | a view class with an owned field next to its borrows | the parser copies the option map per parse; `OptionAdder` became a trusted class |

## What remains unchecked

- The `std::regex` parser (about 100 lines): plain builds still use it by default.
- The ICU branch (`CXXOPTS_USE_UNICODE`) and the `CXXOPTS_NO_EXCEPTIONS` branch of `throw_or_mimic` (it prints
  to `std::cerr` and calls `std::exit`, both refused).
- The 11 `CXXOPTS_UNSAFE` functions above.
- `value(T &)`'s contract: a checked caller can bind a variable that dies before parsing; the checker does not
  see it. Upstream has the same contract; a checked program should read results with `as<T>()` instead.
- Templates instantiated only by user code with other types (each such instantiation is checked if the user's
  file is).
