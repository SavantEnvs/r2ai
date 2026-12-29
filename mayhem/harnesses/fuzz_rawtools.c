// Text-form tool calls ("TOOL: name {json}") extracted from a model answer.
// The parser is static, so the translation unit includes the source file.
#include "../../src/rawtools.c"

int LLVMFuzzerTestOneInput(const uint8_t *data, size_t size) {
	char *text = malloc (size + 1);
	memcpy (text, data, size);
	text[size] = 0;
	char *name = NULL;
	char *args = NULL;
	bool found = parse_raw_tool_call (text, &name, &args);
	free (name);
	free (args);
	free (text);
	return found? 0: -1;
}
