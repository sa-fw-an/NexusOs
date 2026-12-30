/* nexus-rdp-passwd: set the RDP (NLA) password.
 * Stores only the NT hash in $XDG_CONFIG_HOME/nexus-rdp/sam (mode 0600), the format
 * FreeRDP's NTLM SAM lookup expects: user:domain::NTHASH:::
 * Usage: nexus-rdp-passwd            (prompts twice on the tty)
 *        nexus-rdp-passwd --stdin    (reads one line)
 *        nexus-rdp-passwd --env      (from $NX_RDP_PASS; Settings -> Sharing, not visible in ps)
 *        nexus-rdp-passwd --status   (exit 0 if a password is set)
 * A new password needs MIN_CHARS characters; one that is set already keeps working, whatever its length. */
#include <errno.h>
#include <fcntl.h>
#include <pwd.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <termios.h>
#include <unistd.h>
#include <winpr/ntlm.h>
#include <winpr/ssl.h>

#define MIN_CHARS 8

/* 0: fine; else says what is wrong with a new password. buf had room for size bytes */
static int refused(const char *pw, size_t size)
{
	size_t chars = 0;
	for (const char *p = pw; *p; p++)
		chars += ((unsigned char)*p & 0xC0) != 0x80; /* UTF-8: count characters, not bytes */
	if (strlen(pw) + 1 >= size) /* the rest would be cut off, and the password typed later would not fit */
		fprintf(stderr, "password too long: use at most %zu bytes\n", size - 2);
	else if (chars < MIN_CHARS)
		fprintf(stderr, "password too short: use at least %d characters\n", MIN_CHARS);
	else
		return 0;
	return 1;
}

static int read_line(FILE *f, char *buf, size_t n, bool noecho)
{
	struct termios old, raw;
	bool tty = noecho && isatty(fileno(f)) && tcgetattr(fileno(f), &old) == 0;
	if (tty) {
		raw = old;
		raw.c_lflag &= ~(tcflag_t)ECHO;
		tcsetattr(fileno(f), TCSAFLUSH, &raw);
	}
	char *r = fgets(buf, (int)n, f);
	if (tty) {
		tcsetattr(fileno(f), TCSAFLUSH, &old);
		fputc('\n', stderr);
	}
	if (!r)
		return -1;
	buf[strcspn(buf, "\r\n")] = 0;
	return 0;
}

static int not_saved(const char *path)
{
	fprintf(stderr, "the password was not saved: %s: %s\n", path, strerror(errno));
	return 1;
}

int main(int argc, char **argv)
{
	bool from_stdin = argc > 1 && !strcmp(argv[1], "--stdin");
	bool from_env = argc > 1 && !strcmp(argv[1], "--env");
	char pw[256], pw2[256];
	struct passwd *u = getpwuid(getuid());
	if (!u)
		return 1;
	if (argc > 1 && !strcmp(argv[1], "--status")) {
		char path[600];
		const char *x = getenv("XDG_CONFIG_HOME");
		if (x && *x)
			snprintf(path, sizeof(path), "%s/nexus-rdp/sam", x);
		else
			snprintf(path, sizeof(path), "%s/.config/nexus-rdp/sam", u->pw_dir);
		struct stat st;
		return stat(path, &st) == 0 && st.st_size > 0 ? 0 : 1;
	}
	if (from_env) {
		const char *e = getenv("NX_RDP_PASS");
		if (!e)
			return 1;
		snprintf(pw, sizeof(pw), "%s", e);
	} else if (from_stdin) {
		if (read_line(stdin, pw, sizeof(pw), false) < 0)
			return 1;
	} else {
		fprintf(stderr, "New remote desktop password for %s: ", u->pw_name);
		if (read_line(stdin, pw, sizeof(pw), true) < 0)
			return 1;
		if (refused(pw, sizeof(pw)))
			return 1;
		fprintf(stderr, "Repeat: ");
		if (read_line(stdin, pw2, sizeof(pw2), true) < 0 || strcmp(pw, pw2) != 0) {
			fprintf(stderr, "passwords do not match\n");
			return 1;
		}
		memset(pw2, 0, sizeof(pw2));
	}
	if (refused(pw, sizeof(pw))) {
		memset(pw, 0, sizeof(pw));
		return 1;
	}
	winpr_InitializeSSL(WINPR_SSL_INIT_DEFAULT);
	BYTE hash[16];
	if (!NTOWFv1A(pw, (UINT32)strlen(pw), hash)) {
		fprintf(stderr, "hashing failed\n");
		return 1;
	}
	memset(pw, 0, sizeof(pw));

	char dir[512], path[600], tmp[620];
	const char *xdg = getenv("XDG_CONFIG_HOME");
	if (xdg && *xdg)
		snprintf(dir, sizeof(dir), "%s/nexus-rdp", xdg);
	else
		snprintf(dir, sizeof(dir), "%s/.config/nexus-rdp", u->pw_dir);
	char *name = strrchr(dir, '/'); /* a new account may not have ~/.config yet */
	*name = 0;
	mkdir(dir, 0700);
	*name = '/';
	if (mkdir(dir, 0700) != 0 && errno != EEXIST)
		return not_saved(dir);
	snprintf(path, sizeof(path), "%s/sam", dir);
	snprintf(tmp, sizeof(tmp), "%s/.sam.tmp", dir);
	int fd = open(tmp, O_WRONLY | O_CREAT | O_TRUNC | O_CLOEXEC, 0600);
	if (fd < 0)
		return not_saved(tmp);
	FILE *f = fdopen(fd, "w");
	fprintf(f, "%s:::", u->pw_name);
	for (int i = 0; i < 16; i++)
		fprintf(f, "%02x", hash[i]);
	fprintf(f, ":::\n");
	if (fclose(f) != 0 || rename(tmp, path) != 0)
		return not_saved(path);
	fprintf(stderr, "saved NLA credential for '%s' in %s\n", u->pw_name, path);
	return 0;
}
