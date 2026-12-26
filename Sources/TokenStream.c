#include "TokenStream.h"
#include <zstd.h>
#include <string.h>
#include <stdlib.h>
#include <unistd.h>
#include <fcntl.h>
#include <errno.h>
#include <sys/stat.h>

// Stream plain and Zstandard rollouts without expanding an archive onto disk.
// Only candidate lines are passed to the typed decoders. Skip oversized tool payloads.
int hx_read_counts(const char *path, int compressed, const char *needle,
                   void (^ __attribute__((noescape)) visit)(const void *, size_t)) {
    const size_t chunk = 256 * 1024, limit = 32 * 1024 * 1024;
    int fd = open(path, O_RDONLY | O_NOFOLLOW | O_CLOEXEC | O_NONBLOCK);
    if (fd < 0) return errno;
    struct stat s;
    if (fstat(fd, &s) || !S_ISREG(s.st_mode)) { close(fd); return EINVAL; }
    ZSTD_DStream *stream = compressed ? ZSTD_createDStream() : NULL;
    char *src = malloc(chunk), *out = malloc(chunk), *line = NULL;
    size_t len = 0, cap = 0, n = strlen(needle), pending = 0;
    int drop = 0, result = 0;
    if (!src || !out || (compressed && (!stream || ZSTD_isError(ZSTD_initDStream(stream))))) {
        result = ENOMEM; goto done;
    }
    for (;;) {
        ssize_t r = read(fd, src, chunk);
        if (r < 0 && errno == EINTR) continue;
        if (r < 0) { result = errno; break; }
        if (r == 0) { if (pending) result = EIO; break; }
        ZSTD_inBuffer in = {src, (size_t)r, 0};
        size_t filled = 0;
        do {
            ZSTD_outBuffer decoded = {out, chunk, 0};
            const char *p = src;
            if (compressed) {
                pending = ZSTD_decompressStream(stream, &decoded, &in);
                if (ZSTD_isError(pending)) { result = EIO; goto done; }
                p = out; filled = decoded.pos;
            } else { in.pos = in.size; filled = in.size; }
            const char *end = p + filled;
            while (p < end) {
                const char *nl = memchr(p, '\n', end - p);
                size_t part = (nl ? nl : end) - p;
                if (len + part > limit) drop = 1;
                if (!drop && !len && nl) {
                    if (part >= n && memmem(p, part, needle, n)) visit(p, part);
                } else if (!drop) {
                    if (len + part > cap) {
                        cap = (len + part) * 2;
                        if (cap > limit) cap = limit;
                        char *grown = realloc(line, cap);
                        if (!grown) { result = ENOMEM; goto done; }
                        line = grown;
                    }
                    if (part) memcpy(line + len, p, part);
                    len += part;
                    if (nl && len >= n && memmem(line, len, needle, n)) visit(line, len);
                }
                if (nl) { len = 0; drop = 0; p = nl + 1; } else break;
            }
        } while (in.pos < in.size || (compressed && pending && filled == chunk));
    }
    if (!result && !drop && len >= n && memmem(line, len, needle, n)) visit(line, len);
done:
    ZSTD_freeDStream(stream); free(src); free(out); free(line); close(fd);
    return result;
}
