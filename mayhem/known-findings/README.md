# Known upstream findings (reproducers, not targets)

Replay with the `-standalone` binary of the target (`/mayhem/<target>-standalone <input>`).

- `fuzz_markdown/heap-overflow-markdown.c139.input` (a single space): ASan heap-buffer-overflow read in
  `r2ai_markdown` (`src/markdown.c:139`, the `while (*p)` loop; a second site at `:249`).
- `fuzz_anthropic/segv-r_json_get-number.input` (`1`): SEGV in radare2's `r_json_get` (`json_parser.c:416`),
  reached from `r2ai_anthropic_parse_response` (`src/anthropic.c:135`, `r_json_get (j, "usage")`) when the
  top-level JSON is a number. `{"content":[],"usage":5}` crashes the same way. `[1]`, `"x"`, `null` and
  `true` do not. `src/acp.c` guards the same call with its `acp_get` helper; the Anthropic, Gemini-less
  message, OpenAI and Ollama parsers share the call pattern.

Not filed upstream from this session (no issue-tracker access); these files are the reproducers to attach.
