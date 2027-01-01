#!/bin/bash
# Copyright 2026 Anthropic PBC
# SPDX-License-Identifier: Apache-2.0

# Heap exhaustion and stack overflow each write their own line to standard error, naming only
# their own limit, and still die by SIGTRAP (status 133). A program that finishes writes neither.
# The arguments are the heap, stack and finishing programs, each at the default level and then
# from the baseline generator.
set -u

fail() {
    echo "overflow_messages: $1" >&2
    exit 1
}

# check_heap PROGRAM
check_heap() {
    local status
    (ulimit -v 1000000; timeout 30 "$1" >out 2>err) && status=0 || status=$?
    [[ $status == 133 ]] || fail "$1 under ulimit -v exited with $status, not 133"
    [[ ! -s out ]] || fail "$1 wrote to standard output: $(cat out)"
    grep -q 'out of memory: heap exhausted' err ||
        fail "$1 did not name the heap on standard error: $(cat err)"
    grep -q 'ulimit -v' err || fail "$1 did not say how to raise the limit: $(cat err)"
    ! grep -qi 'stack' err || fail "$1 also named the stack: $(cat err)"
}

# check_stack PROGRAM
check_stack() {
    local status
    (ulimit -s 512; timeout 30 "$1" >out 2>err) && status=0 || status=$?
    [[ $status == 133 ]] || fail "$1 under ulimit -s exited with $status, not 133"
    [[ ! -s out ]] || fail "$1 wrote to standard output: $(cat out)"
    grep -q 'stack overflow: stack limit reached' err ||
        fail "$1 did not name the stack on standard error: $(cat err)"
    grep -q 'ulimit -s' err || fail "$1 did not say how to raise the limit: $(cat err)"
    ! grep -qi 'heap\|out of memory' err || fail "$1 also named the heap: $(cat err)"
}

# check_finishes PROGRAM
check_finishes() {
    local status
    (ulimit -s 8192; timeout 30 "$1" >out 2>err) && status=0 || status=$?
    [[ $status == 0 ]] || fail "$1 exited with $status, not 0"
    [[ ! -s out && ! -s err ]] || fail "$1 wrote output: $(cat out err)"
}

cd "$TEST_TMPDIR" || exit 1
check_heap "$1"
check_heap "$2"
check_stack "$3"
check_stack "$4"
check_finishes "$5"
