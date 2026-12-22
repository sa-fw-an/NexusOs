/* nexus-rdp: CLIPRDR (MS-RDPECLIP) <-> Wayland clipboard.
 * text (UTF-8 <-> CF_UNICODETEXT), HTML (<-> "HTML Format"), images (PNG <-> CF_DIB/"PNG"),
 * files both ways (text/uri-list <-> FileGroupDescriptorW + FileContents streaming).
 * Delayed rendering both ways: only format lists cross the wire until someone pastes. */
#define _GNU_SOURCE
#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <poll.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <time.h>
#include <unistd.h>
#include <freerdp/channels/cliprdr.h>
#include <freerdp/server/cliprdr.h>
#include <freerdp/utils/cliprdr_utils.h>
#include <winpr/image.h>
#include <winpr/shell.h>
#include <winpr/string.h>
#include <winpr/user.h>
#include <winpr/wtsapi.h>
#include "clip.h"
#include "clipboard.h"
#include "peer.h"

/* our registered format ids (server side) */
#define FMT_HTML 0xC0A0
#define FMT_PNG 0xC0A1
#define FMT_FILES 0xC0A2
#define CHUNK (4u << 20)
#define MAX_FMTS 64
#define MAX_REQ 16

struct lfile {
	char *path; /* absolute */
	uint64_t size;
	bool dir;
};

struct nx_clip {
	struct nx_peer *p;
	CliprdrServerContext *ctx;
	bool open, ready;
	/* client's current format list */
	uint32_t ids[MAX_FMTS];
	char *names[MAX_FMTS];
	int nfmts;
	uint32_t id_html, id_png, id_files;
	bool has_text, has_dib, has_dibv5;
	/* local files offered to this client (index = listIndex) */
	struct lfile *lfiles;
	int nlfiles;
	/* incoming file transfer from the client */
	FILEDESCRIPTORW *in;
	UINT32 nin, in_idx;
	uint64_t in_off, in_size;
	int in_fd;
	char in_dir[512];
	uint32_t stream_id;
	char *uri_cache; /* uri-list of finished transfer for the current format list */
};

/* ---------------- shared (session-wide) state ---------------- */
static struct {
	struct nx_server *srv;
	struct nx_wlclip *wl;
	bool text, html, image, files;
	char text_mime[64], img_mime[64];
	struct nx_clip *owner; /* client whose clipboard is offered locally */
	struct req {
		char mime[64];
		int fd;
		uint64_t t;
	} q[MAX_REQ];
	int qn;
	bool inflight;
	uint64_t inflight_t;
	uint32_t inflight_fmt;
	struct nx_clip *clips[NX_MAX_PEERS];
	int nclips;
} G;

static void send_local_formats(struct nx_clip *c);

/* ---------------- helpers ---------------- */

static bool write_all(int fd, const uint8_t *d, size_t n)
{
	int fl = fcntl(fd, F_GETFL);
	fcntl(fd, F_SETFL, fl & ~O_NONBLOCK);
	while (n) {
		struct pollfd pf = { fd, POLLOUT, 0 };
		if (poll(&pf, 1, 5000) <= 0)
			return false;
		ssize_t w = write(fd, d, n);
		if (w < 0 && errno == EINTR)
			continue;
		if (w <= 0)
			return false;
		d += w;
		n -= (size_t)w;
	}
	return true;
}

static bool is_text_mime(const char *m)
{
	return !strcmp(m, "text/plain;charset=utf-8") || !strcmp(m, "UTF8_STRING") ||
	       !strcmp(m, "text/plain") || !strcmp(m, "TEXT") || !strcmp(m, "STRING") ||
	       !strcmp(m, "COMPOUND_TEXT");
}

static bool is_file_mime(const char *m)
{
	return !strcmp(m, "text/uri-list") || !strcmp(m, "x-special/gnome-copied-files");
}

/* UTF-8 (LF) -> UTF-16LE (CRLF), NUL terminated */
static uint8_t *utf8_to_cf_unicode(const uint8_t *s, size_t n, size_t *out)
{
	char *crlf = malloc(n * 2 + 1);
	size_t k = 0;
	for (size_t i = 0; i < n && s[i]; i++) {
		if (s[i] == '\n' && (i == 0 || s[i - 1] != '\r'))
			crlf[k++] = '\r';
		crlf[k++] = (char)s[i];
	}
	crlf[k] = 0;
	size_t wl = 0;
	WCHAR *w = ConvertUtf8NToWCharAlloc(crlf, k, &wl);
	free(crlf);
	if (!w)
		return NULL;
	*out = (wl + 1) * sizeof(WCHAR);
	return (uint8_t *)w;
}

/* UTF-16LE (CRLF) -> UTF-8 (LF) */
static char *cf_unicode_to_utf8(const uint8_t *d, size_t n, size_t *out)
{
	size_t wn = n / 2;
	const WCHAR *w = (const WCHAR *)d;
	while (wn && w[wn - 1] == 0)
		wn--;
	size_t len = 0;
	char *s = ConvertWCharNToUtf8Alloc(w, wn, &len);
	if (!s)
		return NULL;
	size_t k = 0;
	for (size_t i = 0; i < len; i++)
		if (!(s[i] == '\r' && i + 1 < len && s[i + 1] == '\n'))
			s[k++] = s[i];
	s[k] = 0;
	*out = k;
	return s;
}

static uint8_t *html_to_cf_html(const uint8_t *h, size_t n, size_t *out)
{
	static const char *hdr = "Version:0.9\r\nStartHTML:%010zu\r\nEndHTML:%010zu\r\n"
	                         "StartFragment:%010zu\r\nEndFragment:%010zu\r\n";
	static const char *pre = "<html><body><!--StartFragment-->";
	static const char *post = "<!--EndFragment--></body></html>";
	size_t hl = (size_t)snprintf(NULL, 0, hdr, (size_t)0, (size_t)0, (size_t)0, (size_t)0);
	size_t sh = hl, sf = hl + strlen(pre), ef = sf + n, eh = ef + strlen(post);
	uint8_t *b = malloc(eh + 1);
	snprintf((char *)b, hl + 1, hdr, sh, eh, sf, ef);
	memcpy(b + hl, pre, strlen(pre));
	memcpy(b + sf, h, n);
	memcpy(b + ef, post, strlen(post));
	b[eh] = 0;
	*out = eh + 1;
	return b;
}

static char *cf_html_to_html(const uint8_t *d, size_t n, size_t *out)
{
	char *s = strndup((const char *)d, n);
	const char *a = strstr(s, "StartFragment:"), *b = strstr(s, "EndFragment:");
	long sf = a ? atol(a + 14) : -1, ef = b ? atol(b + 12) : -1;
	if (sf < 0 || ef <= sf || (size_t)ef > strlen(s)) {
		const char *h = strstr(s, "<html");
		sf = h ? h - s : 0;
		ef = (long)strlen(s);
	}
	char *r = strndup(s + sf, (size_t)(ef - sf));
	*out = strlen(r);
	free(s);
	return r;
}

/* any image -> DIB (BMP without file header) */
static uint8_t *image_to_dib(const uint8_t *d, size_t n, size_t *out)
{
	wImage *img = winpr_image_new();
	uint8_t *res = NULL;
	if (img && winpr_image_read_buffer(img, d, n) > 0) {
		/* winpr's PNG reader reports the channel depth (8) instead of 32 bpp */
		if (img->width && img->scanline >= img->width * 4 && img->bitsPerPixel < 32) {
			img->bitsPerPixel = 32;
			img->bytesPerPixel = 4;
		}
		size_t bl = 0;
		uint8_t *bmp = winpr_image_write_buffer(img, WINPR_IMAGE_BITMAP, &bl);
		if (bmp && bl > 14) {
			res = malloc(bl - 14);
			memcpy(res, bmp + 14, bl - 14);
			*out = bl - 14;
		}
		free(bmp);
	}
	winpr_image_free(img, TRUE);
	return res;
}

/* DIB / DIBV5 -> PNG */
static uint8_t *dib_to_png(const uint8_t *d, size_t n, size_t *out)
{
	if (n < 40)
		return NULL;
	uint32_t hsize = d[0] | d[1] << 8 | d[2] << 16 | (uint32_t)d[3] << 24;
	uint16_t bpp = (uint16_t)(d[14] | d[15] << 8);
	uint32_t comp = d[16] | d[17] << 8 | d[18] << 16 | (uint32_t)d[19] << 24;
	uint32_t clr = d[32] | d[33] << 8 | d[34] << 16 | (uint32_t)d[35] << 24;
	size_t extra = 0;
	if (hsize == 40 && comp == 3)
		extra = 12; /* BI_BITFIELDS masks */
	if (bpp <= 8)
		extra += (clr ? clr : (1u << bpp)) * 4;
	size_t off = 14 + hsize + extra;
	uint8_t *bmp = malloc(n + 14);
	bmp[0] = 'B';
	bmp[1] = 'M';
	uint32_t total = (uint32_t)(n + 14);
	memcpy(bmp + 2, &total, 4);
	memset(bmp + 6, 0, 4);
	uint32_t o = (uint32_t)off;
	memcpy(bmp + 10, &o, 4);
	memcpy(bmp + 14, d, n);
	wImage *img = winpr_image_new();
	uint8_t *res = NULL;
	if (img && winpr_image_read_buffer(img, bmp, n + 14) > 0)
		res = winpr_image_write_buffer(img, WINPR_IMAGE_PNG, out);
	winpr_image_free(img, TRUE);
	free(bmp);
	return res;
}

static char *uri_decode(const char *s)
{
	char *r = malloc(strlen(s) + 1), *o = r;
	for (; *s; s++) {
		if (*s == '%' && s[1] && s[2]) {
			char h[3] = { s[1], s[2], 0 };
			*o++ = (char)strtol(h, NULL, 16);
			s += 2;
		} else
			*o++ = *s;
	}
	*o = 0;
	return r;
}

static char *uri_encode_path(const char *p)
{
	size_t n = strlen(p);
	char *r = malloc(n * 3 + 8), *o = r;
	o += sprintf(o, "file://");
	for (; *p; p++) {
		unsigned char ch = (unsigned char)*p;
		if ((ch >= 'a' && ch <= 'z') || (ch >= 'A' && ch <= 'Z') || (ch >= '0' && ch <= '9') ||
		    strchr("/-_.~", ch))
			*o++ = (char)ch;
		else
			o += sprintf(o, "%%%02X", ch);
	}
	*o = 0;
	return r;
}

/* ---------------- local -> client ---------------- */

static void lfiles_free(struct nx_clip *c)
{
	for (int i = 0; i < c->nlfiles; i++)
		free(c->lfiles[i].path);
	free(c->lfiles);
	c->lfiles = NULL;
	c->nlfiles = 0;
}

static void lfiles_add(struct nx_clip *c, const char *path, int *cap)
{
	struct stat st;
	if (lstat(path, &st) < 0 || c->nlfiles > 10000)
		return;
	if (c->nlfiles == *cap) {
		*cap = *cap ? *cap * 2 : 16;
		c->lfiles = realloc(c->lfiles, (size_t)*cap * sizeof(*c->lfiles));
	}
	bool dir = S_ISDIR(st.st_mode);
	c->lfiles[c->nlfiles++] = (struct lfile){ strdup(path), dir ? 0 : (uint64_t)st.st_size, dir };
	if (!dir)
		return;
	DIR *d = opendir(path);
	if (!d)
		return;
	struct dirent *e;
	while ((e = readdir(d))) {
		if (!strcmp(e->d_name, ".") || !strcmp(e->d_name, ".."))
			continue;
		char sub[4096];
		snprintf(sub, sizeof(sub), "%s/%s", path, e->d_name);
		lfiles_add(c, sub, cap);
	}
	closedir(d);
}

static uint8_t *build_file_list(struct nx_clip *c, const char *uris, size_t *out)
{
	lfiles_free(c);
	int cap = 0;
	char *copy = strdup(uris), *save = NULL;
	char *roots[512];
	int nroots = 0;
	for (char *line = strtok_r(copy, "\r\n", &save); line; line = strtok_r(NULL, "\r\n", &save)) {
		if (strncmp(line, "file://", 7))
			continue;
		char *path = uri_decode(line + 7);
		if (nroots < 512) {
			int before = c->nlfiles;
			lfiles_add(c, path, &cap);
			if (c->nlfiles > before)
				roots[nroots++] = c->lfiles[before].path;
		}
		free(path);
	}
	free(copy);
	if (!c->nlfiles)
		return NULL;
	FILEDESCRIPTORW *fd = calloc((size_t)c->nlfiles, sizeof(*fd));
	for (int i = 0; i < c->nlfiles; i++) {
		/* name relative to the parent of its root, with backslashes */
		const char *path = c->lfiles[i].path, *rel = path;
		for (int r = 0; r < nroots; r++) {
			size_t rl = strlen(roots[r]);
			if (!strncmp(path, roots[r], rl) && (path[rl] == 0 || path[rl] == '/')) {
				const char *slash = strrchr(roots[r], '/');
				rel = path + (slash ? (size_t)(slash - roots[r]) + 1 : 0);
				break;
			}
		}
		char name[1024];
		snprintf(name, sizeof(name), "%s", rel);
		for (char *q = name; *q; q++)
			if (*q == '/')
				*q = '\\';
		(void)ConvertUtf8ToWChar(name, fd[i].cFileName, 260);
		fd[i].dwFlags = FD_ATTRIBUTES | FD_FILESIZE | FD_SHOWPROGRESSUI;
		fd[i].dwFileAttributes = c->lfiles[i].dir ? FILE_ATTRIBUTE_DIRECTORY : FILE_ATTRIBUTE_NORMAL;
		fd[i].nFileSizeLow = (DWORD)(c->lfiles[i].size & 0xffffffff);
		fd[i].nFileSizeHigh = (DWORD)(c->lfiles[i].size >> 32);
	}
	BYTE *data = NULL;
	UINT32 len = 0;
	UINT rc = cliprdr_serialize_file_list_ex(CB_STREAM_FILECLIP_ENABLED | CB_HUGE_FILE_SUPPORT_ENABLED, fd, (UINT32)c->nlfiles, &data, &len);
	free(fd);
	if (rc != CHANNEL_RC_OK)
		return NULL;
	*out = len;
	return data;
}

static void respond(struct nx_clip *c, const uint8_t *d, size_t n, bool ok)
{
	CLIPRDR_FORMAT_DATA_RESPONSE r = { .common = { .msgType = CB_FORMAT_DATA_RESPONSE, .msgFlags = ok ? CB_RESPONSE_OK : CB_RESPONSE_FAIL,
		                                       .dataLen = ok ? (UINT32)n : 0 },
		                           .requestedFormatData = ok ? d : NULL };
	(void)c->ctx->ServerFormatDataResponse(c->ctx, &r);
}

static UINT on_client_data_request(CliprdrServerContext *ctx, const CLIPRDR_FORMAT_DATA_REQUEST *req)
{
	struct nx_clip *c = ctx->custom;
	uint8_t *raw = NULL, *out = NULL;
	size_t rn = 0, on = 0;
	uint32_t id = req->requestedFormatId;
	if ((id == CF_UNICODETEXT || id == CF_TEXT) && G.text &&
	    !nx_wlclip_receive(G.wl, G.text_mime, &raw, &rn, 2000)) {
		if (id == CF_UNICODETEXT)
			out = utf8_to_cf_unicode(raw, rn, &on);
		else {
			out = (uint8_t *)strndup((char *)raw, rn);
			on = strlen((char *)out) + 1;
		}
	} else if (id == FMT_HTML && G.html && !nx_wlclip_receive(G.wl, "text/html", &raw, &rn, 2000)) {
		out = html_to_cf_html(raw, rn, &on);
	} else if ((id == CF_DIB || id == FMT_PNG) && G.image &&
	           !nx_wlclip_receive(G.wl, G.img_mime, &raw, &rn, 5000)) {
		if (id == FMT_PNG && !strcmp(G.img_mime, "image/png")) {
			out = raw;
			on = rn;
			raw = NULL;
		} else if (id == FMT_PNG) {
			size_t dn = 0;
			uint8_t *dib = image_to_dib(raw, rn, &dn);
			out = dib ? dib_to_png(dib, dn, &on) : NULL;
			free(dib);
		} else
			out = image_to_dib(raw, rn, &on);
	} else if (id == FMT_FILES && G.files && !nx_wlclip_receive(G.wl, "text/uri-list", &raw, &rn, 2000)) {
		char *s = strndup((char *)raw, rn);
		out = build_file_list(c, s, &on);
		free(s);
	}
	NX_LOG("clipboard: client %s pasted format 0x%x -> %zu bytes", c->p->ctx.peer->hostname, id, on);
	respond(c, out, on, out != NULL);
	free(raw);
	free(out);
	return CHANNEL_RC_OK;
}

static UINT on_client_file_request(CliprdrServerContext *ctx, const CLIPRDR_FILE_CONTENTS_REQUEST *r)
{
	struct nx_clip *c = ctx->custom;
	CLIPRDR_FILE_CONTENTS_RESPONSE resp = { .common = { .msgType = CB_FILECONTENTS_RESPONSE, .msgFlags = CB_RESPONSE_FAIL }, .streamId = r->streamId };
	uint8_t *buf = NULL;
	if (r->listIndex < (UINT32)c->nlfiles && !c->lfiles[r->listIndex].dir) {
		const struct lfile *f = &c->lfiles[r->listIndex];
		if (r->dwFlags & FILECONTENTS_SIZE) {
			static uint64_t sz;
			sz = f->size;
			resp.common.msgFlags = CB_RESPONSE_OK;
			resp.cbRequested = 8;
			resp.requestedData = (const BYTE *)&sz;
		} else if (r->dwFlags & FILECONTENTS_RANGE) {
			uint64_t pos = ((uint64_t)r->nPositionHigh << 32) | r->nPositionLow;
			uint32_t want = r->cbRequested > (16u << 20) ? (16u << 20) : r->cbRequested;
			int fd = open(f->path, O_RDONLY | O_CLOEXEC);
			buf = malloc(want ? want : 1);
			ssize_t got = fd >= 0 ? pread(fd, buf, want, (off_t)pos) : -1;
			if (fd >= 0)
				close(fd);
			if (got >= 0) {
				resp.common.msgFlags = CB_RESPONSE_OK;
				resp.cbRequested = (UINT32)got;
				resp.requestedData = buf;
			}
		}
	}
	resp.common.dataLen = 4 + resp.cbRequested;
	(void)ctx->ServerFileContentsResponse(ctx, &resp);
	free(buf);
	return CHANNEL_RC_OK;
}

static void send_local_formats(struct nx_clip *c)
{
	if (!c->ready)
		return;
	CLIPRDR_FORMAT f[6];
	int n = 0;
	if (G.text) {
		f[n++] = (CLIPRDR_FORMAT){ CF_UNICODETEXT, NULL };
		f[n++] = (CLIPRDR_FORMAT){ CF_TEXT, NULL };
	}
	if (G.html)
		f[n++] = (CLIPRDR_FORMAT){ FMT_HTML, "HTML Format" };
	if (G.image) {
		f[n++] = (CLIPRDR_FORMAT){ CF_DIB, NULL };
		f[n++] = (CLIPRDR_FORMAT){ FMT_PNG, "PNG" };
	}
	if (G.files)
		f[n++] = (CLIPRDR_FORMAT){ FMT_FILES, "FileGroupDescriptorW" };
	CLIPRDR_FORMAT_LIST fl = { .common = { .msgType = CB_FORMAT_LIST }, .numFormats = (UINT32)n, .formats = f };
	(void)c->ctx->ServerFormatList(c->ctx, &fl);
}

static void wl_selection(void *user, const char *const *mimes, int n)
{
	G.text = G.html = G.image = G.files = false;
	G.text_mime[0] = G.img_mime[0] = 0;
	for (int i = 0; i < n; i++) {
		const char *m = mimes[i];
		if (is_text_mime(m) && (!G.text || !strcmp(m, "text/plain;charset=utf-8"))) {
			G.text = true;
			snprintf(G.text_mime, sizeof(G.text_mime), "%s", m);
		} else if (!strcmp(m, "text/html"))
			G.html = true;
		else if (!strncmp(m, "image/", 6) &&
		         (!G.image || !strcmp(m, "image/png")) &&
		         (!strcmp(m, "image/png") || !strcmp(m, "image/jpeg") || !strcmp(m, "image/bmp") ||
		          !strcmp(m, "image/webp"))) {
			G.image = true;
			snprintf(G.img_mime, sizeof(G.img_mime), "%s", m);
		} else if (!strcmp(m, "text/uri-list"))
			G.files = true;
	}
	if (n > 0)
		G.owner = NULL; /* a local app owns the clipboard now */
	NX_LOG("clipboard: local copy (text=%d html=%d image=%d files=%d) -> %d client(s)", G.text, G.html,
	       G.image, G.files, G.nclips);
	for (int i = 0; i < G.nclips; i++)
		send_local_formats(G.clips[i]);
}

/* ---------------- client -> local ---------------- */

static uint32_t client_fmt_for(struct nx_clip *c, const char *mime)
{
	if (is_text_mime(mime))
		return c->has_text ? CF_UNICODETEXT : 0;
	if (!strcmp(mime, "text/html"))
		return c->id_html;
	if (!strcmp(mime, "image/png"))
		return c->id_png ? c->id_png : c->has_dibv5 ? CF_DIBV5 : c->has_dib ? CF_DIB : 0;
	if (is_file_mime(mime))
		return c->id_files;
	return 0;
}

static void next_request(void);

static void finish_req(const uint8_t *d, size_t n)
{
	if (!G.qn)
		return;
	struct req r = G.q[0];
	memmove(G.q, G.q + 1, (size_t)(--G.qn) * sizeof(G.q[0]));
	G.inflight = false;
	if (d && n) {
		if (!strcmp(r.mime, "x-special/gnome-copied-files")) {
			/* "copy\nfile:///a\nfile:///b" */
			write_all(r.fd, (const uint8_t *)"copy\n", 5);
			char *s = strndup((const char *)d, n), *save = NULL;
			bool first = true;
			for (char *l = strtok_r(s, "\r\n", &save); l; l = strtok_r(NULL, "\r\n", &save)) {
				if (!first)
					write_all(r.fd, (const uint8_t *)"\n", 1);
				write_all(r.fd, (const uint8_t *)l, strlen(l));
				first = false;
			}
			free(s);
		} else
			write_all(r.fd, d, n);
	}
	close(r.fd);
	next_request();
}

static void start_transfer_next(struct nx_clip *c);

static void transfer_done(struct nx_clip *c)
{
	/* uri-list of top-level entries */
	size_t cap = 4096, len = 0;
	char *u = malloc(cap);
	u[0] = 0;
	for (UINT32 i = 0; i < c->nin; i++) {
		char name[1024] = "";
		(void)ConvertWCharNToUtf8(c->in[i].cFileName, 260, name, sizeof(name));
		if (strchr(name, '\\') || strchr(name, '/'))
			continue;
		char path[2048];
		snprintf(path, sizeof(path), "%s/%s", c->in_dir, name);
		char *e = uri_encode_path(path);
		size_t el = strlen(e);
		if (len + el + 3 > cap) {
			cap = (len + el + 3) * 2;
			u = realloc(u, cap);
		}
		len += (size_t)sprintf(u + len, "%s\r\n", e);
		free(e);
	}
	free(c->uri_cache);
	c->uri_cache = u;
	NX_LOG("clipboard: received %u item(s) into %s", c->nin, c->in_dir);
	finish_req((uint8_t *)u, len);
}

static void request_chunk(struct nx_clip *c)
{
	uint64_t left = c->in_size - c->in_off;
	CLIPRDR_FILE_CONTENTS_REQUEST r = {
		.common = { .msgType = CB_FILECONTENTS_REQUEST },
		.streamId = ++c->stream_id, .listIndex = c->in_idx, .dwFlags = FILECONTENTS_RANGE,
		.nPositionLow = (UINT32)(c->in_off & 0xffffffff), .nPositionHigh = (UINT32)(c->in_off >> 32),
		.cbRequested = (UINT32)(left < CHUNK ? left : CHUNK),
	};
	(void)c->ctx->ServerFileContentsRequest(c->ctx, &r);
}

static void start_transfer_next(struct nx_clip *c)
{
	while (c->in_idx < c->nin) {
		FILEDESCRIPTORW *f = &c->in[c->in_idx];
		char name[1024] = "";
		(void)ConvertWCharNToUtf8(f->cFileName, 260, name, sizeof(name));
		for (char *q = name; *q; q++)
			if (*q == '\\')
				*q = '/';
		if (strstr(name, "..")) { /* no path escapes */
			c->in_idx++;
			continue;
		}
		char path[2048];
		snprintf(path, sizeof(path), "%s/%s", c->in_dir, name);
		if (f->dwFileAttributes & FILE_ATTRIBUTE_DIRECTORY) {
			mkdir(path, 0755);
			c->in_idx++;
			continue;
		}
		char *slash = strrchr(path, '/');
		if (slash) { /* parents (descriptors normally list them first anyway) */
			*slash = 0;
			char tmp[2048];
			snprintf(tmp, sizeof(tmp), "%s", path);
			for (char *q = tmp + strlen(c->in_dir) + 1; *q; q++)
				if (*q == '/') {
					*q = 0;
					mkdir(tmp, 0755);
					*q = '/';
				}
			mkdir(tmp, 0755);
			*slash = '/';
		}
		c->in_fd = open(path, O_WRONLY | O_CREAT | O_TRUNC | O_CLOEXEC, 0644);
		c->in_off = 0;
		c->in_size = ((uint64_t)f->nFileSizeHigh << 32) | f->nFileSizeLow;
		if (c->in_fd < 0 || c->in_size == 0) {
			if (c->in_fd >= 0)
				close(c->in_fd);
			c->in_fd = -1;
			c->in_idx++;
			continue;
		}
		request_chunk(c);
		return;
	}
	transfer_done(c);
}

static UINT on_client_file_response(CliprdrServerContext *ctx, const CLIPRDR_FILE_CONTENTS_RESPONSE *r)
{
	struct nx_clip *c = ctx->custom;
	if (c->in_fd < 0)
		return CHANNEL_RC_OK;
	if (r->common.msgFlags != CB_RESPONSE_OK || r->cbRequested == 0) {
		NX_ERR("clipboard: file transfer failed at item %u", c->in_idx);
		close(c->in_fd);
		c->in_fd = -1;
		c->in_idx++;
		start_transfer_next(c);
		return CHANNEL_RC_OK;
	}
	if (!write_all(c->in_fd, r->requestedData, r->cbRequested)) {
		close(c->in_fd);
		c->in_fd = -1;
		c->in_idx++;
		start_transfer_next(c);
		return CHANNEL_RC_OK;
	}
	c->in_off += r->cbRequested;
	if (c->in_off >= c->in_size) {
		close(c->in_fd);
		c->in_fd = -1;
		c->in_idx++;
		start_transfer_next(c);
	} else
		request_chunk(c);
	return CHANNEL_RC_OK;
}

static UINT on_client_data_response(CliprdrServerContext *ctx, const CLIPRDR_FORMAT_DATA_RESPONSE *r)
{
	struct nx_clip *c = ctx->custom;
	if (!G.inflight || !G.qn)
		return CHANNEL_RC_OK;
	const char *mime = G.q[0].mime;
	const uint8_t *d = r->requestedFormatData;
	size_t n = r->common.dataLen;
	if (r->common.msgFlags != CB_RESPONSE_OK || !d) {
		finish_req(NULL, 0);
		return CHANNEL_RC_OK;
	}
	uint8_t *out = NULL;
	size_t on = 0;
	if (is_text_mime(mime))
		out = (uint8_t *)cf_unicode_to_utf8(d, n, &on);
	else if (!strcmp(mime, "text/html"))
		out = (uint8_t *)cf_html_to_html(d, n, &on);
	else if (!strcmp(mime, "image/png")) {
		if (G.inflight_fmt == c->id_png && c->id_png) {
			out = malloc(n);
			memcpy(out, d, n);
			on = n;
		} else
			out = dib_to_png(d, n, &on);
	} else if (is_file_mime(mime)) {
		/* descriptor list: download everything, then answer with the local paths */
		FILEDESCRIPTORW *list = NULL;
		UINT32 cnt = 0;
		if (cliprdr_parse_file_list(d, (UINT32)n, &list, &cnt) != CHANNEL_RC_OK || !cnt) {
			finish_req(NULL, 0);
			return CHANNEL_RC_OK;
		}
		free(c->in);
		c->in = list;
		c->nin = cnt;
		c->in_idx = 0;
		c->in_fd = -1;
		time_t t = time(NULL);
		struct tm tm;
		localtime_r(&t, &tm);
		const char *home = getenv("HOME");
		char base[400];
		snprintf(base, sizeof(base), "%s/Downloads", home);
		mkdir(base, 0755);
		snprintf(base, sizeof(base), "%s/Downloads/RDP", home);
		mkdir(base, 0755);
		snprintf(c->in_dir, sizeof(c->in_dir), "%s/%04d%02d%02d-%02d%02d%02d", base, tm.tm_year + 1900,
		         tm.tm_mon + 1, tm.tm_mday, tm.tm_hour, tm.tm_min, tm.tm_sec);
		mkdir(c->in_dir, 0755);
		NX_LOG("clipboard: receiving %u item(s) from %s", cnt, c->p->ctx.peer->hostname);
		start_transfer_next(c);
		return CHANNEL_RC_OK;
	}
	finish_req(out, on);
	free(out);
	return CHANNEL_RC_OK;
}

static void next_request(void)
{
	while (G.qn && !G.inflight) {
		struct nx_clip *c = G.owner;
		uint32_t fmt = c ? client_fmt_for(c, G.q[0].mime) : 0;
		if (c && is_file_mime(G.q[0].mime) && c->uri_cache) {
			char *u = strdup(c->uri_cache);
			G.inflight = true;
			finish_req((uint8_t *)u, strlen(u));
			free(u);
			return;
		}
		if (!c || !fmt) {
			G.inflight = true;
			finish_req(NULL, 0);
			continue;
		}
		CLIPRDR_FORMAT_DATA_REQUEST r = { .common = { .msgType = CB_FORMAT_DATA_REQUEST }, .requestedFormatId = fmt };
		G.inflight = true;
		G.inflight_fmt = fmt;
		G.inflight_t = nx_now_us();
		(void)c->ctx->ServerFormatDataRequest(c->ctx, &r);
	}
}

static void wl_send(void *user, const char *mime, int fd)
{
	if (G.qn >= MAX_REQ) {
		close(fd);
		return;
	}
	struct req *r = &G.q[G.qn++];
	snprintf(r->mime, sizeof(r->mime), "%s", mime);
	r->fd = fd;
	r->t = nx_now_us();
	next_request();
}

static UINT on_client_format_list(CliprdrServerContext *ctx, const CLIPRDR_FORMAT_LIST *fl)
{
	struct nx_clip *c = ctx->custom;
	for (int i = 0; i < c->nfmts; i++)
		free(c->names[i]);
	c->nfmts = 0;
	c->id_html = c->id_png = c->id_files = 0;
	c->has_text = c->has_dib = c->has_dibv5 = false;
	free(c->uri_cache);
	c->uri_cache = NULL;
	for (UINT32 i = 0; i < fl->numFormats && c->nfmts < MAX_FMTS; i++) {
		const CLIPRDR_FORMAT *f = &fl->formats[i];
		NX_LOG("clipboard:   client format 0x%04x %s", f->formatId, f->formatName ? f->formatName : "");
		c->ids[c->nfmts] = f->formatId;
		c->names[c->nfmts++] = f->formatName ? strdup(f->formatName) : NULL;
		if (f->formatId == CF_UNICODETEXT || f->formatId == CF_TEXT)
			c->has_text = true;
		else if (f->formatId == CF_DIB)
			c->has_dib = true;
		else if (f->formatId == CF_DIBV5)
			c->has_dibv5 = true;
		else if (f->formatName && !strcmp(f->formatName, "HTML Format"))
			c->id_html = f->formatId;
		else if (f->formatName && !strcmp(f->formatName, "PNG"))
			c->id_png = f->formatId;
		else if (f->formatName && !strcmp(f->formatName, "FileGroupDescriptorW"))
			c->id_files = f->formatId;
	}
	CLIPRDR_FORMAT_LIST_RESPONSE resp = { .common = { .msgType = CB_FORMAT_LIST_RESPONSE, .msgFlags = CB_RESPONSE_OK } };
	(void)ctx->ServerFormatListResponse(ctx, &resp);
	const char *mimes[12];
	int n = 0;
	if (c->has_text) {
		mimes[n++] = "text/plain;charset=utf-8";
		mimes[n++] = "UTF8_STRING";
		mimes[n++] = "text/plain";
		mimes[n++] = "TEXT";
		mimes[n++] = "STRING";
	}
	if (c->id_html)
		mimes[n++] = "text/html";
	if (c->id_png || c->has_dib || c->has_dibv5)
		mimes[n++] = "image/png";
	if (c->id_files && G.srv->cfg.clipboard) {
		mimes[n++] = "text/uri-list";
		mimes[n++] = "x-special/gnome-copied-files";
	}
	NX_LOG("clipboard: client %s copied %u format(s) -> %d mime type(s)", c->p->ctx.peer->hostname,
	       fl->numFormats, n);
	if (n == 0)
		return CHANNEL_RC_OK;
	G.owner = c;
	nx_wlclip_set(G.wl, mimes, n);
	return CHANNEL_RC_OK;
}

static UINT on_client_caps(CliprdrServerContext *ctx, const CLIPRDR_CAPABILITIES *caps)
{
	struct nx_clip *c = ctx->custom;
	c->ready = true;
	send_local_formats(c);
	return CHANNEL_RC_OK;
}

static UINT on_format_list_response(CliprdrServerContext *ctx, const CLIPRDR_FORMAT_LIST_RESPONSE *r)
{
	return CHANNEL_RC_OK;
}
static UINT on_lock(CliprdrServerContext *ctx, const CLIPRDR_LOCK_CLIPBOARD_DATA *l) { return CHANNEL_RC_OK; }
static UINT on_unlock(CliprdrServerContext *ctx, const CLIPRDR_UNLOCK_CLIPBOARD_DATA *l) { return CHANNEL_RC_OK; }
static UINT on_temp_dir(CliprdrServerContext *ctx, const CLIPRDR_TEMP_DIRECTORY *t) { return CHANNEL_RC_OK; }

/* ---------------- lifecycle ---------------- */

static const struct nx_wlclip_cbs wl_cbs = { wl_selection, wl_send };

struct nx_clip *nx_clip_open(struct nx_peer *p)
{
	if (!G.wl) {
		G.srv = p->srv;
		G.wl = nx_wlclip_new(p->srv->wl, &wl_cbs, NULL);
		if (!G.wl) {
			NX_ERR("clipboard: compositor has no ext-data-control");
			return NULL;
		}
	}
	struct nx_clip *c = calloc(1, sizeof(*c));
	c->p = p;
	c->in_fd = -1;
	c->ctx = cliprdr_server_context_new(p->vcm);
	if (!c->ctx) {
		free(c);
		return NULL;
	}
	c->ctx->custom = c;
	c->ctx->rdpcontext = &p->ctx;
	c->ctx->useLongFormatNames = TRUE;
	c->ctx->streamFileClipEnabled = TRUE;
	c->ctx->fileClipNoFilePaths = TRUE;
	c->ctx->canLockClipData = FALSE;
	c->ctx->hasHugeFileSupport = TRUE;
	c->ctx->autoInitializationSequence = FALSE;
	c->ctx->ClientCapabilities = on_client_caps;
	c->ctx->ClientFormatList = on_client_format_list;
	c->ctx->ClientFormatListResponse = on_format_list_response;
	c->ctx->ClientFormatDataRequest = on_client_data_request;
	c->ctx->ClientFormatDataResponse = on_client_data_response;
	c->ctx->ClientFileContentsRequest = on_client_file_request;
	c->ctx->ClientFileContentsResponse = on_client_file_response;
	c->ctx->ClientLockClipboardData = on_lock;
	c->ctx->ClientUnlockClipboardData = on_unlock;
	c->ctx->TempDirectory = on_temp_dir;
	if (c->ctx->Open(c->ctx) != CHANNEL_RC_OK) {
		cliprdr_server_context_free(c->ctx);
		free(c);
		return NULL;
	}
	CLIPRDR_GENERAL_CAPABILITY_SET gen = { CB_CAPSTYPE_GENERAL, CB_CAPSTYPE_GENERAL_LEN, CB_CAPS_VERSION_2,
		                               CB_USE_LONG_FORMAT_NAMES | CB_STREAM_FILECLIP_ENABLED |
		                                   CB_FILECLIP_NO_FILE_PATHS | CB_HUGE_FILE_SUPPORT_ENABLED };
	CLIPRDR_CAPABILITIES caps = { .common = { .msgType = CB_CLIP_CAPS }, .cCapabilitiesSets = 1,
		                      .capabilitySets = (CLIPRDR_CAPABILITY_SET *)&gen };
	CLIPRDR_MONITOR_READY mr = { .common = { .msgType = CB_MONITOR_READY } };
	if (c->ctx->ServerCapabilities(c->ctx, &caps) != CHANNEL_RC_OK ||
	    c->ctx->MonitorReady(c->ctx, &mr) != CHANNEL_RC_OK) {
		nx_clip_close(c);
		return NULL;
	}
	if (G.nclips < NX_MAX_PEERS)
		G.clips[G.nclips++] = c;
	NX_LOG("clipboard channel open for %s", p->ctx.peer->hostname);
	return c;
}

HANDLE nx_clip_handle(struct nx_clip *c) { return c->ctx->GetEventHandle(c->ctx); }

BOOL nx_clip_check(struct nx_clip *c)
{
	if (WaitForSingleObject(nx_clip_handle(c), 0) == WAIT_OBJECT_0)
		if (c->ctx->CheckEventHandle(c->ctx) != CHANNEL_RC_OK)
			return FALSE;
	/* a paste the client never answered */
	if (G.inflight && G.owner == c && nx_now_us() - G.inflight_t > 15000000 && c->in_fd < 0 &&
	    c->in_idx >= c->nin) {
		NX_ERR("clipboard: client did not answer a paste request");
		finish_req(NULL, 0);
	}
	return TRUE;
}

void nx_clip_close(struct nx_clip *c)
{
	if (!c)
		return;
	int j = 0;
	for (int i = 0; i < G.nclips; i++)
		if (G.clips[i] != c)
			G.clips[j++] = G.clips[i];
	G.nclips = j;
	if (G.owner == c) {
		G.owner = NULL;
		while (G.qn) { /* fail pending pastes */
			G.inflight = true;
			finish_req(NULL, 0);
		}
	}
	if (c->in_fd >= 0)
		close(c->in_fd);
	(void)c->ctx->Close(c->ctx);
	cliprdr_server_context_free(c->ctx);
	lfiles_free(c);
	for (int i = 0; i < c->nfmts; i++)
		free(c->names[i]);
	free(c->in);
	free(c->uri_cache);
	free(c);
}
