// Prompt files (front matter + body) read from disk by parse_prompt_file.
#include "r2ai_priv.h"
#include <unistd.h>

int LLVMFuzzerInitialize(int *argc, char ***argv) {
	r_log_set_quiet (true);
	return 0;
}

int LLVMFuzzerTestOneInput(const uint8_t *data, size_t size) {
	const char *tmp = getenv ("TMPDIR");
	char path[4096];
	snprintf (path, sizeof (path), "%s/r2ai-prompt-XXXXXX", tmp? tmp: "/tmp");
	int fd = mkstemp (path);
	if (fd < 0) {
		abort ();
	}
	size_t off = 0;
	while (off < size) {
		ssize_t n = write (fd, data + off, size - off);
		if (n <= 0) {
			abort ();
		}
		off += n;
	}
	close (fd);
	R2AIPrompt *prompt = parse_prompt_file (path);
	unlink (path);
	if (!prompt) {
		return -1;
	}
	r2aiprompt_free (prompt);
	return 0;
}
