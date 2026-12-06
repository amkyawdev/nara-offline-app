/**
 * Nara TTS — registration / activation API.
 *
 * Flow
 *   1. App POST /api/register {email, deviceId}
 *        - email format + MX record check (Cloudflare DNS-over-HTTPS)
 *        - disposable / placeholder domains rejected
 *        - row stored as "pending", admin gets a Telegram message with
 *          Approve / Reject buttons.
 *   2. Admin taps Approve or sends /approve USER_ID -> a 6 digit code is
 *      generated and shown in the admin's Telegram chat. The admin passes the
 *      code to the user.
 *   3. App POST /api/verify {email, code} -> license token, row marked used.
 *
 * Admin commands: /start /help /users /pending /approve /reject /code /block
 *                 /unblock /reset /stats /logs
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
const DEFAULT_CODE_MINUTES = 30;
const MAX_CODE_MINUTES = 24 * 60;

const ADMIN_COMMANDS = [
  ['start', 'Bot အကြောင်း'],
  ['help', 'Command စာရင်း'],
  ['users', 'Users စာရင်း (status filter ပါ)'],
  ['pending', 'စောင့်ဆိုင်းနေသူများ'],
  ['approve', 'Approve — user list'],
  ['reject', 'Reject — user list'],
  ['code', 'Code အသစ် — user list'],
  ['block', 'Block — user list'],
  ['unblock', 'Unblock — user list'],
  ['reset', 'Reset + Code — user list'],
  ['stats', 'စာရင်း အနှစ်ချုပ်'],
  ['logs', 'နောက်ဆုံး logs'],
  ['myid', 'သင့် Chat ID ကြည့်ရန်'],
  ['cancel', 'လုပ်ဆောင်ချက် ပယ်ဖျက်'],
];

const ACTION_LABELS = {
  approve: 'Approve',
  reject: 'Reject',
  code: 'Code အသစ်',
  block: 'Block',
  unblock: 'Unblock',
  reset: 'Reset + Code အသစ်',
};

const ACTION_STATUSES = {
  approve: ['pending', 'rejected', 'locked'],
  reject: ['pending', 'approved'],
  code: ['pending', 'approved', 'rejected', 'locked'],
  block: null,
  unblock: ['blocked'],
  reset: null,
};

const SESSION_TTL_MS = 10 * 60 * 1000;

const STATUS_LABELS = {
  pending: '⏳ pending',
  approved: '✅ approved',
  used: '🟢 active',
  rejected: '❌ rejected',
  locked: '🔒 locked',
  blocked: '🚫 blocked',
};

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
     code_expires_at INTEGER,
     license_device_id TEXT,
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
  `CREATE INDEX IF NOT EXISTS idx_reg_status ON registrations (status, created_at)`,
  `CREATE TABLE IF NOT EXISTS admin_logs (
     id INTEGER PRIMARY KEY AUTOINCREMENT,
     action TEXT NOT NULL,
     user_id INTEGER,
     email TEXT,
     actor TEXT,
     detail TEXT,
     created_at INTEGER NOT NULL
   )`,
  `CREATE INDEX IF NOT EXISTS idx_logs_created ON admin_logs (created_at)`,
  `CREATE TABLE IF NOT EXISTS bot_sessions (
     chat_id TEXT PRIMARY KEY,
     action TEXT NOT NULL,
     created_at INTEGER NOT NULL
   )`,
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
    'SELECT rowid AS user_id, id, status, created_at FROM registrations WHERE email_norm = ? ORDER BY created_at DESC LIMIT 1',
  ).bind(norm).first();

  if (existing) {
    if (existing.status === 'blocked') {
      return json({
        error: 'blocked',
        status: 'blocked',
        message: 'ဤအကောင့်ကို Admin က ပိတ်ထားပါသည်။ Admin ကို ဆက်သွယ်ပါ။',
      }, 403);
    }
    if (existing.status === 'rejected') {
      return json({
        error: 'rejected',
        status: 'rejected',
        message: 'မှတ်ပုံတင်မှုကို Admin က ပယ်ချထားပါသည်။ Admin ကို ဆက်သွယ်ပါ။',
      }, 403);
    }
    if (existing.status === 'locked') {
      return json({
        error: 'locked',
        status: 'locked',
        message: 'ကြိုးစားမှု များလွန်းပါသည်။ Admin ကို ပြန်ဆက်သွယ်ပါ။',
      }, 429);
    }
    if (existing.status === 'used') {
      return json({
        error: 'already_active',
        status: 'used',
        message: 'ဤအီးမေးလ်ဖြင့် အသုံးပြုပြီး ဖြစ်ပါသည်။ Admin ကို /Reset ပြုလုပ်ရန် ပြောပါ။',
      }, 409);
    }
    if (existing.status === 'pending' && now - existing.created_at < PENDING_REUSE_MS) {
      return json({
        ok: true,
        status: 'pending',
        requestId: existing.id,
        userId: existing.user_id,
        reused: true,
      });
    }
    if (existing.status === 'approved' && now - existing.created_at < PENDING_REUSE_MS) {
      return json({
        ok: true,
        status: 'approved',
        requestId: existing.id,
        userId: existing.user_id,
        reused: true,
      });
    }
  }

  const id = randomHex(6);
  await db.prepare(
    `INSERT INTO registrations (id, email, email_norm, device_id, status, ip_hash, created_at, updated_at)
     VALUES (?, ?, ?, ?, 'pending', ?, ?, ?)`,
  ).bind(id, email, norm, deviceId, ipHash, now, now).run();

  const inserted = await db.prepare(
    'SELECT rowid AS user_id FROM registrations WHERE id = ?',
  ).bind(id).first();
  const userId = inserted?.user_id ?? null;
  await logEvent(env, 'register', { userId, email, actor: 'app', detail: id });

  const sent = await notifyAdmin(env, id, email, request, userId);
  return json({
    ok: true,
    status: 'pending',
    requestId: id,
    userId,
    notified: sent.ok,
    message: 'မှတ်ပုံတင်မှု ရောက်ပါပြီ။ Code 6 လုံးကို Admin ထံမှ ရယူပါ။',
  });
}

async function handleVerify(request, env) {
  if (request.method !== 'POST') return json({ error: 'method_not_allowed' }, 405);
  const body = await readJson(request);
  const email = String(body.email || '').trim().toLowerCase();
  const code = String(body.code || '').trim();
  const deviceId = String(body.deviceId || '').slice(0, 128);
  if (!EMAIL_RE.test(email)) return json({ error: 'invalid_email', message: 'အီးမေးလ် ပုံစံ မမှန်ပါ' }, 400);
  if (!/^\d{6}$/.test(code)) {
    return json({ error: 'invalid_code', message: 'Code သည် ဂဏန်း ၆ လုံး ဖြစ်ရမည်။' }, 400);
  }

  await ensureSchema(env);
  const db = dbOf(env);
  const userId = Number.parseInt(String(body.userId ?? ''), 10);
  if (!Number.isFinite(userId) || userId <= 0) {
    return json({
      error: 'invalid_user',
      message: 'User ID မမှန်ပါ။ မှတ်ပုံတင်မှုမှ ရရှိသော User ID ကို ပြန်စစ်ပါ။',
    }, 400);
  }
  if (!deviceId) {
    return json({
      error: 'device_required',
      message: 'ဤစက်၏ Device ID မတွေ့ပါ။ အက်ပ်ကို ပြန်ဖွင့်ပြီး ထပ်ကြိုးစားပါ။',
    }, 400);
  }

  const row = await db.prepare(
    'SELECT rowid AS user_id, * FROM registrations WHERE rowid = ? AND email_norm = ? ORDER BY created_at DESC LIMIT 1',
  ).bind(userId, normaliseEmail(email)).first();

  if (!row) {
    return json({
      error: 'user_mismatch',
      message: 'Gmail နှင့် User ID မကိုက်ညီပါ။ Admin ထံမှ User ID ကို ပြန်စစ်ပါ။',
    }, 404);
  }
  if (row.status === 'blocked') {
    return json({ error: 'blocked', message: 'ဤအကောင့်ကို Admin က ပိတ်ထားပါသည်။ Admin ကို ဆက်သွယ်ပါ။' }, 403);
  }
  if (row.status === 'rejected') {
    return json({ error: 'rejected', message: 'မှတ်ပုံတင်မှုကို Admin က ပယ်ချထားပါသည်။' }, 403);
  }
  if (row.status === 'locked') {
    return json({ error: 'locked', message: 'ကြိုးစားမှု များလွန်းပါသည်။ Admin ကို ပြန်ဆက်သွယ်ပါ။' }, 429);
  }
  if (row.status === 'used' && row.license) {
    // A code/license is bound to the first phone that activated it.
    if (row.license_device_id && safeEqual(String(row.license_device_id), deviceId)) {
      return json({
        ok: true,
        status: 'active',
        email: row.email,
        userId: row.user_id,
        license: row.license,
        message: 'ဤစက်တွင် အသုံးပြုနိုင်ပါပြီ။',
      });
    }
    return json({
      error: 'device_mismatch',
      message: 'ဤ Gmail နှင့် Code ကို အခြားဖုန်းတွင် အသုံးပြုပြီး ဖြစ်ပါသည်။ ဖုန်းတစ်လုံးအတွက်သာ အသုံးပြုနိုင်ပါသည်။ Admin ကို ဆက်သွယ်ပါ။',
    }, 409);
  }
  if (row.status !== 'approved' || !row.code) {
    return json({
      error: 'pending',
      status: 'pending',
      message: 'Admin က အတည်ပြုရန် စောင့်ဆိုင်းနေပါသည်။ Code 6 လုံးကို Admin ထံမှ ရယူပါ။',
    }, 409);
  }

  if (row.code_expires_at && Date.now() > Number(row.code_expires_at)) {
    await logEvent(env, 'code_expired', {
      userId: row.user_id,
      email: row.email,
      actor: 'app',
    });
    return json({
      error: 'code_expired',
      status: 'approved',
      message: 'Code သက်တမ်း ကုန်ဆုံးပါပြီ။ Admin ထံမှ Code အသစ် ရယူပါ။',
    }, 410);
  }

  if (!safeEqual(code, row.code)) {
    const attempts = Number(row.attempts || 0) + 1;
    const locked = attempts >= MAX_ATTEMPTS;
    await db.prepare('UPDATE registrations SET attempts = ?, status = ?, updated_at = ? WHERE id = ?')
      .bind(attempts, locked ? 'locked' : row.status, Date.now(), row.id).run();
    await logEvent(env, 'wrong_code', {
      userId: row.user_id,
      email: row.email,
      actor: 'app',
      detail: `attempt ${attempts}${locked ? ' (locked)' : ''}`,
    });
    return json({
      error: locked ? 'locked' : 'wrong_code',
      message: locked
        ? 'ကြိုးစားမှု များလွန်းပါသည်။ Admin ကို ပြန်ဆက်သွယ်ပါ။'
        : `Code မှားနေပါသည်။ ကျန်ရှိ အခွင့်အရေး ${MAX_ATTEMPTS - attempts} ကြိမ်။`,
    }, locked ? 429 : 401);
  }

  const license = randomHex(24);
  const now = Date.now();
  await db.prepare(
    "UPDATE registrations SET status = 'used', used_at = ?, license = ?, license_device_id = ?, device_id = ?, updated_at = ? WHERE id = ?",
  ).bind(now, license, deviceId, deviceId, now, row.id).run();
  await logEvent(env, 'activate', {
    userId: row.user_id,
    email: row.email,
    actor: 'app',
    detail: `license ${license.slice(0, 8)}… device ${deviceId.slice(0, 8)}…`,
  });

  return json({
    ok: true,
    status: 'active',
    email: row.email,
    userId: row.user_id,
    license,
    message: 'အတည်ပြုပြီးပါပြီ။ ဤဖုန်းတစ်လုံးအတွက်သာ အသုံးပြုနိုင်ပါသည်။',
  });
}

async function handleStatus(request, env) {
  if (request.method !== 'POST') return json({ error: 'method_not_allowed' }, 405);
  const body = await readJson(request);
  const email = String(body.email || '').trim().toLowerCase();
  const license = String(body.license || '').trim();
  if (!EMAIL_RE.test(email)) return json({ error: 'invalid_email' }, 400);
  await ensureSchema(env);
  const db = dbOf(env);

  let row = null;
  if (license) {
    row = await db.prepare(
      'SELECT rowid AS user_id, status, email, license, created_at FROM registrations WHERE license = ? AND email_norm = ? ORDER BY created_at DESC LIMIT 1',
    ).bind(license, normaliseEmail(email)).first();
    if (!row) {
      const byEmail = await db.prepare(
        'SELECT rowid AS user_id, status, email, license, created_at FROM registrations WHERE email_norm = ? ORDER BY created_at DESC LIMIT 1',
      ).bind(normaliseEmail(email)).first();
      if (!byEmail) return json({ ok: true, status: 'unknown' });
      return json({
        ok: true,
        status: 'revoked',
        email: byEmail.email,
        userId: byEmail.user_id,
      });
    }
  } else {
    row = await db.prepare(
      'SELECT rowid AS user_id, status, email, license, created_at FROM registrations WHERE email_norm = ? ORDER BY created_at DESC LIMIT 1',
    ).bind(normaliseEmail(email)).first();
    if (!row) return json({ ok: true, status: 'unknown' });
  }

  return json({
    ok: true,
    status: row.status === 'used' ? 'active' : row.status,
    email: row.email,
    userId: row.user_id,
  });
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
    const actorId = query.from?.id ?? query.message?.chat?.id;
    if (!isAdmin(env, actorId)) {
      await answerCallback(env, query.id, 'Admin မဟုတ်ပါ');
      return json({ ok: true });
    }
    const [action, ident] = query.data.split(':');
    const row = ident ? await findRegistration(env, ident) : null;
    if (!row) {
      await answerCallback(env, query.id, 'တောင်းဆိုမှု မတွေ့ပါ');
      return json({ ok: true });
    }
    if (action === 'approve') {
      const result = await approveRegistration(env, row, { actor: 'telegram' });
      if (!result.ok) {
        await answerCallback(env, query.id, result.message);
        return json({ ok: true });
      }
      await answerCallback(env, query.id, 'အတည်ပြုပြီး — Code ကို ပေးလိုက်ပါ');
      await editMessage(
        env,
        query.message,
        approvedText(row.email, row.user_id, result.code, result.expiresAt),
      );
      return json({ ok: true });
    }
    if (action === 'reject') {
      await rejectRegistration(env, row, { actor: 'telegram' });
      await answerCallback(env, query.id, 'ပယ်ချပြီး');
      await editMessage(
        env,
        query.message,
        `❌ ပယ်ချထားသည်\n📧 <code>${escapeHtml(row.email)}</code>\n👤 USER_ID: <code>${row.user_id}</code>`,
      );
      return json({ ok: true });
    }
    await answerCallback(env, query.id, 'မသိသော လုပ်ဆောင်ချက်');
    return json({ ok: true });
  }

  const message = update.message;
  if (!message || typeof message.text !== 'string') return json({ ok: true });
  const chatId = String(message.chat.id);
  const { command, args } = parseCommand(message.text);

  if (command === 'myid') {
    await sendMessage(env, chatId, `သင့် Chat ID: <code>${chatId}</code>`);
    return json({ ok: true });
  }

  if (!isAdmin(env, chatId)) {
    if (command === 'start' || command === 'help') {
      await sendMessage(env, chatId, userHelpText(chatId));
    } else {
      await sendMessage(
        env,
        chatId,
        `ဤ bot သည် Nara TTS Admin အတွက်သာ ဖြစ်ပါသည်။\n` +
          `သင့် Chat ID: <code>${chatId}</code>\n` +
          'Admin: @amkyaw.dev.1 (TikTok)',
      );
    }
    return json({ ok: true });
  }

  if (command === 'cancel') {
    await clearSession(env, chatId);
    await sendMessage(env, chatId, '❎ လုပ်ဆောင်ချက် ပယ်ဖျက်ပြီးပါပြီ။');
    return json({ ok: true });
  }

  const isCommand = message.text.trim().startsWith('/');
  if (!isCommand) {
    const session = await getSession(env, chatId);
    if (session) {
      const selectedUserId = parseUserSelection(message.text);
      if (selectedUserId === null) {
        await sendMessage(
          env,
          chatId,
          'USER_ID ကို <code>user 1</code> ပုံစံနဲ့ ရိုက်ပါ။\nမလုပ်တော့ရင် /cancel ရိုက်ပါ။',
        );
        return json({ ok: true });
      }
      await clearSession(env, chatId);
      return runAdminAction(env, chatId, session.action, String(selectedUserId));
    }
    return json({ ok: true });
  }

  switch (command) {
    case 'start':
    case 'help':
      await sendMessage(env, chatId, helpText());
      return json({ ok: true });
    case 'users':
      await sendMessage(env, chatId, await usersText(env, args[0]));
      return json({ ok: true });
    case 'pending':
      await sendMessage(env, chatId, await usersText(env, 'pending'));
      return json({ ok: true });
    case 'approve':
    case 'reject':
    case 'code':
    case 'block':
    case 'unblock':
    case 'reset':
      if (!args[0]) {
        await startActionSession(env, chatId, command);
        return json({ ok: true });
      }
      return runAdminAction(env, chatId, command, args[0], args[1]);
    case 'stats':
      await sendMessage(env, chatId, await statsText(env));
      return json({ ok: true });
    case 'logs':
      await sendMessage(env, chatId, await logsText(env));
      return json({ ok: true });
    default:
      await sendMessage(
        env,
        chatId,
        `မသိသော command: <code>${escapeHtml(command)}</code>\n\n${helpText()}`,
      );
      return json({ ok: true });
  }
}

function runAdminAction(env, chatId, action, ident, extra) {
  switch (action) {
    case 'approve':
      return adminApprove(env, chatId, ident);
    case 'reject':
      return adminReject(env, chatId, ident);
    case 'code':
      return adminCode(env, chatId, ident, extra);
    case 'block':
      return adminBlock(env, chatId, ident);
    case 'unblock':
      return adminUnblock(env, chatId, ident);
    case 'reset':
      return adminReset(env, chatId, ident);
    default:
      return json({ ok: true });
  }
}

async function startActionSession(env, chatId, action) {
  const rows = await usersForAction(env, action);
  if (rows.length === 0) {
    await clearSession(env, chatId);
    await sendMessage(env, chatId, 'ဒီ action အတွက် user မတွေ့ပါ။');
    return;
  }
  await saveSession(env, chatId, action);
  await sendMessage(env, chatId, userListText(action, rows));
}

async function usersForAction(env, action) {
  const statuses = ACTION_STATUSES[action];
  let sql =
    'SELECT rowid AS user_id, email, status, created_at FROM registrations';
  const params = [];
  if (statuses && statuses.length > 0) {
    sql += ` WHERE status IN (${statuses.map(() => '?').join(',')})`;
    params.push(...statuses);
  }
  sql += ' ORDER BY created_at DESC LIMIT 15';
  const rows = await dbOf(env).prepare(sql).bind(...params).all();
  return rows.results || [];
}

function userListText(action, rows) {
  const label = ACTION_LABELS[action] || action;
  const lines = rows.map((row, index) => {
    const when = new Date(row.created_at).toLocaleString('en-GB', {
      timeZone: 'Asia/Yangon',
    });
    return (
      `${index + 1}. 👤 USER_ID: <code>${row.user_id}</code> · ${escapeHtml(row.email)}\n` +
      `   ${STATUS_LABELS[row.status] || row.status} · ${when}`
    );
  });
  return [
    `🎯 <b>${label}</b> — ဘယ် user ကို ရွေးမလဲ?`,
    '',
    ...lines,
    '',
    'ရွေးရန်: <code>user 1</code> လို့ ရိုက်ပါ။',
    'မလုပ်တော့ရင် /cancel ရိုက်ပါ။',
  ].join('\n');
}

async function saveSession(env, chatId, action) {
  await dbOf(env).prepare(
    'INSERT OR REPLACE INTO bot_sessions (chat_id, action, created_at) VALUES (?, ?, ?)',
  ).bind(String(chatId), action, Date.now()).run();
}

async function getSession(env, chatId) {
  const row = await dbOf(env).prepare(
    'SELECT action, created_at FROM bot_sessions WHERE chat_id = ?',
  ).bind(String(chatId)).first();
  if (!row) return null;
  if (Date.now() - Number(row.created_at) > SESSION_TTL_MS) {
    await clearSession(env, chatId);
    return null;
  }
  return row;
}

async function clearSession(env, chatId) {
  await dbOf(env).prepare('DELETE FROM bot_sessions WHERE chat_id = ?')
    .bind(String(chatId)).run();
}

function parseUserSelection(text) {
  const match = String(text || '').trim().match(/^(?:user[\s_#-]*)?#?(\d+)$/i);
  return match ? Number(match[1]) : null;
}

function isAdmin(env, id) {
  const admin = String(env.ADMIN_CHAT_ID || '');
  return admin !== '' && String(id ?? '') === admin;
}

function parseCommand(text) {
  const parts = String(text || '').trim().split(/\s+/);
  const raw = parts[0] || '';
  const command = raw.replace(/^\//, '').split('@')[0].toLowerCase();
  return { command, args: parts.slice(1) };
}

async function findRegistration(env, ident) {
  const value = String(ident || '').trim();
  if (!value) return null;
  const db = dbOf(env);
  if (/^\d+$/.test(value)) {
    return db.prepare('SELECT rowid AS user_id, * FROM registrations WHERE rowid = ?')
      .bind(Number(value)).first();
  }
  return db.prepare('SELECT rowid AS user_id, * FROM registrations WHERE id = ?')
    .bind(value).first();
}

function clampMinutes(value, fallback = DEFAULT_CODE_MINUTES) {
  const parsed = Number.parseInt(String(value ?? ''), 10);
  if (!Number.isFinite(parsed)) return fallback;
  return Math.min(MAX_CODE_MINUTES, Math.max(1, parsed));
}

async function approveRegistration(env, row, { actor = 'admin' } = {}) {
  if (row.status === 'blocked') {
    return { ok: false, message: 'User ကို block ထားပါသည်။ /Unblock လုပ်ပါ။' };
  }
  if (row.status === 'used') {
    return { ok: false, message: 'User ကို အသုံးပြုပြီး ဖြစ်ပါသည်။ /Reset လုပ်ပါ။' };
  }
  const code = sixDigits();
  const now = Date.now();
  const expiresAt = now + DEFAULT_CODE_MINUTES * 60 * 1000;
  await dbOf(env).prepare(
    "UPDATE registrations SET status='approved', code=?, code_expires_at=?, approved_at=?, attempts=0, updated_at=? WHERE id=?",
  ).bind(code, expiresAt, now, now, row.id).run();
  await logEvent(env, 'approve', {
    userId: row.user_id,
    email: row.email,
    actor,
    detail: `code ${code}, ${DEFAULT_CODE_MINUTES}m`,
  });
  return { ok: true, code, expiresAt };
}

async function rejectRegistration(env, row, { actor = 'admin' } = {}) {
  await dbOf(env).prepare(
    "UPDATE registrations SET status='rejected', code=NULL, code_expires_at=NULL, license=NULL, license_device_id=NULL, updated_at=? WHERE id=?",
  ).bind(Date.now(), row.id).run();
  await logEvent(env, 'reject', { userId: row.user_id, email: row.email, actor });
  return { ok: true };
}

async function issueCode(env, row, minutes, { actor = 'admin' } = {}) {
  if (row.status === 'blocked') {
    return { ok: false, message: 'User ကို block ထားပါသည်။ /Unblock လုပ်ပါ။' };
  }
  if (row.status === 'used') {
    return { ok: false, message: 'User ကို အသုံးပြုပြီး ဖြစ်ပါသည်။ /Reset လုပ်ပါ။' };
  }
  const code = sixDigits();
  const now = Date.now();
  const expiresAt = now + minutes * 60 * 1000;
  await dbOf(env).prepare(
    "UPDATE registrations SET status='approved', code=?, code_expires_at=?, approved_at=?, attempts=0, updated_at=? WHERE id=?",
  ).bind(code, expiresAt, now, now, row.id).run();
  await logEvent(env, 'code', {
    userId: row.user_id,
    email: row.email,
    actor,
    detail: `code ${code}, ${minutes}m`,
  });
  return { ok: true, code, expiresAt, minutes };
}

async function blockRegistration(env, row, { actor = 'admin' } = {}) {
  await dbOf(env).prepare(
    "UPDATE registrations SET status='blocked', code=NULL, code_expires_at=NULL, license=NULL, license_device_id=NULL, updated_at=? WHERE id=?",
  ).bind(Date.now(), row.id).run();
  await logEvent(env, 'block', { userId: row.user_id, email: row.email, actor });
  return { ok: true };
}

async function unblockRegistration(env, row, { actor = 'admin' } = {}) {
  await dbOf(env).prepare(
    "UPDATE registrations SET status='pending', code=NULL, code_expires_at=NULL, license=NULL, license_device_id=NULL, attempts=0, approved_at=NULL, used_at=NULL, updated_at=? WHERE id=?",
  ).bind(Date.now(), row.id).run();
  await logEvent(env, 'unblock', { userId: row.user_id, email: row.email, actor });
  return { ok: true };
}

async function resetRegistration(env, row, { actor = 'admin' } = {}) {
  await dbOf(env).prepare(
    "UPDATE registrations SET status='pending', code=NULL, code_expires_at=NULL, license=NULL, license_device_id=NULL, attempts=0, approved_at=NULL, used_at=NULL, updated_at=? WHERE id=?",
  ).bind(Date.now(), row.id).run();
  await logEvent(env, 'reset', { userId: row.user_id, email: row.email, actor });
  return { ok: true };
}

async function adminApprove(env, chatId, ident) {
  if (!ident) {
    await sendMessage(env, chatId, usageText('approve'));
    return json({ ok: true });
  }
  const row = await findRegistration(env, ident);
  if (!row) {
    await sendMessage(env, chatId, `USER_ID <code>${escapeHtml(ident || '')}</code> မတွေ့ပါ။`);
    return json({ ok: true });
  }
  const result = await approveRegistration(env, row, { actor: 'admin' });
  if (!result.ok) {
    await sendMessage(env, chatId, result.message);
    return json({ ok: true });
  }
  await sendMessage(
    env,
    chatId,
    approvedText(row.email, row.user_id, result.code, result.expiresAt),
  );
  return json({ ok: true });
}

async function adminReject(env, chatId, ident) {
  if (!ident) {
    await sendMessage(env, chatId, usageText('reject'));
    return json({ ok: true });
  }
  const row = await findRegistration(env, ident);
  if (!row) {
    await sendMessage(env, chatId, `USER_ID <code>${escapeHtml(ident || '')}</code> မတွေ့ပါ။`);
    return json({ ok: true });
  }
  await rejectRegistration(env, row, { actor: 'admin' });
  await sendMessage(
    env,
    chatId,
    `❌ ပယ်ချပြီး\n📧 <code>${escapeHtml(row.email)}</code>\n👤 USER_ID: <code>${row.user_id}</code>`,
  );
  return json({ ok: true });
}

async function adminCode(env, chatId, ident, rawMinutes) {
  if (!ident) {
    await sendMessage(env, chatId, usageText('code'));
    return json({ ok: true });
  }
  const row = await findRegistration(env, ident);
  if (!row) {
    await sendMessage(env, chatId, `USER_ID <code>${escapeHtml(ident || '')}</code> မတွေ့ပါ။`);
    return json({ ok: true });
  }
  const minutes = clampMinutes(rawMinutes);
  const result = await issueCode(env, row, minutes, { actor: 'admin' });
  if (!result.ok) {
    await sendMessage(env, chatId, result.message);
    return json({ ok: true });
  }
  await sendMessage(
    env,
    chatId,
    approvedText(row.email, row.user_id, result.code, result.expiresAt, minutes),
  );
  return json({ ok: true });
}

async function adminBlock(env, chatId, ident) {
  if (!ident) {
    await sendMessage(env, chatId, usageText('block'));
    return json({ ok: true });
  }
  const row = await findRegistration(env, ident);
  if (!row) {
    await sendMessage(env, chatId, `USER_ID <code>${escapeHtml(ident || '')}</code> မတွေ့ပါ။`);
    return json({ ok: true });
  }
  await blockRegistration(env, row, { actor: 'admin' });
  await sendMessage(
    env,
    chatId,
    `🚫 Block လုပ်ပြီး\n📧 <code>${escapeHtml(row.email)}</code>\n👤 USER_ID: <code>${row.user_id}</code>`,
  );
  return json({ ok: true });
}

async function adminUnblock(env, chatId, ident) {
  if (!ident) {
    await sendMessage(env, chatId, usageText('unblock'));
    return json({ ok: true });
  }
  const row = await findRegistration(env, ident);
  if (!row) {
    await sendMessage(env, chatId, `USER_ID <code>${escapeHtml(ident || '')}</code> မတွေ့ပါ။`);
    return json({ ok: true });
  }
  await unblockRegistration(env, row, { actor: 'admin' });
  await sendMessage(
    env,
    chatId,
    `♻️ Unblock လုပ်ပြီး — status: pending\n📧 <code>${escapeHtml(row.email)}</code>\n👤 USER_ID: <code>${row.user_id}</code>`,
  );
  return json({ ok: true });
}

async function adminReset(env, chatId, ident) {
  if (!ident) {
    await sendMessage(env, chatId, usageText('reset'));
    return json({ ok: true });
  }
  const row = await findRegistration(env, ident);
  if (!row) {
    await sendMessage(env, chatId, `USER_ID <code>${escapeHtml(ident || '')}</code> မတွေ့ပါ။`);
    return json({ ok: true });
  }
  await resetRegistration(env, row, { actor: 'admin' });
  const fresh = await findRegistration(env, row.user_id);
  const result = await issueCode(env, fresh, DEFAULT_CODE_MINUTES, { actor: 'admin' });
  if (!result.ok) {
    await sendMessage(env, chatId, result.message);
    return json({ ok: true });
  }
  await sendMessage(
    env,
    chatId,
    `🔄 Reset လုပ်ပြီး Code အသစ်\n\n${approvedText(
      fresh.email,
      fresh.user_id,
      result.code,
      result.expiresAt,
      DEFAULT_CODE_MINUTES,
    )}`,
  );
  return json({ ok: true });
}

async function usersText(env, statusFilter) {
  const db = dbOf(env);
  const allowed = new Set(['pending', 'approved', 'used', 'rejected', 'locked', 'blocked']);
  const filter = String(statusFilter || '').toLowerCase();
  let sql =
    'SELECT rowid AS user_id, email, status, code, code_expires_at, created_at FROM registrations';
  const params = [];
  if (allowed.has(filter)) {
    sql += ' WHERE status = ?';
    params.push(filter);
  }
  sql += ' ORDER BY created_at DESC LIMIT 25';
  const rows = await db.prepare(sql).bind(...params).all();
  const list = rows.results || [];
  if (list.length === 0) return 'မတွေ့ပါ။';
  const lines = list.map((row) => {
    const when = new Date(row.created_at).toLocaleString('en-GB', {
      timeZone: 'Asia/Yangon',
    });
    const code =
      row.status === 'approved' && row.code
        ? ` · 🔑 <code>${row.code}</code>` +
          (row.code_expires_at
            ? ` (${new Date(row.code_expires_at).toLocaleTimeString('en-GB', {
                timeZone: 'Asia/Yangon',
              })})`
            : '')
        : '';
    return `👤 USER_ID: <code>${row.user_id}</code> · ${escapeHtml(row.email)}\n   ${
      STATUS_LABELS[row.status] || row.status
    }${code} · ${when}`;
  });
  return `<b>Users</b> (${list.length}${allowed.has(filter) ? ` · ${filter}` : ''})\n\n${lines.join('\n\n')}`;
}

async function statsText(env) {
  const db = dbOf(env);
  const rows = await db.prepare(
    'SELECT status, COUNT(*) AS c FROM registrations GROUP BY status',
  ).all();
  const counts = {};
  for (const row of rows.results || []) counts[row.status] = Number(row.c);
  const total = Object.values(counts).reduce((sum, value) => sum + value, 0);
  const last24 = await db.prepare(
    'SELECT COUNT(*) AS c FROM registrations WHERE created_at > ?',
  ).bind(Date.now() - 24 * 60 * 60 * 1000).first();
  return [
    '📊 <b>Nara TTS Stats</b>',
    `👥 Total: <b>${total}</b>`,
    `⏳ Pending: ${counts.pending || 0}`,
    `✅ Approved: ${counts.approved || 0}`,
    `🟢 Active: ${counts.used || 0}`,
    `❌ Rejected: ${counts.rejected || 0}`,
    `🔒 Locked: ${counts.locked || 0}`,
    `🚫 Blocked: ${counts.blocked || 0}`,
    `🆕 Last 24h: ${last24?.c || 0}`,
  ].join('\n');
}

async function logsText(env) {
  const rows = await dbOf(env).prepare(
    'SELECT action, user_id, email, actor, detail, created_at FROM admin_logs ORDER BY id DESC LIMIT 20',
  ).all();
  const list = rows.results || [];
  if (list.length === 0) return 'Logs မရှိပါ။';
  const lines = list.map((row) => {
    const when = new Date(row.created_at).toLocaleString('en-GB', {
      timeZone: 'Asia/Yangon',
    });
    const who = row.user_id ? `#${row.user_id}` : row.email || '—';
    const detail = row.detail ? ` · ${escapeHtml(row.detail)}` : '';
    return `• ${when} · <b>${escapeHtml(row.action)}</b> · ${escapeHtml(String(who))}${detail}`;
  });
  return `<b>Logs</b> (last ${list.length})\n\n${lines.join('\n')}`;
}

function usageText(command) {
  const usage =
    {
      approve: '/approve USER_ID',
      reject: '/reject USER_ID',
      code: '/code USER_ID [minutes]',
      block: '/block USER_ID',
      unblock: '/unblock USER_ID',
      reset: '/reset USER_ID',
    }[command] || `/${command} USER_ID`;
  return [
    `အသုံးပြုနည်း: <code>${usage}</code>`,
    'ဥပမာ: <code>/reset 2</code>',
    'USER_ID ကို /users သို့မဟုတ် /pending မှာ ကြည့်ပါ။',
  ].join('\n');
}

function helpText() {
  return [
    '🤖 <b>Myanmar TTS App — Admin Bot</b>',
    '',
    '<b>Commands</b>',
    '/start — Bot အကြောင်း',
    '/help — Command စာရင်း',
    '/users [status] — Users စာရင်း',
    '/pending — စောင့်ဆိုင်းနေသူများ',
    '/approve — User list ကြည့်ပြီး ရွေးရန်',
    '/reject — User list ကြည့်ပြီး ရွေးရန်',
    '/code — User list ကြည့်ပြီး Code အသစ်',
    '/block — User list ကြည့်ပြီး ရွေးရန်',
    '/unblock — Blocked user list ကြည့်ပြီး ရွေးရန်',
    '/reset — Reset + Code အသစ် (user list)',
    '/stats — အနှစ်ချုပ်',
    '/logs — နောက်ဆုံး logs',
    '/myid — သင့် Chat ID',
    '/cancel — လုပ်ဆောင်ချက် ပယ်ဖျက်',
    '',
    'Command နှိပ်ပြီးရင် <code>user 1</code> လို့ ရိုက်ပြီး user ကို ရွေးပါ။',
    'တိုက်ရိုက်လုပ်ချင်ရင် <code>/approve 1</code> လို့လည်း ရိုက်နိုင်ပါတယ်။',
  ].join('\n');
}

function userHelpText(chatId) {
  return [
    '🤖 <b>Myanmar TTS App — Admin Bot</b>',
    'ဒီ bot က Admin အတွက်သာ ဖြစ်ပါသည်။',
    '',
    'App မှာ Gmail နဲ့ မှတ်ပုံတင်ပါ။',
    'Admin က အတည်ပြုပြီး Code 6 လုံး ပေးပါမည်။',
    '',
    `သင့် Chat ID: <code>${chatId}</code>`,
    'Admin: @amkyaw.dev.1 (TikTok)',
  ].join('\n');
}

async function logEvent(
  env,
  action,
  { userId = null, email = null, actor = 'system', detail = null } = {},
) {
  try {
    await dbOf(env).prepare(
      'INSERT INTO admin_logs (action, user_id, email, actor, detail, created_at) VALUES (?, ?, ?, ?, ?, ?)',
    ).bind(action, userId, email, actor, detail, Date.now()).run();
  } catch (_) {
    // Logging is best effort and must never break the main flow.
  }
}

async function notifyAdmin(env, id, email, request, userId) {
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
    `👤 USER_ID: <code>${userId ?? '—'}</code>`,
    `🆔 Request: <code>${id}</code>`,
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

function approvedText(email, userId, code, expiresAt, minutes = DEFAULT_CODE_MINUTES) {
  const expiry = new Date(expiresAt).toLocaleString('en-GB', {
    timeZone: 'Asia/Yangon',
  });
  return [
    '✅ <b>အတည်ပြုပြီး</b>',
    `📧 <code>${escapeHtml(email)}</code>`,
    `👤 USER_ID: <code>${userId}</code>`,
    '',
    `🔑 Code: <code>${code}</code>`,
    `⏳ သက်တမ်း: ${minutes} မိနစ် — ${expiry} (MMT)`,
    'ဤ Code ကို user ထံ ပေးပို့ပါ။ Code တစ်ခုကို ဖုန်းတစ်လုံးအတွက်သာ သုံးနိုင်ပါသည်။',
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
    await tg(env, 'setMyCommands', {
      commands: ADMIN_COMMANDS.map(([command, description]) => ({
        command,
        description,
      })),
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
  await ensureColumn(db, 'registrations', 'code_expires_at', 'INTEGER');
  await ensureColumn(db, 'registrations', 'license_device_id', 'TEXT');
  schemaReady = true;
}

/** Add a column to an existing D1 table when the schema predates it. */
async function ensureColumn(db, table, column, definition) {
  const info = await db.prepare(`PRAGMA table_info(${table})`).all();
  const exists = (info.results || []).some((row) => row.name === column);
  if (!exists) {
    await db.prepare(`ALTER TABLE ${table} ADD COLUMN ${column} ${definition}`).run();
  }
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
