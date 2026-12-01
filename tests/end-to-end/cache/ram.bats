#!/usr/bin/env bash

# Reads after allocations of blocks failed. The cache counts the memory of a
# block before it allocates it, and must give the count back when the
# allocation fails. The preload library failalloc fails the first 42
# allocations of a block of 24 MiB. A read of 4 KiB from each of the 42 blocks
# of the file A takes them, and the cache reads these ranges directly from the
# origin. 42 blocks of 24 MiB are 1008 MiB: one more block would not fit into
# the 1 GiB of the cache, if it had kept the count of the failed blocks. A read
# from the file B, of one block, follows. The tests share this state.

load cache.bash

readonly BLOCK_SIZE=$((24 * 1024 * 1024))
readonly N_FAILED=42

setup_file() {
    [[ "$(uname)" == Linux ]] || skip "the preload library failalloc works only on Linux"
    require_commands xrdpfc_print xrdpfc-read
    start_server origin
    export ORIGIN="localhost:$ORIGIN_PORT"
    start_collector gstream
    export FAILALLOC_SIZE=$BLOCK_SIZE FAILALLOC_COUNT=$N_FAILED
    SETUP_PRELOAD=$FAILALLOC start_server cache cache gstream.cfg ram.cfg

    # A sparse file, the reads take only one page of each block
    local ranges=() i
    truncate -s $((N_FAILED * BLOCK_SIZE)) "$ORIGIN_DATA/a.dat"
    for (( i = 0; i < N_FAILED; i++ )); do
        ranges+=("$((i * BLOCK_SIZE)):4096")
    done
    xrdpfc-read read "$CACHE_URL//a.dat" "$BATS_FILE_TMPDIR/a.out" "${ranges[@]}"
    wait_for_close a.dat 1

    make_origin_file b.dat $((BLOCK_SIZE / BLOCK))
    xrdpfc-read read "$CACHE_URL//b.dat" "$BATS_FILE_TMPDIR/b.out" 0:4096
    # The cache closes the file after it wrote the block: it checks 10 s after
    # the close, then 20 s later
    wait_for 60 _close_record b.dat 1 || true
}

teardown_file() {
    stop_servers
}

setup() {
    cd "$BATS_TEST_TMPDIR"
}

@test "the reads for which the allocation of the block fails bypass the cache" {
    run -0 close_field a.dat 1 b_bypass
    assert_output $((N_FAILED * 4096))
}

@test "a read after failed allocations of blocks does not bypass the cache" {
    run -0 close_field b.dat 1 b_bypass
    assert_output 0
}
