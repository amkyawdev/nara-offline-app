// Local end-to-end test of the activation worker on Miniflare (real D1 + KV).
// Telegram API calls are intercepted so the whole admin flow can be exercised.
import { Miniflare } from 'miniflare';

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
  check('gmail register -> pending', res.status === 200 && json.status === 'pending', JSON.stringify(json));
  const requestId = json.requestId;
  const userId = json.userId;
  check('register returns a numeric USER_ID', Number.isInteger(userId), String(userId));

  const setWebhook = tgCalls.find((c) => c.method === 'setWebhook');
  check('webhook self-registered on first register',
    Boolean(setWebhook && setWebhook.body.url.endsWith(`/tg/${SECRET}`)),
    setWebhook ? setWebhook.body.url : 'no setWebhook call');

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
  check('duplicate register reuses the pending row',
    json.status === 'pending' && json.reused === true && tgCalls.length === 0, JSON.stringify(json));

  // 8. verify before approval
  res = await post('/api/verify', {
    email: 'miniflare.test.2026@gmail.com',
    userId,
    code: '123456',
    deviceId: 'dev-1',
  });
  json = await bodyOf(res);
  check('verify before approval -> pending', res.status === 409 && json.status === 'pending', json.error);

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

  // 14. reject flow
  res = await post('/api/register', { email: 'second.person.2026@outlook.com', deviceId: 'dev-2' });
  json = await bodyOf(res);
  const secondId = json.requestId;
  const secondUserId = json.userId;
  check('second registration -> pending', json.status === 'pending', JSON.stringify(json));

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

  // 19. rate limit by IP: 5 rows per 10 min, the same client IP is used throughout
  const seen = [];
  for (let i = 0; i < 6; i += 1) {
    res = await post('/api/register', { email: `rate.limit.${i}.2026@outlook.com`, deviceId: 'dev-rl' });
    json = await bodyOf(res);
    seen.push(res.status + ':' + (json.error || json.status));
  }
  const firstLimited = seen.findIndex((s) => s === '429:rate_limited');
  check('registration rate limit kicks in and stays on',
    firstLimited === 2 && seen.slice(firstLimited).every((s) => s === '429:rate_limited'),
    seen.join(', '));
} catch (error) {
  check('test run completed without throwing', false, String(error && error.stack ? error.stack : error));
} finally {
  await mf.dispose();
}

const failed = results.filter((r) => !r.ok);
console.log(`\n${results.length - failed.length}/${results.length} passed`);
process.exit(failed.length === 0 ? 0 : 1);
