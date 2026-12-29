// OpenAI-compatible chat response (and, built with -DOLLAMA, the native Ollama /api/chat response)
// parsed by the real r2ai_openai(): request building, the mocked POST, response parsing, tool calls.
#include "r2ai_priv.h"

extern const uint8_t *r2ai_mock_data;
extern size_t r2ai_mock_len;

static RCore *core;
static RCorePluginSession cps;

int LLVMFuzzerInitialize(int *argc, char ***argv) {
	r_log_set_quiet (true);
	core = r_core_new ();
	cps.core = core;
	if (!r2ai_init (&cps)) {
		abort ();
	}
	r_cons_set_interactive (core->cons, false);
#ifdef OLLAMA
	r_config_set (core->config, "r2ai.baseurl", "http://fixture.invalid/api");
#endif
	return 0;
}

int LLVMFuzzerTestOneInput(const uint8_t *data, size_t size) {
	char *error = NULL;
	RList *messages = r2ai_msgs_new ();
	R2AI_Message user = { .role = "user", .content = "hello" };
	r2ai_msgs_add (messages, &user);
	R2AIArgs args = {
		.model = "gpt-4o",
#ifdef OLLAMA
		.provider = "ollama",
#else
		.provider = "openai",
#endif
		.system_prompt = "system",
		.messages = messages,
		.thinking_budget = -1,
		.error = &error,
	};
	r2ai_mock_data = data;
	r2ai_mock_len = size;
	R2AI_ChatResponse *res = r2ai_openai (&cps, args);
	r2ai_mock_data = NULL;
	r2ai_msgs_free (messages);
	free (error);
	if (!res) {
		return -1;
	}
	r2ai_chat_response_free (res);
	return 0;
}
