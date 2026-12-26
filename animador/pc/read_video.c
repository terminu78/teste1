/* Leitor de vídeo da versão para computador (MP4, WebM...).
 * Uso: animador_video read <vídeo> <saída> <início ms> <duração ms> <fps> <máx. de quadros> <máx. de pontos somados>
 * No Windows quem decodifica é o próprio sistema (Media Foundation), carregado só da
 * pasta do sistema. Grava "AVF1", largura, altura, quadros, fps*1000 e tem_mais (32 bits) e os
 * quadros RGBA crus. Saída: como em video.c, e 7 = o sistema não abre esse formato */
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <wchar.h>
#include "read_video.h"

#ifndef _WIN32
int read_video(const void *in, FILE *out, ReadJob j) { (void)in; (void)out; (void)j; return 7; }
#else
#define COBJMACROS
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <initguid.h>
#include <mfapi.h>
#include <mfidl.h>
#include <mfreadwrite.h>
#include <propvarutil.h>

enum { NO_WRITE = 4, TOO_BIG, BROKEN, NO_FORMAT };
#define MAX_SIDE 8192
#define SYSTEM_ONLY 0x800 /* LOAD_LIBRARY_SEARCH_SYSTEM32 */

typedef HRESULT(WINAPI *Startup)(ULONG, DWORD);
typedef HRESULT(WINAPI *MakeAttr)(IMFAttributes **, UINT32);
typedef HRESULT(WINAPI *MakeType)(IMFMediaType **);
typedef HRESULT(WINAPI *MakeReader)(LPCWSTR, IMFAttributes *, IMFSourceReader **);

typedef struct { int w, h, stride, turn, x, y, cw, ch; } Shape;

/* Medidas do quadro que o leitor entrega; mudam no meio de alguns vídeos. */
static int shape_of(IMFSourceReader *r, Shape *s) {
	IMFMediaType *t = NULL;
	UINT64 size = 0;
	UINT32 v = 0;
	MFVideoArea a;
	if (FAILED(IMFSourceReader_GetCurrentMediaType(r, (DWORD)MF_SOURCE_READER_FIRST_VIDEO_STREAM, &t))) return 0;
	int ok = SUCCEEDED(IMFMediaType_GetUINT64(t, &MF_MT_FRAME_SIZE, &size));
	s->w = (int)(size >> 32);
	s->h = (int)(size & 0xffffffff);
	/* sem a informação, imagem RGB no Windows vem de baixo para cima */
	if (FAILED(IMFMediaType_GetUINT32(t, &MF_MT_DEFAULT_STRIDE, &v))) v = (UINT32)-1;
	s->stride = (int)v < 0 ? -1 : 1;
	s->turn = SUCCEEDED(IMFMediaType_GetUINT32(t, &MF_MT_VIDEO_ROTATION, &v)) ? (int)(v / 90 % 4) : 0;
	s->x = s->y = 0;
	s->cw = s->w;
	s->ch = s->h;
	if (SUCCEEDED(IMFMediaType_GetBlob(t, &MF_MT_MINIMUM_DISPLAY_APERTURE, (UINT8 *)&a, sizeof a, NULL)) &&
			a.OffsetX.value >= 0 && a.OffsetY.value >= 0 && a.Area.cx > 0 && a.Area.cy > 0 &&
			a.OffsetX.value + a.Area.cx <= s->w && a.OffsetY.value + a.Area.cy <= s->h) {
		s->x = a.OffsetX.value; s->y = a.OffsetY.value; s->cw = a.Area.cx; s->ch = a.Area.cy;
	}
	IMFMediaType_Release(t);
	return ok && s->w > 0 && s->h > 0 && s->w <= MAX_SIDE && s->h <= MAX_SIDE;
}

/* Reduz pela média, gira e troca BGRX por RGBA. */
static void scale(const uint8_t *top, int pitch, const Shape *s, uint8_t *o, int w, int h) {
	int rw = s->turn & 1 ? h : w, rh = s->turn & 1 ? w : h; /* medidas antes do giro */
	for (int y = 0; y < rh; y++) {
		int y0 = (int)((int64_t)y * s->ch / rh), y1 = (int)((int64_t)(y + 1) * s->ch / rh);
		if (y1 <= y0) y1 = y0 + 1;
		for (int x = 0; x < rw; x++) {
			int x0 = (int)((int64_t)x * s->cw / rw), x1 = (int)((int64_t)(x + 1) * s->cw / rw);
			uint32_t c[3] = { 0, 0, 0 }, n = 0;
			if (x1 <= x0) x1 = x0 + 1;
			for (int b = y0; b < y1; b++) {
				const uint8_t *q = top + (ptrdiff_t)pitch * (b + s->y) + (ptrdiff_t)(x0 + s->x) * 4;
				for (int a = x0; a < x1; a++, q += 4, n++) { c[0] += q[2]; c[1] += q[1]; c[2] += q[0]; }
			}
			int ox = x, oy = y;
			if (s->turn == 1) { ox = w - 1 - y; oy = x; }
			else if (s->turn == 2) { ox = w - 1 - x; oy = h - 1 - y; }
			else if (s->turn == 3) { ox = y; oy = h - 1 - x; }
			uint8_t *p = o + ((size_t)oy * (size_t)w + (size_t)ox) * 4;
			for (int k = 0; k < 3; k++) p[k] = (uint8_t)((c[k] + n / 2) / n);
			p[3] = 255;
		}
	}
}

static int copy_sample(IMFSample *smp, const Shape *s, uint8_t *o, int w, int h) {
	IMFMediaBuffer *b = NULL;
	BYTE *d = NULL;
	DWORD len = 0;
	DWORD parts = 0;
	int ok = 0;
	if (SUCCEEDED(IMFSample_GetBufferCount(smp, &parts)) && parts == 1 && SUCCEEDED(IMFSample_GetBufferByIndex(smp, 0, &b))) {
		IMF2DBuffer2 *q = NULL; /* diz a direção e o tamanho certos da linha */
		if (SUCCEEDED(IMFMediaBuffer_QueryInterface(b, &IID_IMF2DBuffer2, (void **)&q))) {
			BYTE *top = NULL;
			LONG pitch = 0;
			if (SUCCEEDED(IMF2DBuffer2_Lock2DSize(q, MF2DBuffer_LockFlags_Read, &top, &pitch, &d, &len))) {
				int64_t at = top - d, last = at + (int64_t)pitch * (s->h - 1), row = (int64_t)s->w * 4;
				if (at >= 0 && last >= 0 && at + row <= len && last + row <= len && llabs(pitch) >= row) {
					scale(top, pitch, s, o, w, h);
					ok = 1;
				}
				IMF2DBuffer2_Unlock2D(q);
			}
			IMF2DBuffer2_Release(q);
		}
		IMFMediaBuffer_Release(b);
		if (ok) return 1;
	}
	if (FAILED(IMFSample_ConvertToContiguousBuffer(smp, &b))) return 0;
	if (SUCCEEDED(IMFMediaBuffer_Lock(b, &d, NULL, &len))) {
		size_t row = len / (size_t)s->h & ~(size_t)3;
		if (row >= (size_t)s->w * 4) { /* nunca lê além do que veio */
			scale(s->stride < 0 ? d + row * (size_t)(s->h - 1) : d, s->stride * (int)row, s, o, w, h);
			ok = 1;
		}
		IMFMediaBuffer_Unlock(b);
	}
	IMFMediaBuffer_Release(b);
	return ok;
}

int read_video(const void *in, FILE *out, ReadJob j) {
	const wchar_t *path = in;
	const DWORD video = (DWORD)MF_SOURCE_READER_FIRST_VIDEO_STREAM;
	HMODULE plat = LoadLibraryExW(L"mfplat.dll", NULL, SYSTEM_ONLY), rw = LoadLibraryExW(L"mfreadwrite.dll", NULL, SYSTEM_ONLY);
	if (!plat || !rw || wcsstr(path, L"://")) return NO_FORMAT;
	Startup startup = (Startup)(void *)GetProcAddress(plat, "MFStartup");
	MakeAttr make_attr = (MakeAttr)(void *)GetProcAddress(plat, "MFCreateAttributes");
	MakeType make_type = (MakeType)(void *)GetProcAddress(plat, "MFCreateMediaType");
	MakeReader make_reader = (MakeReader)(void *)GetProcAddress(rw, "MFCreateSourceReaderFromURL");
	IMFAttributes *attr = NULL;
	IMFSourceReader *r = NULL;
	IMFMediaType *want = NULL;
	Shape s;
	if (!startup || !make_attr || !make_type || !make_reader) return NO_FORMAT;
	CoInitializeEx(NULL, COINIT_MULTITHREADED);
	if (FAILED(startup(MF_VERSION, MFSTARTUP_LITE)) || FAILED(make_attr(&attr, 1))) return NO_FORMAT;
	IMFAttributes_SetUINT32(attr, &MF_SOURCE_READER_ENABLE_VIDEO_PROCESSING, TRUE); /* converte para RGB */
	if (FAILED(make_reader(path, attr, &r))) return NO_FORMAT;
	IMFSourceReader_SetStreamSelection(r, (DWORD)MF_SOURCE_READER_ALL_STREAMS, FALSE);
	if (FAILED(IMFSourceReader_SetStreamSelection(r, video, TRUE)) || FAILED(make_type(&want))) return NO_FORMAT;
	IMFMediaType_SetGUID(want, &MF_MT_MAJOR_TYPE, &MFMediaType_Video);
	IMFMediaType_SetGUID(want, &MF_MT_SUBTYPE, &MFVideoFormat_RGB32);
	if (FAILED(IMFSourceReader_SetCurrentMediaType(r, video, NULL, want)) || !shape_of(r, &s)) return NO_FORMAT;

	/* quantos quadros cabem e em que tamanho */
	PROPVARIANT pv;
	int64_t length = INT64_MAX, from = (int64_t)j.start * 10000, span = (int64_t)j.span * 10000; /* 100 ns */
	PropVariantInit(&pv);
	if (SUCCEEDED(IMFSourceReader_GetPresentationAttribute(r, (DWORD)MF_SOURCE_READER_MEDIASOURCE, &MF_PD_DURATION, &pv)) && pv.vt == VT_UI8 && pv.uhVal.QuadPart > 0 && pv.uhVal.QuadPart < INT64_MAX / 4)
		length = (int64_t)pv.uhVal.QuadPart;
	if (from >= length) from = 0;
	if (length != INT64_MAX && span > length - from) span = length - from;
	int64_t count = (span * j.fps + 9999999) / 10000000;
	int more = (length != INT64_MAX && length - from > span + 5000000) || count > j.frames;
	if (count > j.frames) count = j.frames;
	if (count < 1) count = 1;
	double k2 = (double)j.points / ((double)s.cw * s.ch * (double)count), k = 1;
	while (k * k > k2) k *= 0.995;
	int rw_ = (int)(s.cw * k), rh_ = (int)(s.ch * k), w = s.turn & 1 ? rh_ : rw_, h = s.turn & 1 ? rw_ : rh_;
	if (w < 1) w = 1;
	if (h < 1) h = 1;
	size_t n = (size_t)w * (size_t)h * 4;
	uint8_t *px = malloc(n);
	if (!px) return TOO_BIG;
	uint32_t head[5] = { (uint32_t)w, (uint32_t)h, 0, (uint32_t)j.fps * 1000, (uint32_t)more };
	if (fwrite("AVF1", 1, 4, out) != 4 || fwrite(head, 4, 5, out) != 5) return NO_WRITE;
	if (from > 0) {
		const GUID none = { 0 };
		pv.vt = VT_I8;
		pv.hVal.QuadPart = from;
		IMFSourceReader_SetCurrentPosition(r, &none, &pv); /* se falhar, chega lá decodificando */
	}
	int64_t i = 0, end = -1;
	int have = 0, result = 0;
#define WHEN(q) (from + (q) * 10000000 / j.fps)
	while (i < count) {
		IMFSample *smp = NULL;
		DWORD flags = 0;
		LONGLONG ts = 0, dur = 0;
		HRESULT hr = IMFSourceReader_ReadSample(r, video, 0, NULL, &flags, &ts, &smp);
		if (FAILED(hr) || flags & MF_SOURCE_READERF_ERROR) { result = have ? 0 : BROKEN; break; } /* fica com o que já leu */
		if (flags & MF_SOURCE_READERF_CURRENTMEDIATYPECHANGED && !shape_of(r, &s)) { if (smp) IMFSample_Release(smp); result = BROKEN; break; }
		if (smp) {
			while (have && i < count && WHEN(i) < ts) { /* o quadro na tela até este chegar */
				if (fwrite(px, 1, n, out) != n) { result = NO_WRITE; break; }
				i++;
			}
			if (!result && i < count) {
				if (copy_sample(smp, &s, px, w, h)) have = 1;
				if (FAILED(IMFSample_GetSampleDuration(smp, &dur)) || dur <= 0) dur = 400000;
				end = ts + dur;
			}
			IMFSample_Release(smp);
		}
		if (result || flags & MF_SOURCE_READERF_ENDOFSTREAM) break;
	}
	while (!result && have && i < count && (i == 0 || WHEN(i) < end)) {
		if (fwrite(px, 1, n, out) != n) result = NO_WRITE;
		i++;
	}
	if (!result && !i) result = BROKEN;
	head[2] = (uint32_t)i;
	if (!result && (fseek(out, 4, SEEK_SET) || fwrite(head, 4, 5, out) != 5)) result = NO_WRITE;
	free(px);
	IMFMediaType_Release(want);
	IMFSourceReader_Release(r);
	IMFAttributes_Release(attr);
	return result;
}
#endif
