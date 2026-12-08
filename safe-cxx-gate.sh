#!/bin/bash
# The port's gate. Builds upstream's own tests (test/options.cpp, Catch) and the example program three ways and
# requires identical results:
#   (a) upstream (the `upstream` tag), plain;
#   (b) the port, plain;
#   (c) the port with its out-of-line code in safe-cxx/cxxopts.cpp compiled with -fsafe-cxx (0 errors required),
#       tests and example compiled plain against it (CXXOPTS_DECLARATIONS_ONLY) with the same libc++ ABI settings.
# (a) and (b) run with and without CXXOPTS_NO_REGEX; (c) is the no-regex parser (std::regex is not on the Safe C++
# library list), compared with upstream's no-regex build.
# `safe-cxx-gate.sh plant` instead plants off-by-ones in the port, one at a time, and requires (c) to refuse each or
# trap at run time.
set -uo pipefail
ROOT=$(cd "$(dirname "$0")" && pwd)
W=${W:-$ROOT/build-gate}
# CXX: the clang++ of a Safe C release package (https://github.com/safe-c-project/safe-c/releases), bin/clang++.
CXX=${CXX:?set CXX to the bin/clang++ of a Safe C release package}
SAFE_STD=${SAFE_STD:-$(dirname "$CXX")/../share/safe-cxx-std}
SDK=$(xcrun --show-sdk-path)
CF=(-std=c++20 -isysroot "$SDK" -O1 -g0 -w)
mkdir -p "$W/up/include"
fail() { echo "FAIL: $*"; exit 1; }

# The tests are upstream's, unchanged: a port that edits what they expect proves nothing.
git -C "$ROOT" diff --quiet upstream -- test/options.cpp test/main.cpp test/catch.hpp src/example.cpp \
  || fail "test/ or src/example.cpp differ from upstream"
git -C "$ROOT" show upstream:include/cxxopts.hpp > "$W/up/include/cxxopts.hpp"

# Catch's main is the same file for every build; compile it once per ABI.
[ -f "$W/main-plain.o" ] || "$CXX" "${CF[@]}" -c "$ROOT/test/main.cpp" -o "$W/main-plain.o" || fail "main-plain"
[ -f "$W/main-abi.o" ] || "$CXX" "${CF[@]}" -include "$ROOT/safe-cxx/abi.h" -c "$ROOT/test/main.cpp" \
  -o "$W/main-abi.o" || fail "main-abi"

# build_checked <include dir> <out prefix>: the checked object, then tests and example against it.
build_checked() {
  local inc=$1 out=$2
  "$CXX" "${CF[@]}" -fsafe-cxx -isystem "$SAFE_STD" -I"$inc" -DCXXOPTS_NO_REGEX -ferror-limit=0 \
    -c "$ROOT/safe-cxx/cxxopts.cpp" -o "$out-lib.o" > "$out-lib.log" 2>&1
  local rc=$?
  local errs
  errs=$(grep -c ': error:' "$out-lib.log")
  echo "checked TU: $errs errors" > "$out-lib.count"
  [ $rc = 0 ] || return 1
  local P=(-include "$ROOT/safe-cxx/abi.h" -DCXXOPTS_DECLARATIONS_ONLY -DCXXOPTS_NO_REGEX -I"$inc")
  "$CXX" "${CF[@]}" "${P[@]}" "$ROOT/test/options.cpp" "$W/main-abi.o" "$out-lib.o" -o "$out-test" &&
  "$CXX" "${CF[@]}" "${P[@]}" "$ROOT/src/example.cpp" "$out-lib.o" -o "$out-example"
}

build_plain() { # <include dir> <out prefix> [defines]
  local inc=$1 out=$2; shift 2
  "$CXX" "${CF[@]}" -I"$inc" "$@" "$ROOT/test/options.cpp" "$W/main-plain.o" -o "$out-test" &&
  "$CXX" "${CF[@]}" -I"$inc" "$@" "$ROOT/src/example.cpp" -o "$out-example"
}

EXAMPLE_ARGS=(
  "--help"
  "-a -b -c -f a.txt --file b.txt --long --int 7 --float 2.5 pos1 pos2 -- --x"
  "-aaa --vector=1,2,3 -i 42 --int=-5 --option_that_is_too_long_for_the_help -l -d x"
  "--int 0x10 -d 3.5 --char z --range --positional a b c --extra -t false -x=q"
  "--int notanumber"
  "--no-such-option"
  "-f"
  "--help --help-group=Group"
)

# run_all <prefix> -> <prefix>.out: test results and example outputs with exit codes.
run_all() {
  local p=$1
  {
    "$p-test" -r compact -s 2>&1 | LC_ALL=C sed -e "s|$ROOT/||g"
    echo "tests exit ${PIPESTATUS[0]}"
    for a in "${EXAMPLE_ARGS[@]}"; do
      # shellcheck disable=SC2086
      # The program prints argv[0] in its usage line, wrapped to the help width: give every build the same one.
      echo "== example $a"; (exec -a example "$p-example" $a 2>&1); echo "exit $?"
    done
  } > "$p.out"
}

if [ "${1:-}" = plant ]; then
  # Off-by-ones, each planted alone: one argument past the end of the argument vector, and one name past the
  # end of the positional list. Each must be refused when compiled, or stop at run time with SIGTRAP (exit
  # 133: a bounds check, not a crash), in the checked build.
  PLANTS=(
    '  while (current < args.size())|  while (current <= args.size())'
    '  while (next != m_positional.size())|  while (next <= m_positional.size())'
  )
  k=0
  for p in "${PLANTS[@]}"; do
    k=$((k + 1)); from=${p%%|*}; to=${p#*|}
    D="$W/plant$k"; rm -rf "$D"; mkdir -p "$D/include"
    [ "$(grep -cxF "$from" "$ROOT/include/cxxopts.hpp")" = 1 ] || fail "plant $k: pattern not found once"
    F="$from" T="$to" awk '$0 == ENVIRON["F"] { print ENVIRON["T"]; next } { print }' \
      "$ROOT/include/cxxopts.hpp" > "$D/include/cxxopts.hpp"
    [ "$(diff "$ROOT/include/cxxopts.hpp" "$D/include/cxxopts.hpp" | grep -c '^>')" = 1 ] \
      || fail "plant $k: expected one changed line"
    if ! build_checked "$D/include" "$D/c"; then
      echo "plant $k: refused at compile time ($(cat "$D/c-lib.count"))"; continue
    fi
    "$D/c-test" > "$D/run.log" 2>&1; rc=$?
    [ $rc = 133 ] || fail "plant $k: checked build exited $rc, not a trap"
    echo "plant $k: trapped at run time (exit $rc)"
  done
  echo "gate plant: PASS ($k plants)"; exit 0
fi

build_plain "$W/up/include" "$W/a-regex" & p1=$!
build_plain "$W/up/include" "$W/a-noregex" -DCXXOPTS_NO_REGEX & p2=$!
build_plain "$ROOT/include" "$W/b-regex" & p3=$!
build_plain "$ROOT/include" "$W/b-noregex" -DCXXOPTS_NO_REGEX & p4=$!
build_checked "$ROOT/include" "$W/c"; rc_c=$?
for p in $p1 $p2 $p3 $p4; do wait $p || fail "plain build"; done
cat "$W/c-lib.count"
[ $rc_c = 0 ] || { grep ': error:' "$W/c-lib.log" | head -20; fail "checked build"; }

for b in a-regex a-noregex b-regex b-noregex c; do run_all "$W/$b" & done; wait
for b in a-regex a-noregex b-regex b-noregex c; do
  echo "$b: $(grep -E '^(Passed|Failed)' "$W/$b.out" | head -1) $(grep '^tests exit' "$W/$b.out")"
done
grep -q '^tests exit 0$' "$W/a-noregex.out" || fail "upstream tests do not pass"
cmp -s "$W/a-regex.out" "$W/b-regex.out" || { diff "$W/a-regex.out" "$W/b-regex.out" | head; fail "(b) regex differs from upstream"; }
cmp -s "$W/a-noregex.out" "$W/b-noregex.out" || { diff "$W/a-noregex.out" "$W/b-noregex.out" | head; fail "(b) no-regex differs from upstream"; }
cmp -s "$W/a-noregex.out" "$W/c.out" || { diff "$W/a-noregex.out" "$W/c.out" | head; fail "(c) differs from upstream"; }
echo "gate: PASS (a == b == c, $(grep -c '^== example' "$W/c.out") example runs)"
