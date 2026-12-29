#!/usr/bin/env sh
set -eu
cd "$(dirname "$0")/.."
task_binary=$(mktemp /tmp/tandy-clock-test.XXXXXX)
trap 'rm -f "$task_binary"' EXIT
cc -std=c99 -Wall -Wextra -Werror -pedantic clock/tests/core.c -lm -o "$task_binary"
"$task_binary"
