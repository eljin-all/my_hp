import assert from 'node:assert/strict';
import { spawn } from 'node:child_process';
import http from 'node:http';
import test from 'node:test';
import { once } from 'node:events';

const UPSTREAM_PORT = 18787;
const PROXY_PORT = 18788;
const UPSTREAM_KEY = 'test-upstream-key';
const PROXY_TOKEN = 'test-proxy-token';

function startMockUpstream() {
  const seen = [];
  const server = http.createServer((req, res) => {
    if (req.method !== 'POST' || req.url !== '/chat/completions') {
      res.writeHead(404);
      res.end();
      return;
    }
    const chunks = [];
    req.on('data', (c) => chunks.push(c));
    req.on('end', () => {
      const body = JSON.parse(Buffer.concat(chunks).toString('utf8'));
      seen.push({ headers: req.headers, body });
      if (req.headers.authorization !== `Bearer ${UPSTREAM_KEY}`) {
        res.writeHead(401, { 'Content-Type': 'application/json' });
        res.end(JSON.stringify({ error: { message: 'bad key' } }));
        return;
      }
      if (body.stream) {
        res.writeHead(200, {
          'Content-Type': 'text/event-stream',
          'Cache-Control': 'no-cache',
        });
        const first = JSON.stringify({
          choices: [{ delta: { content: '{"reply":' } }],
        });
        const second = JSON.stringify({
          choices: [{ delta: { content: '"ok"}' } }],
        });
        res.write(`data: ${first}\n\n`);
        res.write(`data: ${second}\n\n`);
        res.end('data: [DONE]\n\n');
        return;
      }
      res.writeHead(200, { 'Content-Type': 'application/json' });
      res.end(
        JSON.stringify({
          choices: [{ message: { content: '{"reply":"ok"}' } }],
        }),
      );
    });
  });
  return { server, seen };
}

test('AI proxy: health, auth, JSON, SSE streaming и фильтр моделей', async (t) => {
  const upstream = startMockUpstream();
  upstream.server.listen(UPSTREAM_PORT, '127.0.0.1');
  await once(upstream.server, 'listening');

  const proxy = spawn(process.execPath, ['server.js'], {
    cwd: new URL('.', import.meta.url),
    env: {
      ...process.env,
      HOST: '127.0.0.1',
      PORT: String(PROXY_PORT),
      OPENCODE_API_KEY: UPSTREAM_KEY,
      OPENCODE_BASE_URL: `http://127.0.0.1:${UPSTREAM_PORT}`,
      OPENCODE_MODEL: 'deepseek-v4.1-flash',
      ALLOWED_MODELS: 'deepseek-v4.1-flash',
      AI_PROXY_TOKEN: PROXY_TOKEN,
      RATE_LIMIT_PER_MINUTE: '100',
    },
    stdio: ['ignore', 'pipe', 'pipe'],
  });
  let logs = '';
  proxy.stdout.on('data', (d) => (logs += d.toString()));
  proxy.stderr.on('data', (d) => (logs += d.toString()));

  t.after(async () => {
    proxy.kill();
    upstream.server.close();
  });

  const base = `http://127.0.0.1:${PROXY_PORT}`;
  // Ждём старт прокси.
  for (let i = 0; i < 50; i++) {
    try {
      const r = await fetch(`${base}/health`);
      if (r.ok) break;
    } catch {}
    await new Promise((r) => setTimeout(r, 50));
  }

  const health = await (await fetch(`${base}/health`)).json();
  assert.equal(health.ok, true);
  assert.equal(health.configured, true);
  assert.equal(health.authRequired, true);

  const noAuth = await fetch(`${base}/v1/chat/completions`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({
      messages: [{ role: 'user', content: 'привет' }],
    }),
  });
  assert.equal(noAuth.status, 401);

  const jsonResp = await fetch(`${base}/v1/chat/completions`, {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      Authorization: `Bearer ${PROXY_TOKEN}`,
    },
    body: JSON.stringify({
      model: 'unknown-model',
      messages: [{ role: 'user', content: 'привет' }],
      response_format: { type: 'json_object' },
    }),
  });
  assert.equal(jsonResp.status, 200);
  const jsonBody = await jsonResp.json();
  assert.match(jsonBody.choices[0].message.content, /"ok"/);
  const upstreamRequest = upstream.seen.at(-1);
  assert.equal(upstreamRequest.body.model, 'deepseek-v4.1-flash');
  assert.deepEqual(upstreamRequest.body.response_format, { type: 'json_object' });

  const streamResp = await fetch(`${base}/v1/chat/completions`, {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      Authorization: `Bearer ${PROXY_TOKEN}`,
    },
    body: JSON.stringify({
      model: 'deepseek-v4.1-flash',
      stream: true,
      messages: [{ role: 'user', content: 'привет' }],
    }),
  });
  assert.equal(streamResp.status, 200);
  assert.match(streamResp.headers.get('content-type') || '', /text\/event-stream/);
  const streamText = await streamResp.text();
  assert.match(streamText, /reply/);
  assert.match(streamText, /\[DONE\]/);

  const bad = await fetch(`${base}/v1/chat/completions`, {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      Authorization: `Bearer ${PROXY_TOKEN}`,
    },
    body: JSON.stringify({ messages: [] }),
  });
  assert.equal(bad.status, 400);

  assert.equal(logs.includes(UPSTREAM_KEY), false);
});
