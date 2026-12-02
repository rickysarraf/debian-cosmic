#!/bin/bash
# Dry-run the lines of `just install` before the image compiles anything.
# just --dry-run prints that plan on stderr and does not run it. A line such
# as `cd xdg-desktop-portal-cosmic && just debug=0` is only checked when that
# just is invoked again with --dry-run: an unknown override then fails at
# startup. {{make}} is left as `which make` in the plan, so that form is
# recognized here. Recipe bodies are not executed.
set -euo pipefail

if [[ $# -ne 2 ]]; then
    echo "usage: preflight-just ROOTDIR PREFIX" >&2
    exit 2
fi

rootdir=$1
prefix=$2

if [[ ! -f justfile && ! -f Justfile ]]; then
    echo "preflight: no justfile in $PWD" >&2
    exit 1
fi

set +e
plan=$(just --dry-run install "$rootdir" "$prefix" 2>&1)
status=$?
set -e
if [[ $status -ne 0 ]]; then
    printf 'preflight: just --dry-run install %s %s failed\n%s\n' \
        "$rootdir" "$prefix" "$plan" >&2
    exit "$status"
fi

checked=0
while IFS= read -r line || [[ -n $line ]]; do
    trimmed=${line#"${line%%[![:space:]]*}"}
    [[ -z $trimmed ]] && continue

    dir=.
    rest=$trimmed
    kind=
    bin_path=
    args=()
    if [[ $trimmed =~ ^cd[[:space:]]+([^[:space:]]+)[[:space:]]+\&\&[[:space:]]+(.+)$ ]]; then
        dir=${BASH_REMATCH[1]}
        rest=${BASH_REMATCH[2]}
    fi

    if [[ $trimmed =~ ^mkdir[[:space:]]+-p[[:space:]]+([^[:space:]]+)$ && $dir == . ]]; then
        mkdir -p -- "${BASH_REMATCH[1]}"
        printf 'preflight: ok: %s\n' "$trimmed"
        checked=$((checked + 1))
        continue
    fi

    if [[ $rest =~ ^\`which[[:space:]]+make\`[[:space:]]+(.+)$ ]]; then
        kind=make
        read -r -a args <<< "${BASH_REMATCH[1]}"
    else
        if [[ $rest =~ ^([^[:space:]]+)[[:space:]]+(.*)$ ]]; then
            bin=${BASH_REMATCH[1]}
            argstr=${BASH_REMATCH[2]}
        else
            bin=$rest
            argstr=
        fi
        base=$(basename "$bin")
        if [[ -n $argstr ]]; then
            read -r -a args <<< "$argstr"
        else
            args=()
        fi
        if [[ $base == just ]]; then
            kind=just
            bin_path=$bin
        elif [[ $base == make ]]; then
            kind=make
            bin_path=$bin
        fi
    fi

    if [[ -z $kind ]]; then
        printf 'preflight: refusing an unrecognized line from just install:\n%s\n' \
            "$trimmed" >&2
        exit 1
    fi

    set +e
    if [[ $kind == just ]]; then
        if [[ $dir == . ]]; then
            out=$("$bin_path" --dry-run "${args[@]}" 2>&1)
        else
            out=$(cd "$dir" && "$bin_path" --dry-run "${args[@]}" 2>&1)
        fi
    else
        if [[ $kind == make && -z ${bin_path:-} ]]; then
            out=$(make -n "${args[@]}" 2>&1)
        elif [[ $dir == . ]]; then
            out=$("$bin_path" -n "${args[@]}" 2>&1)
        else
            out=$(cd "$dir" && "$bin_path" -n "${args[@]}" 2>&1)
        fi
    fi
    status=$?
    set -e
    if [[ $status -ne 0 ]]; then
        printf 'preflight: failed: %s\n%s\n' "$trimmed" "$out" >&2
        exit "$status"
    fi
    printf 'preflight: ok: %s\n' "$trimmed"
    checked=$((checked + 1))
    unset bin_path
done <<< "$plan"

if [[ $checked -lt 1 ]]; then
    echo "preflight: just install produced no lines" >&2
    exit 1
fi
printf 'preflight: %s checks passed\n' "$checked"
