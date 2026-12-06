/**
 * Nara TTS — registration / activation API.
 *
 * Flow
 *   1. App POST /api/register {email, deviceId}
 *        - email format + MX record check (Cloudflare DNS-over-HTTPS)
 *        - disposable / placeholder domains rejected
 *        - row stored as "pending", admin gets a Telegram message with
 *          Approve / Reject buttons.
 *   2. Admin taps Approve -> a 6 digit code is generated and shown in the
 *      admin's Telegram chat. The admin passes the code to the user.
 *   3. App POST /api/verify {email, code} -> license token, row marked used.
 *
 * Secrets: TELEGRAM_BOT_TOKEN, ADMIN_CHAT_ID, TG_WEBHOOK_SECRET
 * Bindings: NARA_DB (D1, falls back to DB) and optional NARA_KV (MX cache)
 */

const JSON_HEADERS = {
  'content-type': 'application/json; charset=utf-8',
  'cache-control': 'no-store',
};

const MAX_ATTEMPTS = 5;
const PENDING_REUSE_MS = 12 * 60 * 60 * 1000;
const RATE_WINDOW_MS = 10 * 60 * 1000;
const RATE_LIMIT = 5;

const EMAIL_RE = /^[a-z0-9._%+-]+@[a-z0-9-]+(\.[a-z0-9-]+)+$/;

// Obvious throwaway / placeholder providers. Real domains with an MX record pass.
const BLOCKED_DOMAINS = new Set([
  'mailinator.com', 'guerrillamail.com', 'guerrillamail.net', 'sharklasers.com',
  '10minutemail.com', '10minutemail.net', 'tempmail.com', 'temp-mail.org',
  'tempmail.net', 'throwawaymail.com', 'yopmail.com', 'yopmail.net',
  'getnada.com', 'nada.email', 'dispostable.com', 'trashmail.com',
  'trashmail.net', 'fakeinbox.com', 'maildrop.cc', 'mailnesia.com',
  'mintemail.com', 'spambog.com', 'spamgourmet.com', 'mailcatch.com',
  'emailondeck.com', 'mohmal.com', 'moakt.com', 'tempr.email',
  'discard.email', 'burnermail.io', 'inboxkitten.com', 'test.com',
  'example.com', 'example.org', 'example.net', 'localhost', 'gmail.co',
  'gmail.con', 'gmial.com', 'gmai.com', 'gmailcom', 'yahoo.co', 'hotmai.com',
]);

const SCHEMA = [
  `CREATE TABLE IF NOT EXISTS registrations (
     id TEXT PRIMARY KEY,
     email TEXT NOT NULL,
     email_norm TEXT NOT NULL,
     device_id TEXT,
     status TEXT NOT NULL DEFAULT 'pending',
     code TEXT,
     attempts INTEGER NOT NULL DEFAULT 0,
     ip_hash TEXT,
     created_at INTEGER NOT NULL,
     updated_at INTEGER NOT NULL,
     approved_at INTEGER,
     used_at INTEGER,
     license TEXT
   )`,
  `CREATE INDEX IF NOT EXISTS idx_reg_email ON registrations (email_norm, created_at)`,
  `CREATE INDEX IF NOT EXISTS idx_reg_ip ON registrations (ip_hash, created_at)`,
];

let schemaReady = false;
let webhookReady = false;

export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    try {
      if (url.pathname === '/api/health') {
        // Booleans only: never echo a secret value.
        return json({
          ok: true,
          service: 'nara-tts-api',
          configured: {
            telegramBotToken: Boolean(env.TELEGRAM_BOT_TOKEN),
            adminChatId: Boolean(env.ADMIN_CHAT_ID),
            webhookSecret: Boolean(env.TG_WEBHOOK_SECRET),
          },
          database: Boolean(env.NARA_DB || env.DB),
          kv: Boolean(env.NARA_KV),
        });
      }
      if (url.pathname === '/api/register') return await handleRegister(request, env);
      if (url.pathname === '/api/verify') return await handleVerify(request, env);
      if (url.pathname === '/api/status') return await handleStatus(request, env);
      if (url.pathname === '/tg' || url.pathname.startsWith('/tg/')) {
        return await handleTelegram(request, env, url);
      }
      return json({ error: 'not_found' }, 404);
    } catch (error) {
      return json({ error: 'server_error', message: String(error && error.message ? error.message : error) }, 500);
    }
  },
};

/* ------------------------------------------------------------------ routes */

async function handleRegister(request, env) {
  if (request.method !== 'POST') return json({ error: 'method_not_allowed' }, 405);
  const body = await readJson(request);
  const email = String(body.email || '').trim().toLowerCase();
  const deviceId = String(body.deviceId || '').slice(0, 128);

  if (!EMAIL_RE.test(email) || email.length > 254) {
    return json({ error: 'invalid_email', message: 'အီးမေးလ် ပုံစံ မမှန်ပါ' }, 400);
  }
  const domain = email.split('@')[1];
  if (BLOCKED_DOMAINS.has(domain) || BLOCKED_DOMAINS.has(domain.split('.').slice(-2).join('.'))) {
    return json({ error: 'disposable_email', message: 'ယာယီ/အတု အီးမေးလ် လက်မခံပါ' }, 400);
  }
  if (!(await domainHasMail(domain, env))) {
    return json({
      error: 'fake_email',
      message: 'ဒီအီးမေးလ် လက်ခံနိုင်တဲ့ ဆာဗာ (MX) မတွေ့ပါ။ တကယ့် Gmail လိပ်စာ ထည့်ပါ။',
    }, 400);
  }

  await ensureSchema(env);

  const db = dbOf(env);
  const ipHash = await hashIp(request, env);
  const now = Date.now();
  const recent = await db.prepare(
    'SELECT COUNT(*) AS c FROM registrations WHERE ip_hash = ? AND created_at > ?',
  ).bind(ipHash, now - RATE_WINDOW_MS).first();
  if (recent && recent.c >= RATE_LIMIT) {
    return json({ error: 'rate_limited', message: 'မှတ်ပုံတင်မှု များလွန်းနေပါသည်။ ခဏနေမှ ပြန်ကြိုးစားပါ။' }, 429);
  }

  const norm = normaliseEmail(email);
  const existing = await db.prepare(
    'SELECT id, status, created_at FROM registrations WHERE email_norm = ? ORDER BY created_at DESC LIMIT 1',
  ).bind(norm).first();

  if (existing) {
    if (existing.status === 'pending' && now - existing.created_at < PENDING_REUSE_MS) {
      return json({ ok: true, status: 'pending', requestId: existing.id, reused: true });
    }
    if (existing.status === 'approved' && now - existing.created_at < PENDING_REUSE_MS) {
      return json({ ok: true, status: 'approved', requestId: existing.id, reused: true });
    }
  }

  const id = randomHex(6);
  await db.prepare(
    `INSERT INTO registrations (id, email, email_norm, device_id, status, ip_hash, created_at, updated_at)
     VALUES (?, ?, ?, ?, 'pending', ?, ?, ?)`,
  ).bind(id, email, norm, deviceId, ipHash, now, now).run();

  const sent = await notifyAdmin(env, id, email, request);
  return json({
    ok: true,
    status: 'pending',
    requestId: id,
    notified: sent.ok,
    message: 'မှတ်ပုံတင်မှု ရောက်ပါပြီ။ Code 6 လုံးကို Admin ထံမှ ရယူပါ။',
  });
}

async function handleVerify(request, env) {
  if (request.method !== 'POST') return json({ error: 'method_not_allowed' }, 405);
  const body = await readJson(request);
  const email = String(body.email || '').trim().toLowerCase();
  const code = String(body.code || '').trim();
  if (!EMAIL_RE.test(email)) return json({ error: 'invalid_email', message: 'အီးမေးလ် ပုံစံ မမှန်ပါ' }, 400);
  if (!/^\d{6}$/.test(code)) {
    return json({ error: 'invalid_code', message: 'Code သည် ဂဏန်း ၆ လုံး ဖြစ်ရမည်။' }, 400);
  }

  await ensureSchema(env);
  const row = await dbOf(env).prepare(
    'SELECT * FROM registrations WHERE email_norm = ? ORDER BY created_at DESC LIMIT 1',
  ).bind(normaliseEmail(email)).first();

  if (!row) {
    return json({ error: 'not_registered', message: 'ဤအီးမေးလ်ဖြင့် မှတ်ပုံတင်ထားခြင်း မရှိပါ။' }, 404);
  }
  if (row.status === 'rejected') {
    return json({ error: 'rejected', message: 'မှတ်ပုံတင်မှုကို Admin က ပယ်ချထားပါသည်။' }, 403);
  }
  if (row.status === 'locked') {
    return json({ error: 'locked', message: 'ကြိုးစားမှု များလွန်းပါသည်။ Admin ကို ပြန်ဆက်သွယ်ပါ။' }, 429);
  }
  if (row.status === 'used' && row.license) {
    return json({ ok: true, status: 'active', email: row.email, license: row.license, message: 'ဤစက်တွင် အသုံးပြုနိုင်ပါပြီ။' });
  }
  if (row.status !== 'approved' || !row.code) {
    return json({
      error: 'pending',
      status: 'pending',
      message: 'Admin က အတည်ပြုရန် စောင့်ဆိုင်းနေပါသည်။ Code 6 လုံးကို Admin ထံမှ ရယူပါ။',
    }, 409);
  }

  if (!safeEqual(code, row.code)) {
    const attempts = Number(row.attempts || 0) + 1;
    const locked = attempts >= MAX_ATTEMPTS;
    await dbOf(env).prepare('UPDATE registrations SET attempts = ?, status = ?, updated_at = ? WHERE id = ?')
      .bind(attempts, locked ? 'locked' : row.status, Date.now(), row.id).run();
    return json({
      error: locked ? 'locked' : 'wrong_code',
      message: locked
        ? 'ကြိုးစားမှု များလွန်းပါသည်။ Admin ကို ပြန်ဆက်သွယ်ပါ။'
        : `Code မှားနေပါသည်။ ကျန်ရှိ အခွင့်အရေး ${MAX_ATTEMPTS - attempts} ကြိမ်။`,
    }, locked ? 429 : 401);
  }

  const license = randomHex(24);
  const now = Date.now();
  await dbOf(env).prepare(
    "UPDATE registrations SET status = 'used', used_at = ?, license = ?, updated_at = ? WHERE id = ?",
  ).bind(now, license, now, row.id).run();

  return json({ ok: true, status: 'active', email: row.email, license, message: 'အတည်ပြုပြီးပါပြီ။' });
}

async function handleStatus(request, env) {
  if (request.method !== 'POST') return json({ error: 'method_not_allowed' }, 405);
  const body = await readJson(request);
  const email = String(body.email || '').trim().toLowerCase();
  if (!EMAIL_RE.test(email)) return json({ error: 'invalid_email' }, 400);
  await ensureSchema(env);
  const row = await dbOf(env).prepare(
    'SELECT status, created_at FROM registrations WHERE email_norm = ? ORDER BY created_at DESC LIMIT 1',
  ).bind(normaliseEmail(email)).first();
  return json({ ok: true, status: row ? row.status : 'unknown' });
}

/* ---------------------------------------------------------------- telegram */

async function handleTelegram(request, env, url) {
  if (request.method !== 'POST') return json({ ok: true, note: 'telegram webhook' });

  const expected = String(env.TG_WEBHOOK_SECRET || '');
  if (expected) {
    const providedSecret = url.pathname.slice('/tg/'.length);
    const header = request.headers.get('x-telegram-bot-api-secret-token') || '';
    if (!safeEqual(providedSecret, expected) && !safeEqual(header, expected)) {
      return json({ error: 'forbidden' }, 403);
    }
  }

  const update = await readJson(request);
  await ensureSchema(env);

  const query = update.callback_query;
  if (query && typeof query.data === 'string') {
    const [action, id] = query.data.split(':');
    const row = id
      ? await dbOf(env).prepare('SELECT * FROM registrations WHERE id = ?').bind(id).first()
      : null;
    if (!row) {
      await answerCallback(env, query.id, 'တောင်းဆိုမှု မတွေ့ပါ');
      return json({ ok: true });
    }
    if (action === 'approve') {
      const code = row.code || sixDigits();
      const now = Date.now();
      await dbOf(env).prepare(
        "UPDATE registrations SET status = 'approved', code = ?, approved_at = ?, updated_at = ? WHERE id = ?",
      ).bind(code, now, now, row.id).run();
      await answerCallback(env, query.id, 'အတည်ပြုပြီး — Code ကို ပေးလိုက်ပါ');
      await editMessage(env, query.message, approvedText(row.email, row.id, code, now));
      return json({ ok: true });
    }
    if (action === 'reject') {
      await dbOf(env).prepare("UPDATE registrations SET status = 'rejected', updated_at = ? WHERE id = ?")
        .bind(Date.now(), row.id).run();
      await answerCallback(env, query.id, 'ပယ်ချပြီး');
      await editMessage(env, query.message, `❌ ပယ်ချထားသည်\n${row.email}\nID: <code>${row.id}</code>`);
      return json({ ok: true });
    }
    await answerCallback(env, query.id, 'မသိသော လုပ်ဆောင်ချက်');
    return json({ ok: true });
  }

  const message = update.message;
  if (message && typeof message.text === 'string') {
    const text = message.text.trim();
    if (text === '/start' || text === '/help') {
      await sendMessage(env, String(message.chat.id),
        'Nara TTS Admin Bot\n\nUser တစ်ဦး မှတ်ပုံတင်လာလျှင် ဤနေရာတွင် ✅ Approve / ❌ Reject ခလုတ်များ ရောက်လာမည်။\n\nApprove လုပ်လိုက်လျှင် Code 6 လုံး ပေါ်လာမည်။ ထို Code ကို user ကို ပေးလိုက်ပါ။');
      return json({ ok: true });
    }
    if (text === '/pending') {
      const rows = await dbOf(env).prepare(
        "SELECT email, id, created_at FROM registrations WHERE status = 'pending' ORDER BY created_at DESC LIMIT 20",
      ).all();
      const list = (rows.results || []).map((r) => `• ${r.email} — <code>${r.id}</code>`).join('\n');
      await sendMessage(env, String(message.chat.id), list ? `စောင့်ဆိုင်းနေသည် ${rows.results.length} ခု\n${list}` : 'စောင့်ဆိုင်းနေသည် မရှိပါ။');
      return json({ ok: true });
    }
  }
  return json({ ok: true });
}

async function notifyAdmin(env, id, email, request) {
  const chatId = String(env.ADMIN_CHAT_ID || '');
  if (!chatId || !env.TELEGRAM_BOT_TOKEN) return { ok: false };
  await ensureWebhook(env, request);
  const domain = email.split('@')[1];
  const when = new Date().toLocaleString('en-GB', { timeZone: 'Asia/Yangon' });
  const text = [
    '🆕 <b>Nara TTS — မှတ်ပုံတင်တောင်းဆိုမှု</b>',
    `📧 <code>${escapeHtml(email)}</code>`,
    `🌐 ${escapeHtml(domain)} — MX ✔`,
    `🕒 ${when} (MMT)`,
    `🆔 <code>${id}</code>`,
    '',
    'Admin က အတည်ပြုမည်ဆိုလျှင် Code 6 လုံး ထုတ်ပေးပါမည်။',
    'ထို Code ကို user ထံ ပေးပို့ပါ။',
  ].join('\n');
  return sendMessage(env, chatId, text, {
    reply_markup: {
      inline_keyboard: [[
        { text: '✅ Approve', callback_data: `approve:${id}` },
        { text: '❌ Reject', callback_data: `reject:${id}` },
      ]],
    },
  });
}

function approvedText(email, id, code, when) {
  return [
    '✅ <b>အတည်ပြုပြီး</b>',
    `📧 <code>${escapeHtml(email)}</code>`,
    `🆔 <code>${id}</code>`,
    '',
    `🔑 ကုဒ်: <code>${code}</code>`,
    'ဤ Code 6 လုံးကို user ထံ ပေးပို့ပါ။',
    new Date(when).toLocaleString('en-GB', { timeZone: 'Asia/Yangon' }),
  ].join('\n');
}

async function ensureWebhook(env, request) {
  if (webhookReady || !env.TELEGRAM_BOT_TOKEN) return;
  webhookReady = true;
  try {
    const origin = new URL(request.url).origin;
    const secret = String(env.TG_WEBHOOK_SECRET || '');
    const target = `${origin}/tg${secret ? `/${secret}` : ''}`;
    await fetch(`https://api.telegram.org/bot${env.TELEGRAM_BOT_TOKEN}/setWebhook`, {
      method: 'POST',
      headers: { 'content-type': 'application/json' },
      body: JSON.stringify({
        url: target,
        secret_token: secret || undefined,
        allowed_updates: ['message', 'callback_query'],
        drop_pending_updates: false,
      }),
    });
  } catch (_) {
    webhookReady = false;
  }
}

async function sendMessage(env, chatId, text, extra) {
  return tg(env, 'sendMessage', {
    chat_id: chatId,
    text,
    parse_mode: 'HTML',
    disable_web_page_preview: true,
    ...(extra || {}),
  });
}

async function editMessage(env, message, text) {
  if (!message) return { ok: false };
  return tg(env, 'editMessageText', {
    chat_id: message.chat.id,
    message_id: message.message_id,
    text,
    parse_mode: 'HTML',
    disable_web_page_preview: true,
  });
}

async function answerCallback(env, id, text) {
  return tg(env, 'answerCallbackQuery', { callback_query_id: id, text, show_alert: false });
}

async function tg(env, method, payload) {
  if (!env.TELEGRAM_BOT_TOKEN) return { ok: false };
  try {
    const res = await fetch(`https://api.telegram.org/bot${env.TELEGRAM_BOT_TOKEN}/${method}`, {
      method: 'POST',
      headers: { 'content-type': 'application/json' },
      body: JSON.stringify(payload),
    });
    return await res.json();
  } catch (error) {
    return { ok: false, error: String(error) };
  }
}

/* ------------------------------------------------------------------ helpers */

/** D1 binding: a dedicated NARA_DB when present, otherwise the Sites DB. */
function dbOf(env) {
  const db = env.NARA_DB || env.DB;
  if (!db) throw new Error('No D1 binding: add NARA_DB (or DB) to the Worker');
  return db;
}

async function ensureSchema(env) {
  if (schemaReady) return;
  const db = dbOf(env);
  for (const statement of SCHEMA) {
    await db.prepare(statement).run();
  }
  schemaReady = true;
}

/** True when the domain publishes an MX record (so it can really receive mail). */
async function domainHasMail(domain, env) {
  if (!domain || domain.length > 253) return false;
  const kv = env.NARA_KV;
  if (kv) {
    try {
      const cached = await kv.get(`mx:${domain}`);
      if (cached === '1') return true;
      if (cached === '0') return false;
    } catch (_) {
      /* cache is best effort */
    }
  }
  const result = await lookupMailDomain(domain);
  if (kv) {
    try {
      await kv.put(`mx:${domain}`, result ? '1' : '0', { expirationTtl: 43200 });
    } catch (_) {
      /* cache is best effort */
    }
  }
  return result;
}

async function lookupMailDomain(domain) {
  const query = async (type) => {
    const res = await fetch(
      `https://cloudflare-dns.com/dns-query?name=${encodeURIComponent(domain)}&type=${type}`,
      { headers: { accept: 'application/dns-json' } },
    );
    if (!res.ok) return null;
    return res.json();
  };
  try {
    const mx = await query('MX');
    const answers = (mx && mx.Answer) || [];
    const hasMx = answers.some((a) => a.type === 15 && a.data && a.data.trim() !== '.');
    if (hasMx) return true;
    // A.N.S. null MX (". ") explicitly rejects mail.
    if (answers.some((a) => a.type === 15 && a.data && a.data.trim() === '.')) return false;
    const a = await query('A');
    return Boolean(a && (a.Answer || []).length > 0);
  } catch (_) {
    return false;
  }
}

function normaliseEmail(email) {
  const [localRaw, domain] = email.split('@');
  let local = localRaw;
  if (domain === 'gmail.com' || domain === 'googlemail.com') {
    local = local.split('+')[0].replace(/\./g, '');
    return `${local}@gmail.com`;
  }
  return `${local}@${domain}`;
}

async function hashIp(request, env) {
  const ip = request.headers.get('cf-connecting-ip') || 'unknown';
  const data = new TextEncoder().encode(`${ip}|${env.TG_WEBHOOK_SECRET || 'nara'}`);
  const digest = await crypto.subtle.digest('SHA-256', data);
  return [...new Uint8Array(digest)].slice(0, 12).map((b) => b.toString(16).padStart(2, '0')).join('');
}

function sixDigits() {
  const buffer = new Uint32Array(1);
  crypto.getRandomValues(buffer);
  return String(100000 + (buffer[0] % 900000));
}

function randomHex(bytes) {
  const buffer = new Uint8Array(bytes);
  crypto.getRandomValues(buffer);
  return [...buffer].map((b) => b.toString(16).padStart(2, '0')).join('');
}

function safeEqual(a, b) {
  const left = String(a);
  const right = String(b);
  if (left.length !== right.length) return false;
  let diff = 0;
  for (let i = 0; i < left.length; i += 1) diff |= left.charCodeAt(i) ^ right.charCodeAt(i);
  return diff === 0;
}

function escapeHtml(value) {
  return String(value).replace(/[&<>]/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;' }[c]));
}

async function readJson(request) {
  try {
    const text = await request.text();
    return text ? JSON.parse(text) : {};
  } catch (_) {
    return {};
  }
}

function json(body, status = 200) {
  return new Response(JSON.stringify(body), { status, headers: JSON_HEADERS });
}
