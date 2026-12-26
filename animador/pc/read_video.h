#pragma once
#include <stdio.h>
typedef struct { int start, span, fps, frames, points; } ReadJob; /* ms, ms, por segundo, máximo, máximo */
/* `in`: caminho em wchar_t no Windows, char nos outros */
int read_video(const void *in, FILE *out, ReadJob j);
