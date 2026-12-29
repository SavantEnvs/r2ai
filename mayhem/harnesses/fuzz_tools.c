// Tool definitions: the OpenAI function-list JSON (r2ai.async.tools, also as "base64:..."), then the
// serializers for both providers.
#include "r2ai_priv.h"

int LLVMFuzzerInitialize(int *argc, char ***argv) {
	r_log_set_quiet (true);
	return 0;
}

static void roundtrip(RList *tools) {
	char *a = r2ai_tools_to_openai_json (tools);
	char *b = r2ai_tools_to_anthropic_json (tools);
	free (a);
	free (b);
	r2ai_tools_free (tools);
}

int LLVMFuzzerTestOneInput(const uint8_t *data, size_t size) {
	char *text = malloc (size + 1);
	memcpy (text, data, size);
	text[size] = 0;
	RList *tools = r2ai_tools_parse (text);
	RList *frontend = r2ai_frontend_tools_parse (text);
	free (text);
	if (tools) {
		roundtrip (tools);
	}
	if (frontend) {
		roundtrip (frontend);
	}
	return (tools || frontend)? 0: -1;
}
