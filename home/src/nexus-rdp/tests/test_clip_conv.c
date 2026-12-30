/* clipboard conversions, there and back (includes clip.c to reach its static helpers): test-clip-conv [picture.png [copy.png]] */
#include "../src/clip.c"
#include <sys/stat.h>

static int bad;
static const char *check(bool good)
{
	if (!good)
		bad++;
	return good ? "ok" : "FAIL";
}

int main(int argc, char **argv)
{
	/* text round trip with newlines + non-ASCII */
	const char *t = "héllo\nwörld ✓";
	size_t n1, n2;
	uint8_t *w = utf8_to_cf_unicode((const uint8_t *)t, strlen(t), &n1);
	char *back = cf_unicode_to_utf8(w, n1, &n2);
	printf("text: %zu bytes utf16, back='%s' %s\n", n1, back, check(back && !strcmp(back, t)));
	/* html */
	const char *h = "<b>bold</b>";
	uint8_t *ch = html_to_cf_html((const uint8_t *)h, strlen(h), &n1);
	char *hb = cf_html_to_html(ch, n1, &n2);
	printf("html: back='%s' %s\n", hb, check(hb && !strcmp(hb, h)));
	/* image: png file -> dib -> png */
	if (argc > 1) {
		FILE *f = fopen(argv[1], "rb");
		fseek(f, 0, SEEK_END);
		long sz = ftell(f);
		fseek(f, 0, SEEK_SET);
		uint8_t *png = malloc((size_t)sz);
		fread(png, 1, (size_t)sz, f);
		fclose(f);
		size_t dn = 0, pn = 0;
		uint8_t *dib = image_to_dib(png, (size_t)sz, &dn);
		if (dib) printf("dib hdr size %u bpp %u comp %u\n", dib[0]|dib[1]<<8, dib[14]|dib[15]<<8, dib[16]);
		uint8_t *png2 = dib ? dib_to_png(dib, dn, &pn) : NULL;
		printf("image: png %ld -> dib %zu -> png %zu %s\n", sz, dn, pn, check(png2 != NULL));
		if (png2 && argc > 2) {
			f = fopen(argv[2], "wb");
			fwrite(png2, 1, pn, f);
			fclose(f);
		}
	}
	/* uri list -> file descriptors: a file, and a folder with what is in it */
	char dir[] = "/tmp/nx-clip-XXXXXX", sub[64], one[64], two[64], uris[256];
	if (!mkdtemp(dir))
		return 2;
	snprintf(sub, sizeof(sub), "%s/folder", dir);
	snprintf(one, sizeof(one), "%s/a b.txt", dir);
	snprintf(two, sizeof(two), "%s/ä.txt", sub);
	mkdir(sub, 0700);
	FILE *f1 = fopen(one, "w"), *f2 = fopen(two, "w");
	if (!f1 || !f2)
		return 2;
	fputs("12345", f1);
	fputs("123", f2);
	fclose(f1);
	fclose(f2);
	snprintf(uris, sizeof(uris), "file://%s/a%%20b.txt\r\nfile://%s\r\n", dir, sub);
	struct nx_clip c = { 0 };
	size_t ln = 0;
	uint8_t *fl = build_file_list(&c, uris, &ln);
	FILEDESCRIPTORW *list = NULL;
	UINT32 cnt = 0;
	if (fl)
		cliprdr_parse_file_list(fl, (UINT32)ln, &list, &cnt);
	printf("files: %d entries, %u read back %s\n", c.nlfiles, cnt, check(c.nlfiles == 3 && cnt == 3));
	static const struct { const char *name; bool dir; UINT32 size; } want[] = {
		{ "a b.txt", false, 5 }, { "folder", true, 0 }, { "folder\\ä.txt", false, 3 } };
	for (UINT32 i = 0; i < cnt; i++) {
		char nm[300];
		ConvertWCharNToUtf8(list[i].cFileName, 260, nm, sizeof(nm));
		bool d = list[i].dwFileAttributes & FILE_ATTRIBUTE_DIRECTORY;
		printf("  %s %s %u %s\n", d ? "D" : "F", nm, list[i].nFileSizeLow,
		       check(i < 3 && d == want[i].dir && !strcmp(nm, want[i].name) && list[i].nFileSizeLow == want[i].size));
	}
	unlink(one);
	unlink(two);
	rmdir(sub);
	rmdir(dir);
	return bad != 0;
}
