/* Codificador de GIF e MP4 da versão para computador.
 * Uso: animador_video gif|mp4 <saída> <largura> <altura> <fps> <frames> <transparente 0|1>
 *      animador_video read ... (ver read_video.c)
 * Lê os frames RGBA crus da entrada padrão, um atrás do outro. Não usa a rede.
 * O GIF é o mesmo algoritmo de web/video.js; o MP4 usa o OpenH264, da Cisco
 * (licença BSD, em pc/OPENH264-LICENCA.txt).
 * Saída: 0 = pronto, 2 = pedido inválido, 3 = faltou frame, 4 = não gravou,
 *        5 = grande demais, 6 = falha no vídeo, 7 = formato não aceito */
#include <math.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#ifdef _WIN32
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <shellapi.h>
#include <fcntl.h>
#include <io.h>
#endif
#include "codec_api.h"
#include "read_video.h"

enum { BAD = 2, SHORT_INPUT, NO_WRITE, TOO_BIG, BROKEN };
#define MAX_BYTES (256u * 1024 * 1024)
#define MAX_SIDE 8192
#define MAX_FRAMES 20000

typedef struct { int w, h, fps, count, transparent; } Job;

static int read_frame(uint8_t *px, size_t n) { return fread(px, 1, n, stdin) == n; }

/* ---------- GIF ---------- */
static FILE *out;
static size_t written;
static int bad_write;

static void put(const void *d, size_t n) {
	written += n;
	if (written <= MAX_BYTES && fwrite(d, 1, n, out) != n) bad_write = 1;
}
static void put8(int v) { uint8_t b = (uint8_t)v; put(&b, 1); }
static void put16(int v) { put8(v & 255); put8(v >> 8); }

static uint32_t cnt[32768];
static double sum[3][32768];
static uint8_t pal[768], idx_of[32768];
static int bins[32768], tmp_bins[32768], nbins;

typedef struct { int from, len, axis; double n, score; } Box;

static Box make_box(int from, int len) {
	Box b = { from, len, 0, 0, 0 };
	int lo[3] = { 32, 32, 32 }, hi[3] = { -1, -1, -1 }, d[3];
	for (int i = from; i < from + len; i++) {
		b.n += cnt[bins[i]];
		for (int a = 0; a < 3; a++) {
			int v = bins[i] >> (10 - 5 * a) & 31;
			if (v < lo[a]) lo[a] = v;
			if (v > hi[a]) hi[a] = v;
		}
	}
	for (int a = 0; a < 3; a++) d[a] = hi[a] - lo[a];
	b.axis = d[0] > d[1] ? (d[0] > d[2] ? 0 : 2) : (d[1] >= d[2] ? 1 : 2);
	b.score = d[b.axis] * sqrt(b.n);
	return b;
}

/* ordenação estável pelo canal, como a do navegador */
static void sort_bins(int from, int len, int shift) {
	int at[33] = { 0 };
	for (int i = from; i < from + len; i++) at[(bins[i] >> shift & 31) + 1]++;
	for (int i = 0; i < 32; i++) at[i + 1] += at[i];
	for (int i = from; i < from + len; i++) tmp_bins[at[bins[i] >> shift & 31]++] = bins[i];
	memcpy(bins + from, tmp_bins, sizeof(int) * (size_t)len);
}

static void quantize(void) {
	static Box boxes[255];
	int n = 0;
	memset(pal, 0, sizeof pal);
	if (nbins) boxes[n++] = make_box(0, nbins);
	while (n < 255) {
		int best = -1;
		for (int i = 0; i < n; i++)
			if (boxes[i].score > 0 && (best < 0 || boxes[i].score > boxes[best].score)) best = i;
		if (best < 0) break;
		Box b = boxes[best];
		sort_bins(b.from, b.len, 10 - 5 * b.axis);
		double acc = 0;
		int cut = 0;
		while (cut < b.len - 1 && (acc += cnt[bins[b.from + cut]]) < b.n / 2) cut++;
		if (cut + 1 < b.len - 1) cut++; else cut = b.len - 1;
		boxes[best] = make_box(b.from, cut);
		boxes[n++] = make_box(b.from + cut, b.len - cut);
	}
	for (int i = 0; i < n; i++) {
		double s[3] = { 0, 0, 0 };
		for (int k = boxes[i].from; k < boxes[i].from + boxes[i].len; k++) {
			for (int a = 0; a < 3; a++) s[a] += sum[a][bins[k]];
			idx_of[bins[k]] = (uint8_t)i;
		}
		for (int a = 0; a < 3; a++) pal[i * 3 + a] = (uint8_t)floor(s[a] / boxes[i].n + 0.5);
	}
}

static uint8_t block[256];
static int block_n;
static uint32_t acc_bits;
static int nbits;

static void flush_block(void) {
	if (block_n) { block[0] = (uint8_t)block_n; put(block, (size_t)block_n + 1); block_n = 0; }
}
static void emit(int code, int size) {
	acc_bits |= (uint32_t)code << nbits;
	nbits += size;
	while (nbits >= 8) {
		block[++block_n] = acc_bits & 255;
		if (block_n == 255) flush_block();
		acc_bits >>= 8;
		nbits -= 8;
	}
}

static void lzw(const uint8_t *p, size_t n) {
	static uint16_t map[4096 * 256];
	int size = 9, next = 258, cur = p[0];
	memset(map, 0, sizeof map);
	acc_bits = 0; nbits = 0; block_n = 0;
	put8(8);
	emit(256, size);
	for (size_t i = 1; i < n; i++) {
		int key = cur << 8 | p[i];
		if (map[key]) { cur = map[key]; continue; }
		emit(cur, size);
		if (next < 4096) {
			if (next == 1 << size) size++;
			map[key] = (uint16_t)next++;
		} else {
			emit(256, size);
			memset(map, 0, sizeof map);
			size = 9; next = 258;
		}
		cur = p[i];
	}
	emit(cur, size);
	if (next == 1 << size && size < 12) size++;
	emit(257, size);
	if (nbits) emit(0, 8 - nbits);
	flush_block();
	put8(0);
}

static int gif(Job j, uint8_t *px) {
	size_t n = (size_t)j.w * (size_t)j.h;
	int *delay = calloc((size_t)j.count, sizeof(int));
	int32_t *keys = malloc(n * sizeof *keys);
	uint8_t *idx = malloc(n);
	uint32_t *prev = malloc(n * 4), *cur = (uint32_t *)px;
	int have_prev = 0;
	if (!delay || !keys || !idx || !prev) return TOO_BIG;
	/* tempo em centésimos; menos de 2 é ignorado pelos leitores: pula frames */
	int last = -2, last_i = -1;
	for (int i = 0; i < j.count; i++) {
		int t = (int)floor(i * 100.0 / j.fps + 0.5);
		if (t - last < 2) continue;
		if (last_i >= 0) delay[last_i] = t - last;
		last = t; last_i = i;
	}
	int end = (int)floor(j.count * 100.0 / j.fps + 0.5) - last;
	delay[last_i] = end > 2 ? end : 2;
	put("GIF89a", 6); put16(j.w); put16(j.h); put("\x70\0\0", 3);
	put("\x21\xff\x0bNETSCAPE2.0\x03\x01\0\0\0", 19);
	for (int f = 0; f < j.count; f++) {
		if (!read_frame(px, n * 4)) return SHORT_INPUT;
		if (!delay[f]) continue;
#define USE(p) (j.transparent ? px[(p) * 4 + 3] >= 128 : !have_prev || cur[p] != prev[p])
		int x0 = j.w, y0 = j.h, x1 = -1, y1 = -1;
		size_t p = 0;
		for (int y = 0; y < j.h; y++)
			for (int x = 0; x < j.w; x++, p++)
				if (USE(p)) {
					if (x < x0) x0 = x;
					if (x > x1) x1 = x;
					if (y < y0) y0 = y;
					y1 = y;
				}
		if (x1 < 0) x0 = y0 = x1 = y1 = 0;
		int cw = x1 - x0 + 1, ch = y1 - y0 + 1;
		size_t k = 0;
		memset(cnt, 0, sizeof cnt); memset(sum, 0, sizeof sum);
		nbins = 0;
		for (int y = y0; y <= y1; y++)
			for (int x = x0; x <= x1; x++, k++) {
				p = (size_t)y * (size_t)j.w + (size_t)x;
				keys[k] = -1;
				if (!USE(p)) continue;
				const uint8_t *c = px + p * 4;
				int key = (c[0] >> 3) << 10 | (c[1] >> 3) << 5 | c[2] >> 3;
				if (!cnt[key]++) bins[nbins++] = key;
				for (int a = 0; a < 3; a++) sum[a][key] += c[a];
				keys[k] = key;
			}
		quantize();
		for (size_t i = 0; i < k; i++) idx[i] = keys[i] < 0 ? 255 : idx_of[keys[i]];
		put("\x21\xf9\x04", 3); put8((j.transparent ? 2 : 1) << 2 | 1); put16(delay[f]); put("\xff\0", 2);
		put8(0x2c); put16(x0); put16(y0); put16(cw); put16(ch); put8(0x87);
		put(pal, 768);
		lzw(idx, k);
		if (!j.transparent) { memcpy(prev, px, n * 4); have_prev = 1; }
		if (written > MAX_BYTES) return TOO_BIG;
		if (bad_write) return NO_WRITE;
	}
	put8(0x3b);
	free(delay); free(keys); free(idx); free(prev);
	return bad_write ? NO_WRITE : 0;
}

/* ---------- MP4 (H.264 pelo OpenH264, embutido) ---------- */
/* RGBA -> YUV 4:2:0 BT.709 de faixa limitada; medidas pares */
static void to_i420(const uint8_t *px, uint8_t *o, int w, int h) {
	size_t n = (size_t)w * (size_t)h;
	uint8_t *u = o + n, *v = u + n / 4;
	for (size_t i = 0; i < n; i++) {
		const uint8_t *c = px + i * 4;
		o[i] = (uint8_t)(16.5 + 0.18259 * c[0] + 0.61423 * c[1] + 0.06201 * c[2]);
	}
	for (int y = 0; y < h; y += 2)
		for (int x = 0; x < w; x += 2) {
			const uint8_t *a = px + ((size_t)y * (size_t)w + (size_t)x) * 4, *b = a + (size_t)w * 4;
			int r = a[0] + a[4] + b[0] + b[4], g = a[1] + a[5] + b[1] + b[5], l = a[2] + a[6] + b[2] + b[6];
			*u++ = (uint8_t)(128.5 + (-0.10064 * r - 0.33857 * g + 0.43922 * l) / 4);
			*v++ = (uint8_t)(128.5 + (0.43922 * r - 0.39894 * g - 0.04027 * l) / 4);
		}
}

typedef struct { uint8_t *d; size_t n, cap; } Buf;

static int add(Buf *b, const void *d, size_t n) {
	if (b->n + n > MAX_BYTES) return 0;
	if (b->n + n > b->cap) {
		size_t cap = (b->n + n) * 2;
		uint8_t *q = realloc(b->d, cap);
		if (!q) return 0;
		b->d = q; b->cap = cap;
	}
	memcpy(b->d + b->n, d, n);
	b->n += n;
	return 1;
}

/* caixas do MP4: o cabeçalho é pequeno e montado na memória */
static Buf head;
static void w8(int v) { uint8_t b = (uint8_t)v; add(&head, &b, 1); }
static void w16(int v) { w8(v >> 8); w8(v); }
static void w32(uint32_t v) { w16((int)(v >> 16)); w16((int)(v & 65535)); }
static void w0(int n) { while (n--) w8(0); }
static size_t open_box(const char *type) { size_t at = head.n; w32(0); add(&head, type, 4); return at; }
static void close_box(size_t at) {
	uint32_t n = (uint32_t)(head.n - at);
	for (int i = 0; i < 4; i++) head.d[at + (size_t)i] = (uint8_t)(n >> (24 - 8 * i));
}
static void matrix(void) { w32(0x10000); w0(12); w32(0x10000); w0(12); w32(0x40000000); }

static void write_head(Job j, const uint32_t *sizes, const Buf *sps, const Buf *pps) {
	const uint32_t tick = 512, scale = (uint32_t)j.fps * tick, n = (uint32_t)j.count, dur = n * tick;
	size_t b[8];
	b[0] = open_box("ftyp"); add(&head, "isom", 4); w32(512); add(&head, "isomiso2avc1mp41", 16); close_box(b[0]);
	b[0] = open_box("moov");
	b[1] = open_box("mvhd"); w0(12); w32(scale); w32(dur); w32(0x10000); w16(0x100); w0(10); matrix(); w0(24); w32(2); close_box(b[1]);
	b[1] = open_box("trak");
	b[2] = open_box("tkhd"); w32(3); w0(8); w32(1); w32(0); w32(dur); w0(16); matrix(); w32((uint32_t)j.w << 16); w32((uint32_t)j.h << 16); close_box(b[2]);
	b[2] = open_box("mdia");
	b[3] = open_box("mdhd"); w0(12); w32(scale); w32(dur); w16(0x55c4); w16(0); close_box(b[3]);
	b[3] = open_box("hdlr"); w0(8); add(&head, "vide", 4); w0(13); close_box(b[3]);
	b[3] = open_box("minf");
	b[4] = open_box("vmhd"); w32(1); w0(8); close_box(b[4]);
	b[4] = open_box("dinf"); b[5] = open_box("dref"); w32(0); w32(1); b[6] = open_box("url "); w32(1); close_box(b[6]); close_box(b[5]); close_box(b[4]);
	b[4] = open_box("stbl");
	b[5] = open_box("stsd"); w32(0); w32(1);
	b[6] = open_box("avc1"); w0(6); w16(1); w0(16); w16(j.w); w16(j.h); w32(0x480000); w32(0x480000); w32(0); w16(1); w0(32); w16(24); w16(0xffff);
	b[7] = open_box("avcC"); w8(1); add(&head, sps->d + 1, 3); w8(0xff); w8(0xe1); w16((int)sps->n); add(&head, sps->d, sps->n); w8(1); w16((int)pps->n); add(&head, pps->d, pps->n); close_box(b[7]);
	b[7] = open_box("colr"); add(&head, "nclx", 4); w16(1); w16(1); w16(1); w8(0); close_box(b[7]);
	close_box(b[6]); close_box(b[5]);
	b[5] = open_box("stts"); w32(0); w32(1); w32(n); w32(tick); close_box(b[5]);
	uint32_t keys = 0;
	for (uint32_t i = 0; i < n; i++) keys += sizes[i] >> 31;
	b[5] = open_box("stss"); w32(0); w32(keys);
	for (uint32_t i = 0; i < n; i++) if (sizes[i] >> 31) w32(i + 1);
	close_box(b[5]);
	b[5] = open_box("stsc"); w32(0); w32(1); w32(1); w32(n); w32(1); close_box(b[5]);
	b[5] = open_box("stsz"); w32(0); w32(0); w32(n);
	for (uint32_t i = 0; i < n; i++) w32(sizes[i] & 0x7fffffff);
	close_box(b[5]);
	b[5] = open_box("stco"); w32(0); w32(1);
	size_t offset = head.n;
	w32(0);
	for (int i = 5; i >= 0; i--) close_box(b[i]);
	uint32_t at = (uint32_t)head.n + 8;
	for (int i = 0; i < 4; i++) head.d[offset + (size_t)i] = (uint8_t)(at >> (24 - 8 * i));
}

static ISVCEncoder *open_encoder(Job j) {
	ISVCEncoder *e = NULL;
	SEncParamExt p;
	int quiet = WELS_LOG_QUIET;
	double rate = (double)j.w * j.h * (j.fps > 12 ? j.fps : 12) * 0.2;
	if (WelsCreateSVCEncoder(&e) || !e) return NULL;
	(*e)->SetOption(e, ENCODER_OPTION_TRACE_LEVEL, &quiet);
	(*e)->GetDefaultParams(e, &p);
	p.iUsageType = CAMERA_VIDEO_REAL_TIME;
	p.iPicWidth = j.w;
	p.iPicHeight = j.h;
	p.iTargetBitrate = (int)(rate < 2e6 ? 2e6 : rate > 40e6 ? 40e6 : rate);
	p.iMaxBitrate = UNSPECIFIED_BIT_RATE;
	p.fMaxFrameRate = (float)j.fps;
	p.iRCMode = RC_QUALITY_MODE;
	p.bEnableFrameSkip = false;
	p.iEntropyCodingModeFlag = 1;
	p.uiIntraPeriod = (unsigned)j.fps * 4;
	p.eSpsPpsIdStrategy = CONSTANT_ID;
	p.iMultipleThreadIdc = 0;
	p.iMinQp = 0;
	p.iMaxQp = 30; /* desenho chapado: não deixa borrar */
	SSpatialLayerConfig *l = &p.sSpatialLayers[0];
	l->iVideoWidth = j.w;
	l->iVideoHeight = j.h;
	l->fFrameRate = (float)j.fps;
	l->iSpatialBitrate = p.iTargetBitrate;
	l->iMaxSpatialBitrate = UNSPECIFIED_BIT_RATE;
	l->uiProfileIdc = PRO_MAIN;
	l->bVideoSignalTypePresent = true;
	l->uiVideoFormat = VF_UNDEF;
	l->bFullRange = false;
	l->bColorDescriptionPresent = true;
	l->uiColorPrimaries = CP_BT709;
	l->uiTransferCharacteristics = TRC_BT709;
	l->uiColorMatrix = CM_BT709;
	if ((*e)->InitializeExt(e, &p)) { WelsDestroySVCEncoder(e); return NULL; }
	return e;
}

static int mp4(Job j, uint8_t *px) {
	size_t n = (size_t)j.w * (size_t)j.h;
	Buf data = { 0 }, sps = { 0 }, pps = { 0 };
	uint32_t *sizes = calloc((size_t)j.count, sizeof *sizes); /* bit 31 = quadro-chave */
	uint8_t *yuv = malloc(n * 3 / 2);
	int r = 0;
	if (j.w % 2 || j.h % 2) return BAD;
	if (!sizes || !yuv) return TOO_BIG;
	ISVCEncoder *e = open_encoder(j);
	for (int f = 0; f < j.count && !r; f++) {
		if (!read_frame(px, n * 4)) { r = SHORT_INPUT; break; }
		if (!e) return BROKEN; /* depois de ler: quem envia recebe o motivo */
		to_i420(px, yuv, j.w, j.h);
		SSourcePicture pic = { 0 };
		SFrameBSInfo info = { 0 };
		pic.iColorFormat = videoFormatI420;
		pic.iPicWidth = j.w;
		pic.iPicHeight = j.h;
		pic.iStride[0] = j.w;
		pic.iStride[1] = pic.iStride[2] = j.w / 2;
		pic.pData[0] = yuv;
		pic.pData[1] = yuv + n;
		pic.pData[2] = yuv + n + n / 4;
		pic.uiTimeStamp = (long long)(f * 1000.0 / j.fps + 0.5);
		if ((*e)->EncodeFrame(e, &pic, &info) || info.eFrameType == videoFrameTypeSkip) { r = BROKEN; break; }
		size_t from = data.n;
		for (int k = 0; k < info.iLayerNum && !r; k++) {
			const uint8_t *q = info.sLayerInfo[k].pBsBuf;
			for (int i = 0; i < info.sLayerInfo[k].iNalCount && !r; i++) {
				int len = info.sLayerInfo[k].pNalLengthInByte[i], skip = q[2] == 1 ? 3 : 4; /* 00 00 (00) 01 */
				const uint8_t *nal = q + skip;
				int size = len - skip, type = nal[0] & 31;
				Buf *set = type == 7 ? &sps : type == 8 ? &pps : NULL;
				if (set) { /* vão para o cabeçalho, uma vez */
					if (!set->n && !add(set, nal, (size_t)size)) r = TOO_BIG;
				} else {
					uint8_t be[4] = { (uint8_t)(size >> 24), (uint8_t)(size >> 16), (uint8_t)(size >> 8), (uint8_t)size };
					if (!add(&data, be, 4) || !add(&data, nal, (size_t)size)) r = TOO_BIG;
				}
				q += len;
			}
		}
		sizes[f] = (uint32_t)(data.n - from) | (info.eFrameType == videoFrameTypeIDR ? 0x80000000u : 0);
		if (data.n == from && !r) r = BROKEN;
	}
	if (e) { (*e)->Uninitialize(e); WelsDestroySVCEncoder(e); }
	if (r) return r;
	if (sps.n < 4 || !pps.n) return BROKEN;
	write_head(j, sizes, &sps, &pps);
	size_t at = open_box("mdat");
	uint32_t total = (uint32_t)data.n + 8;
	for (int i = 0; i < 4; i++) head.d[at + (size_t)i] = (uint8_t)(total >> (24 - 8 * i));
	put(head.d, head.n);
	put(data.d, data.n);
	return bad_write ? NO_WRITE : written > MAX_BYTES ? TOO_BIG : 0;
}

static int number(const char *s, int lo, int hi) {
	char *e;
	long v = strtol(s, &e, 10);
	return *s && !*e && v >= lo && v <= hi ? (int)v : -1;
}

/* leitura de vídeo: ver read_video.c */
static int read_main(char **argv) {
	ReadJob q = { number(argv[4], 0, 86400000), number(argv[5], 1, 600000), number(argv[6], 1, 60), number(argv[7], 1, 2000), number(argv[8], 1, 100000000) };
	int r;
	if (q.start < 0 || q.span < 0 || q.fps < 0 || q.frames < 0 || q.points < 0) return BAD;
#ifdef _WIN32
	int wn = 0;
	wchar_t **wide = CommandLineToArgvW(GetCommandLineW(), &wn);
	if (!wide || wn != 9 || !(out = _wfopen(wide[3], L"wb"))) return NO_WRITE;
	r = read_video(wide[2], out, q);
#else
	if (!(out = fopen(argv[3], "wb"))) return NO_WRITE;
	r = read_video(argv[2], out, q);
#endif
	return fclose(out) != 0 && !r ? NO_WRITE : r;
}

int main(int argc, char **argv) {
	if (argc == 9 && !strcmp(argv[1], "read")) return read_main(argv);
	if (argc != 8) return BAD;
	Job j = { number(argv[3], 1, MAX_SIDE), number(argv[4], 1, MAX_SIDE), number(argv[5], 1, 120), number(argv[6], 1, MAX_FRAMES), number(argv[7], 0, 1) };
	if (j.w < 0 || j.h < 0 || j.fps < 0 || j.count < 0 || j.transparent < 0) return BAD;
	uint8_t *px = malloc((size_t)j.w * (size_t)j.h * 4);
	if (!px) return TOO_BIG;
	int is_gif = !strcmp(argv[1], "gif");
	if (!is_gif && strcmp(argv[1], "mp4")) return BAD;
#ifdef _WIN32
	_setmode(_fileno(stdin), _O_BINARY);
	int wn = 0;
	wchar_t **wide = CommandLineToArgvW(GetCommandLineW(), &wn); /* acentos no nome da pasta */
	if (!wide || wn != argc) return BAD;
	out = _wfopen(wide[2], L"wb");
#else
	out = fopen(argv[2], "wb");
#endif
	if (!out) return NO_WRITE;
	int r = is_gif ? gif(j, px) : mp4(j, px);
	if (fclose(out) != 0 && !r) r = NO_WRITE;
	return r;
}
