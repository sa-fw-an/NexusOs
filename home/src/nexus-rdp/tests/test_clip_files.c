/* files on the clipboard, the awkward cases (includes clip.c to reach its static helpers) */
#define nx_wlclip_set fake_set
#include "../src/clip.c"
#include <ftw.h>

static int bad, asked_list, asked_part;
static void check(const char *what, bool good)
{
	printf("%s: %s\n", what, good ? "ok" : "FAIL");
	bad += !good;
}
void nx_wlclip_set(struct nx_wlclip *w, const char *const *m, int n) {}
static UINT f_resp(CliprdrServerContext *c, const CLIPRDR_FORMAT_LIST_RESPONSE *r) { return 0; }
static UINT f_data(CliprdrServerContext *c, const CLIPRDR_FORMAT_DATA_REQUEST *r) { asked_list++; return 0; }
static UINT f_part(CliprdrServerContext *c, const CLIPRDR_FILE_CONTENTS_REQUEST *r) { asked_part++; return 0; }

static int descriptors(struct nx_clip *c, const char *uris, FILEDESCRIPTORW **list)
{
	size_t n = 0;
	UINT32 cnt = 0;
	uint8_t *d = build_file_list(c, uris, &n);
	if (d)
		cliprdr_parse_file_list(d, (UINT32)n, list, &cnt);
	free(d);
	return (int)cnt;
}

static void client_copies(CliprdrServerContext *ctx)
{
	CLIPRDR_FORMAT f = { 0xC123, "FileGroupDescriptorW" };
	CLIPRDR_FORMAT_LIST fl = { .numFormats = 1, .formats = &f };
	on_client_format_list(ctx, &fl);
}
static void client_sends_list(CliprdrServerContext *ctx, const char *a, const char *b)
{
	FILEDESCRIPTORW d[2] = { 0 };
	BYTE *data = NULL;
	UINT32 len = 0;
	ConvertUtf8ToWChar(a, d[0].cFileName, 260);
	ConvertUtf8ToWChar(b, d[1].cFileName, 260);
	for (int i = 0; i < 2; i++) {
		d[i].dwFlags = FD_ATTRIBUTES | FD_FILESIZE;
		d[i].dwFileAttributes = FILE_ATTRIBUTE_NORMAL;
		d[i].nFileSizeLow = 3;
	}
	cliprdr_serialize_file_list_ex(CB_STREAM_FILECLIP_ENABLED, d, 2, &data, &len);
	CLIPRDR_FORMAT_DATA_RESPONSE r = { .common = { .msgFlags = CB_RESPONSE_OK, .dataLen = len }, .requestedFormatData = data };
	on_client_data_response(ctx, &r);
	free(data);
}
static void client_sends_part(CliprdrServerContext *ctx, struct nx_clip *c, bool ok)
{
	CLIPRDR_FILE_CONTENTS_RESPONSE r = { .common = { .msgFlags = ok ? CB_RESPONSE_OK : CB_RESPONSE_FAIL }, .streamId = c->stream_id,
		                             .cbRequested = ok ? 3 : 0, .requestedData = (const BYTE *)"abc" };
	on_client_file_response(ctx, &r);
}
static void paste(int fd[2])
{
	if (pipe(fd))
		exit(2);
	G.offered_t = 0;
	wl_send(NULL, "text/uri-list", fd[1]);
}
static int rm(const char *p, const struct stat *s, int t, struct FTW *f) { return remove(p); }

int main(void)
{
	char dir[] = "/tmp/nx-files-XXXXXX", p[4096], *uris = calloc(1, 600 * 80);
	if (!mkdtemp(dir))
		return 2;
	setenv("HOME", dir, 1);
	struct nx_clip c = { .in_fd = -1 };
	FILEDESCRIPTORW *list = NULL;

	for (int i = 0; i < 600; i++) {
		snprintf(p, sizeof(p), "%s/photo%d", dir, i);
		close(open(p, O_CREAT | O_WRONLY, 0600));
		sprintf(uris + strlen(uris), "file://%s\r\n", p);
	}
	check("600 files selected, all offered", descriptors(&c, uris, &list) == 600);
	snprintf(p, sizeof(p), "%s/many", dir);
	mkdir(p, 0700);
	for (int i = 0; i < 12000; i++) {
		snprintf(p, sizeof(p), "%s/many/%d", dir, i);
		close(open(p, O_CREAT | O_WRONLY, 0600));
	}
	snprintf(p, sizeof(p), "file://%s/many/\r\n", dir);
	int n = descriptors(&c, p, &list);
	printf("%d entries\n", n);
	check("a folder with 12000 files, all offered", n == 12001);
	char nm[600] = "";
	if (n)
		ConvertWCharNToUtf8(list[0].cFileName, 260, nm, sizeof(nm));
	check("a folder with a slash at the end keeps its name", !strcmp(nm, "many"));
	/* a path that a descriptor cannot hold */
	snprintf(p, sizeof(p), "%s/long", dir);
	mkdir(p, 0700);
	for (int i = 0; i < 2; i++) {
		size_t l = strlen(p);
		p[l] = '/';
		memset(p + l + 1, 'a' + i, 200);
		p[l + 201] = 0;
		mkdir(p, 0700);
	}
	snprintf(p, sizeof(p), "file://%s/long\r\n", dir);
	n = descriptors(&c, p, &list);
	bool empty = n == 0;
	for (int i = 0; i < n; i++)
		empty |= !list[i].cFileName[0] || list[i].cFileName[259];
	check("a path too long for a descriptor: no nameless entry", !empty);

	/* exactly as long as it may be, one more, and a name that is no UTF-8 */
	char x[261];
	memset(x, 'x', sizeof(x));
	x[250] = '/';
	for (int l = 259; l <= 260; l++) {
		x[l] = 0;
		snprintf(p, sizeof(p), "%s/%.250s", dir, x);
		mkdir(p, 0700);
		snprintf(p, sizeof(p), "%s/%s", dir, x);
		close(open(p, O_CREAT | O_WRONLY, 0600));
		x[l] = 'x';
	}
	snprintf(p, sizeof(p), "file://%s/%.250s\r\n", dir, x);
	n = descriptors(&c, p, &list);
	printf("%d entries, %u left out\n", n, c.llost);
	check("259 characters fit, 260 do not", n == 2 && c.llost == 1);
	snprintf(p, sizeof(p), "%s/bad\xff\xfename", dir);
	close(open(p, O_CREAT | O_WRONLY, 0600));
	snprintf(p, sizeof(p), "file://%s/bad%%FF%%FEname\r\n", dir);
	n = descriptors(&c, p, &list);
	check("a name that is no UTF-8: left out and counted, or with a name", n ? list[0].cFileName[0] != 0 : c.llost == 1);

	struct nx_server srv = { .cfg.clipboard = true };
	struct nx_peer *peer = calloc(1, sizeof(*peer));
	freerdp_peer fp = { .hostname = "client" };
	peer->ctx.peer = &fp;
	c.p = peer;
	CliprdrServerContext ctx = { .custom = &c, .ServerFormatListResponse = f_resp, .ServerFormatDataRequest = f_data,
		                     .ServerFileContentsRequest = f_part };
	c.ctx = &ctx;
	G.srv = &srv;
	int a[2], b[2], d[2];
	client_copies(&ctx);
	paste(a);
	client_sends_list(&ctx, "old1", "old2");
	client_sends_part(&ctx, &c, true); /* old1 is here, old2 on its way */
	client_copies(&ctx);               /* the person copies something else over there */
	client_sends_part(&ctx, &c, true);
	int before = asked_list;
	paste(b);
	check("copied anew during a transfer: the next paste asks for the new files", asked_list == before + 1);
	client_sends_list(&ctx, "new1", "new2");
	client_sends_part(&ctx, &c, true);
	client_sends_part(&ctx, &c, false); /* the second one fails */
	before = asked_list;
	sleep(4);
	paste(d);
	check("pasting again after a failure tries again", asked_list == before + 1);
	nftw(dir, rm, 64, FTW_DEPTH | FTW_PHYS);
	return bad != 0;
}
