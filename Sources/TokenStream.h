#pragma once
#include <stddef.h>
int hx_read_counts(const char *path, int compressed, const char *needle,
                    void (^ __attribute__((noescape)) visit)(const void *line, size_t count));
