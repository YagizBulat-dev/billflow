import test from "node:test";
import assert from "node:assert/strict";
import type { Request as ExpressRequest, Response as ExpressResponse } from "express";
import {
  ALLOWED_BODY_FIELDS,
  createOpenRouterProxyHandler,
  OPENROUTER_BASE_URL,
  type OpenRouterProxyTimeouts,
} from "../open_router_proxy";

interface FakeResState {
  statusCode: number;
  headers: Record<string, string>;
  payload: unknown;
  sent: boolean;
  destroyed: boolean;
  raw: string;
  writtenChunks: string[];
  closeListeners: Array<() => void>;
}

function createRes(): { res: ExpressResponse; state: FakeResState } {
  const state: FakeResState = {
    statusCode: 200,
    headers: {},
    payload: undefined,
    sent: false,
    destroyed: false,
    raw: "",
    writtenChunks: [],
    closeListeners: [],
  };
  const res = {
    set(name: string, value: string) {
      state.headers[name.toLowerCase()] = value;
      return res;
    },
    status(code: number) {
      state.statusCode = code;
      return res;
    },
    json(payload: unknown) {
      state.payload = payload;
      state.sent = true;
      return res;
    },
    send(payload: unknown) {
      state.raw = String(payload ?? "");
      state.sent = true;
      return res;
    },
    write(chunk: unknown) {
      const text = Buffer.isBuffer(chunk) ? chunk.toString() : String(chunk);
      state.writtenChunks.push(text);
      state.raw += text;
      return true;
    },
    end() {
      state.sent = true;
      return res;
    },
    once(name: string, fn: () => void) {
      if (name === "close") {
        state.closeListeners.push(fn);
      }
      return res;
    },
    emit(name: string) {
      if (name === "close") {
        for (const fn of [...state.closeListeners]) {
          fn();
        }
      }
      return res;
    },
    destroy() {
      state.destroyed = true;
      state.sent = true;
      return res;
    },
    get destroyed() {
      return state.destroyed;
    },
    get writableEnded() {
      return state.sent;
    },
  } as unknown as ExpressResponse;
  return { res, state };
}

function createReq(overrides: Record<string, unknown> = {}): ExpressRequest {
  const headers: Record<string, string> = {
    authorization: "Bearer good-token",
    accept: "application/json",
  };
  const base: Record<string, unknown> = {
    method: "POST",
    path: "/v1/chat/completions",
    header: (name: string) => headers[name.toLowerCase()],
    body: {
      model: "deepseek/deepseek-v4-flash-0731",
      messages: [{ role: "user", content: "hi" }],
    },
  };
  return { ...base, ...overrides } as unknown as ExpressRequest;
}

function makeBody(chunks: string[]) {
  let index = 0;
  return {
    getReader() {
      return {
        read: async () => {
          if (index < chunks.length) {
            const value = new TextEncoder().encode(chunks[index]);
            index += 1;
            return { done: false as const, value };
          }
          return { done: true as const, value: undefined };
        },
        releaseLock() {
          /* no-op */
        },
      };
    },
  };
}

function makeUpstream(opts: {
  status?: number;
  contentType?: string;
  chunks?: string[];
  text?: string;
}) {
  return {
    status: opts.status ?? 200,
    headers: {
      get: (name: string) =>
        name.toLowerCase() === "content-type" ? (opts.contentType ?? "application/json") : null,
    },
    text: async () => opts.text ?? "",
    body: opts.chunks ? makeBody(opts.chunks) : null,
  } as unknown as Response;
}

/// Upstream that yields [firstChunk] once, then hangs forever — rejecting only
/// if [signal] aborts, exactly like a real fetch body under AbortController.
function makeStallingUpstream(signal: AbortSignal | null, firstChunk: string) {
  let first = true;
  const body = {
    getReader() {
      return {
        read: () => {
          if (first) {
            first = false;
            return Promise.resolve({
              done: false as const,
              value: new TextEncoder().encode(firstChunk),
            });
          }
          return new Promise<{ done: boolean; value?: Uint8Array }>(
            (_, reject) => {
              if (signal?.aborted) {
                reject(new DOMException("Aborted", "AbortError"));
                return;
              }
              signal?.addEventListener(
                "abort",
                () => reject(new DOMException("Aborted", "AbortError")),
                { once: true },
              );
            },
          );
        },
        releaseLock() {
          /* no-op */
        },
      };
    },
  };
  return {
    status: 200,
    headers: { get: () => "text/event-stream" },
    text: async () => "",
    body,
  } as unknown as Response;
}

/// Upstream whose body read() never resolves and never rejects (a fully wedged
/// socket).
function makeHangingUpstream() {
  const body = {
    getReader() {
      return {
        read: () => new Promise<{ done: boolean; value?: Uint8Array }>(() => {}),
        releaseLock() {
          /* no-op */
        },
      };
    },
  };
  return {
    status: 200,
    headers: { get: () => "text/event-stream" },
    text: async () => "",
    body,
  } as unknown as Response;
}

function defaultDeps(overrides: {
  fetchImpl?: (url: string, init: RequestInit) => Promise<Response>;
  getOpenRouterKey?: () => string | undefined;
  verifyIdToken?: (token: string) => Promise<unknown>;
  skipAuth?: boolean;
  timeouts?: Partial<OpenRouterProxyTimeouts>;
} = {}) {
  return {
    verifyIdToken: async (token: string) => {
      if (token !== "good-token") throw new Error("bad token");
      return { uid: "u1" };
    },
    getOpenRouterKey: () => "sk-test",
    fetchImpl: async (url: string, init: RequestInit) => {
      assert.equal(url, `${OPENROUTER_BASE_URL}/chat/completions`);
      assert.equal(init.method, "POST");
      const headers = init.headers as Record<string, string>;
      assert.equal(headers["Authorization"], "Bearer sk-test");
      assert.equal(headers["HTTP-Referer"], "https://billflow.app");
      const sentBody = JSON.parse(String(init.body));
      assert.equal(sentBody.model, "deepseek/deepseek-v4-flash-0731");
      return makeUpstream({ chunks: ["data: {\"ok\":true}\n\n", "data: [DONE]\n\n"] });
    },
    ...overrides,
  };
}

test("OPTIONS returns 204 with CORS headers", async () => {
  const { res, state } = createRes();
  const handler = createOpenRouterProxyHandler(defaultDeps());
  await handler(createReq({ method: "OPTIONS" }), res);
  assert.equal(state.statusCode, 204);
  assert.equal(state.headers["access-control-allow-origin"], "*");
  assert.equal(state.headers["access-control-allow-methods"], "GET, POST, OPTIONS");
});

test("non-GET/POST methods are rejected", async () => {
  const { res, state } = createRes();
  const handler = createOpenRouterProxyHandler(defaultDeps());
  await handler(createReq({ method: "DELETE" }), res);
  assert.equal(state.statusCode, 405);
});

test("missing Authorization is rejected with 401", async () => {
  const { res, state } = createRes();
  const handler = createOpenRouterProxyHandler(defaultDeps());
  await handler(
    createReq({ header: (name: string) => (name.toLowerCase() === "authorization" ? undefined : "application/json") }),
    res,
  );
  assert.equal(state.statusCode, 401);
});

test("invalid Firebase token is rejected with 401", async () => {
  const { res, state } = createRes();
  const handler = createOpenRouterProxyHandler(defaultDeps());
  await handler(
    createReq({
      header: (name: string) =>
        name.toLowerCase() === "authorization" ? "Bearer bogus" : "application/json",
    }),
    res,
  );
  assert.equal(state.statusCode, 401);
});

test("missing OPENROUTER_API_KEY returns 503", async () => {
  const { res, state } = createRes();
  const handler = createOpenRouterProxyHandler(defaultDeps({ getOpenRouterKey: () => undefined }));
  await handler(createReq(), res);
  assert.equal(state.statusCode, 503);
});

test("unsupported path returns 404", async () => {
  const { res, state } = createRes();
  const handler = createOpenRouterProxyHandler(defaultDeps());
  await handler(createReq({ path: "/v1/accounts/me" }), res);
  assert.equal(state.statusCode, 404);
});

test("unsupported body field returns 400", async () => {
  const { res, state } = createRes();
  const handler = createOpenRouterProxyHandler(defaultDeps());
  await handler(
    createReq({ body: { messages: [{ role: "user", content: "hi" }], evil: true } }),
    res,
  );
  assert.equal(state.statusCode, 400);
});

test("empty messages array returns 400", async () => {
  const { res, state } = createRes();
  const handler = createOpenRouterProxyHandler(defaultDeps());
  await handler(createReq({ body: { messages: [] } }), res);
  assert.equal(state.statusCode, 400);
});

test("successful POST forwards the body and streams the response", async () => {
  const { res, state } = createRes();
  const handler = createOpenRouterProxyHandler(defaultDeps());
  await handler(createReq(), res);
  assert.equal(state.statusCode, 200);
  assert.equal(state.sent, true);
  assert.deepEqual(state.writtenChunks, ["data: {\"ok\":true}\n\n", "data: [DONE]\n\n"]);
});

test("upstream failure returns 502 with a structured error", async () => {
  const { res, state } = createRes();
  const handler = createOpenRouterProxyHandler(
    defaultDeps({
      fetchImpl: async () => {
        throw new Error("ECONNREFUSED");
      },
    }),
  );
  await handler(createReq(), res);
  assert.equal(state.statusCode, 502);
  assert.deepEqual(state.payload, { error: { message: "Failed to reach the AI provider" } });
});

test("non-2xx upstream status is forwarded", async () => {
  const { res, state } = createRes();
  const handler = createOpenRouterProxyHandler(
    defaultDeps({
      fetchImpl: async () =>
        makeUpstream({
          status: 429,
          contentType: "application/json",
          text: "{\"error\":{\"message\":\"rate limited\"}}",
        }),
    }),
  );
  await handler(createReq(), res);
  assert.equal(state.statusCode, 429);
  assert.match(state.raw, /rate limited/);
});

test("every allowed body field is whitelisted", () => {
  for (const field of ["messages", "model", "stream", "temperature", "tools", "provider", "reasoning"]) {
    assert.ok(ALLOWED_BODY_FIELDS.has(field), `expected ${field} to be allowed`);
  }
});

test("skipAuth bypasses token verification", async () => {
  const { res, state } = createRes();
  const handler = createOpenRouterProxyHandler(
    defaultDeps({
      verifyIdToken: async () => {
        throw new Error("verifyIdToken should not be called when skipAuth is true");
      },
      skipAuth: true,
    })
  );
  // Request without Authorization header
  await handler(createReq({ header: () => undefined }), res);
  // Should NOT return 401 (auth required) - should proceed to upstream
  assert.notEqual(state.statusCode, 401);
  // Should succeed (200) because skipAuth bypasses auth and upstream mock returns 200
  assert.equal(state.statusCode, 200);
});

test("a body that stalls after headers is aborted by the end-to-end timeout", async () => {
  const { res, state } = createRes();
  const captured: { signal: AbortSignal | null } = { signal: null };
  const handler = createOpenRouterProxyHandler(
    defaultDeps({
      timeouts: { endToEndMs: 25, inactivityMs: 10_000 },
      fetchImpl: async (_url, init) => {
        captured.signal = init.signal ?? null;
        return makeStallingUpstream(init.signal ?? null, "data: {\"ok\":true}\n\n");
      },
    }),
  );
  await handler(createReq(), res);

  // The first chunk was forwarded before the stall...
  assert.deepEqual(state.writtenChunks, ["data: {\"ok\":true}\n\n"]);
  // ...then the end-to-end deadline fired, aborted the upstream, and tore the
  // client stream down instead of hanging (the old code cleared its timer the
  // moment headers arrived, so this test would never have returned).
  assert.equal(captured.signal?.aborted, true);
  assert.equal(state.destroyed, true);
});

test("a body that stops mid-stream is aborted by the inactivity timeout", async () => {
  const { res, state } = createRes();
  const captured: { signal: AbortSignal | null } = { signal: null };
  const handler = createOpenRouterProxyHandler(
    defaultDeps({
      timeouts: { endToEndMs: 10_000, inactivityMs: 25 },
      fetchImpl: async (_url, init) => {
        captured.signal = init.signal ?? null;
        return makeStallingUpstream(init.signal ?? null, "data: {\"ok\":true}\n\n");
      },
    }),
  );
  await handler(createReq(), res);

  assert.deepEqual(state.writtenChunks, ["data: {\"ok\":true}\n\n"]);
  assert.equal(captured.signal?.aborted, true);
  assert.equal(state.destroyed, true);
});

test("an upstream that never sends a body byte returns 502 on inactivity", async () => {
  const { res, state } = createRes();
  const captured: { signal: AbortSignal | null } = { signal: null };
  const handler = createOpenRouterProxyHandler(
    defaultDeps({
      timeouts: { endToEndMs: 10_000, inactivityMs: 25 },
      fetchImpl: async (_url, init) => {
        captured.signal = init.signal ?? null;
        return makeHangingUpstream();
      },
    }),
  );
  await handler(createReq(), res);

  // Nothing reached the client, so a structured error is still honest.
  assert.equal(state.statusCode, 502);
  assert.deepEqual(state.payload, { error: { message: "Upstream request timed out" } });
  assert.equal(captured.signal?.aborted, true);
});

test("a disconnected client aborts the upstream", async () => {
  const { res, state } = createRes();
  const captured: { signal: AbortSignal | null } = { signal: null };
  const handler = createOpenRouterProxyHandler(
    defaultDeps({
      timeouts: { endToEndMs: 10_000, inactivityMs: 10_000 },
      fetchImpl: async (_url, init) => {
        captured.signal = init.signal ?? null;
        return makeStallingUpstream(init.signal ?? null, "data: {\"ok\":true}\n\n");
      },
    }),
  );
  const pending = handler(createReq(), res);
  // Let the first chunk be written, then drop the client mid-stream.
  await new Promise((resolve) => setTimeout(resolve, 10));
  res.emit("close");
  await pending;

  assert.equal(captured.signal?.aborted, true);
  assert.equal(state.destroyed, true);
});

test("logs the request lifecycle without leaking tokens or prompts", async () => {
  const lines: string[] = [];
  const original = console.log;
  console.log = (...args: unknown[]) => {
    lines.push(args.map(String).join(" "));
  };
  try {
    const { res, state } = createRes();
    const handler = createOpenRouterProxyHandler(defaultDeps());
    await handler(createReq(), res);
    assert.equal(state.statusCode, 200);
  } finally {
    console.log = original;
  }

  const joined = lines.join("\n");
  // Lifecycle markers are present.
  assert.match(joined, /\[openRouterProxy\] request/);
  assert.match(joined, /\[openRouterProxy\] headers/);
  assert.match(joined, /\[openRouterProxy\] complete/);
  // Sanitized: no Firebase token, no Authorization header, no API key, no
  // request body, no user prompt content, no model id.
  assert.ok(!joined.includes("good-token"), "must not log the Firebase token");
  assert.ok(!joined.includes("Bearer"), "must not log the Authorization header");
  assert.ok(!joined.includes("sk-test"), "must not log the OpenRouter key");
  assert.ok(!joined.includes("deepseek"), "must not log the model id");
  assert.ok(!joined.includes('"hi"'), "must not log the user prompt");
  assert.ok(!joined.includes("messages"), "must not log the request body");
});
