# Curl Command Explanation & Ollama Connection

This document explains the curl commands used in `run_query.sh` (Step 1) and how Ollama connects to the pipeline.

---

## Part 1: Step 1 Curl Command Explained (Lines 10–16)

### Line 10: `echo "Step 1: Getting intent..."`

Prints a progress message so you know the script is running Step 1.

---

### Lines 11–14: The curl command

```bash
RESP1=$(curl -s -X POST http://localhost:11434/api/chat \
  -H "Content-Type: application/json" \
  -d "$(jq -n --rawfile sys schema_and_instructions.txt --arg q "$QUESTION" \
    '{model: "llama3.1:8b", stream: false, messages: [{role: "system", content: $sys}, {role: "user", content: ("User question: " + $q)}]}')")
```

#### What `curl` does

`curl` is a command-line tool that sends HTTP requests. Here it sends a **POST** request to Ollama’s chat API.

| Option | Meaning |
|--------|---------|
| `-s` | Silent mode (no progress bar or extra output) |
| `-X POST` | Use the POST HTTP method |
| `http://localhost:11434/api/chat` | The URL of Ollama’s chat API |
| `-H "Content-Type: application/json"` | Tells the server we’re sending JSON |
| `-d "..."` | The request body (the JSON payload) |

#### What `jq` does

`jq` builds the JSON body we pass to `-d`. It reads your files and variables and outputs a single JSON string.

| Part | Meaning |
|------|---------|
| `jq -n` | Don’t read any input – build JSON from scratch |
| `--rawfile sys schema_and_instructions.txt` | Read the entire file into variable `$sys` |
| `--arg q "$QUESTION"` | Put your question into variable `$q` |
| `'{model: "llama3.1:8b", stream: false, messages: [...]}'` | The JSON template |

The template uses `$sys` for the system prompt (content of `schema_and_instructions.txt`) and `$q` for the user question.

#### What the final JSON looks like

```json
{
  "model": "llama3.1:8b",
  "stream": false,
  "messages": [
    {
      "role": "system",
      "content": "You are a strict intent classifier... [full schema_and_instructions.txt]"
    },
    {
      "role": "user",
      "content": "User question: How many patients had glaucoma?"
    }
  ]
}
```

So we’re sending the system prompt (schema + instructions) and the user question to Ollama’s chat API.

#### Why use `jq` instead of embedding the JSON directly?

- The system prompt is long and contains special characters.
- `jq` handles escaping and quoting correctly.
- It keeps the JSON valid and avoids shell escaping issues.

---

### Line 15: `INTENT_JSON=$(echo "$RESP1" | jq -r '.message.content')`

`RESP1` is the full JSON response from Ollama. We only need the model’s reply text.

| Part | Meaning |
|------|---------|
| `echo "$RESP1"` | Pass the response into `jq` |
| `jq -r '.message.content'` | Extract the value at `message.content` (the model’s text) |
| `-r` | Raw output (no extra quotes) |

So `INTENT_JSON` holds the model’s intent JSON string.

---

### Line 16: `echo "$INTENT_JSON" > intent.json`

Writes the intent JSON to `intent.json` for the next steps to use.

---

### Summary table

| Line | Action |
|------|--------|
| 10 | Print status message |
| 11–14 | POST to Ollama with system prompt + user question; store full response in `RESP1` |
| 15 | Extract the model’s reply into `INTENT_JSON` |
| 16 | Save `INTENT_JSON` to `intent.json` |

---

## Part 2: How is Ollama Connected? Is the URL Generic?

### How is Ollama "connected"?

There’s no special import or connection logic. Ollama is a **local HTTP server** on your Mac. When you open the Ollama app, it:

1. Starts a web server on `localhost:11434`
2. Listens for HTTP requests
3. Responds to them using its built-in LLM

The script “connects” by making **regular HTTP requests** to that server. `curl` sends a POST request with JSON to `http://localhost:11434/api/chat` and receives JSON back. That’s the entire connection.

```
┌─────────────────┐                    ┌─────────────────┐
│  run_query.sh   │  HTTP POST (curl)   │  Ollama server  │
│                 │ ─────────────────► │  (localhost)    │
│  Your machine   │  JSON request       │  Your machine   │
│                 │ ◄─────────────────  │                 │
│                 │  JSON response      │  Runs LLM       │
└─────────────────┘                    └─────────────────┘
```

No SDK, no import, no network setup. As long as Ollama is running and listening on `localhost:11434`, the script can talk to it.

---

### Is `http://localhost:11434/api/chat` generic?

Yes. It’s the **default Ollama API** URL and endpoint.

| Part | Meaning |
|------|---------|
| `localhost` | Your own machine |
| `11434` | Default port Ollama uses |
| `/api/chat` | Chat completion endpoint (conversation-style) |

So any app (curl, Python, JavaScript, etc.) can call Ollama by sending HTTP requests to that URL. The `/api/chat` endpoint is one of Ollama’s standard API endpoints.

---

### Other common Ollama endpoints

- `/api/chat` – chat completion (what we use)
- `/api/generate` – non-chat completion
- `/api/tags` – list installed models
- `/api/pull` – download a model

---

### What if Ollama isn’t running?

If the server isn’t running, curl will fail with something like:

```
curl: (7) Failed to connect to localhost port 11434 after 0 ms: Connection refused
```

The “connection” is plain HTTP: curl asks for a page at that URL; if Ollama is running, it responds; if not, the request fails.

---

### Summary

- **Connection**: Ollama runs as a local HTTP server; the script connects by sending HTTP requests (via `curl`).
- **No import**: No Python/JS imports needed.
- **URL**: `http://localhost:11434/api/chat` is the standard Ollama chat endpoint when running locally.
