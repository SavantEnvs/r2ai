// Message storage and serialization: a provider response is parsed, appended to the conversation
// (deep copy of content blocks and tool calls), serialized for OpenAI and Anthropic, trimmed and freed.
// The first byte picks the provider whose parser builds the message; the rest is that provider's JSON.
#include "r2ai_priv.h"

int LLVMFuzzerTestOneInput(const uint8_t *data, size_t size) {
	if (size < 1) {
		return -1;
	}
	char *json = malloc (size);
	memcpy (json, data + 1, size - 1);
	json[size - 1] = 0;
	char *error = NULL;
	R2AI_ChatResponse *res = (data[0] & 1)? r2ai_gemini_parse (json, &error): r2ai_anthropic_parse_response (json, &error);
	free (json);
	free (error);
	if (!res) {
		return -1;
	}
	RList *msgs = r2ai_msgs_new ();
	if (res->message) {
		r2ai_msgs_add (msgs, res->message);
		r2ai_msgs_add (msgs, res->message);
	}
	char *a = r2ai_msgs_to_json (msgs, false);
	char *b = r2ai_msgs_to_json (msgs, true);
	char *c = r2ai_msgs_to_anthropic_json (msgs);
	free (a);
	free (b);
	free (c);
	r2ai_delete_last_messages (msgs, 1);
	r2ai_msgs_free (msgs);
	r2ai_chat_response_free (res);
	return 0;
}
