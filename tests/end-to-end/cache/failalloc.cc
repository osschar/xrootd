// A preload library for cache/ram.bats: the first FAILALLOC_COUNT calls of
// posix_memalign() for FAILALLOC_SIZE bytes fail with ENOMEM, as when the
// memory runs out. The cache allocates its blocks with posix_memalign(); the
// buffers of the server are at most 2 MiB, thus a larger block size matches
// only the blocks.

#include <dlfcn.h>
#include <errno.h>
#include <stdlib.h>

#include <atomic>

namespace {

long long from_env(const char *name)
{
    const char *value = getenv(name);
    return value ? atoll(value) : 0;
}

bool fail(size_t size)
{
    static const long long fail_size = from_env("FAILALLOC_SIZE");
    static std::atomic<long long> left{from_env("FAILALLOC_COUNT")};

    return fail_size > 0 && size == static_cast<size_t>(fail_size) && left.fetch_sub(1) > 0;
}

} // namespace

extern "C" int posix_memalign(void **memptr, size_t alignment, size_t size)
{
    static auto real = reinterpret_cast<int (*)(void **, size_t, size_t)>(
        dlsym(RTLD_NEXT, "posix_memalign"));
    if (fail(size))
        return ENOMEM;
    return real(memptr, alignment, size);
}
