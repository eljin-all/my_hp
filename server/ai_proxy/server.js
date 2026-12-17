import http from 'node:http';
import { Readable } from 'node:stream';

const PORT = Number(process.env.PORT || 8787);
const HOST = process.env.HOST || '0.0.0.0';
const UPSTREAM_BASE_URL = (
  process.env.OPENCODE_BASE_URL ||
  'https://opencode.ai/inference/go/openai/v1'
).replace(/\/+$/, '');
const UPSTREAM_API_KEY = (process.env.OPENCODE_API_KEY || '').trim();
const PROXY_TOKEN = (process.env.AI_PROXY_TOKEN || '').trim();
const DEFAULT_MODEL = process.env.OPENCODE_MODEL || 'deepseek-v4.1-flash';
const ALLOWED_MODELS = new Set(
  (process.env.ALLOWED_MODELS || DEFAULT_MODEL)
    .split(',')
    .map((value) => value.trim())
    .filter(Boolean),
);
const RATE_LIMIT_PER_MINUTE = Number(process.env.RATE_LIMIT_PER_MINUTE || 30);
const MAX_BODY_BYTES = Number(process.env.MAX_BODY_BYTES || 1024 * 1024);
const USER_AGENT = process.env.USER_AGENT || 'MyHP-AI-Proxy/1.0';
const REQUEST_TIMEOUT_MS = Number(process.env.REQUEST_TIMEOUT_MS || 45000);

// Простой per-IP token bucket (in-memory). Для нескольких инстансов
// замените на Redis/шлюз с распределённым лимитом.
const buckets = new Map();

function consumeRateLimit(ip) {
  if (!Number.isFinite(RATE_LIMIT_PER_MINUTE) || RATE_LIMIT_PER_MINUTE <= 0) {
    return { allowed: true, remaining: -1 };
  }
  const now = Date.now();
  const capacity = RATE_LIMIT_PER_MINUTE;
  const refillPerMs = capacity / 60000;
  const key = ip || 'unknown';
  let bucket = buckets.get(key);
  if (!bucket) {
    bucket = { tokens: capacity, updatedAt: now };
    buckets.set(key, bucket);
  }
  const elapsed = Math.max(0, now - bucket.updatedAt);
  bucket.tokens = Math.min(capacity, bucket.tokens + elapsed * refillPerMs);
  bucket.updatedAt = now;
  if (bucket.tokens < 1) {
    return { allowed: false, remaining: 0 };
  }
  bucket.tokens -= 1;
  return { allowed: true, remaining: Math.floor(bucket.tokens) };
}

setInterval(() => {
  const cutoff = Date.now() - 10 * 60000;
  for (const [ip, bucket] of buckets) {
    if (bucket.updatedAt < cutoff) buckets.delete(ip);
  }
}, 60000).unref();

function sendJson(res, status, payload, extraHeaders = {}) {
  const body = JSON.stringify(payload);
  res.writeHead(status, {
    'Content-Type': 'application/json; charset=utf-8',
    'Cache-Control': 'no-store',
    ...extraHeaders,
  });
  res.end(body);
}

function unauthorized(res) {
  sendJson(res, 401, {
    error: {
      message: 'AI proxy token missing or invalid.',
      type: 'authentication_error',
    },
  });
}

function clientIp(req) {
  const forwarded = req.headers['x-forwarded-for'];
  if (typeof forwarded === 'string' && forwarded.length > 0) {
    return forwarded.split(',')[0].trim();
  }
  return req.socket.remoteAddress || 'unknown';
}

function readJsonBody(req) {
  return new Promise((resolve, reject) => {
    const chunks = [];
    let size = 0;
    req.on('data', (chunk) => {
      size += chunk.length;
      if (size > MAX_BODY_BYTES) {
        reject(Object.assign(new Error('Payload too large'), { status: 413 }));
        req.destroy();
        return;
      }
      chunks.push(chunk);
    });
    req.on('end', () => {
      try {
        const raw = Buffer.concat(chunks).toString('utf8');
        if (!raw.trim()) {
          reject(Object.assign(new Error('Empty body'), { status: 400 }));
          return;
        }
        const parsed = JSON.parse(raw);
        if (!parsed || typeof parsed !== 'object' || Array.isArray(parsed)) {
          reject(Object.assign(new Error('JSON object expected'), { status: 400 }));
          return;
        }
        resolve(parsed);
      } catch {
        reject(Object.assign(new Error('Invalid JSON'), { status: 400 }));
      }
    });
    req.on('error', () => {
      reject(Object.assign(new Error('Request stream error'), { status: 400 }));
    });
  });
}

function isAuthorized(req) {
  if (!PROXY_TOKEN) return true;
  const header = req.headers.authorization || '';
  if (!header.startsWith('Bearer ')) return false;
  const token = header.slice('Bearer '.length).trim();
  if (!token || token.length !== PROXY_TOKEN.length) return false;
  // Сравнение без раннего выхода по длине/символам.
  let diff = 0;
  for (let i = 0; i < token.length; i += 1) {
    diff |= token.charCodeAt(i) ^ PROXY_TOKEN.charCodeAt(i);
  }
  return diff === 0;
}

async function handleChat(req, res) {
  if (!UPSTREAM_API_KEY) {
    sendJson(res, 503, {
      error: {
        message: 'AI proxy is not configured: OPENCODE_API_KEY is missing.',
        type: 'configuration_error',
      },
    });
    return;
  }
  if (!isAuthorized(req)) {
    unauthorized(res);
    return;
  }

  const limit = consumeRateLimit(clientIp(req));
  const rateHeaders = {
    'X-RateLimit-Limit': String(RATE_LIMIT_PER_MINUTE),
    'X-RateLimit-Remaining': String(Math.max(0, limit.remaining)),
  };
  if (!limit.allowed) {
    sendJson(
      res,
      429,
      {
        error: {
          message: 'Rate limit exceeded. Try again later.',
          type: 'rate_limit_error',
        },
      },
      { ...rateHeaders, 'Retry-After': '60' },
    );
    return;
  }

  let body;
  try {
    body = await readJsonBody(req);
  } catch (error) {
    sendJson(res, error.status || 400, {
      error: { message: error.message || 'Bad request', type: 'invalid_request_error' },
    });
    return;
  }

  const messages = body.messages;
  if (!Array.isArray(messages) || messages.length === 0) {
    sendJson(res, 400, {
      error: { message: 'messages[] is required', type: 'invalid_request_error' },
    });
    return;
  }
  if (messages.length > 40) {
    sendJson(res, 400, {
      error: { message: 'Too many messages', type: 'invalid_request_error' },
    });
    return;
  }
  for (const message of messages) {
    if (
      !message ||
      typeof message !== 'object' ||
      !['system', 'user', 'assistant'].includes(message.role) ||
      typeof message.content !== 'string' ||
      message.content.length > 64000
    ) {
      sendJson(res, 400, {
        error: { message: 'Invalid message format', type: 'invalid_request_error' },
      });
      return;
    }
  }

  const requestedModel =
    typeof body.model === 'string' && body.model.trim()
      ? body.model.trim()
      : DEFAULT_MODEL;
  const model = ALLOWED_MODELS.has(requestedModel)
    ? requestedModel
    : DEFAULT_MODEL;

  const upstreamPayload = {
    model,
    messages,
    stream: body.stream === true,
    temperature:
      typeof body.temperature === 'number'
        ? Math.min(2, Math.max(0, body.temperature))
        : 0.2,
    max_tokens:
      typeof body.max_tokens === 'number'
        ? Math.min(8000, Math.max(1, Math.floor(body.max_tokens)))
        : 4000,
  };
  if (
    body.response_format &&
    typeof body.response_format === 'object' &&
    body.response_format.type === 'json_object'
  ) {
    upstreamPayload.response_format = { type: 'json_object' };
  }

  const controller = new AbortController();
  const timeout = setTimeout(() => controller.abort(), REQUEST_TIMEOUT_MS);
  let clientClosed = false;
  res.on('close', () => {
    clientClosed = true;
    controller.abort();
  });

  try {
    const upstream = await fetch(`${UPSTREAM_BASE_URL}/chat/completions`, {
      method: 'POST',
      headers: {
        Authorization: `Bearer ${UPSTREAM_API_KEY}`,
        'Content-Type': 'application/json',
        'User-Agent': USER_AGENT,
        Accept: upstreamPayload.stream ? 'text/event-stream' : 'application/json',
      },
      body: JSON.stringify(upstreamPayload),
      signal: controller.signal,
    });

    if (!upstream.ok) {
      let errorBody = '';
      try {
        errorBody = await upstream.text();
      } catch {
        errorBody = '';
      }
      const safeMessage =
        upstream.status === 401
          ? 'AI provider rejected server key.'
          : upstream.status === 403
            ? 'AI provider subscription/limit issue.'
            : upstream.status === 429
              ? 'AI provider rate limit exceeded.'
              : `AI provider error ${upstream.status}.`;
      if (!res.headersSent) {
        sendJson(
          res,
          upstream.status,
          { error: { message: safeMessage, type: 'upstream_error' } },
          rateHeaders,
        );
      }
      if (errorBody) {
        console.warn(
          `[ai-proxy] upstream ${upstream.status} for model ${model} (${errorBody.length} bytes)`,
        );
      }
      return;
    }

    const contentType =
      upstream.headers.get('content-type') || 'application/json';
    res.writeHead(200, {
      'Content-Type': contentType,
      'Cache-Control': 'no-store',
      'X-Accel-Buffering': 'no',
      ...rateHeaders,
    });
    if (!upstream.body) {
      res.end();
      return;
    }
    const nodeStream = Readable.fromWeb(upstream.body);
    nodeStream.on('error', () => {
      if (!clientClosed) res.destroy();
    });
    nodeStream.pipe(res);
  } catch (error) {
    if (clientClosed) return;
    if (!res.headersSent) {
      const aborted = error?.name === 'AbortError';
      sendJson(res, aborted ? 504 : 502, {
        error: {
          message: aborted
            ? 'AI provider timeout.'
            : 'Failed to reach AI provider.',
          type: 'upstream_error',
        },
      });
    } else {
      res.destroy();
    }
  } finally {
    clearTimeout(timeout);
  }
}

const server = http.createServer(async (req, res) => {
  const url = new URL(req.url || '/', `http://${req.headers.host || 'localhost'}`);
  if (req.method === 'GET' && url.pathname === '/health') {
    sendJson(res, 200, {
      ok: true,
      configured: Boolean(UPSTREAM_API_KEY),
      authRequired: Boolean(PROXY_TOKEN),
      model: DEFAULT_MODEL,
    });
    return;
  }
  if (
    req.method === 'POST' &&
    (url.pathname === '/v1/chat/completions' ||
      url.pathname === '/chat/completions')
  ) {
    await handleChat(req, res);
    return;
  }
  sendJson(res, 404, {
    error: { message: 'Not found', type: 'invalid_request_error' },
  });
});

server.requestTimeout = 0;
server.headersTimeout = 15000;
server.listen(PORT, HOST, () => {
  console.log(
    `[ai-proxy] listening on http://${HOST}:${PORT} | upstream=${UPSTREAM_BASE_URL} | key=${UPSTREAM_API_KEY ? 'set' : 'missing'} | token=${PROXY_TOKEN ? 'set' : 'off'}`,
  );
});

function shutdown() {
  server.close(() => process.exit(0));
  setTimeout(() => process.exit(0), 5000).unref();
}
process.on('SIGINT', shutdown);
process.on('SIGTERM', shutdown);
