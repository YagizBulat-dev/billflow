import type { Request as ExpressRequest, Response as ExpressResponse } from "express";

/**
 * OpenRouter OpenAI-compatible upstream used by the authenticated proxy.
 */
export const OPENROUTER_BASE_URL = "https://openrouter.ai/api/v1";

/**
 * Only these OpenRouter paths may be proxied. Everything else is rejected so
 * the function can never be abused as a general HTTP forwarder.
 */
export const ALLOWED_PATHS: ReadonlySet<string> = new Set([
  "/chat/completions",
  "/responses",
  "/models",
]);

/**
 * Whitelist of chat-completion body fields the client may pass through.
 * Unknown fields are rejected instead of being forwarded blindly.
 */
export const ALLOWED_BODY_FIELDS: ReadonlySet<string> = new Set([
  "messages",
  "model",
  "stream",
  "temperature",
  "top_p",
  "max_tokens",
  "max_completion_tokens",
  "stop",
  "tools",
  "tool_choice",
  "response_format",
  "presence_penalty",
  "frequency_penalty",
  "seed",
  "logprobs",
  "provider",
  "reasoning",
  "reasoning_effort",
  "stream_options",
]);

/**
 * End-to-end budget for ONE proxied request: from the moment we start the
 * upstream call until its last byte is forwarded (or it is torn down). It is
 * set shortly below the Flutter client's 2-minute request timeout so we can
 * return a structured error instead of a socket hang when the provider
 * stalls. Unlike a connect-only timer, it keeps running while the SSE body
 * streams, so a body that stalls after headers cannot hold the function open.
 */
export const UPSTREAM_TIMEOUT_MS = 115_000;

/**
 * Longest silence allowed between upstream body chunks once headers are in.
 * OpenRouter emits a chunk roughly every few seconds for a busy model, so 30s
 * of nothing means the upstream is wedged and worth aborting even before the
 * end-to-end deadline. Coherent: strictly smaller than [UPSTREAM_TIMEOUT_MS].
 */
export const STREAM_INACTIVITY_MS = 30_000;

/** Injectable timeout budgets so tests need not wait the production defaults. */
export interface OpenRouterProxyTimeouts {
  endToEndMs: number;
  inactivityMs: number;
}

export interface OpenRouterProxyDeps {
  /** Verifies a Firebase ID token; rejects when it is not a valid token. */
  verifyIdToken(token: string): Promise<unknown>;
  /** Returns the OpenRouter API key from the runtime env / Secret Manager. */
  getOpenRouterKey(): string | undefined;
  /** Injectable fetch, replaced with a stub in tests. */
  fetchImpl(input: string | URL, init?: RequestInit): Promise<Response>;
  /** When true (emulator mode), skip token verification and read API key from env. */
  skipAuth?: boolean;
  /** Overrides for [OpenRouterProxyTimeouts]; production defaults when absent. */
  timeouts?: Partial<OpenRouterProxyTimeouts>;
}

/**
 * Races [promise] against a silence budget. On timeout, [onTimeout] fires
 * (which must tear the underlying work down) and the race rejects so the
 * caller can decide whether the stream is still salvageable.
 */
function withInactivity<T>(
  promise: Promise<T>,
  ms: number,
  onTimeout: () => void,
): Promise<T> {
  let timer: NodeJS.Timeout | undefined;
  const timeoutPromise = new Promise<never>((_, reject) => {
    timer = setTimeout(() => {
      onTimeout();
      reject(new Error("Upstream stream inactive"));
    }, ms);
  });
  return Promise.race([promise, timeoutPromise]).finally(() => {
    if (timer) clearTimeout(timer);
  });
}

function writeError(
  res: ExpressResponse,
  status: number,
  message: string,
): void {
  if (res.writableEnded) return;
  res.status(status).json({ error: { message } });
}

/**
 * Builds the `openRouterProxy` HTTP handler with injectable dependencies so
 * auth, config and networking can be unit-tested without Firebase.
 *
 * Protocol (matching the Flutter client in
 * `lib/shared/services/firebase_openrouter_transport.dart`):
 *   POST {base}/openRouterProxy/v1/chat/completions
 *   Authorization: Bearer <Firebase ID token>
 */
export function createOpenRouterProxyHandler(deps: OpenRouterProxyDeps) {
  const endToEndMs = deps.timeouts?.endToEndMs ?? UPSTREAM_TIMEOUT_MS;
  const inactivityMs = deps.timeouts?.inactivityMs ?? STREAM_INACTIVITY_MS;

  return async (req: ExpressRequest, res: ExpressResponse): Promise<void> => {
    res.set("Access-Control-Allow-Origin", "*");
    res.set("Access-Control-Allow-Headers", "Content-Type, Authorization, HTTP-Referer, X-Title");
    res.set("Access-Control-Allow-Methods", "GET, POST, OPTIONS");

    if (req.method === "OPTIONS") {
      res.status(204).send();
      return;
    }

    if (req.method !== "GET" && req.method !== "POST") {
      writeError(res, 405, "Method not allowed");
      return;
    }

    // Skip Firebase Auth verification in emulator mode.
    if (!deps.skipAuth) {
      const authorization = req.header("authorization");
      const token = authorization?.startsWith("Bearer ")
        ? authorization.slice("Bearer ".length)
        : null;
      if (!token) {
        writeError(res, 401, "Authentication required");
        return;
      }

      try {
        await deps.verifyIdToken(token);
      } catch {
        writeError(res, 401, "Invalid Firebase token");
        return;
      }
    }

    const openRouterKey = deps.getOpenRouterKey();
    if (!openRouterKey) {
      writeError(res, 503, "AI proxy is not configured");
      return;
    }

    const rawPath = req.path || "/chat/completions";
    const requestPath = rawPath.replace(/^\/v1/, "") || "/chat/completions";
    if (!ALLOWED_PATHS.has(requestPath)) {
      writeError(res, 404, `Unsupported path: ${requestPath}`);
      return;
    }

    // Request lifecycle diagnostics — sanitized on purpose. Only the method
    // and the whitelisted path are logged; never the Authorization header,
    // the Firebase ID token, the request body, or any user prompt content.
    console.log(
      `[openRouterProxy] request method=${req.method} path=${requestPath}`,
    );

    let body: Record<string, unknown> | undefined;
    if (req.method === "POST") {
      const raw = req.body;
      if (raw === undefined || raw === null || typeof raw !== "object" || Array.isArray(raw)) {
        writeError(res, 400, "A JSON object body is required");
        return;
      }
      body = raw as Record<string, unknown>;
      for (const key of Object.keys(body)) {
        if (!ALLOWED_BODY_FIELDS.has(key)) {
          writeError(res, 400, `Unsupported field: ${key}`);
          return;
        }
      }
      const messages = body.messages;
      if (messages !== undefined && (!Array.isArray(messages) || messages.length === 0)) {
        writeError(res, 400, "messages must be a non-empty array");
        return;
      }
    }

    const controller = new AbortController();
    const startedAt = Date.now();
    let timeoutReason: string | null = null;
    // One end-to-end deadline for the WHOLE exchange. Cleared only in the
    // finally below, so it covers the SSE body stream — not just the connect.
    // On fire it aborts the upstream fetch, which rejects the body reader and
    // lets us tear the client stream down too.
    const endToEndTimer = setTimeout(() => {
      timeoutReason = "end_to_end";
      controller.abort();
    }, endToEndMs);

    let upstream: Response;
    try {
      upstream = await deps.fetchImpl(`${OPENROUTER_BASE_URL}${requestPath}`, {
        method: req.method,
        headers: {
          "Content-Type": "application/json",
          Accept: req.header("accept") ?? "application/json",
          Authorization: `Bearer ${openRouterKey}`,
          "HTTP-Referer": "https://billflow.app",
          "X-Title": "BillFlow",
        },
        body: req.method === "POST" ? JSON.stringify(body) : undefined,
        signal: controller.signal,
      });
    } catch (err) {
      clearTimeout(endToEndTimer);
      const timedOut = err instanceof Error && err.name === "AbortError";
      console.log(
        `[openRouterProxy] connect_failed method=${req.method} path=${requestPath} ` +
          `error=${timedOut ? "timeout" : "network"} ` +
          `durationMs=${Date.now() - startedAt}`,
      );
      const message = timedOut
        ? "Upstream request timed out"
        : "Failed to reach the AI provider";
      writeError(res, 502, message);
      return;
    }

    res.status(upstream.status);
    const contentType = upstream.headers.get("content-type");
    if (contentType) {
      res.set("Content-Type", contentType);
    }
    console.log(
      `[openRouterProxy] headers method=${req.method} path=${requestPath} ` +
        `status=${upstream.status} durationMs=${Date.now() - startedAt}`,
    );

    // If the client goes away before we finish, stop pulling upstream bytes so
    // a dead client does not keep a model call running to completion.
    let finished = false;
    res.once("close", () => {
      if (!finished) {
        controller.abort();
      }
    });

    // True once the client has received at least one byte: from then on a
    // timeout can no longer be reported as a JSON error and must destroy the
    // stream instead.
    let bytesSentToClient = false;
    let bytes = 0;

    try {
      if (upstream.body === null) {
        const text = await upstream.text();
        if (res.writableEnded) return;
        bytesSentToClient = true;
        res.send(text);
      } else {
        const reader = upstream.body.getReader();
        try {
          while (true) {
            // Each read gets its own silence budget, so a body that stops
            // mid-stream is aborted even before the end-to-end deadline.
            const chunk = await withInactivity(
              reader.read(),
              inactivityMs,
              () => {
                timeoutReason = "inactivity";
                controller.abort();
              },
            );
            if (chunk.done) break;
            if (res.writableEnded) return;
            res.write(Buffer.from(chunk.value));
            bytesSentToClient = true;
            bytes += chunk.value.length;
          }
        } finally {
          reader.releaseLock();
        }
        if (!res.writableEnded) res.end();
      }
      finished = true;
      console.log(
        `[openRouterProxy] complete method=${req.method} path=${requestPath} ` +
          `status=${upstream.status} bytes=${bytes} ` +
          `durationMs=${Date.now() - startedAt}`,
      );
    } catch (err) {
      const reason = timeoutReason ?? (err instanceof Error ? err.name : "unknown");
      console.log(
        `[openRouterProxy] stream_error method=${req.method} path=${requestPath} ` +
          `status=${upstream.status} error=${reason} ` +
          `durationMs=${Date.now() - startedAt}`,
      );
      if (!bytesSentToClient && !res.writableEnded) {
        // Nothing reached the client yet: a structured error is still honest.
        writeError(
          res,
          502,
          timeoutReason !== null
            ? "Upstream request timed out"
            : "Stream interrupted",
        );
      } else {
        // Mid-stream: force the connection closed so the client's own SSE
        // inactivity handling sees a definite end instead of a hang.
        res.destroy();
      }
    } finally {
      finished = true;
      clearTimeout(endToEndTimer);
      controller.abort();
    }
  };
}
