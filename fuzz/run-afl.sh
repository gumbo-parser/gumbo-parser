#!/bin/sh
# Build the AFL++ target with the build system and fuzz it in parallel;
# exit 2 on first crash. AFL_DUR=seconds (default 3600)
# AFL_INSTANCES=n (default 12, capped by nproc)
set -eu
cd "$(dirname "$0")/.."
DUR=${AFL_DUR:-3600}
INST=${AFL_INSTANCES:-12}
NP=$(nproc 2>/dev/null || getconf _NPROCESSORS_ONLN 2>/dev/null || echo 1)
[ "$INST" -gt "$NP" ] && INST=$NP
BIN=build-afl/gumbo_afl
OUT=${AFL_OUT:-build-afl/out}
SEEDS=build-afl/seeds
case "$OUT" in ""|/|.) echo "bad AFL_OUT: $OUT" >&2; exit 1;; esac
MESON=${MESON:-meson}
command -v "$MESON" >/dev/null 2>&1 || MESON=muon
rm -rf build-afl
if [ -e "$OUT" ]; then
	echo "AFL_OUT $OUT exists; remove it first" >&2
	exit 1
fi
CC=afl-clang-fast CXX=afl-clang-fast++ "$MESON" setup -Dafl=true -Dtests=false -Dexamples=false -Dbuildtype=debugoptimized build-afl
ninja -C build-afl gumbo_afl
ulimit -c 0 || true
export ASAN_OPTIONS="abort_on_error=1:halt_on_error=1:symbolize=0:detect_stack_use_after_return=1:detect_leaks=0:max_malloc_fill_size=$((1 << 30))"
export UBSAN_OPTIONS="halt_on_error=1:abort_on_error=1"
export AFL_SKIP_CPUFREQ=1 AFL_I_DONT_CARE_ABOUT_MISSING_CRASHES=1 AFL_NO_UI=1
mkdir -p "$SEEDS"
cp fuzz/afl_seeds/* fuzz/corpus/*.html "$SEEDS"/
PIDS=""
trap 'kill $PIDS 2>/dev/null || true; exit 130' INT TERM
afl-fuzz -V "$DUR" -o "$OUT" -x fuzz/html.dict -t 2000+ -m none -G 262144 \
	-M main -i "$SEEDS" -- "$BIN" &
PIDS=$!
sleep 3
i=1
while [ "$i" -lt "$INST" ]; do
	afl-fuzz -V "$DUR" -o "$OUT" -x fuzz/html.dict -t 2000+ -m none -G 262144 \
		-S "w$i" -i "$SEEDS" -- "$BIN" &
	PIDS="$PIDS $!"
	i=$((i + 1))
done
echo "fuzzing ${INST} instances for ${DUR}s, pids: $PIDS" >&2
START=$(date +%s)
while :; do
	alive=0
	for p in $PIDS; do
		if kill -0 "$p" 2>/dev/null; then alive=1; fi
	done
	[ "$alive" -eq 1 ] || break
	for d in "$OUT"/*/crashes; do
		[ -d "$d" ] || continue
		c=$(find "$d" -maxdepth 1 -name 'id:*' | head -1)
		if [ -n "$c" ]; then
			echo "CRASH: $c" >&2
			kill $PIDS 2>/dev/null || true
			wait 2>/dev/null || true
			exit 2
		fi
	done
	sleep 5
done
status=0
for p in $PIDS; do wait "$p" || status=1; done
ELAPSED=$(( $(date +%s) - START ))
total=0
hangs=0
n=0
for s in "$OUT"/*/fuzzer_stats; do
	[ -f "$s" ] || continue
	n=$((n + 1))
	v=$(sed -n 's/^saved_crashes *: //p' "$s")
	[ -n "$v" ] && total=$((total + v))
	v=$(sed -n 's/^saved_hangs *: //p' "$s")
	[ -n "$v" ] && hangs=$((hangs + v))
done
echo "done: saved_crashes=$total saved_hangs=$hangs instances=$n/$INST" >&2
for s in "$OUT"/*/fuzzer_stats; do
	[ -f "$s" ] || continue
	echo "== $s" >&2
	grep -E '^(execs_done|execs_per_sec|saved_crashes|saved_hangs|corpus_count|edges_found|total_time)' "$s" >&2 || true
done
echo "elapsed=${ELAPSED}s crashes=$total hangs=$hangs" >&2
[ "$status" -eq 0 ] && [ "$n" -eq "$INST" ] || exit 2
[ "$total" -eq 0 ] && [ "$hangs" -eq 0 ] || exit 2
MARGIN=$((DUR - 30))
[ "$MARGIN" -lt 0 ] && MARGIN=0
[ "$ELAPSED" -ge "$MARGIN" ]
