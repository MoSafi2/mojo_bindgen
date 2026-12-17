#!/usr/bin/env bash
# Mojo suites own the assertions. Bash handles compilation and external processes.
set -euo pipefail
cd "$(dirname "$0")/.."
root=$PWD
native=$root/.pixi/envs/default
stable=$root/.pixi/envs/stable-tests
inventory=tests/mojo/fixtures/inventory.json
suite=all opt=all list=false jobs=2
sources=()
die() { echo "$*" >&2; exit 1; }
while (( $# )); do
    case $1 in
        --suite) suite=$2; shift ;;
        --optimization) opt=$2; shift ;;
        --jobs) jobs=$2; shift ;;
        --list) list=true ;;
        tests/mojo/*) sources+=("$1") ;;
        *) die "Unknown argument: $1" ;;
    esac
    shift
done
[[ $jobs =~ ^[1-9][0-9]*$ ]] || die 'Expected positive --jobs'
case $opt in
    all) levels=(0 3) ;;
    0|3) levels=("$opt") ;;
    *) die 'Use --optimization 0, 3 or all' ;;
esac
if (( ! ${#sources[@]} )); then
    case $suite in
        all|unit)
            mapfile -t sources < <(find tests/mojo/unit -name 'test_*.mojo' | sort)
            if [[ $suite == all ]]; then
                sources+=(tests/mojo/suites/test_*.mojo)
                while read -r path; do
                    [[ -f $path ]] || die "Missing inventory source: $path"
                done < <(jq -r '.[].native_source' "$inventory" | sort -u)
            fi ;;
        acceptance) sources=(tests/mojo/suites/test_{backend,frontend,fixtures,vectors}.mojo) ;;
        compile-fail) sources=(tests/mojo/suites/test_compiler.mojo) ;;
        examples|runtime) sources=("tests/mojo/suites/test_$suite.mojo") ;;
        *) die "Unknown suite: $suite" ;;
    esac
fi
(( ${#sources[@]} )) || die 'No tests selected'
mkdir -p mojo/build
run=$(mktemp -d "$root/mojo/build/tests.XXXXXXXX")
echo "Test logs: $run"
export BINDGEN_TEST_ROOT=$root
flags=(--target-cpu x86-64-v3 --num-threads 1)
sdk_env() {
    export CONDA_PREFIX=$1 MODULAR_HOME=$1/share/max LD_LIBRARY_PATH=$1/lib PATH=$1/bin:$PATH
    export MODULAR_CACHE_DIR="$root/mojo/build/compiler-cache/${1##*/}"
    unset MOJO_BINDGEN_LIBRARY_PATH MOJO_BINDGEN_MODERNFFI_LIBRARY_PATH MOJO_BINDGEN_CLANG_LIBRARY_PATH
    if [[ $1 == "$native" ]]; then export MOJO_BINDGEN_CLANG_LIBRARY_PATH=$1/lib/libclang.so; fi
}
sdk_env "$native"

run_step() (
    local step=$1 role cwd rc=0 file
    role=$(jq -r .role <<<"$step")
    cwd=$(jq -r --arg root "$root" '.cwd // $root' <<<"$step")
    mapfile -d '' -t args < <(jq --raw-output0 '.args[]' <<<"$step")
    case $role in
        native-cli) cmd=("$cli" "${args[@]}") ;;
        native-compile) cmd=(mojo "${args[@]}" "-O$opt" "${flags[@]}") ;;
        cc) cmd=(cc "${args[@]}") ;;
        stable) sdk_env "$stable"; cmd=("$stable/bin/mojo" "${args[@]}" "${flags[@]}") ;;
        program) sdk_env "$stable"; cmd=("${args[@]}") ;;
        *) die "Unexpected role: $role" ;;
    esac
    while IFS= read -r -d '' pair; do export "$pair"; done < <(
        jq --raw-output0 '.env | to_entries[] | .key + "=" + .value' <<<"$step"
    )
    export LD_LIBRARY_PATH="$case_dir:$CONDA_PREFIX/lib:$LD_LIBRARY_PATH"
    cd "$cwd"
    timeout 300 "${cmd[@]}" >"$case_dir/out" 2>"$case_dir/err" || rc=$?
    if (( rc >= 124 && rc <= 127 )) || { (( rc > 128 )) && [[ $role != program ]]; }; then
        cat "$case_dir/err" >&2
        die "Process failed ($rc): ${cmd[*]}"
    fi
    while IFS= read -r file; do
        [[ $(realpath -m "$case_dir/$file") == "$case_dir/"* ]] || die "Unsafe output: $file"
        cp "$case_dir/out" "$case_dir/$file"
    done < <(jq -r '.stdout_files[]?' <<<"$step")
    jq -cn --argjson returncode "$rc" --rawfile stdout "$case_dir/out" --rawfile stderr "$case_dir/err" \
        '{ $returncode, $stdout, $stderr }' >>"$case_dir/results"
)

prepare() (
    local rel=$1 leaf=${1##*/} file step
    local fixture="tests/mojo/fixtures/acceptance/$rel" case_dir="$work/${leaf%%.*}"
    export TMPDIR="$case_dir/tmp"
    mkdir -p "$TMPDIR"
    gzip -cdf "$fixture" >"$case_dir/fixture.json"
    jq -e '.files | type == "object"' "$case_dir/fixture.json" >/dev/null
    while IFS= read -r file; do
        [[ $(realpath -m "$case_dir/$file") == "$case_dir/"* ]] || die "Unsafe fixture: $file"
        mkdir -p "$(dirname "$case_dir/$file")"
        jq -j --arg name "$file" --arg root "$root" --arg work "$case_dir" \
            '.files[$name] | split("@ROOT@") | join($root) | split("@WORK@") | join($work)' \
            "$case_dir/fixture.json" >"$case_dir/$file"
    done < <(jq -r '.files | keys[]' "$case_dir/fixture.json")
    timeout 300 "$work/test" --prepare "$rel"
    : >"$case_dir/results"
    jq -c '.[]' "$case_dir/plan.json" >"$case_dir/steps"
    while read -r step; do run_step "$step"; done <"$case_dir/steps"
    jq -s . "$case_dir/results" >"$case_dir/processes.json"
)

run_suite() (
    local src=$1 work="$run/O$opt/${1%.mojo}" rel
    mkdir -p "$work/tmp"
    export BINDGEN_TEST_OPT=$opt BINDGEN_TEST_WORK=$work TMPDIR=$work/tmp
    includes=(-I "$root/mojo" -I "$root/tests/mojo/support")
    if [[ $src == tests/mojo/suites/* ]]; then includes+=(-I "$root/tests/mojo"); fi
    echo "Build $src O$opt"
    timeout 900 mojo build --Werror "-O$opt" "${flags[@]}" -D ASSERT=all "${includes[@]}" "$src" -o "$work/test"
    jq -r --arg src "$src" '.[] | select(.native_source==$src or .original_native_source==$src)
        | [.native_test,.fixture] | @tsv' "$inventory" >"$work/cases"
    args=()
    if $list; then args=(--skip-all); else
        while IFS=$'\t' read -r name rel; do prepare "$rel"; done <"$work/cases"
    fi
    timeout 600 "$work/test" "${args[@]}" >"$work/report" 2>&1 || { cat "$work/report"; exit 1; }
    awk 'tolower($1) ~ /^(pass|skip|fail)$/ {print $NF}' "$work/report" | sort >"$work/names"
    [[ -s $work/names ]] || { cat "$work/report"; die "Empty suite: $src"; }
    if [[ -s $work/cases ]]; then
        cut -f1 "$work/cases" | sort | diff -u - "$work/names"
    fi
    if $list; then cat "$work/names"; else
        grep -E '^Summary .* [1-9][0-9]* tests run: [1-9][0-9]* passed , 0 failed , 0 skipped' "$work/report" ||
            { cat "$work/report"; exit 1; }
    fi
    echo "PASS $src O$opt"
)

failed=0
for opt in "${levels[@]}"; do
    cli="$run/O$opt/mojo-bindgen"
    mkdir -p "$run/O$opt/tmp"
    export TMPDIR="$run/O$opt/tmp"
    if ! $list && [[ " ${sources[*]}" == *" tests/mojo/suites/"* ]]; then
        mojo build --Werror "-O$opt" "${flags[@]}" -I mojo mojo/main.mojo -o "$cli"
    fi
    active=0
    for src in "${sources[@]}"; do
        run_suite "$src" &
        (( ++active ))
        if (( active >= jobs )); then wait -n || failed=1; active=$((active-1)); fi
    done
    while (( active )); do wait -n || failed=1; active=$((active-1)); done
done
exit "$failed"
