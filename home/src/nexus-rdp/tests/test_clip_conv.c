/* unit test for clipboard conversions (includes clip.c to reach static helpers) */
#include "../src/clip.c"
#include <assert.h>

int main(int argc, char **argv)
{
	/* text round trip with newlines + non-ASCII */
	const char *t = "héllo\nwörld ✓";
	size_t n1, n2;
	uint8_t *w = utf8_to_cf_unicode((const uint8_t *)t, strlen(t), &n1);
	char *back = cf_unicode_to_utf8(w, n1, &n2);
	printf("text: %zu bytes utf16, back='%s' %s\n", n1, back, strcmp(back, t) ? "FAIL" : "ok");
	/* html */
	const char *h = "<b>bold</b>";
	uint8_t *ch = html_to_cf_html((const uint8_t *)h, strlen(h), &n1);
	char *hb = cf_html_to_html(ch, n1, &n2);
	printf("html: back='%s' %s\n", hb, strcmp(hb, h) ? "FAIL" : "ok");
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
		printf("image: png %ld -> dib %zu -> png %zu %s\n", sz, dn, pn, png2 ? "ok" : "FAIL");
		if (png2 && argc > 2) {
			f = fopen(argv[2], "wb");
			fwrite(png2, 1, pn, f);
			fclose(f);
		}
	}
	/* uri list -> file descriptors */
	struct nx_clip c = { 0 };
	size_t ln = 0;
	uint8_t *fl = build_file_list(&c, "file:///etc/hostname\r\nfile://@HOME@/src/nexus-rdp/protocols\r\n", &ln);
	printf("files: %d entries, %zu bytes %s\n", c.nlfiles, ln, fl ? "ok" : "FAIL");
	FILEDESCRIPTORW *list = NULL;
	UINT32 cnt = 0;
	cliprdr_parse_file_list(fl, (UINT32)ln, &list, &cnt);
	for (UINT32 i = 0; i < cnt; i++) {
		char nm[300];
		ConvertWCharNToUtf8(list[i].cFileName, 260, nm, sizeof(nm));
		printf("  %s %s %u\n", list[i].dwFileAttributes & FILE_ATTRIBUTE_DIRECTORY ? "D" : "F", nm, list[i].nFileSizeLow);
	}
	return 0;
}
