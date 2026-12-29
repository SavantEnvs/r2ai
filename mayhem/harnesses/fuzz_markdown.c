// Markdown renderer for LLM output.
#include "r2ai_priv.h"
#include "markdown.h"

int LLVMFuzzerTestOneInput(const uint8_t *data, size_t size) {
	char *text = malloc (size + 1);
	memcpy (text, data, size);
	text[size] = 0;
	RMarkdown md;
	r2ai_markdown_init (&md);
	char *out = r2ai_markdown (&md, text);
	free (out);
	free (text);
	return 0;
}
