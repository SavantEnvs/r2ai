// The network layer (src/http.c) is replaced by a mock, as upstream's own test/tool-roundtrip.c does:
// the provider code builds its real request, and the "server" answers with the fuzzer's bytes.
#include "r2ai_priv.h"

const uint8_t *r2ai_mock_data = NULL;
size_t r2ai_mock_len = 0;

char *r2ai_post(RCore *core, const char *name, const char *url, const char **headers, const char *data, int *code, char **error) {
	if (!r2ai_mock_data) {
		return NULL;
	}
	char *body = malloc (r2ai_mock_len + 1);
	memcpy (body, r2ai_mock_data, r2ai_mock_len);
	body[r2ai_mock_len] = 0;
	*code = 200;
	return body;
}

char *r2ai_http_get(RCore *core, const char *url, const char **headers, int *code, int *length) {
	return NULL;
}

R_API char *r2ai_http_post(RCore *core, const char *url, const char **headers, const char *data, int *code, int *rlen) {
	return NULL;
}
