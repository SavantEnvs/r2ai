#!/usr/bin/env bash
#
# mayhem/build.sh — builds r2ai (the radare2 plugin sources) with sanitizers + SanCov, the fuzz harnesses
# (+ standalone reproducers), and the project's own test fixtures with normal flags.
# radare2 itself is an uninstrumented static dependency under /opt/toolchains/deps (Dockerfile).
set -euo pipefail
[ -n "${SOURCE_DATE_EPOCH:-}" ] || unset SOURCE_DATE_EPOCH
: "${SANITIZER_FLAGS=-fsanitize=address,undefined -fno-sanitize-recover=all -fno-omit-frame-pointer}"
: "${DEBUG_FLAGS:=-g -gdwarf-3}"
: "${CC:=clang}" ; : "${CXX:=clang++}" ; : "${LIB_FUZZING_ENGINE:=-fsanitize=fuzzer}"
: "${MAYHEM_JOBS:=$(nproc)}"
: "${COVERAGE_FLAGS=}"
: "${SRC:=/mayhem}"
: "${STANDALONE_FUZZ_MAIN:=/opt/mayhem/StandaloneFuzzTargetMain.c}"
export SANITIZER_FLAGS DEBUG_FLAGS CC CXX LIB_FUZZING_ENGINE MAYHEM_JOBS COVERAGE_FLAGS

cd "$SRC"
R2=/opt/toolchains/deps/radare2-6.2.6
export PKG_CONFIG_PATH="$R2/lib/x86_64-linux-gnu/pkgconfig"
R2_CFLAGS=$(pkg-config --cflags r_core)
R2_LIBS=$(pkg-config --static --libs r_core)
# r2ai.c exports the plugin as `radare_plugin`, which libr_lang (static qjs plugin) also defines: rename it
DEFS="-DUSE_R2_CURL=1 -DUSE_LIBCURL=0 -Dradare_plugin=r2ai_radare_plugin"
# the Makefile's object list, without http.o (the network layer is mocked, as upstream's own tests do)
OBJS="r2ai acp apikeys async claw data llm auto json vdb tools messages anthropic gemini vertex openai markdown query rawtools wizard"
EXTRA_OBJS=""
B="$SRC/mayhem/build"
mkdir -p "$B/fuzz" "$B/test"

compile() { # <outdir> <flags...> -- compiles every project object (plus http for tests) into <outdir>
  local out="$1"; shift
  for o in $OBJS $EXTRA_OBJS; do
    echo "$CC $* $DEFS $R2_CFLAGS -I$SRC/src -c $SRC/src/$o.c -o $out/$o.o"
  done | xargs -P "$MAYHEM_JOBS" -I{} sh -c '{}'
}

# 1) the project, sanitized + SanCov + DWARF 3
compile "$B/fuzz" -O1 $SANITIZER_FLAGS $DEBUG_FLAGS -fsanitize=fuzzer-no-link -Wno-everything
rm -f "$B/libr2ai_fuzz.a"
ar rcs "$B/libr2ai_fuzz.a" $(for o in $OBJS; do echo "$B/fuzz/$o.o"; done)

# 2) leak detection off + the network mock
$CXX $SANITIZER_FLAGS $DEBUG_FLAGS -c "$SRC/mayhem/lsan_off.cc" -o "$B/lsan_off.o"
$CC $SANITIZER_FLAGS $DEBUG_FLAGS -fsanitize=fuzzer-no-link -O1 -Wno-everything $DEFS $R2_CFLAGS -I"$SRC/src" \
  -c "$SRC/mayhem/harnesses/net_stub.c" -o "$B/net_stub.o"
$CC $SANITIZER_FLAGS $DEBUG_FLAGS -c "$STANDALONE_FUZZ_MAIN" -o "$B/standalone_main.o"

# 3) harnesses, each as fuzzer and standalone reproducer
build_harness() { # <name> <source> [extra cflags]
  local name="$1" srcf="$2"; shift 2
  local cflags="-O1 $SANITIZER_FLAGS $DEBUG_FLAGS -fsanitize=fuzzer-no-link -Wno-everything $DEFS $R2_CFLAGS -I$SRC/src $*"
  $CC $cflags -c "$srcf" -o "$B/$name.o"
  $CC $SANITIZER_FLAGS $DEBUG_FLAGS $LIB_FUZZING_ENGINE "$B/$name.o" "$B/net_stub.o" "$B/lsan_off.o" \
    "$B/libr2ai_fuzz.a" $R2_LIBS -o "$SRC/$name"
  $CC $SANITIZER_FLAGS $DEBUG_FLAGS "$B/standalone_main.o" "$B/$name.o" "$B/net_stub.o" "$B/lsan_off.o" \
    "$B/libr2ai_fuzz.a" $R2_LIBS -o "$SRC/$name-standalone"
}
H="$SRC/mayhem/harnesses"
build_harness fuzz_anthropic "$H/fuzz_anthropic.c"
build_harness fuzz_gemini "$H/fuzz_gemini.c"
build_harness fuzz_msgs "$H/fuzz_msgs.c"
build_harness fuzz_tools "$H/fuzz_tools.c"
build_harness fuzz_markdown "$H/fuzz_markdown.c"
build_harness fuzz_prompt "$H/fuzz_prompt.c"
build_harness fuzz_rawtools "$H/fuzz_rawtools.c"
build_harness fuzz_openai "$H/fuzz_openai.c"
build_harness fuzz_ollama "$H/fuzz_openai.c" -DOLLAMA

# 4) upstream's own tests (test/tool-roundtrip.c, test/vdb.c), normal flags, no sanitizers
EXTRA_OBJS=http compile "$B/test" -O2 -UNDEBUG $COVERAGE_FLAGS -Wno-everything
for t in tool-roundtrip vdb; do
  # test/tool-roundtrip.c replaces r_file_home/r2ai_post/r2ai_http_get itself (it interposes them on
  # shared libr); with static libr the replaced r_file_home needs --allow-multiple-definition.
  $CC -O2 -UNDEBUG $COVERAGE_FLAGS -Wno-everything $DEFS $R2_CFLAGS -I"$SRC/src" "$SRC/test/$t.c" \
    $(for o in $OBJS $( [ "$t" = vdb ] && echo http ); do echo "$B/test/$o.o"; done) \
    $R2_LIBS -Wl,--allow-multiple-definition -o "$B/test/$t"
done

# 5) the real r2ai binary and plugin library (normal flags, shared libr) for upstream's test/acp.py and
# test/local.py, which `make test` runs against them (src/Makefile test-acp, test-local). The plugin keeps its
# own `radare_plugin` symbol here: r2 dlopens it, no static libr_lang to clash with.
R2S=/opt/toolchains/deps/radare2-git7d535e4-shared
SAVE_DEFS="$DEFS"; SAVE_CF="$R2_CFLAGS"
export PKG_CONFIG_PATH="$R2S/lib/x86_64-linux-gnu/pkgconfig"
R2_CFLAGS=$(pkg-config --cflags r_core)
R2S_LIBS=$(pkg-config --libs r_core)
DEFS="-DUSE_R2_CURL=1 -DUSE_LIBCURL=0"
mkdir -p "$B/bin"
EXTRA_OBJS=http compile "$B/bin" -O2 -fPIC -UNDEBUG -Wno-everything
BO=$(for o in $OBJS http; do echo "$B/bin/$o.o"; done)
RP="-Wl,-rpath,$R2S/lib/x86_64-linux-gnu"
$CC -fPIC -shared -o "$B/bin/r2ai.so" $BO $R2S_LIBS $RP -lm
$CC -pie -o "$B/bin/r2ai" $BO "$SRC/src/main.c" -I"$SRC/src" $DEFS $R2_CFLAGS -fPIC -Wno-everything $R2S_LIBS $RP -lm
DEFS="$SAVE_DEFS"; R2_CFLAGS="$SAVE_CF"
