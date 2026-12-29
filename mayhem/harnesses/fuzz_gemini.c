// Gemini (and vertex) response JSON: candidates, parts, functionCall.
#include "r2ai_priv.h"

int LLVMFuzzerTestOneInput(const uint8_t *data, size_t size) {
	char *json = malloc (size + 1);
	memcpy (json, data, size);
	json[size] = 0;
	char *error = NULL;
	R2AI_ChatResponse *res = r2ai_gemini_parse (json, &error);
	free (json);
	free (error);
	if (!res) {
		return -1;
	}
	r2ai_chat_response_free (res);
	return 0;
}
