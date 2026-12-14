// Local end-to-end test of the activation worker on Miniflare (real D1 + KV).
// Telegram API calls are intercepted so the whole admin flow can be exercised.
import { Miniflare } from 'miniflare';

import {
  adminPasswordResetCallback,
  ensureSchema,
  handleLogin,
  handlePasswordResetRequest,
  hashPassword,
  paidAccess,
  parseRecapScript,
  timestampLabel,
  transcribeWithGemini,
  transcribeWithGroq,
  transcribeWithWorkersAi,
  translateWithGemini,
  translateWithGroq,
  translateWithModelScope,
  verifyPassword,
  versionFromUrl,
} from './worker.js';

const results = [];
const check = (name, ok, detail = '') => {
  results.push({ name, ok, detail });
  console.log(`${ok ? 'PASS' : 'FAIL'}  ${name}${detail ? ` — ${detail}` : ''}`);
};

const SECRET = 'localsecret';
const MAIL_DOMAINS = new Map([
  ['gmail.com', '5 gmail-smtp-in.l.google.com.'],
  ['outlook.com', '10 outlook-com.olc.protection.outlook.com.'],
]);
const tgCalls = [];
const ADMIN = '7471069920';

// 0. Provider helpers: Groq Whisper and ModelScope/Groq translation must reach
// their endpoints and parse segments/arrays.
{
  const originalFetch = globalThis.fetch;
  const seen = [];
  globalThis.fetch = async (url) => {
    seen.push(String(url));
    return new Response(
      JSON.stringify({ text: 'hi', segments: [{ start: 0, end: 1, text: 'hi' }] }),
      { status: 200, headers: { 'content-type': 'application/json' } },
    );
  };
  try {
    const asr = await transcribeWithGroq('AAAA', 'audio/wav', { GROQ_API_KEY: 'test' });
    check('groq ASR reaches the Groq endpoint',
      seen.some((url) => url.startsWith('https://api.groq.com/openai/v1/audio/transcriptions')),
      seen.join(','));
    check('groq ASR parses segments',
      asr.segments.length === 1 && asr.segments[0].text === 'hi' && asr.engine === 'groq',
      JSON.stringify(asr));

    globalThis.fetch = async () => new Response(
      JSON.stringify({
        candidates: [{ content: { parts: [{ text: '{"segments":[{"start":0,"end":2,"text":"မင်္ဂလာပါ"}]}' }] } }],
      }),
      { status: 200, headers: { 'content-type': 'application/json' } },
    );
    const geminiAsr = await transcribeWithGemini('AAAA', 'audio/wav', 'gkey');
    check('gemini ASR parses segments',
      geminiAsr.segments.length === 1 && geminiAsr.segments[0].text === 'မင်္ဂလာပါ',
      JSON.stringify(geminiAsr));

    globalThis.fetch = async () => new Response(
      JSON.stringify({
        candidates: [{ content: { parts: [{ text: '["မင်္ဂလာပါ"]' }] } }],
      }),
      { status: 200, headers: { 'content-type': 'application/json' } },
    );
    const geminiTranslated = await translateWithGemini(['Hello'], 'gkey');
    check('gemini translate parses the array',
      geminiTranslated.length === 1 && geminiTranslated[0] === 'မင်္ဂလာပါ',
      JSON.stringify(geminiTranslated));

    const paid1m = paidAccess({ email: 'user@example.com', amount: 3000, payment_status: 'approved', expiry_date: Date.now() + 86400000 });
    const paid3m = paidAccess({ email: 'user@example.com', amount: 5000, payment_status: 'approved', expiry_date: Date.now() + 86400000 });
    const paid6m = paidAccess({ email: 'user@example.com', amount: 25000, payment_status: 'approved', expiry_date: Date.now() + 86400000 });
    const paidCustom = paidAccess({ email: 'user@example.com', amount: 12000, payment_status: 'approved', expiry_date: Date.now() + 86400000 });
    check('payment amount sets the daily limit 5/10/15',
      paid1m.ok && paid1m.limit === 5 && paid3m.limit === 10 && paid6m.limit === 15 &&
        paidCustom.limit === 10,
      `${paid1m.limit}/${paid3m.limit}/${paid6m.limit}/${paidCustom.limit}`);
    const unpaid = paidAccess({ email: 'user@example.com', plan: '1m', payment_status: 'pending', expiry_date: null });
    check('unpaid users are blocked', unpaid.ok === false, JSON.stringify(unpaid));
    const expired = paidAccess({ email: 'user@example.com', plan: '1m', payment_status: 'approved', expiry_date: Date.now() - 1000 });
    check('expired plans are blocked', expired.ok === false, JSON.stringify(expired));

    check('timestamp labels use mm:ss',
      timestampLabel(65000) === '1:05' && timestampLabel(3723000) === '1:02:03',
      timestampLabel(3723000));

    const parsedScript = parseRecapScript(
      '```json\n{"title":"T","logline":"L","scenes":[{"startMs":0,"endMs":2000,"narration":"မင်္ဂလာပါ"}]}\n```',
      [{ startMs: 0, endMs: 2000, text: 'hi' }],
    );
    check('recap script parses model JSON',
      parsedScript.title === 'T' && parsedScript.scenes.length === 1 &&
        parsedScript.fullText === 'မင်္ဂလာပါ',
      JSON.stringify(parsedScript));

    const fallbackScript = parseRecapScript('not json', [
      { startMs: 0, endMs: 1000, text: 'a' },
      { startMs: 1000, endMs: 2000, text: 'b' },
      { startMs: 2000, endMs: 3000, text: 'c' },
    ]);
    check('recap script falls back to cue groups',
      fallbackScript.scenes.length > 0 && fallbackScript.fullText.includes('a'),
      JSON.stringify(fallbackScript));

    check('update version is read from the release URL',
      versionFromUrl('https://github.com/x/y/releases/download/v2.0.6-recap-update/app.apk') === '2.0.6',
      versionFromUrl('https://github.com/x/y/releases/download/v2.0.6-recap-update/app.apk'));
    check('update version is empty when the URL has none',
      versionFromUrl('https://example.com/app.apk') === '',
      versionFromUrl('https://example.com/app.apk'));

    const aiResult = await transcribeWithWorkersAi('AAAA', 'audio/wav', {
      AI: {
        run: async () => ({
          text: 'hi',
          segments: [{ start: 0, end: 1.5, text: 'hi' }],
        }),
      },
    });
    check('workers-ai ASR parses segments',
      aiResult.segments.length === 1 &&
        aiResult.segments[0].endMs === 1500 &&
        aiResult.engine === 'workers-ai',
      JSON.stringify(aiResult));

    const vttResult = await transcribeWithWorkersAi('AAAA', 'audio/wav', {
      AI: {
        run: async () => ({
          text: '',
          vtt: 'WEBVTT\n\n00:00:00.000 --> 00:00:02.500\nမင်္ဂလာပါ\n',
        }),
      },
    });
    check('workers-ai ASR falls back to VTT timings',
      vttResult.segments.length === 1 &&
        vttResult.segments[0].endMs === 2500 &&
        vttResult.segments[0].text === 'မင်္ဂလာပါ',
      JSON.stringify(vttResult));

    globalThis.fetch = async (url) => {
      seen.push(String(url));
      return new Response(
        JSON.stringify({ choices: [{ message: { content: '["မင်္ဂလာပါ"]' } }] }),
        { status: 200, headers: { 'content-type': 'application/json' } },
      );
    };
    const translated = await translateWithModelScope(
      ['Hello'],
      { MODELSCOPE_API_KEY: 'test' },
      'deepseek-ai/DeepSeek-V4.1-Flash-1017',
    );
    check('modelscope translate reaches the ModelScope endpoint',
      seen.some((url) => url.startsWith('https://api-inference.modelscope.ai/v1/chat/completions')),
      seen.join(','));
    check('modelscope translate parses the array',
      translated.length === 1 && translated[0] === 'မင်္ဂလာပါ', JSON.stringify(translated));

    const groqTranslated = await translateWithGroq(
      ['Hello'],
      { GROQ_API_KEY: 'test' },
      'openai/gpt-oss-120b',
    );
    check('groq translate reaches the Groq endpoint',
      seen.some((url) => url.startsWith('https://api.groq.com/openai/v1/chat/completions')),
      seen.join(','));
    check('groq translate parses the array',
      groqTranslated.length === 1 && groqTranslated[0] === 'မင်္ဂလာပါ',
      JSON.stringify(groqTranslated));
  } finally {
    globalThis.fetch = originalFetch;
  }
}

const mf = new Miniflare({
  modules: true,
  scriptPath: new URL('./worker.js', import.meta.url).pathname,
  compatibilityDate: '2026-12-06',
  d1Databases: { NARA_DB: 'nara-test-db' },
  kvNamespaces: { NARA_KV: 'nara-test-kv' },
  bindings: {
    TELEGRAM_BOT_TOKEN: '123456:TEST-TOKEN',
    ADMIN_CHAT_ID: ADMIN,
    TG_WEBHOOK_SECRET: SECRET,
  },
  outboundService: async (request) => {
    const url = new URL(request.url);
    if (url.hostname === 'api.telegram.org') {
      const method = url.pathname.split('/').pop();
      let body = {};
      try {
        body = JSON.parse(await request.clone().text());
      } catch (_) {
        body = {};
      }
      tgCalls.push({ method, body });
      return new Response(JSON.stringify({ ok: true, result: { message_id: 77 } }), {
        headers: { 'content-type': 'application/json' },
      });
    }
    if (url.hostname === 'cloudflare-dns.com') {
      // Deterministic stand-in for DNS-over-HTTPS (the live worker does real lookups).
      const name = url.searchParams.get('name');
      const type = url.searchParams.get('type');
      const mx = MAIL_DOMAINS.get(name);
      if (mx && type === 'MX') {
        return new Response(JSON.stringify({ Status: 0, Answer: [{ name, type: 15, data: mx }] }), {
          headers: { 'content-type': 'application/dns-json' },
        });
      }
      if (mx && type === 'A') {
        return new Response(JSON.stringify({ Status: 0, Answer: [{ name, type: 1, data: '1.2.3.4' }] }), {
          headers: { 'content-type': 'application/dns-json' },
        });
      }
      return new Response(JSON.stringify({ Status: 3, Answer: [] }), {
        headers: { 'content-type': 'application/dns-json' },
      });
    }
    return new Response('unexpected outbound host: ' + url.hostname, { status: 500 });
  },
});

const base = 'http://worker.test';
const post = (path, body) =>
  mf.dispatchFetch(base + path, {
    method: 'POST',
    headers: { 'content-type': 'application/json' },
    body: JSON.stringify(body ?? {}),
  });

const bodyOf = async (res) => {
  try {
    return await res.json();
  } catch (_) {
    return {};
  }
};

try {
  const d1 = await mf.getD1Database('NARA_DB');

  // 1. health
  let res = await mf.dispatchFetch(base + '/api/health');
  let json = await bodyOf(res);
  check('health', res.status === 200 && json.ok === true, `status ${res.status}`);

  const setWebhook = tgCalls.find((c) => c.method === 'setWebhook');
  check('webhook self-registered on first request',
    Boolean(setWebhook && setWebhook.body.url.endsWith(`/tg/${SECRET}`)),
    setWebhook ? setWebhook.body.url : 'no setWebhook call');

  const defaultCommands = tgCalls.find((c) => c.method === 'setMyCommands' && !c.body.scope);
  check('default command menu is user-only',
    Boolean(defaultCommands) &&
      defaultCommands.body.commands.some((c) => c.command === 'start') &&
      !defaultCommands.body.commands.some((c) => c.command === 'users'),
    defaultCommands ? defaultCommands.body.commands.map((c) => c.command).join(',') : 'none');

  const adminCommands = tgCalls.find(
    (c) => c.method === 'setMyCommands' && c.body.scope?.chat_id === Number(ADMIN),
  );
  check('admin command menu scoped to admin chat',
    Boolean(adminCommands) && adminCommands.body.commands.some((c) => c.command === 'users'),
    adminCommands ? `${adminCommands.body.scope.type}:${adminCommands.body.scope.chat_id}` : 'none');

  // 2. unknown route
  res = await mf.dispatchFetch(base + '/nope');
  check('unknown route -> 404', res.status === 404);

  // 3. bad e-mail format
  res = await post('/api/register', { email: 'nope' });
  json = await bodyOf(res);
  check('invalid e-mail rejected', res.status === 400 && json.error === 'invalid_email', json.error);

  // 4. disposable domain
  res = await post('/api/register', { email: 'a@mailinator.com' });
  json = await bodyOf(res);
  check('disposable domain rejected', res.status === 400 && json.error === 'disposable_email', json.error);

  // 5. real DNS check: domain without MX
  res = await post('/api/register', { email: 'a@this-domain-does-not-exist-xyz123.com' });
  json = await bodyOf(res);
  check('fake domain rejected by MX lookup', res.status === 400 && json.error === 'fake_email', json.error);

  // 6. register a real-shaped Gmail address
  tgCalls.length = 0;
  res = await post('/api/register', { email: 'Miniflare.Test.2026@gmail.com', deviceId: 'dev-1' });
  json = await bodyOf(res);
  check('gmail register -> auto-approved with code',
    res.status === 200 && json.status === 'approved' && /^\d{6}$/.test(String(json.code || '')),
    JSON.stringify(json));
  const requestId = json.requestId;
  const userId = json.userId;
  check('register returns a numeric USER_ID', Number.isInteger(userId), String(userId));

  const notify = tgCalls.find((c) => c.method === 'sendMessage');
  const keyboard = notify?.body.reply_markup?.inline_keyboard?.[0] || [];
  check('admin notified with Approve/Reject buttons',
    Boolean(notify) && notify.body.chat_id === ADMIN &&
      keyboard[0]?.callback_data === `approve:${requestId}` &&
      keyboard[1]?.callback_data === `reject:${requestId}`,
    notify ? notify.body.text.split('\n')[1] : 'no sendMessage call');

  // 7. duplicate registration is reused, not spammed to the admin
  tgCalls.length = 0;
  res = await post('/api/register', { email: 'miniflare.test.2026@gmail.com', deviceId: 'dev-1' });
  json = await bodyOf(res);
  check('duplicate register reuses the approved row',
    json.status === 'approved' && json.reused === true && tgCalls.length === 0, JSON.stringify(json));

  // 8. verify before approval
  res = await post('/api/verify', {
    email: 'miniflare.test.2026@gmail.com',
    userId,
    code: '123456',
    deviceId: 'dev-1',
  });
  json = await bodyOf(res);
  check('wrong code is rejected before activation',
    res.status === 401 && json.error === 'wrong_code', json.error);

  // 9. webhook rejects a wrong path secret
  res = await post('/tg/wrong-secret', {});
  check('webhook wrong secret -> 403', res.status === 403);

  // 10. admin approves via callback_query
  tgCalls.length = 0;
  res = await post(`/tg/${SECRET}`, {
    callback_query: {
      id: 'cb-1',
      data: `approve:${requestId}`,
      message: { chat: { id: Number(ADMIN) }, message_id: 77 },
    },
  });
  json = await bodyOf(res);
  const edited = tgCalls.find((c) => c.method === 'editMessageText');
  const codeMatch = edited?.body.text.match(/<code>(\d{6})<\/code>/);
  check('approve generates a 6-digit code in the admin chat',
    json.ok === true && Boolean(codeMatch), edited ? edited.body.text.replace(/\n/g, ' | ').slice(0, 120) : 'no edit');
  const code = codeMatch ? codeMatch[1] : '000000';

  res = await post('/api/status', { email: 'miniflare.test.2026@gmail.com' });
  json = await bodyOf(res);
  check('status is approved after approve', json.status === 'approved', json.status);

  // 11. wrong code decrements the remaining attempts
  res = await post('/api/verify', {
    email: 'miniflare.test.2026@gmail.com',
    userId,
    code: '000000',
    deviceId: 'dev-1',
  });
  json = await bodyOf(res);
  check('wrong code -> 401 wrong_code with attempt count',
    res.status === 401 && json.error === 'wrong_code' && json.message.includes('4'), json.message);

  // 12. correct code returns a license
  res = await post('/api/verify', {
    email: 'miniflare.test.2026@gmail.com',
    userId,
    code,
    deviceId: 'dev-1',
  });
  json = await bodyOf(res);
  const license = json.license;
  check('correct code -> active + license',
    res.status === 200 && json.ok === true && typeof license === 'string' && license.length === 48,
    `${json.status} license ${license ? license.slice(0, 8) + '…' : 'missing'}`);

  // 13. re-verifying on the same phone returns the same license
  res = await post('/api/verify', {
    email: 'miniflare.test.2026@gmail.com',
    userId,
    code,
    deviceId: 'dev-1',
  });
  json = await bodyOf(res);
  check('re-verify on the same phone returns the stored license',
    json.status === 'active' && json.license === license, json.status);

  // 13b. the same Gmail + code cannot activate a second phone
  res = await post('/api/verify', {
    email: 'miniflare.test.2026@gmail.com',
    userId,
    code,
    deviceId: 'dev-other',
  });
  json = await bodyOf(res);
  check('same code rejected on a second phone',
    res.status === 409 && json.error === 'device_mismatch', json.error);

  // 13b2. 3-day free trial expires and blocks re-entry
  await d1.prepare(
    'UPDATE registrations SET trial_expires = ? WHERE rowid = ?',
  ).bind(Date.now() - 1000, userId).run();
  res = await post('/api/status', { email: 'miniflare.test.2026@gmail.com' });
  json = await bodyOf(res);
  check('expired free trial reports expired',
    json.status === 'expired' && json.trialExpired === true,
    JSON.stringify(json));
  res = await post('/api/verify', {
    email: 'miniflare.test.2026@gmail.com',
    userId,
    code,
    deviceId: 'dev-1',
  });
  json = await bodyOf(res);
  check('expired free trial cannot re-enter',
    res.status === 403 && json.error === 'trial_expired', json.error);
  await d1.prepare(
    'UPDATE registrations SET trial_expires = ?, subscription_status = ? WHERE rowid = ?',
  ).bind(Date.now() + 3 * 86400000, 'none', userId).run();

  // 13c. device lock: a new e-mail on an already-used phone is rejected
  res = await post('/api/register', { email: 'another.person.2026@outlook.com', deviceId: 'dev-1' });
  json = await bodyOf(res);
  check('used device blocks a new account',
    res.status === 409 && json.error === 'device_used', JSON.stringify(json));

  res = await post('/api/device', { deviceId: 'dev-1' });
  json = await bodyOf(res);
  check('/api/device reports the used phone',
    json.ok && json.status === 'used', JSON.stringify(json));

  res = await post('/api/device', { deviceId: 'dev-free' });
  json = await bodyOf(res);
  check('/api/device reports a free phone',
    json.ok && json.status === 'free', JSON.stringify(json));

  // 13d. translation endpoint auth + configuration
  res = await post('/api/translate', { texts: ['Hello'] });
  json = await bodyOf(res);
  check('translation requires a license',
    res.status === 403 && json.error === 'auth_required', json.error);

  res = await post('/api/translate', {
    email: 'miniflare.test.2026@gmail.com',
    license,
    texts: ['Hello'],
  });
  json = await bodyOf(res);
  check('unpaid users cannot translate',
    res.status === 403 && json.error === 'payment_required', `${res.status} ${json.error}`);

  // 14. reject flow
  res = await post('/api/register', { email: 'second.person.2026@outlook.com', deviceId: 'dev-2' });
  json = await bodyOf(res);
  const secondId = json.requestId;
  const secondUserId = json.userId;
  check('second registration -> auto-approved',
    json.status === 'approved' && /^\d{6}$/.test(String(json.code || '')), JSON.stringify(json));

  res = await post(`/tg/${SECRET}`, {
    callback_query: {
      id: 'cb-2',
      data: `reject:${secondId}`,
      message: { chat: { id: Number(ADMIN) }, message_id: 78 },
    },
  });
  await bodyOf(res);
  res = await post('/api/verify', {
    email: 'second.person.2026@outlook.com',
    userId: secondUserId,
    code: '123456',
    deviceId: 'dev-2',
  });
  json = await bodyOf(res);
  check('rejected email cannot activate', res.status === 403 && json.error === 'rejected', json.error);

  // 15. unknown e-mail / user id
  res = await post('/api/verify', {
    email: 'nobody.here.2026@gmail.com',
    userId: 999999,
    code: '123456',
    deviceId: 'dev-x',
  });
  json = await bodyOf(res);
  check('unknown e-mail/user -> user_mismatch',
    res.status === 404 && json.error === 'user_mismatch', json.error);

  // 16. admin /pending command
  tgCalls.length = 0;
  res = await post(`/tg/${SECRET}`, { message: { chat: { id: Number(ADMIN) }, text: '/pending' } });
  await bodyOf(res);
  check('/pending replies to the admin', tgCalls.some((c) => c.method === 'sendMessage'),
    tgCalls.find((c) => c.method === 'sendMessage')?.body.text?.slice(0, 60));

  // 17. KV caches the MX lookup
  const kv = await mf.getKVNamespace('NARA_KV');
  const cached = await kv.get('mx:gmail.com');
  check('KV caches the MX result', cached === '1', `mx:gmail.com = ${cached}`);

  // 18. lockout after too many wrong codes
  res = await post('/api/register', { email: 'third.person.2026@outlook.com', deviceId: 'dev-3' });
  json = await bodyOf(res);
  const thirdId = json.requestId;
  const thirdUserId = json.userId;
  await post(`/tg/${SECRET}`, {
    callback_query: {
      id: 'cb-3',
      data: `approve:${thirdId}`,
      message: { chat: { id: Number(ADMIN) }, message_id: 79 },
    },
  });
  let lastStatus = 0;
  for (let i = 0; i < 5; i += 1) {
    const attempt = await post('/api/verify', {
      email: 'third.person.2026@outlook.com',
      userId: thirdUserId,
      code: '999999',
      deviceId: 'dev-3',
    });
    lastStatus = attempt.status;
    await bodyOf(attempt);
  }
  res = await post('/api/status', { email: 'third.person.2026@outlook.com' });
  json = await bodyOf(res);
  check('5 wrong codes lock the request', json.status === 'locked' && lastStatus === 429, `${json.status}, last HTTP ${lastStatus}`);

  // 18b. admin command surface
  const adminCommand = async (text) => {
    tgCalls.length = 0;
    const response = await post(`/tg/${SECRET}`, {
      message: { chat: { id: Number(ADMIN) }, text },
    });
    await bodyOf(response);
    return tgCalls.filter((c) => c.method === 'sendMessage').at(-1)?.body.text || '';
  };

  let reply = await adminCommand('/stats');
  check('/stats replies with totals', reply.includes('Total'), reply.slice(0, 80));

  reply = await adminCommand('/users');
  check('/users lists the second user',
    reply.includes('second.person.2026@outlook.com'), reply.slice(0, 120));

  reply = await adminCommand('/logs');
  check('/logs replies', reply.includes('Logs'), reply.slice(0, 80));

  reply = await adminCommand('/update');
  check('/update asks for a link', reply.includes('Update link'), reply.slice(0, 80));

  reply = await adminCommand('https://example.com/nara-update.apk');
  check('/update stores the link', reply.includes('Update link ချပြီး'), reply.slice(0, 100));

  res = await mf.dispatchFetch(base + '/api/update');
  json = await bodyOf(res);
  check('/api/update returns the active link',
    json.enabled === true && json.url === 'https://example.com/nara-update.apk',
    JSON.stringify(json));

  reply = await adminCommand('/update off');
  check('/update off clears the link', reply.includes('ပိတ်'), reply.slice(0, 80));
  res = await mf.dispatchFetch(base + '/api/update');
  json = await bodyOf(res);
  check('/api/update reports disabled after off', json.enabled === false, JSON.stringify(json));

  reply = await adminCommand(`/approve ${secondUserId}`);
  check('/approve USER_ID issues a code',
    reply.includes('USER_ID') && /<code>\d{6}<\/code>/.test(reply), reply.slice(0, 120));

  reply = await adminCommand(`/code ${secondUserId} 30`);
  check('/code USER_ID 30 issues a fresh code',
    reply.includes('30'), reply.slice(0, 120));

  reply = await adminCommand(`/block ${secondUserId}`);
  check('/block USER_ID blocks the user', reply.includes('Block'), reply.slice(0, 80));

  res = await post('/api/verify', {
    email: 'second.person.2026@outlook.com',
    userId: secondUserId,
    code: '123456',
    deviceId: 'dev-2',
  });
  json = await bodyOf(res);
  check('blocked user cannot activate', res.status === 403 && json.error === 'blocked', json.error);

  reply = await adminCommand(`/unblock ${secondUserId}`);
  check('/unblock USER_ID returns to pending', reply.includes('pending'), reply.slice(0, 80));

  reply = await adminCommand(`/reset ${secondUserId}`);
  let resetRow = await d1.prepare(
    'SELECT status, code FROM registrations WHERE rowid = ?',
  ).bind(secondUserId).first();
  check('/reset USER_ID resets and issues a new code',
    reply.includes('Reset') && /<code>\d{6}<\/code>/.test(reply) &&
      resetRow?.status === 'approved' && resetRow?.code?.length === 6,
    `${resetRow?.status} code=${resetRow?.code ? 'set' : 'missing'}`);

  reply = await adminCommand(`/reject ${secondUserId}`);
  check('/reject USER_ID rejects the user', reply.includes('ပယ်ချ'), reply.slice(0, 80));

  reply = await adminCommand('/pending');
  check('/pending replies to the admin', reply.length > 0, reply.slice(0, 60));

  // 18c. interactive user-list flow
  reply = await adminCommand('/approve');
  check('/approve without ID shows a user list',
    reply.includes('USER_ID') && reply.includes('user 1'), reply.slice(0, 100));

  reply = await adminCommand('user 2');
  check('typing user 2 approves the selected user',
    reply.includes('USER_ID') && /<code>\d{6}<\/code>/.test(reply), reply.slice(0, 100));

  let selected = await d1.prepare(
    'SELECT status, code FROM registrations WHERE rowid = ?',
  ).bind(secondUserId).first();
  check('interactive approve sets approved + code',
    selected?.status === 'approved' && selected?.code?.length === 6,
    selected?.status);

  reply = await adminCommand('/reset');
  check('/reset without ID shows a user list',
    reply.includes('USER_ID') && reply.includes('user 1'), reply.slice(0, 100));

  reply = await adminCommand('user_2');
  check('typing user_2 resets and issues a new code',
    reply.includes('Reset') && /<code>\d{6}<\/code>/.test(reply), reply.slice(0, 120));

  selected = await d1.prepare(
    'SELECT status, code FROM registrations WHERE rowid = ?',
  ).bind(secondUserId).first();
  check('interactive reset sets approved + code',
    selected?.status === 'approved' && selected?.code?.length === 6,
    selected?.status);

  await adminCommand('/approve');
  reply = await adminCommand('/cancel');
  check('/cancel clears the session', reply.includes('ပယ်ဖျက်'), reply.slice(0, 60));

  reply = await adminCommand('user 2');
  check('after /cancel a bare user selection is ignored', reply === '', reply.slice(0, 60));

  // 18b. payment flow (user -> admin approve -> expiry)
  const userChat = '555001';
  const userSend = async (payload) => {
    tgCalls.length = 0;
    await post(`/tg/${SECRET}`, payload);
    return tgCalls;
  };

  let calls = await userSend({
    message: { chat: { id: Number(userChat) }, text: `/pay ${secondUserId}` },
  });
  const planMessage = calls.filter((c) => c.method === 'sendMessage').at(-1);
  check('user /pay USER_ID shows the three plans',
    Boolean(planMessage) &&
      planMessage.body.text.includes('ငွေချေရန်') &&
      planMessage.body.reply_markup?.inline_keyboard?.[0]?.length === 3 &&
      planMessage.body.reply_markup.inline_keyboard[0][0].callback_data === 'payplan:1m',
    planMessage?.body.text?.slice(0, 100));

  calls = await userSend({
    callback_query: {
      id: 'pay-cb-1',
      from: { id: Number(userChat) },
      message: { chat: { id: Number(userChat) }, message_id: 5 },
      data: 'payplan:1m',
    },
  });
  const detailsMsg = calls.filter((c) => c.method === 'editMessageText').at(-1);
  check('plan selection shows the amount and the features',
    Boolean(detailsMsg) &&
      detailsMsg.body.text.includes('ပေးချေရမည့်ငွေ') &&
      detailsMsg.body.text.includes('Auto Script') &&
      detailsMsg.body.reply_markup?.inline_keyboard?.[0]?.[0]?.callback_data ===
        'paycontinue:1m',
    detailsMsg?.body.text?.slice(0, 120));

  calls = await userSend({
    callback_query: {
      id: 'pay-cb-continue',
      from: { id: Number(userChat) },
      message: { chat: { id: Number(userChat) }, message_id: 5 },
      data: 'paycontinue:1m',
    },
  });
  const kpayMsg = calls.filter((c) => c.method === 'editMessageText').at(-1);
  check('continue shows KPay details with copyable values',
    Boolean(kpayMsg) &&
      kpayMsg.body.text.includes('U Aung Myo Kyaw') &&
      kpayMsg.body.text.includes('09677740154') &&
      kpayMsg.body.text.includes('<code>09677740154</code>') &&
      kpayMsg.body.reply_markup?.inline_keyboard?.[0]?.[0]?.callback_data ===
        'payconfirm:1m',
    kpayMsg?.body.text?.slice(0, 120));

  calls = await userSend({
    callback_query: {
      id: 'pay-cb-confirm',
      from: { id: Number(userChat) },
      message: { chat: { id: Number(userChat) }, message_id: 5 },
      data: 'payconfirm:1m',
    },
  });
  const usernameAsk = calls.filter((c) => c.method === 'editMessageText').at(-1);
  check('confirm asks for the user name',
    Boolean(usernameAsk) && usernameAsk.body.text.includes('User Name'),
    usernameAsk?.body.text?.slice(0, 80));

  calls = await userSend({
    message: { chat: { id: Number(userChat) }, text: 'U Aung Myo Kyaw' },
  });
  const screenshotAsk = calls.filter((c) => c.method === 'sendMessage').at(-1);
  check('user name is stored and the receipt photo is requested',
    Boolean(screenshotAsk) && screenshotAsk.body.text.includes('ပြေစာ'),
    screenshotAsk?.body.text?.slice(0, 80));

  calls = await userSend({
    message: {
      chat: { id: Number(userChat) },
      photo: [{ file_id: 'receipt-file-id' }],
    },
  });
  const last5Ask = calls.filter((c) => c.method === 'sendMessage').at(-1);
  check('receipt photo is stored and the last 5 digits are requested',
    Boolean(last5Ask) && last5Ask.body.text.includes('၅ လုံး'),
    last5Ask?.body.text?.slice(0, 80));

  calls = await userSend({
    message: { chat: { id: Number(userChat) }, text: '12345' },
  });
  const submitMsg = calls.filter((c) => c.method === 'sendMessage').at(-1);
  check('last 5 digits are stored and the send button is shown',
    Boolean(submitMsg) &&
      submitMsg.body.text.includes('ပို့မယ်') &&
      submitMsg.body.reply_markup?.inline_keyboard?.[0]?.[0]?.callback_data ===
        'paysubmit',
    submitMsg?.body.text?.slice(0, 100));

  calls = await userSend({
    callback_query: {
      id: 'pay-cb-submit',
      from: { id: Number(userChat) },
      message: { chat: { id: Number(userChat) }, message_id: 7 },
      data: 'paysubmit',
    },
  });
  const adminPhoto = calls.find((c) => c.method === 'sendPhoto');
  check('admin caption shows user id, name, gmail, payment and last 5',
    Boolean(adminPhoto) &&
      adminPhoto.body.caption.includes('User ID:') &&
      adminPhoto.body.caption.includes('Name:') &&
      adminPhoto.body.caption.includes('Gmail:') &&
      adminPhoto.body.caption.includes('Payment:') &&
      adminPhoto.body.caption.includes('၅ လုံး') &&
      adminPhoto.body.caption.includes('12345'),
    adminPhoto?.body.caption?.slice(0, 160));
  check('admin receives the receipt with Approve/Reject buttons',
    Boolean(adminPhoto) &&
      adminPhoto.body.chat_id === ADMIN &&
      adminPhoto.body.reply_markup?.inline_keyboard?.[0]?.[0]?.callback_data ===
        `payapprove:${secondUserId}:1m`,
    adminPhoto?.body.caption?.split('\n')[0]);
  const userConfirm = calls
    .filter((c) => c.method === 'sendMessage')
    .find((c) => c.body.chat_id === userChat && c.body.text.includes('ရောက်ပါပြီ'));
  check('user receives a receipt confirmation', Boolean(userConfirm));

  let paymentRow = await d1.prepare(
    'SELECT payment_status, plan, amount, payment_username, payment_email, payment_last6, telegram_chat_id FROM registrations WHERE rowid = ?',
  ).bind(secondUserId).first();
  check('payment is stored as pending with the receipt details',
    paymentRow?.payment_status === 'pending' &&
      paymentRow?.plan === '1m' &&
      paymentRow?.amount === 3000 &&
      paymentRow?.payment_username === 'U Aung Myo Kyaw' &&
      paymentRow?.payment_email === 'second.person.2026@outlook.com' &&
      paymentRow?.payment_last6 === '12345' &&
      paymentRow?.telegram_chat_id === userChat,
    JSON.stringify(paymentRow));

  reply = await adminCommand('/payments');
  check('/payments lists the pending request',
    reply.includes('second.person.2026@outlook.com') && reply.includes('1m'),
    reply.slice(0, 120));

  tgCalls.length = 0;
  await post(`/tg/${SECRET}`, {
    callback_query: {
      id: 'pay-cb-2',
      from: { id: Number(ADMIN) },
      message: { chat: { id: Number(ADMIN) }, message_id: 6 },
      data: `payapprove:${secondUserId}:1m`,
    },
  });
  const approveMsg = tgCalls
    .filter((c) => c.method === 'editMessageText')
    .find((c) => String(c.body.chat_id) === String(ADMIN) && c.body.text.includes('ငွေပေးချေမှု အတည်ပြု'));
  check('admin approval message has no code to send',
    Boolean(approveMsg) && approveMsg.body.text.includes('User ကို အသိပေးပြီးပါပြီ'),
    approveMsg?.body.text?.slice(0, 140));
  const userThanks = tgCalls
    .filter((c) => c.method === 'sendMessage')
    .find((c) => c.body.chat_id === userChat && c.body.text.includes('ကျေးဇူးတင်ပါတယ်'));
  check('payment approve thanks the user without a code',
    Boolean(userThanks) &&
      userThanks.body.text.includes('သက်တမ်းကုန်') &&
      !/<code>\d{6}<\/code>/.test(userThanks.body.text),
    userThanks?.body.text?.slice(0, 140));

  paymentRow = await d1.prepare(
    'SELECT payment_status, plan, expiry_date, start_date, subscription_status FROM registrations WHERE rowid = ?',
  ).bind(secondUserId).first();
  const expectedExpiry = Date.now() + 30 * 86400000;
  reply = await adminCommand('/paid');
  check('/paid lists approved payment users',
    reply.includes('second.person.2026@outlook.com') && reply.includes('active'),
    reply.slice(0, 140));
  reply = await adminCommand('/free');
  check('/free lists trial users',
    reply.includes('Free/Trial'), reply.slice(0, 120));

  check('payment approve sets a 30-day expiry from approval',
    paymentRow?.payment_status === 'approved' &&
      paymentRow?.plan === '1m' &&
      paymentRow?.subscription_status === 'active' &&
      Math.abs(Number(paymentRow.expiry_date) - expectedExpiry) < 5 * 60 * 1000,
    JSON.stringify(paymentRow));

  res = await post('/api/status', { email: 'second.person.2026@outlook.com' });
  json = await bodyOf(res);
  check('/api/status returns plan, expiry and days left',
    json.ok &&
      json.plan === '1m' &&
      Number(json.expiryDate) > Date.now() &&
      Number(json.daysLeft) >= 29 &&
      json.subscriptionStatus === 'active',
    JSON.stringify(json));

  await d1.prepare(
    "UPDATE registrations SET expiry_date = ?, subscription_status = 'active' WHERE rowid = ?",
  ).bind(Date.now() - 1000, secondUserId).run();
  res = await post('/api/status', { email: 'second.person.2026@outlook.com' });
  json = await bodyOf(res);
  check('/api/status reports an expired subscription',
    json.status === 'expired' && json.subscriptionStatus === 'expired',
    JSON.stringify(json));

  // 18d. payment amount in /users and /delete
  reply = await adminCommand(`/payapprove ${secondUserId} 1m 12000`);
  check('/payapprove accepts an amount',
    reply.includes('12000') || reply.includes('12,000'), reply.slice(0, 120));

  reply = await adminCommand('/users paid');
  check('/users shows the payment amount',
    reply.includes('12,000 MMK'), reply.slice(0, 200));

  const throwawayId = 'delete-test-row';
  await d1.prepare(
    `INSERT INTO registrations (id, email, email_norm, status, created_at, updated_at, ip_hash, payment_status, subscription_status)
     VALUES (?, ?, ?, 'pending', ?, ?, 'delete-test-ip', 'none', 'none')`,
  ).bind(throwawayId, 'delete.me.2026@outlook.com', 'delete.me.2026@outlook.com', Date.now(), Date.now()).run();
  const throwaway = await d1
    .prepare('SELECT rowid AS user_id FROM registrations WHERE id = ?')
    .bind(throwawayId)
    .first();
  reply = await adminCommand(`/delete ${throwaway.user_id}`);
  check('/delete USER_ID removes the user', reply.includes('ဖျက်ပြီး'), reply.slice(0, 80));
  const deleted = await d1
    .prepare('SELECT rowid FROM registrations WHERE id = ?')
    .bind(throwawayId)
    .first();
  check('deleted user is gone from D1', !deleted, JSON.stringify(deleted));

  // 18c. admin e-mail is unlimited
  res = await post('/api/register', {
    email: 'aung.thuyrain.at449@gmail.com',
    deviceId: 'dev-admin',
  });
  json = await bodyOf(res);
  check('admin register -> approved with code',
    res.status === 200 && json.admin === true && /^\d{6}$/.test(String(json.code || '')),
    JSON.stringify(json));
  const adminUserId = json.userId;
  const adminCode = json.code;
  res = await post('/api/verify', {
    email: 'aung.thuyrain.at449@gmail.com',
    userId: adminUserId,
    code: adminCode,
    deviceId: 'dev-admin',
  });
  json = await bodyOf(res);
  check('admin verify -> active unlimited',
    json.ok === true && json.admin === true && json.trialExpires === null &&
      json.paymentStatus === 'approved',
    JSON.stringify(json));
  const adminLicense = json.license;
  res = await post('/api/status', {
    email: 'aung.thuyrain.at449@gmail.com',
    license: adminLicense,
  });
  json = await bodyOf(res);
  check('admin status -> active unlimited',
    json.status === 'active' && json.admin === true && json.subscriptionStatus === 'active',
    JSON.stringify(json));
  res = await post('/api/translate', {
    email: 'aung.thuyrain.at449@gmail.com',
    license: adminLicense,
    texts: ['Hello'],
  });
  json = await bodyOf(res);
  check('admin bypasses the payment gate',
    res.status === 502 && json.error === 'upstream', `${res.status} ${json.error}`);
  await d1.prepare('DELETE FROM registrations WHERE rowid = ?').bind(adminUserId).run();

  // 19. rate limit by IP: 5 rows per 10 min, the same client IP is used throughout
  const seen = [];
  for (let i = 0; i < 6; i += 1) {
    res = await post('/api/register', { email: `rate.limit.${i}.2026@outlook.com`, deviceId: `dev-rl-${i}` });
    json = await bodyOf(res);
    seen.push(res.status + ':' + (json.error || json.status));
  }
  const firstLimited = seen.findIndex((s) => s === '429:rate_limited');
  check('registration rate limit kicks in and stays on',
    firstLimited === 2 && seen.slice(firstLimited).every((s) => s === '429:rate_limited'),
    seen.join(', '));
// 20. Password hashing + login endpoint
{
  const env = await mf.getBindings();
  await ensureSchema(env);
  const hash = await hashPassword('secret123');
  check('password hash verifies', await verifyPassword('secret123', hash));
  check('wrong password fails', !(await verifyPassword('nope', hash)));

  const now = Date.now();
  await env.NARA_DB.prepare(
    `INSERT OR REPLACE INTO registrations
       (id, email, email_norm, device_id, status, created_at, updated_at,
        password_hash, license, license_device_id, trial_expires)
     VALUES (?, ?, ?, ?, 'used', ?, ?, ?, ?, ?, ?)`,
  ).bind(
    'pw-row-1',
    'pw.user.2026@gmail.com',
    'pwuser2026@gmail.com',
    'dev-pw',
    now,
    now,
    hash,
    'license-pw-1',
    'dev-pw',
    now + 30 * 86400000,
  ).run();

  const login = (password, deviceId) =>
    handleLogin(
      new Request('https://nara.test/api/login', {
        method: 'POST',
        headers: { 'content-type': 'application/json' },
        body: JSON.stringify({
          email: 'pw.user.2026@gmail.com',
          password,
          deviceId,
        }),
      }),
      env,
    );

  let res = await login('secret123', 'dev-pw');
  let json = await res.json();
  check('login with the right password returns the license',
    res.status === 200 && json.status === 'active' && json.license === 'license-pw-1',
    `${res.status} ${json.status}`);

  res = await login('wrong', 'dev-pw');
  json = await res.json();
  check('login with a wrong password is rejected',
    res.status === 401 && json.error === 'wrong_password', `${res.status} ${json.error}`);

  res = await login('secret123', 'other-device');
  json = await res.json();
  check('login on another device is blocked',
    res.status === 409 && json.error === 'device_used', `${res.status} ${json.error}`);

  const pwRow = await env.NARA_DB.prepare(
    "SELECT rowid AS user_id FROM registrations WHERE id = 'pw-row-1'",
  ).first();
  let resetRes = await handlePasswordResetRequest(
    new Request('https://nara.test/api/reset-request', {
      method: 'POST',
      headers: { 'content-type': 'application/json' },
      body: JSON.stringify({
        email: 'pw.user.2026@gmail.com',
        newPassword: 'newpass1',
      }),
    }),
    env,
  );
  let resetJson = await resetRes.json();
  check('password reset request is queued',
    resetRes.status === 200 && resetJson.ok === true,
    `${resetRes.status} ${resetJson.error || resetJson.status}`);

  await adminPasswordResetCallback(
    env,
    { id: 'pwreset-cb', message: { chat: { id: Number(ADMIN) }, message_id: 1 } },
    String(pwRow.user_id),
    true,
  );
  res = await login('newpass1', 'dev-pw');
  json = await res.json();
  check('approved reset changes the password',
    res.status === 200 && json.license === 'license-pw-1',
    `${res.status} ${json.error || json.status}`);
}

} catch (error) {
  check('test run completed without throwing', false, String(error && error.stack ? error.stack : error));
} finally {
  await mf.dispose();
}

const failed = results.filter((r) => !r.ok);
console.log(`\n${results.length - failed.length}/${results.length} passed`);
process.exit(failed.length === 0 ? 0 : 1);
