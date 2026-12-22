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

import * as Menus from './bot/menus.js';

const JSON_HEADERS = {
  'content-type': 'application/json; charset=utf-8',
  'cache-control': 'no-store',
};

const MAX_ATTEMPTS = 5;
const PENDING_REUSE_MS = 12 * 60 * 60 * 1000;
const RATE_WINDOW_MS = 10 * 60 * 1000;
const RATE_LIMIT = 5;
const DEFAULT_CODE_MINUTES = 30;

// ModelScope (DeepSeek/Qwen) models selectable for subtitle translation.
const TRANSLATE_MODELS = new Set([
  'deepseek-ai/DeepSeek-V4.1-Flash-1017',
  'Qwen/Qwen3.5-35B-A3B',
  'deepseek-ai/DeepSeek-V4-Pro-0813',
]);
const MAX_CODE_MINUTES = 24 * 60;

const DAY_MS = 24 * 60 * 60 * 1000;
const TRIAL_DAYS = 30;
const ADMIN_EMAILS = new Set(['aungthuyrainat449@gmail.com']);
const EXPIRY_WARNING_DAYS = 3;

// Subscription plans. Expiry is calculated from the approval time, not the
// payment time, as requested.
const PLANS = {
  '1m': { days: 30, price: Menus.PLANS['1m'].price, label: '၁ လ (ရက် ၃၀)' },
  '3m': { days: 90, price: Menus.PLANS['3m'].price, label: '၃ လ (ရက် ၉၀)' },
  '6m': { days: 180, price: Menus.PLANS['6m'].price, label: '၆ လ (ရက် ၁၈၀)' },
};

// KBZPay account shown to users in the bot and the app.
const PAYMENT = {
  name: 'U Aung Myo Kyaw',
  kpay: '09677740154',
  note: 'မလွှဲခင် ဖုန်းကြိုဆက်ပါ',
};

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
  ['payments', 'ငွေပေးချေမှု စောင့်ဆိုင်းနေသူများ'],
  ['free', 'Free/Trial user စာရင်း (No · Gmail · start · expiry · active)'],
  ['paid', 'Payment user စာရင်း (No · Gmail · start · expiry · amount)'],
  ['payapprove', 'ငွေပေးချေမှု Approve — /payapprove USER_ID plan [amount]'],
  ['payreject', 'ငွေပေးချေမှု Reject — /payreject USER_ID'],
  ['expiry', 'သက်တမ်း ကြည့်ရန် — /expiry USER_ID'],
  ['update', 'App update link ချရန် — /update [url|off]'],
  ['delete', 'User ဖျက်ရန် — /delete USER_ID'],
  ['myid', 'သင့် Chat ID ကြည့်ရန်'],
  ['cancel', 'လုပ်ဆောင်ချက် ပယ်ဖျက်'],
];

const USER_COMMANDS = [
  ['start', 'Bot အကြောင်း'],
  ['help', 'Command စာရင်း'],
  ['pay', 'ငွေချေရန် — ၁ လ / ၃ လ / ၆ လ'],
  ['myid', 'သင့် Chat ID ကြည့်ရန်'],
];

const ACTION_LABELS = {
  approve: 'Approve',
  reject: 'Reject',
  code: 'Code အသစ်',
  block: 'Block',
  unblock: 'Unblock',
  reset: 'Reset + Code အသစ်',
  delete: 'Delete User (ဖျက်ရန်)',
};

const ACTION_STATUSES = {
  approve: ['pending', 'rejected', 'locked'],
  reject: ['pending', 'approved'],
  code: ['pending', 'approved', 'rejected', 'locked'],
  block: null,
  unblock: ['blocked'],
  reset: null,
  delete: null,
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
     license TEXT,
     plan TEXT,
     amount INTEGER,
     payment_status TEXT NOT NULL DEFAULT 'none',
     payment_username TEXT,
     payment_email TEXT,
     payment_last6 TEXT,
     payment_screenshot TEXT,
     payment_requested_at INTEGER,
     payment_approved_at INTEGER,
     payment_token TEXT,
     trial_expires INTEGER,
     start_date INTEGER,
     expiry_date INTEGER,
     subscription_status TEXT NOT NULL DEFAULT 'none',
     notified_expiry INTEGER NOT NULL DEFAULT 0,
     telegram_chat_id TEXT,
     password_hash TEXT,
     pending_password_hash TEXT,
     pending_password_at INTEGER
   )`,
  `CREATE INDEX IF NOT EXISTS idx_reg_email ON registrations (email_norm, created_at)`,
  `CREATE INDEX IF NOT EXISTS idx_reg_ip ON registrations (ip_hash, created_at)`,
  `CREATE INDEX IF NOT EXISTS idx_reg_status ON registrations (status, created_at)`,
  `CREATE INDEX IF NOT EXISTS idx_reg_device ON registrations (device_id, created_at)`,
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
  `CREATE TABLE IF NOT EXISTS payment_sessions (
     chat_id TEXT PRIMARY KEY,
     user_id INTEGER NOT NULL,
     step TEXT NOT NULL,
     plan TEXT,
     amount INTEGER,
     username TEXT,
     email TEXT,
     last6 TEXT,
     screenshot TEXT,
     created_at INTEGER NOT NULL
   )`,
];

let schemaReady = false;
let webhookReady = false;

export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    try {
      await ensureWebhook(env, request);
      if (url.pathname === '/api/health') {
        // Booleans only: never echo a secret value.
        return json({
          ok: true,
          service: 'nara-tts-api',
          configured: {
            telegramBotToken: Boolean(env.TELEGRAM_BOT_TOKEN),
            adminChatId: Boolean(env.ADMIN_CHAT_ID),
            webhookSecret: Boolean(env.TG_WEBHOOK_SECRET),
            modelscope: Boolean(env.MODELSCOPE_API_KEY),
            groq: Boolean(env.GROQ_API_KEY),
            gemini: Boolean(env.GEMINI_API_KEY),
            workersAi: Boolean(env.AI),
          },
          database: Boolean(env.NARA_DB || env.DB),
          kv: Boolean(env.NARA_KV),
        });
      }
      if (url.pathname === '/api/register') return await handleRegister(request, env);
      if (url.pathname === '/api/login') return await handleLogin(request, env);
      if (url.pathname === '/api/reset-request') {
        return await handlePasswordResetRequest(request, env);
      }
      if (url.pathname === '/api/verify') return await handleVerify(request, env);
      if (url.pathname === '/api/status') return await handleStatus(request, env);
      if (url.pathname === '/api/device') return await handleDeviceStatus(request, env);
      if (url.pathname === '/api/translate') return await handleTranslate(request, env);
      if (url.pathname === '/api/asr') return await handleAsr(request, env);
      if (url.pathname === '/api/recap-script') return await handleRecapScript(request, env);
      if (url.pathname === '/api/update') return await handleAppUpdate(env);
      if (url.pathname === '/tg' || url.pathname.startsWith('/tg/')) {
        return await handleTelegram(request, env, url);
      }
      return json({ error: 'not_found' }, 404);
    } catch (error) {
      return json({ error: 'server_error', message: String(error && error.message ? error.message : error) }, 500);
    }
  },

  async scheduled(event, env, ctx) {
    ctx.waitUntil(expireSubscriptions(env));
    ctx.waitUntil(notifyStalePayments(env));
  },
};

/* ------------------------------------------------------------------ routes */

async function handleTranslate(request, env) {
  if (request.method !== 'POST') return json({ error: 'method_not_allowed' }, 405);
  const body = await readJson(request);
  const email = String(body.email || '').trim().toLowerCase();
  const license = String(body.license || '').trim();
  const texts = Array.isArray(body.texts)
    ? body.texts.map((item) => String(item)).slice(0, 80)
    : [];
  if (!email || !license) {
    return json({ error: 'auth_required', message: 'Active license required.' }, 403);
  }
  if (
    texts.length === 0 ||
    texts.some((text) => text.length > 2000) ||
    texts.join('').length > 20000
  ) {
    return json({ error: 'invalid_text', message: 'Text is too long.' }, 400);
  }

  await ensureSchema(env);
  const db = dbOf(env);
  const row = await db.prepare(
    "SELECT rowid AS user_id, status, license, email, plan, payment_status, expiry_date FROM registrations WHERE email_norm = ? AND license = ? ORDER BY created_at DESC LIMIT 1",
  ).bind(normaliseEmail(email), license).first();
  if (!row || row.status !== 'used' || !row.license) {
    return json({ error: 'not_authorized', message: 'Active license required.' }, 403);
  }
  const access = paidAccess(row);
  if (!access.ok) {
    return json(
      {
        error: 'payment_required',
        message: 'Auto Script နှင့် Translate ကို payment ချေပြီးသူများသာ အသုံးပြုနိုင်ပါသည်။ Admin ကို ဆက်သွယ်ပါ။',
      },
      403,
    );
  }

  const requestedModel = String(body.model || '').trim();
  const model = TRANSLATE_MODELS.has(requestedModel)
    ? requestedModel
    : (env.MODELSCOPE_MODEL || 'deepseek-ai/DeepSeek-V4.1-Flash-1017');
  const geminiKey =
    String(body.geminiKey || '').trim() || String(env.GEMINI_API_KEY || '').trim();
  const requestedEngine = String(body.engine || 'auto').trim().toLowerCase();
  const engine = ['auto', 'modelscope', 'groq', 'gemini', 'google'].includes(requestedEngine)
    ? requestedEngine
    : 'auto';

  const day = new Date().toISOString().slice(0, 10);
  const key = `translate:${row.user_id}:${day}`;
  const count = Number(await env.NARA_KV.get(key)) || 0;
  if (count >= access.limit) {
    return json(
      {
        error: 'rate_limited',
        message:
          access.admin
            ? 'Admin အတွက် အကန့်အသတ် မရှိပါ။'
            : `ယနေ့ ဘာသာပြန် အသုံးပြုခွင့် ${access.limit} ကြိမ် ပြည့်ပါပြီ။`,
      },
      429,
    );
  }

  const errors = [];
  let translations = [];
  let usedEngine = '';

  if (engine === 'google') {
    try {
      translations = await translateWithGoogle(texts);
      usedEngine = 'google';
    } catch (error) {
      errors.push(`google: ${error}`);
    }
  } else if (engine === 'gemini') {
    try {
      translations = await translateWithGemini(texts, geminiKey);
      usedEngine = 'gemini';
    } catch (error) {
      errors.push(`gemini: ${error}`);
    }
  } else if (engine === 'groq') {
    try {
      translations = await translateWithGroq(texts, env, model);
      usedEngine = 'groq';
    } catch (error) {
      errors.push(`groq: ${error}`);
    }
  } else {
    if (env.MODELSCOPE_API_KEY) {
      try {
        translations = await translateWithModelScope(texts, env, model);
        usedEngine = 'modelscope';
      } catch (error) {
        errors.push(`modelscope: ${error}`);
      }
    } else {
      errors.push('modelscope: not configured');
    }
    if (translations.length !== texts.length && engine === 'auto' && env.GROQ_API_KEY) {
      try {
        translations = await translateWithGroq(texts, env, model);
        usedEngine = 'groq';
      } catch (error) {
        errors.push(`groq: ${error}`);
      }
    }
    if (
      translations.length !== texts.length &&
      engine === 'auto' &&
      (geminiKey || env.GEMINI_API_KEY)
    ) {
      try {
        translations = await translateWithGemini(
          texts,
          geminiKey || env.GEMINI_API_KEY,
        );
        usedEngine = 'gemini';
      } catch (error) {
        errors.push(`gemini: ${error}`);
      }
    }
    if (translations.length !== texts.length && engine === 'auto') {
      try {
        translations = await translateWithGoogle(texts);
        usedEngine = 'google';
      } catch (error) {
        errors.push(`google: ${error}`);
      }
    }
  }

  if (translations.length !== texts.length) {
    return json(
      {
        error: 'upstream',
        message: errors.length ? errors.join('; ') : 'Translation failed.',
      },
      502,
    );
  }

  await env.NARA_KV.put(key, String(count + 1), { expirationTtl: 172800 });
  return json({
    ok: true,
    translations,
    model,
    engine: usedEngine,
    count: count + 1,
    limit: access.admin ? null : access.limit,
    admin: access.admin,
  });
}

async function modelScopeChat(env, messages, options = {}) {
  const apiKey = String(env.MODELSCOPE_API_KEY || '').trim();
  if (!apiKey) throw new Error('not configured');
  const response = await fetch('https://api-inference.modelscope.ai/v1/chat/completions', {
    method: 'POST',
    headers: {
      Authorization: `Bearer ${apiKey}`,
      'Content-Type': 'application/json',
    },
    body: JSON.stringify({
      model: options.model || env.MODELSCOPE_MODEL || 'deepseek-ai/DeepSeek-V4.1-Flash-1017',
      messages,
      max_tokens: options.maxTokens || 1500,
      temperature: options.temperature ?? 0,
      // DeepSeek/Qwen on ModelScope think by default; we want plain output.
      enable_thinking: false,
    }),
  });
  if (!response.ok) throw new Error(`HTTP ${response.status}`);
  const data = await response.json();
  return String(data?.choices?.[0]?.message?.content || '');
}

async function groqChat(env, messages, options = {}) {
  const apiKey = String(env.GROQ_API_KEY || '').trim();
  if (!apiKey) throw new Error('not configured');
  const response = await fetch('https://api.groq.com/openai/v1/chat/completions', {
    method: 'POST',
    headers: {
      Authorization: `Bearer ${apiKey}`,
      'Content-Type': 'application/json',
    },
    body: JSON.stringify({
      model: options.model || env.GROQ_TRANSLATE_MODEL || 'openai/gpt-oss-120b',
      messages,
      max_tokens: options.maxTokens || 1500,
      temperature: options.temperature ?? 0,
    }),
  });
  if (!response.ok) throw new Error(`HTTP ${response.status}`);
  const data = await response.json();
  return String(data?.choices?.[0]?.message?.content || '');
}

async function chatWithFallback(env, messages, options = {}) {
  const errors = [];
  if (env.MODELSCOPE_API_KEY) {
    try {
      return { text: await modelScopeChat(env, messages, options), engine: 'modelscope' };
    } catch (error) {
      errors.push(`modelscope: ${error}`);
    }
  }
  if (env.GROQ_API_KEY) {
    try {
      return { text: await groqChat(env, messages, options), engine: 'groq' };
    } catch (error) {
      errors.push(`groq: ${error}`);
    }
  }
  throw new Error(errors.join('; ') || 'no provider configured');
}

async function translateWithModelScope(texts, env, model) {
  const content = await modelScopeChat(
    env,
    [
      {
        role: 'system',
        content:
          'Translate each English subtitle line to Burmese. Return only a JSON array of strings with the same length and order. No explanations.',
      },
      { role: 'user', content: JSON.stringify(texts) },
    ],
    { model, maxTokens: Math.min(4000, 200 + texts.length * 120) },
  );
  return parseTranslationArray(content, texts.length);
}

async function translateWithGroq(texts, env, model) {
  const content = await groqChat(
    env,
    [
      {
        role: 'system',
        content:
          'Translate each English subtitle line to Burmese. Return only a JSON array of strings with the same length and order. No explanations.',
      },
      { role: 'user', content: JSON.stringify(texts) },
    ],
    { model, maxTokens: Math.min(4000, 200 + texts.length * 120) },
  );
  return parseTranslationArray(content, texts.length);
}

async function translateWithGemini(texts, apiKey) {
  if (!apiKey) throw new Error('Gemini key missing');
  const prompt =
    'Translate each English subtitle line to Burmese. Return only a JSON array of strings with the same length and order. No explanations.\n\n' +
    JSON.stringify(texts);
  const response = await fetch(
    `https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash:generateContent?key=${apiKey}`,
    {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        contents: [{ parts: [{ text: prompt }] }],
        generationConfig: { temperature: 0.2, maxOutputTokens: 2048 },
      }),
    },
  );
  if (!response.ok) throw new Error(`HTTP ${response.status}`);
  const data = await response.json();
  const content = (data?.candidates?.[0]?.content?.parts || [])
    .map((part) => part?.text || '')
    .join('');
  return parseTranslationArray(content, texts.length);
}

async function translateWithGoogle(texts) {
  const output = [];
  for (const text of texts) {
    const url =
      'https://translate.googleapis.com/translate_a/single?client=gtx&sl=en&tl=my&dt=t&q=' +
      encodeURIComponent(text);
    const response = await fetch(url);
    if (!response.ok) throw new Error(`HTTP ${response.status}`);
    const data = await response.json();
    const parts = Array.isArray(data?.[0]) ? data[0] : [];
    const translated = parts.map((part) => (Array.isArray(part) ? part[0] || '' : '')).join('');
    output.push(translated || text);
  }
  if (output.length !== texts.length) throw new Error('length mismatch');
  return output;
}

function parseTranslationArray(content, expected) {
  try {
    const match = content.match(/\[[\s\S]*\]/);
    const parsed = JSON.parse(match ? match[0] : content);
    if (Array.isArray(parsed) && parsed.length === expected) {
      return parsed.map((value) => String(value));
    }
  } catch (error) {
    // fall through
  }
  return [];
}

async function handleAsr(request, env) {
  if (request.method !== 'POST') return json({ error: 'method_not_allowed' }, 405);
  const body = await readJson(request);
  const email = String(body.email || '').trim().toLowerCase();
  const license = String(body.license || '').trim();
  const audio = String(body.audio || '');
  const mime = String(body.mime || 'audio/wav').toLowerCase();
  // Encoded containers (m4a/mp4/aac/mp3) go straight to Groq; Workers AI
  // Whisper needs decoded PCM.
  const compressed = /(mp4|m4a|aac|mpeg|mp3|ogg|opus|webm)/.test(mime);
  const geminiKey =
    String(body.geminiKey || '').trim() || String(env.GEMINI_API_KEY || '').trim();
  if (!email || !license) {
    return json({ error: 'auth_required', message: 'Active license required.' }, 403);
  }
  if (!audio || audio.length > 21000000) {
    return json({ error: 'invalid_audio', message: 'Audio is missing or larger than 15 MB.' }, 400);
  }

  await ensureSchema(env);
  const db = dbOf(env);
  const row = await db.prepare(
    "SELECT rowid AS user_id, status, license FROM registrations WHERE email_norm = ? AND license = ? ORDER BY created_at DESC LIMIT 1",
  ).bind(normaliseEmail(email), license).first();
  if (!row || row.status !== 'used' || !row.license) {
    return json({ error: 'not_authorized', message: 'Active license required.' }, 403);
  }

  const day = new Date().toISOString().slice(0, 10);
  const key = `asr:${row.user_id}:${day}`;
  const count = Number(await env.NARA_KV.get(key)) || 0;
  if (count >= 5) {
    return json(
      { error: 'rate_limited', message: 'ယနေ့ ASR အသုံးပြုခွင့် ၅ ကြိမ် ပြည့်ပါပြီ။' },
      429,
    );
  }

  const engine = String(body.engine || 'auto').trim().toLowerCase();
  const wantAi =
    !compressed &&
    (engine === 'auto' ||
      engine === 'cloud' ||
      engine === 'whisper' ||
      engine === 'workersai' ||
      engine === 'workers-ai' ||
      engine === 'ai');
  const wantGroq = engine === 'auto' || engine === 'groq';
  const wantGemini =
    engine === 'gemini' || engine === 'google' || engine === 'auto';
  const errors = [];
  let result = null;
  if (wantAi && env.AI) {
    try {
      result = await transcribeWithWorkersAi(audio, mime, env);
    } catch (error) {
      errors.push(`workers-ai: ${error}`);
    }
  } else if (wantAi) {
    errors.push('workers-ai: not configured');
  }
  if (!result && wantGroq && env.GROQ_API_KEY) {
    try {
      result = await transcribeWithGroq(audio, mime, env);
    } catch (error) {
      errors.push(`groq: ${error}`);
    }
  } else if (!result && wantGroq) {
    errors.push('groq: not configured');
  }
  if (!result && wantGemini && geminiKey) {
    try {
      result = await transcribeWithGemini(audio, mime, geminiKey);
    } catch (error) {
      errors.push(`gemini: ${error}`);
    }
  } else if (!result && wantGemini) {
    errors.push('gemini: no API key');
  }
  if (!result) {
    return json(
      {
        error: 'upstream',
        message:
          'Cloud ASR မရပါ။ On-device ASR ကို ရွေးပါ။' +
          (errors.length ? ` (${errors.join('; ')})` : ''),
        detail: errors.join('; '),
      },
      502,
    );
  }

  await env.NARA_KV.put(key, String(count + 1), { expirationTtl: 172800 });
  return json({
    ok: true,
    text: result.text,
    segments: result.segments,
    engine: result.engine,
    count: count + 1,
    limit: 5,
  });
}

async function transcribeWithWorkersAi(audio, mime, env) {
  if (!env.AI) throw new Error('not configured');
  const result = await env.AI.run('@cf/openai/whisper-large-v3-turbo', {
    audio,
    task: 'transcribe',
    vad_filter: true,
  });
  const text = String(result?.text || '').trim();
  let segments = Array.isArray(result?.segments)
    ? result.segments
        .map((segment) => ({
          startMs: Math.max(0, Math.round(Number(segment.start || 0) * 1000)),
          endMs: Math.max(0, Math.round(Number(segment.end || 0) * 1000)),
          text: String(segment.text || '').trim(),
        }))
        .filter((segment) => segment.text)
    : [];
  if (segments.length === 0 && result?.vtt) {
    segments = segmentsFromVtt(result.vtt);
  }
  return { text, segments, engine: 'workers-ai' };
}

function segmentsFromVtt(vtt) {
  const timeRe =
    /(\d{1,2}):(\d{2}):(\d{2})[.,](\d{3})\s*-->\s*(\d{1,2}):(\d{2}):(\d{2})[.,](\d{3})/;
  const out = [];
  for (const block of String(vtt || '').split(/\n\s*\n/)) {
    const match = block.match(timeRe);
    if (!match) continue;
    const startMs =
      (Number(match[1]) * 3600 + Number(match[2]) * 60 + Number(match[3])) * 1000 +
      Number(match[4]);
    const endMs =
      (Number(match[5]) * 3600 + Number(match[6]) * 60 + Number(match[7])) * 1000 +
      Number(match[8]);
    const text = block
      .split('\n')
      .filter(
        (line) =>
          line.trim() &&
          !timeRe.test(line) &&
          !/^WEBVTT/i.test(line) &&
          !/^\d+$/.test(line.trim()),
      )
      .join(' ')
      .trim();
    if (text) out.push({ startMs, endMs, text });
  }
  return out;
}

async function transcribeWithGroq(audio, mime, env) {
  const apiKey = String(env.GROQ_API_KEY || '').trim();
  if (!apiKey) throw new Error('not configured');
  const bytes = base64ToBytes(audio);
  const form = new FormData();
  const extension = /(mp4|m4a|aac)/.test(mime)
    ? 'audio.m4a'
    : /(mp3|mpeg)/.test(mime)
      ? 'audio.mp3'
      : /(ogg|opus)/.test(mime)
        ? 'audio.ogg'
        : 'audio.wav';
  form.append('file', new Blob([bytes], { type: mime }), extension);
  form.append('model', env.GROQ_WHISPER_MODEL || 'whisper-large-v3-turbo');
  form.append('response_format', 'verbose_json');
  form.append('temperature', '0');
  const response = await fetch('https://api.groq.com/openai/v1/audio/transcriptions', {
    method: 'POST',
    headers: { Authorization: `Bearer ${apiKey}` },
    body: form,
  });
  if (!response.ok) throw new Error(`HTTP ${response.status}`);
  const data = await response.json();
  const segments = Array.isArray(data.segments)
    ? data.segments
        .map((segment) => ({
          startMs: Math.max(0, Math.round(Number(segment.start || 0) * 1000)),
          endMs: Math.max(0, Math.round(Number(segment.end || 0) * 1000)),
          text: String(segment.text || '').trim(),
        }))
        .filter((segment) => segment.text)
    : [];
  return { text: String(data.text || ''), segments, engine: 'groq' };
}

async function transcribeWithGemini(audio, mime, apiKey) {
  if (!apiKey) throw new Error('Gemini key missing');
  const prompt =
    'Transcribe this audio. Return only JSON of the form ' +
    '{"segments":[{"start":0.0,"end":2.5,"text":"..."}]} with one segment per ' +
    'spoken phrase, timestamps in seconds. No commentary.';
  const response = await fetch(
    `https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash:generateContent?key=${apiKey}`,
    {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        contents: [
          {
            parts: [
              { text: prompt },
              { inline_data: { mime_type: mime, data: audio } },
            ],
          },
        ],
        generationConfig: { temperature: 0.0, maxOutputTokens: 4096 },
      }),
    },
  );
  if (!response.ok) throw new Error(`HTTP ${response.status}`);
  const data = await response.json();
  const content = (data?.candidates?.[0]?.content?.parts || [])
    .map((part) => part?.text || '')
    .join('');
  const match = content.match(/\{[\s\S]*\}/);
  const parsed = JSON.parse(match ? match[0] : content);
  const segments = Array.isArray(parsed.segments)
    ? parsed.segments
        .map((segment) => ({
          startMs: Math.max(0, Math.round(Number(segment.start || 0) * 1000)),
          endMs: Math.max(0, Math.round(Number(segment.end || 0) * 1000)),
          text: String(segment.text || '').trim(),
        }))
        .filter((segment) => segment.text)
    : [];
  return {
    text: segments.map((segment) => segment.text).join(' '),
    segments,
    engine: 'gemini',
  };
}


const SCENE_SELECT_PROMPT = [
  'You are a senior Burmese movie-recap editor selecting which scenes to keep.',
  'You receive numbered shots with timestamps and transcript lines.',
  '',
  'Selection rules:',
  '- Keep the story chronological and understandable to someone who never saw the film.',
  '- Story continuity protection: never drop a setup scene when a later kept scene depends on it.',
  '  Example: "enters the house" must stay when the next kept scene is "finds something inside".',
  '  Same for meeting a character before they matter, a cause before its effect, a plan before it happens.',
  '- Keep the opening scene that establishes the protagonist/setting and the final resolution.',
  '- Drop only filler: repeated shots, walking/traveling with no information, credits, recaps of what the viewer already saw.',
  '- Prefer turning points, reveals, emotional beats and decisions over action filler.',
  '- If a payoff scene is kept, keep the cheapest setup scene that explains it.',
  '- Stay within the requested total duration if possible; you may keep one extra setup scene to protect continuity.',
  '- Never invent scenes; only choose indices from the supplied list.',
  '',
  'Return JSON only: {"keep":[0,2,3],"reason":"short reason in Burmese"}',
].join('\n');

const RECAP_SYSTEM_PROMPT = [
  'You are a top Burmese YouTube movie-recap narrator and scriptwriter.',
  'Your goal: keep the viewer watching from the first second to the last.',
  '',
  'Writing style:',
  '- Write in the SAME language as the transcript (natural, conversational). If the transcript is Burmese, write Burmese; never translate or switch languages.',
  '- Open with a strong hook: a shocking moment, a question, or a bold claim (1-2 sentences).',
  '- Use short, punchy sentences and vivid verbs; avoid long formal paragraphs.',
  '- Build curiosity: foreshadow, ask rhetorical questions, and end each scene with a small cliffhanger that pulls the viewer forward.',
  '- Highlight emotions, stakes and turning points; explain why each event matters.',
  '- Cover the beginning, the middle and the ending; a recap may spoil the story.',
  '- Close with a satisfying wrap-up and one memorable closing line.',
  '',
  'Accuracy rules:',
  '- Keep character names, places, numbers and product names exactly as in the transcript.',
  '- Never invent events, characters or dialogue that the transcript does not support.',
  '- If something is unclear, describe it generally instead of guessing.',
  '- Use only timestamps that appear in the transcript. Do not invent times.',
  '- If the transcript is too sparse to describe a scene, skip that scene instead of making one up.',
  '',
  'Format: return only JSON, no markdown fences and no commentary.',
].join('\n');

function timestampLabel(ms) {
  const total = Math.max(0, Math.round(Number(ms) || 0));
  const seconds = Math.floor(total / 1000) % 60;
  const minutes = Math.floor(total / 60000) % 60;
  const hours = Math.floor(total / 3600000);
  const pad = (value) => String(value).padStart(2, '0');
  return hours > 0
    ? `${hours}:${pad(minutes)}:${pad(seconds)}`
    : `${minutes}:${pad(seconds)}`;
}

function chunkLines(lines, maxChars) {
  const chunks = [];
  let current = [];
  let size = 0;
  for (const line of lines) {
    if (current.length && size + line.length + 1 > maxChars) {
      chunks.push(current);
      current = [];
      size = 0;
    }
    current.push(line);
    size += line.length + 1;
  }
  if (current.length) chunks.push(current);
  return chunks;
}

function parseRecapScript(content, cues) {
  let parsed = null;
  try {
    const match = String(content || '').match(/\{[\s\S]*\}/);
    parsed = JSON.parse(match ? match[0] : String(content || ''));
  } catch (_) {
    parsed = null;
  }
  const scenes = [];
  if (parsed && Array.isArray(parsed.scenes)) {
    for (const scene of parsed.scenes) {
      const narration = String(scene?.narration || '').replace(/\s+/g, ' ').trim();
      if (!narration) continue;
      scenes.push({
        startMs: Math.max(0, Math.round(Number(scene?.startMs) || 0)),
        endMs: Math.max(0, Math.round(Number(scene?.endMs) || 0)),
        narration,
      });
    }
  }
  if (scenes.length === 0) {
    // Fallback: group the cues so the user still gets a usable script.
    const groupSize = Math.max(1, Math.ceil(cues.length / 8));
    for (let index = 0; index < cues.length; index += groupSize) {
      const group = cues.slice(index, index + groupSize);
      const narration = group
        .map((cue) => String(cue.text || '').trim())
        .filter(Boolean)
        .join(' ')
        .replace(/\s+/g, ' ')
        .trim();
      if (!narration) continue;
      scenes.push({
        startMs: Math.max(0, Math.round(Number(group[0]?.startMs) || 0)),
        endMs: Math.max(0, Math.round(Number(group[group.length - 1]?.endMs) || 0)),
        narration,
      });
    }
  }
  scenes.sort((a, b) => a.startMs - b.startMs);
  const title = String(parsed?.title || '').trim() || 'Recap';
  const logline = String(parsed?.logline || '').trim();
  const fullText = scenes.map((scene) => scene.narration).join('\n\n');
  return { title, logline, scenes, fullText };
}

async function handleRecapScript(request, env) {
  if (request.method !== 'POST') return json({ error: 'method_not_allowed' }, 405);
  const body = await readJson(request);
  const email = String(body.email || '').trim().toLowerCase();
  const license = String(body.license || '').trim();
  if (!email || !license) {
    return json({ error: 'auth_required', message: 'Active license required.' }, 403);
  }
  const targetSeconds = Math.min(900, Math.max(60, Math.round(Number(body.targetSeconds) || 120)));
  const targetWords = Math.max(120, Math.round(targetSeconds * 2.4));
  const sceneTarget = Math.min(14, Math.max(4, Math.round(targetSeconds / 20)));
  const rawCues = Array.isArray(body.cues) ? body.cues.slice(0, 3000) : [];
  const cues = rawCues
    .map((cue) => ({
      startMs: Math.max(0, Math.round(Number(cue?.startMs) || 0)),
      endMs: Math.max(0, Math.round(Number(cue?.endMs) || 0)),
      text: String(cue?.text || '').replace(/\s+/g, ' ').trim(),
    }))
    .filter((cue) => cue.text);
  if (cues.length < 3) {
    return json(
      { error: 'invalid_cues', message: 'Recap script အတွက် စာတန်း အနည်းဆုံး ၃ ကြောင်း လိုပါသည်။' },
      400,
    );
  }
  const transcriptChars = cues.reduce((sum, cue) => sum + cue.text.length, 0);
  if (transcriptChars < 120 || cues.length < 5) {
    return json(
      {
        error: 'transcript_too_short',
        message:
          'Whisper ရလဒ် စာသား နည်းလွန်းပါသည်။ အသံထုတ်မှုကို စစ်ဆေးပြီး ပြန်ကြိုးစားပါ။',
      },
      422,
    );
  }

  await ensureSchema(env);
  const db = dbOf(env);
  const row = await db.prepare(
    "SELECT rowid AS user_id, status, license, email, plan, payment_status, expiry_date FROM registrations WHERE email_norm = ? AND license = ? ORDER BY created_at DESC LIMIT 1",
  ).bind(normaliseEmail(email), license).first();
  if (!row || row.status !== 'used' || !row.license) {
    return json({ error: 'not_authorized', message: 'Active license required.' }, 403);
  }
  const access = paidAccess(row);
  if (!access.ok) {
    return json(
      {
        error: 'payment_required',
        message: 'Auto Script နှင့် Translate ကို payment ချေပြီးသူများသာ အသုံးပြုနိုင်ပါသည်။ Admin ကို ဆက်သွယ်ပါ။',
      },
      403,
    );
  }

  const day = new Date().toISOString().slice(0, 10);
  const key = `script:${row.user_id}:${day}`;
  const count = Number(await env.NARA_KV.get(key)) || 0;
  if (count >= access.limit) {
    return json(
      {
        error: 'rate_limited',
        message:
          access.admin
            ? 'Admin အတွက် အကန့်အသတ် မရှိပါ။'
            : `ယနေ့ Recap Script အသုံးပြုခွင့် ${access.limit} ကြိမ် ပြည့်ပါပြီ။`,
      },
      429,
    );
  }


  if (String(body.mode || '') === 'select') {
    const sceneList = (Array.isArray(body.scenes) ? body.scenes : [])
      .slice(0, 400)
      .map((scene) => ({
        startMs: Math.max(0, Math.round(Number(scene?.startMs) || 0)),
        endMs: Math.max(0, Math.round(Number(scene?.endMs) || 0)),
        text: String(scene?.text || '').replace(/\s+/g, ' ').trim().slice(0, 400),
      }));
    if (sceneList.length < 2) {
      return json({ error: 'invalid_scenes', message: 'Scene အနည်းဆုံး ၂ ခု လိုပါသည်။' }, 400);
    }
    const sceneLines = sceneList
      .map((scene, index) =>
        `${index}. ${timestampLabel(scene.startMs)}-${timestampLabel(scene.endMs)} ${scene.text || '(no dialogue)'}`)
      .join('\n')
      .slice(0, 40000);
    const minSeconds = Math.max(30, Math.round(Number(body.minSeconds) || targetSeconds));
    const maxSeconds = Math.max(minSeconds, Math.round(Number(body.maxSeconds) || targetSeconds));
    const selectPrompt = `${SCENE_SELECT_PROMPT}

Movie length: ${Math.round((Number(body.movieMs) || 0) / 60000)} min.
Target recap length: ${minSeconds}-${maxSeconds} seconds.

SCENES:
${sceneLines}

Return only the JSON object.`;

    let pick;
    try {
      pick = await chatWithFallback(
        env,
        [
          { role: 'system', content: SCENE_SELECT_PROMPT },
          { role: 'user', content: selectPrompt },
        ],
        { maxTokens: 900, temperature: 0.2 },
      );
    } catch (error) {
      return json({ error: 'scene_select_failed', message: String(error?.message || error) }, 502);
    }
    const raw = String(pick.text || '').replace(/^```(?:json)?/i, '').replace(/```$/i, '').trim();
    let parsed;
    try {
      parsed = JSON.parse(raw);
    } catch {
      const match = raw.match(/\{[\s\S]*\}/);
      parsed = match ? JSON.parse(match[0]) : null;
    }
    const keep = Array.isArray(parsed?.keep)
      ? [...new Set(parsed.keep.map((value) => Number(value)).filter((value) => Number.isInteger(value) && value >= 0 && value < sceneList.length))].sort((a, b) => a - b)
      : [];
    if (!keep.length) {
      return json({ error: 'scene_select_empty', message: 'AI က Scene မရွေးနိုင်ပါ။' }, 422);
    }
    return json({ keep, reason: String(parsed?.reason || '').slice(0, 400), engine: pick.engine, model: pick.model });
  }

  const lines = cues.map((cue) => `[${timestampLabel(cue.startMs)}] ${cue.text}`);
  const transcript = lines.join('\n').slice(0, 60000);
  let study = transcript;
  if (transcript.length > 9000) {
    const parts = [];
    for (const chunk of chunkLines(lines, 6000)) {
      const summary = await chatWithFallback(
        env,
        [
          {
            role: 'system',
            content:
              'You are a film analyst. Summarize the plot beats in Burmese, keeping the [mm:ss] timestamps. Output bullet lines only, no preamble.',
          },
          { role: 'user', content: chunk.join('\n') },
        ],
        { maxTokens: 700, temperature: 0.2 },
      );
      parts.push(summary.text.trim());
    }
    study = parts.join('\n');
  }

  const prompt = `${RECAP_SYSTEM_PROMPT}

Return only JSON with this shape:
{"title":"...","logline":"...","scenes":[{"startMs":0,"endMs":12000,"narration":"..."}]}
Use about ${sceneTarget} scenes in chronological order. startMs/endMs are milliseconds taken from the transcript timestamps.
The whole narration must read aloud in about ${targetSeconds} seconds at normal speaking speed, roughly ${targetWords} words in total. Do not exceed that budget. Keep the narration in the transcript language; the app translates it to Burmese next.
Make the title catchy, the logline one sentence, and every scene's narration 2-4 spoken sentences that end with a hook.

TRANSCRIPT:
${study}`;

  let reply;
  try {
    reply = await chatWithFallback(
      env,
      [
        { role: 'system', content: RECAP_SYSTEM_PROMPT },
        { role: 'user', content: prompt },
      ],
      { maxTokens: Math.min(4000, targetWords * 3 + 600), temperature: 0.5 },
    );
  } catch (error) {
    return json(
      { error: 'upstream', message: `Recap script မရပါ။ (${error})` },
      502,
    );
  }

  const script = parseRecapScript(reply.text, cues);
  if (script.scenes.length === 0) {
    return json({ error: 'empty_script', message: 'Recap script ဗလာ ဖြစ်နေပါသည်။' }, 502);
  }

  await env.NARA_KV.put(key, String(count + 1), { expirationTtl: 172800 });
  return json({
    ok: true,
    script,
    engine: reply.engine,
    model: env.MODELSCOPE_MODEL || 'deepseek-ai/DeepSeek-V4.1-Flash-1017',
    targetSeconds,
    count: count + 1,
    limit: access.admin ? null : access.limit,
    admin: access.admin,
  });
}

function base64ToBytes(value) {
  const binary = atob(value);
  const bytes = new Uint8Array(binary.length);
  for (let index = 0; index < binary.length; index += 1) {
    bytes[index] = binary.charCodeAt(index);
  }
  return bytes;
}

async function handleDeviceStatus(request, env) {
  const url = new URL(request.url);
  let deviceId = (url.searchParams.get('deviceId') || '').slice(0, 128);
  if (!deviceId && request.method === 'POST') {
    const body = await readJson(request);
    deviceId = String(body.deviceId || '').slice(0, 128);
  }
  if (!deviceId) return json({ ok: false, error: 'device_required' }, 400);

  await ensureSchema(env);
  const db = dbOf(env);
  const row = await db.prepare(
    "SELECT rowid AS user_id, email, status FROM registrations WHERE device_id = ? AND status IN ('used', 'approved', 'pending', 'locked') ORDER BY created_at DESC LIMIT 1",
  ).bind(deviceId).first();
  if (!row) return json({ ok: true, status: 'free' });
  if (row.status === 'used') {
    return json({
      ok: true,
      status: 'used',
      userId: row.user_id,
      message: 'ဤစက်တွင်အကောင့်တစ်ခု အသုံးပြုပြီးဖြစ်သည်။ ထပ်မံအသုံးပြုရန် Admin ကို ဆက်သွယ်ပါ။',
    });
  }
  return json({
    ok: true,
    status: row.status,
    userId: row.user_id,
    message: 'ဤစက်တွင် မှတ်ပုံတင်မှု ရှိနေပါသည်။ Admin ကို ဆက်သွယ်ပါ။',
  });
}

async function handleRegister(request, env) {
  if (request.method !== 'POST') return json({ error: 'method_not_allowed' }, 405);
  const body = await readJson(request);
  const email = String(body.email || '').trim().toLowerCase();
  const deviceId = String(body.deviceId || '').slice(0, 128);
  const password = String(body.password || '');
  const wantsPassword = password.length > 0;

  if (!EMAIL_RE.test(email) || email.length > 254) {
    return json({ error: 'invalid_email', message: 'အီးမေးလ် ပုံစံ မမှန်ပါ' }, 400);
  }
  const domain = email.split('@')[1];
  if (BLOCKED_DOMAINS.has(domain) || BLOCKED_DOMAINS.has(domain.split('.').slice(-2).join('.'))) {
    return json({ error: 'disposable_email', message: 'ယာယီ/အတု အီးမေးလ် လက်မခံပါ' }, 400);
  }
  if (wantsPassword && (password.length < 6 || password.length > 72)) {
    return json(
      { error: 'invalid_password', message: 'Password သည် အနည်းဆုံး ၆ လုံး ဖြစ်ရမည်။' },
      400,
    );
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
    'SELECT rowid AS user_id, id, status, created_at, password_hash, device_id, license_device_id, license, trial_expires FROM registrations WHERE email_norm = ? ORDER BY created_at DESC LIMIT 1',
  ).bind(norm).first();

  if (existing && isAdminEmail(email) && wantsPassword) {
    const hash = await hashPassword(password);
    const now = Date.now();
    const license = randomHex(24);
    await db.prepare(
      "UPDATE registrations SET status='used', used_at=?, license=?, license_device_id=?, device_id=?, password_hash=?, payment_status='approved', subscription_status='active', trial_expires=NULL, updated_at=? WHERE id=?",
    ).bind(now, license, deviceId, deviceId, hash, now, existing.id).run();
    return json({
      ok: true,
      status: 'active',
      requestId: existing.id,
      userId: existing.user_id,
      email,
      license,
      paymentStatus: 'approved',
      admin: true,
      message: 'Admin account — unlimited access.',
    });
  }
  if (wantsPassword && existing && existing.password_hash) {
    return json(
      {
        error: 'already_registered',
        status: 'already_registered',
        message: 'ဤ Gmail ဖြင့် မှတ်ပုံတင်ပြီးဖြစ်သည်။ Password ဖြင့် ဝင်ပါ။',
      },
      409,
    );
  }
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
      const bound = existing.license_device_id || existing.device_id;
      if (wantsPassword && (!bound || bound === deviceId)) {
        const hash = await hashPassword(password);
        await db.prepare(
          'UPDATE registrations SET password_hash = ?, updated_at = ? WHERE id = ?',
        ).bind(hash, now, existing.id).run();
        const row = await db.prepare(
          'SELECT rowid AS user_id, * FROM registrations WHERE id = ?',
        ).bind(existing.id).first();
        return json(loginPayload(row));
      }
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

  // One activation per device: uninstalling and registering a new e-mail on
  // the same phone must go through the admin reset.
  if (deviceId && !isAdminEmail(email)) {
    const deviceRow = await db.prepare(
      "SELECT rowid AS user_id, id, email, status FROM registrations WHERE device_id = ? AND status IN ('used', 'approved', 'pending', 'locked') ORDER BY created_at DESC LIMIT 1",
    ).bind(deviceId).first();
    if (deviceRow) {
      if (deviceRow.status === 'used') {
        return json({
          error: 'device_used',
          status: 'device_used',
          userId: deviceRow.user_id,
          message: 'ဤစက်တွင်အကောင့်တစ်ခု အသုံးပြုပြီးဖြစ်သည်။ ထပ်မံအသုံးပြုရန် Admin ကို ဆက်သွယ်ပါ။',
        }, 409);
      }
      if (deviceRow.status === 'locked') {
        return json({
          error: 'locked',
          status: 'locked',
          message: 'ဤစက်တွင် ကြိုးစားမှု များလွန်းပါသည်။ Admin ကို ဆက်သွယ်ပါ။',
        }, 429);
      }
      return json({
        error: 'device_pending',
        status: deviceRow.status,
        userId: deviceRow.user_id,
        message: 'ဤစက်တွင် မှတ်ပုံတင်မှု ရှိနေပါသည်။ Admin ကို ဆက်သွယ်ပါ။',
      }, 409);
    }
  }

  const id = randomHex(6);
  const passwordHash = wantsPassword ? await hashPassword(password) : null;
  await db.prepare(
    `INSERT INTO registrations (id, email, email_norm, device_id, status, ip_hash, created_at, updated_at, password_hash)
     VALUES (?, ?, ?, ?, 'pending', ?, ?, ?, ?)`,
  ).bind(id, email, norm, deviceId, ipHash, now, now, passwordHash).run();

  const inserted = await db.prepare(
    'SELECT rowid AS user_id FROM registrations WHERE id = ?',
  ).bind(id).first();
  const userId = inserted?.user_id ?? null;
  await logEvent(env, 'register', { userId, email, actor: 'app', detail: id });

  const sent = await notifyAdmin(env, id, email, request, userId);
  // Free registrations are accepted automatically; the 3-day trial starts
  // when the app verifies the issued code.
  const auto = await approveRegistration(
    env,
    { id, user_id: userId, email, status: 'pending' },
    { actor: 'auto' },
  );
  if (auto.ok) {
    if (wantsPassword) {
      const activation = await activateAccount(env, { id, email }, deviceId);
      return json({
        ok: true,
        status: 'active',
        requestId: id,
        userId,
        email,
        license: activation.license,
        trialExpires: activation.trialExpires,
        trialExpired: false,
        paymentStatus: 'none',
        admin: isAdminEmail(email),
        notified: sent.ok,
        message: 'မှတ်ပုံတင်ပြီး ဝင်ရောက်ပြီးပါပြီ။',
      });
    }
    return json({
      ok: true,
      status: 'approved',
      requestId: id,
      userId,
      code: auto.code,
      admin: isAdminEmail(email),
      notified: sent.ok,
      message: 'မှတ်ပုံတင်မှုကို အလိုအလျောက် လက်ခံပြီးပါပြီ။',
    });
  }
  return json({
    ok: true,
    status: 'pending',
    requestId: id,
    userId,
    notified: sent.ok,
    message: 'မှတ်ပုံတင်မှု ရောက်ပါပြီ။ Code 6 လုံးကို Admin ထံမှ ရယူပါ။',
  });
}

async function activateAccount(env, row, deviceId) {
  const now = Date.now();
  const license = randomHex(24);
  const trialExpires = isAdminEmail(row.email) ? null : now + TRIAL_DAYS * DAY_MS;
  await dbOf(env).prepare(
    `UPDATE registrations SET
       status = 'used',
       used_at = ?,
       license = ?,
       license_device_id = ?,
       device_id = ?,
       trial_expires = ?,
       updated_at = ?
     WHERE id = ?`,
  ).bind(now, license, deviceId || null, deviceId || null, trialExpires, now, row.id).run();
  return { license, trialExpires };
}

function loginPayload(row) {
  const now = Date.now();
  const admin = isAdminEmail(row.email);
  const trialExpires = row.trial_expires ? Number(row.trial_expires) : null;
  const expiry = row.expiry_date ? Number(row.expiry_date) : null;
  const paid = String(row.payment_status || '') === 'approved';
  const trialExpired =
    !admin && !paid && trialExpires !== null && trialExpires <= now;
  const expired = !admin && expiry !== null && expiry <= now;
  return {
    ok: true,
    status: expired ? 'expired' : 'active',
    email: row.email,
    userId: row.user_id,
    license: row.license,
    plan: row.plan || (admin ? 'admin' : null),
    expiryDate: expiry,
    daysLeft: expiry ? Math.max(0, Math.ceil((expiry - now) / DAY_MS)) : null,
    subscriptionStatus: row.subscription_status || (admin ? 'active' : 'none'),
    paymentStatus: admin ? 'approved' : row.payment_status || 'none',
    trialExpires,
    trialExpired,
    amount: row.amount,
    paymentToken: row.payment_token,
    admin,
    message: expired ? 'သက်တမ်း ကုန်ဆုံးပါပြီ။' : 'ဝင်ရောက်ပြီးပါပြီ။',
  };
}

async function handlePasswordResetRequest(request, env) {
  if (request.method !== 'POST') return json({ error: 'method_not_allowed' }, 405);
  const body = await readJson(request);
  const email = String(body.email || '').trim().toLowerCase();
  const newPassword = String(body.newPassword || '');
  if (!EMAIL_RE.test(email)) {
    return json({ error: 'invalid_email', message: 'အီးမေးလ် ပုံစံ မမှန်ပါ' }, 400);
  }
  if (newPassword.length < 6 || newPassword.length > 72) {
    return json(
      { error: 'invalid_password', message: 'Password သည် အနည်းဆုံး ၆ လုံး ဖြစ်ရမည်။' },
      400,
    );
  }
  await ensureSchema(env);
  const db = dbOf(env);
  const row = await db.prepare(
    'SELECT rowid AS user_id, id, email, status, password_hash FROM registrations WHERE email_norm = ? ORDER BY created_at DESC LIMIT 1',
  ).bind(normaliseEmail(email)).first();
  if (!row) {
    return json(
      { error: 'not_registered', message: 'ဤ Gmail ဖြင့် မှတ်ပုံတင်ထားတာ မတွေ့ပါ။' },
      404,
    );
  }
  if (!row.password_hash) {
    return json(
      {
        error: 'password_not_set',
        message: 'ဤအကောင့်တွင် Password မရှိသေးပါ။ Gmail + Password ဖြင့် ပြန်မှတ်ပုံတင်ပါ။',
      },
      409,
    );
  }
  const day = new Date().toISOString().slice(0, 10);
  const key = `pwreset:${row.user_id}:${day}`;
  const count = Number(await env.NARA_KV.get(key)) || 0;
  if (count >= 3) {
    return json(
      { error: 'rate_limited', message: 'ယနေ့ Password reset တောင်းဆိုခွင့် ၃ ကြိမ် ပြည့်ပါပြီ။' },
      429,
    );
  }
  const hash = await hashPassword(newPassword);
  await db.prepare(
    'UPDATE registrations SET pending_password_hash = ?, pending_password_at = ?, updated_at = ? WHERE id = ?',
  ).bind(hash, Date.now(), Date.now(), row.id).run();
  await env.NARA_KV.put(key, String(count + 1), { expirationTtl: 172800 });

  const admin = String(env.ADMIN_CHAT_ID || '');
  if (admin) {
    await sendMessage(
      env,
      admin,
      [
        '🔑 <b>Password Reset တောင်းဆိုမှု</b>',
        `📧 <code>${escapeHtml(row.email)}</code>`,
        `👤 USER_ID: <code>${row.user_id}</code>`,
        `🕒 ${formatDate(Date.now())} (MMT)`,
        '',
        'အတည်ပြုရင် user ရဲ့ Password အသစ် အသုံးဝင်လာပါမည်။',
      ].join('\n'),
      {
        reply_markup: Menus.approveRejectKeyboard(
          `pwreset:${row.user_id}`,
          `pwresetno:${row.user_id}`,
        ),
      },
    );
  }
  return json({
    ok: true,
    status: 'pending',
    message: 'Admin အတည်ပြုပြီးမှ Password အသစ် အသုံးဝင်ပါမည်။',
  });
}

async function adminPasswordResetCallback(env, query, ident, approve) {
  const row = await findRegistration(env, ident);
  if (!row || !row.pending_password_hash) {
    await answerCallback(env, query.id, 'Reset တောင်းဆိုမှု မတွေ့ပါ');
    return;
  }
  const db = dbOf(env);
  if (approve) {
    await db.prepare(
      'UPDATE registrations SET password_hash = ?, pending_password_hash = NULL, pending_password_at = NULL, updated_at = ? WHERE id = ?',
    ).bind(row.pending_password_hash, Date.now(), row.id).run();
    if (row.telegram_chat_id) {
      await sendMessage(
        env,
        row.telegram_chat_id,
        '✅ Password အသစ် အတည်ပြုပြီးပါပြီ။ App မှာ Password အသစ်ဖြင့် ဝင်ပါ။',
      );
    }
    await answerCallback(env, query.id, 'အတည်ပြုပြီး');
    await editMessage(
      env,
      query.message,
      `✅ Password reset အတည်ပြုပြီး\n📧 <code>${escapeHtml(row.email)}</code>\n👤 USER_ID: <code>${row.user_id}</code>`,
    );
  } else {
    await db.prepare(
      'UPDATE registrations SET pending_password_hash = NULL, pending_password_at = NULL, updated_at = ? WHERE id = ?',
    ).bind(Date.now(), row.id).run();
    await answerCallback(env, query.id, 'ပယ်ချပြီး');
    await editMessage(
      env,
      query.message,
      `❌ Password reset ပယ်ချထားသည်\n📧 <code>${escapeHtml(row.email)}</code>\n👤 USER_ID: <code>${row.user_id}</code>`,
    );
  }
}

async function handleLogin(request, env) {
  if (request.method !== 'POST') return json({ error: 'method_not_allowed' }, 405);
  const body = await readJson(request);
  const email = String(body.email || '').trim().toLowerCase();
  const password = String(body.password || '');
  const deviceId = String(body.deviceId || '').slice(0, 128);
  if (!EMAIL_RE.test(email)) {
    return json({ error: 'invalid_email', message: 'အီးမေးလ် ပုံစံ မမှန်ပါ' }, 400);
  }
  if (!password) {
    return json({ error: 'password_required', message: 'Password ထည့်ပါ။' }, 400);
  }

  await ensureSchema(env);
  const db = dbOf(env);
  const row = await db.prepare(
    'SELECT rowid AS user_id, * FROM registrations WHERE email_norm = ? ORDER BY created_at DESC LIMIT 1',
  ).bind(normaliseEmail(email)).first();
  if (!row) {
    return json(
      { error: 'not_registered', message: 'ဤ Gmail ဖြင့် မှတ်ပုံတင်ထားတာ မတွေ့ပါ။' },
      404,
    );
  }
  if (!row.password_hash) {
    return json(
      {
        error: 'password_not_set',
        message: 'ဤအကောင့်တွင် Password မရှိသေးပါ။ App မှာ Gmail + Password ဖြင့် ပြန်မှတ်ပုံတင်ပါ။',
      },
      409,
    );
  }
  if (!(await verifyPassword(password, row.password_hash))) {
    return json({ error: 'wrong_password', message: 'Password မှားနေပါသည်။' }, 401);
  }
  if (row.status === 'blocked' || row.status === 'rejected' || row.status === 'locked') {
    return json(
      { error: row.status, status: row.status, message: 'Admin ကို ဆက်သွယ်ပါ။' },
      403,
    );
  }
  if (
    row.license_device_id &&
    deviceId &&
    row.license_device_id !== deviceId
  ) {
    return json(
      {
        error: 'device_used',
        status: 'device_used',
        message: 'ဤအကောင့်ကို အခြားစက်တွင် အသုံးပြုထားပါသည်။ Admin ကို ဆက်သွယ်ပါ။',
      },
      409,
    );
  }
  if (!row.license) {
    return json(
      {
        error: 'not_activated',
        status: 'approved',
        userId: row.user_id,
        email: row.email,
        message: 'အကောင့် အသက်မဝင်သေးပါ။ Admin ကို ဆက်သွယ်ပါ။',
      },
      409,
    );
  }
  const current = row;
  if (deviceId && current.device_id !== deviceId) {
    await db.prepare('UPDATE registrations SET device_id = ?, updated_at = ? WHERE id = ?')
      .bind(deviceId, Date.now(), current.id).run();
  }
  return json(loginPayload(current));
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
      const admin = isAdminEmail(row.email);
      const trialExpires = row.trial_expires ? Number(row.trial_expires) : null;
      if (
        !admin &&
        trialExpires !== null &&
        trialExpires <= Date.now() &&
        row.payment_status !== 'approved'
      ) {
        return json(
          {
            error: 'trial_expired',
            status: 'expired',
            message: '၃ ရက် အခမဲ့ အသုံးပြုခွင့် ကုန်ဆုံးပါပြီ။ Payment လုပ်ပြီး Admin ကို ဆက်သွယ်ပါ။',
          },
          403,
        );
      }
      return json({
        ok: true,
        status: 'active',
        email: row.email,
        userId: row.user_id,
        license: row.license,
        trialExpires: admin ? null : trialExpires,
        paymentStatus: admin ? 'approved' : (row.payment_status || 'none'),
        admin,
        ...subscriptionFields(row),
        paymentStatus: admin ? 'approved' : (row.payment_status || 'none'),
        subscriptionStatus: admin ? 'active' : row.subscription_status,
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
  const admin = isAdminEmail(row.email);
  const trialExpires = admin
    ? null
    : row.trial_expires
      ? Number(row.trial_expires)
      : now + TRIAL_DAYS * DAY_MS;
  await db.prepare(
    "UPDATE registrations SET status = 'used', used_at = ?, license = ?, license_device_id = ?, device_id = ?, trial_expires = ?, updated_at = ? WHERE id = ?",
  ).bind(now, license, deviceId, deviceId, trialExpires, now, row.id).run();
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
    trialExpires,
    paymentStatus: admin ? 'approved' : (row.payment_status || 'none'),
    admin,
    ...subscriptionFields(row),
    paymentStatus: admin ? 'approved' : (row.payment_status || 'none'),
    subscriptionStatus: admin ? 'active' : row.subscription_status,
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
      'SELECT rowid AS user_id, id, status, email, license, plan, amount, payment_token, expiry_date, trial_expires, subscription_status, payment_status, created_at FROM registrations WHERE license = ? AND email_norm = ? ORDER BY created_at DESC LIMIT 1',
    ).bind(license, normaliseEmail(email)).first();
    if (!row) {
      const byEmail = await db.prepare(
        'SELECT rowid AS user_id, id, status, email, license, plan, amount, payment_token, expiry_date, trial_expires, subscription_status, payment_status, created_at FROM registrations WHERE email_norm = ? ORDER BY created_at DESC LIMIT 1',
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
      'SELECT rowid AS user_id, id, status, email, license, plan, amount, payment_token, expiry_date, trial_expires, subscription_status, payment_status, created_at FROM registrations WHERE email_norm = ? ORDER BY created_at DESC LIMIT 1',
    ).bind(normaliseEmail(email)).first();
    if (!row) return json({ ok: true, status: 'unknown' });
  }

  const now = Date.now();
  const admin = isAdminEmail(row.email);
  const expiryDate = row.expiry_date ? Number(row.expiry_date) : null;
  const trialExpires = row.trial_expires ? Number(row.trial_expires) : null;
  const trialExpired =
    !admin &&
    trialExpires !== null &&
    trialExpires <= now &&
    (row.payment_status || 'none') !== 'approved';
  const expired =
    !admin && ((expiryDate !== null && expiryDate <= now) || trialExpired);
  if (expired && row.subscription_status !== 'expired') {
    await db.prepare(
      "UPDATE registrations SET subscription_status = 'expired', updated_at = ? WHERE id = ?",
    ).bind(now, row.id).run();
  }
  const daysLeft = expiryDate === null
    ? null
    : Math.max(0, Math.ceil((expiryDate - now) / DAY_MS));

  return json({
    ok: true,
    status: admin
      ? 'active'
      : (expired ? 'expired' : (row.status === 'used' ? 'active' : row.status)),
    email: row.email,
    userId: row.user_id,
    plan: row.plan || (admin ? 'admin' : null),
    amount: row.amount == null ? 0 : Number(row.amount),
    paymentToken: row.payment_token || null,
    trialExpires: admin ? null : trialExpires,
    trialExpired,
    expiryDate,
    daysLeft,
    admin,
    subscriptionStatus: admin
      ? 'active'
      : (expired ? 'expired' : (row.subscription_status || 'none')),
    paymentStatus: admin ? 'approved' : (row.payment_status || 'none'),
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
    const data = query.data;
    if (data === 'paymenu') {
      const chatId = String(query.message?.chat?.id ?? actorId);
      await answerCallback(env, query.id, 'ငွေချေရန်');
      await startPayment(env, chatId, null);
      return json({ ok: true });
    }
    if (data.startsWith('payplan:')) {
      const plan = data.split(':')[1];
      if (!Menus.isPlanKey(plan)) {
        await answerCallback(env, query.id, 'အစီအစဉ် မမှန်ပါ');
        return json({ ok: true });
      }
      const chatId = String(query.message?.chat?.id ?? actorId);
      await handlePayPlanCallback(env, chatId, plan, query);
      return json({ ok: true });
    }
    if (data.startsWith('paycontinue:')) {
      const plan = data.split(':')[1];
      if (!Menus.isPlanKey(plan)) {
        await answerCallback(env, query.id, 'အစီအစဉ် မမှန်ပါ');
        return json({ ok: true });
      }
      const chatId = String(query.message?.chat?.id ?? actorId);
      await handlePayContinueCallback(env, chatId, plan, query);
      return json({ ok: true });
    }
    if (data.startsWith('payconfirm:')) {
      const plan = data.split(':')[1];
      if (!Menus.isPlanKey(plan)) {
        await answerCallback(env, query.id, 'အစီအစဉ် မမှန်ပါ');
        return json({ ok: true });
      }
      const chatId = String(query.message?.chat?.id ?? actorId);
      await handlePayConfirmCallback(env, chatId, plan, query);
      return json({ ok: true });
    }
    if (data === 'paystop') {
      const chatId = String(query.message?.chat?.id ?? actorId);
      await handlePayStopCallback(env, chatId, query);
      return json({ ok: true });
    }
    if (data === 'paysubmit') {
      const chatId = String(query.message?.chat?.id ?? actorId);
      await handlePaySubmitCallback(env, chatId, query);
      return json({ ok: true });
    }
    if (!isAdmin(env, actorId)) {
      await answerCallback(env, query.id, 'Admin မဟုတ်ပါ');
      return json({ ok: true });
    }
    if (data.startsWith('payapprove:')) {
      const [, ident, plan] = data.split(':');
      await adminPayApproveCallback(env, query, ident, plan);
      return json({ ok: true });
    }
    if (data.startsWith('pwreset:')) {
      await adminPasswordResetCallback(env, query, data.split(':')[1], true);
      return json({ ok: true });
    }
    if (data.startsWith('pwresetno:')) {
      await adminPasswordResetCallback(env, query, data.split(':')[1], false);
      return json({ ok: true });
    }
    if (data.startsWith('payreject:')) {
      const [, ident] = data.split(':');
      await adminPayRejectCallback(env, query, ident);
      return json({ ok: true });
    }
    const [action, ident] = data.split(':');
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
  if (!message) return json({ ok: true });
  const chatId = String(message.chat.id);
  const text = typeof message.text === 'string' ? message.text : '';
  const { command, args } = parseCommand(text);

  if (!isAdmin(env, chatId)) {
    if (await handlePaymentMessage(env, chatId, message)) return json({ ok: true });
    if (command === 'pay') {
      await startPayment(env, chatId, args[0]);
      return json({ ok: true });
    }
    if (command === 'myid') {
      await sendMessage(env, chatId, `သင့် Chat ID: <code>${chatId}</code>`);
      return json({ ok: true });
    }
    if (command === 'start' || command === 'help') {
      await sendMessage(env, chatId, userHelpText(chatId), {
        reply_markup: Menus.userKeyboard(),
      });
    } else {
      await sendMessage(
        env,
        chatId,
        `ဤ bot သည် Zero Recap Admin အတွက်သာ ဖြစ်ပါသည်။\n` +
          `သင့် Chat ID: <code>${chatId}</code>\n` +
          `Admin: ${Menus.ADMIN_CONTACT_URL}`,
      );
    }
    return json({ ok: true });
  }

  if (typeof message.text !== 'string') return json({ ok: true });

  const updatePendingKey = `update_pending:${chatId}`;
  if (await env.NARA_KV.get(updatePendingKey)) {
    await env.NARA_KV.delete(updatePendingKey);
    if (command === 'cancel') {
      await sendMessage(env, chatId, '❎ Update link ထည့်တာ ပယ်ဖျက်ပြီးပါပြီ။');
      return json({ ok: true });
    }
    return adminUpdate(env, chatId, message.text.trim());
  }

  if (command === 'myid') {
    await sendMessage(env, chatId, `သင့် Chat ID: <code>${chatId}</code>`);
    return json({ ok: true });
  }

  if (command === 'cancel') {
    await clearSession(env, chatId);
    await sendMessage(env, chatId, '❎ လုပ်ဆောင်ချက် ပယ်ဖျက်ပြီးပါပြီ။');
    return json({ ok: true });
  }

  const isCommand = message.text.trim().startsWith('/');
  if (!isCommand) {
    if (message.text.trim() === Menus.ADMIN_BUTTON_CHAT_ID) {
      await sendMessage(env, chatId, `Chat ID: <code>${chatId}</code>`);
      return json({ ok: true });
    }
    if (message.text.trim() === Menus.ADMIN_BUTTON_PENDING) {
      await sendPendingList(env, chatId);
      return json({ ok: true });
    }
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
    case 'menu':
      await sendMessage(env, chatId, helpText(), {
        reply_markup: Menus.adminKeyboard(),
      });
      return json({ ok: true });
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
    case 'find':
    case 'user':
      await sendMessage(env, chatId, await findUserText(env, args[0]));
      return json({ ok: true });
    case 'payments':
      await sendMessage(env, chatId, await paymentsText(env));
      return json({ ok: true });
    case 'free':
      await sendMessage(env, chatId, await freeUsersText(env));
      return json({ ok: true });
    case 'paid':
      await sendMessage(env, chatId, await paidUsersText(env));
      return json({ ok: true });
    case 'payapprove':
      return adminPayApprove(env, chatId, args[0], args[1], args[2]);
    case 'payreject':
      return adminPayReject(env, chatId, args[0]);
    case 'expiry':
      return adminExpiry(env, chatId, args[0]);
    case 'delete':
    case 'del':
      if (!args[0]) {
        await startActionSession(env, chatId, 'delete');
        return json({ ok: true });
      }
      return runAdminAction(env, chatId, 'delete', args[0]);
    case 'update':
      return adminUpdate(env, chatId, args[0]);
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
    case 'delete':
      return adminDelete(env, chatId, ident);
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
  if (value.includes('@')) {
    return db.prepare(
      'SELECT rowid AS user_id, * FROM registrations WHERE email_norm = ? ORDER BY created_at DESC LIMIT 1',
    ).bind(normaliseEmail(value)).first();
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

function planDays(plan) {
  return PLANS[plan]?.days || 0;
}

function planLabel(plan) {
  return PLANS[plan]?.label || plan || '—';
}

function formatDate(ms) {
  return new Date(Number(ms)).toLocaleString('en-GB', {
    timeZone: 'Asia/Yangon',
  });
}

function formatAmount(value) {
  const n = Number(value);
  return Number.isFinite(n) ? n.toLocaleString('en-US') : String(value ?? '—');
}

function daysLeft(expiry) {
  if (!expiry) return null;
  return Math.max(0, Math.ceil((Number(expiry) - Date.now()) / DAY_MS));
}

function subscriptionFields(row) {
  const now = Date.now();
  const expiry = row.expiry_date ? Number(row.expiry_date) : null;
  const expired = expiry !== null && expiry <= now;
  return {
    plan: row.plan || null,
    expiryDate: expiry,
    daysLeft: expiry === null ? null : Math.max(0, Math.ceil((expiry - now) / DAY_MS)),
    subscriptionStatus: expired ? 'expired' : (row.subscription_status || 'none'),
    paymentStatus: row.payment_status || 'none',
  };
}

async function getPaymentSession(env, chatId) {
  const row = await dbOf(env).prepare(
    'SELECT * FROM payment_sessions WHERE chat_id = ?',
  ).bind(String(chatId)).first();
  if (!row) return null;
  if (Date.now() - Number(row.created_at) > 15 * 60 * 1000) {
    await clearPaymentSession(env, chatId);
    return null;
  }
  return row;
}

async function putPaymentSession(env, session) {
  await dbOf(env).prepare(
    `INSERT OR REPLACE INTO payment_sessions
       (chat_id, user_id, step, plan, amount, username, email, last6, screenshot, created_at)
     VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`,
  ).bind(
    String(session.chat_id),
    Number(session.user_id),
    String(session.step),
    session.plan || null,
    session.amount == null ? null : Number(session.amount),
    session.username || null,
    session.email || null,
    session.last6 || null,
    session.screenshot || null,
    Number(session.created_at || Date.now()),
  ).run();
}

async function clearPaymentSession(env, chatId) {
  await dbOf(env).prepare('DELETE FROM payment_sessions WHERE chat_id = ?')
    .bind(String(chatId)).run();
}

function paymentAccountText() {
  return [
    `💳 <b>KBZPay</b>`,
    `အမည်: <b>${escapeHtml(PAYMENT.name)}</b>`,
    `ဖုန်း: <code>${escapeHtml(PAYMENT.kpay)}</code>`,
    `⚠️ ${escapeHtml(PAYMENT.note)}`,
  ].join('\n');
}

async function sendPendingList(env, chatId) {
  const db = dbOf(env);
  const { results } = await db.prepare(
    "SELECT rowid AS user_id, email, created_at FROM registrations WHERE status = 'pending' ORDER BY created_at ASC LIMIT 20",
  ).all();
  const rows = results || [];
  if (rows.length === 0) {
    await sendMessage(env, chatId, 'စောင့်ဆိုင်းနေသော တောင်းဆိုမှု မရှိပါ။');
    return;
  }
  const lines = ['📋 <b>စောင့်ဆိုင်းနေသော တောင်းဆိုမှုများ</b>', ''];
  rows.forEach((row, index) => {
    lines.push(`${index + 1}. <code>${escapeHtml(String(row.email || ''))}</code>`);
    lines.push(`   👤 USER_ID: <code>${row.user_id}</code>`);
    lines.push(`   🕒 ${formatDate(Number(row.created_at) || 0)} (MMT)`);
  });
  let chunk = '';
  for (const line of lines) {
    if ((chunk + '\n' + line).length > 3800) {
      await sendMessage(env, chatId, chunk);
      chunk = line;
    } else {
      chunk = chunk ? `${chunk}\n${line}` : line;
    }
  }
  if (chunk) await sendMessage(env, chatId, chunk);
}

function payPlanText() {
  return [
    '💳 <b>ငွေချေရန်</b>',
    '',
    'အစီအစဉ်ကို ရွေးပါ — <b>၁ လ / ၃ လ / ၆ လ</b>',
  ].join('\n');
}

function planFeatures(plan) {
  const limit = dailyLimitForAmount(PLANS[plan]?.price);
  const days = PLANS[plan]?.days;
  return [
    '✅ <b>အသုံးပြုနိုင်မည့် အချက်များ</b>',
    '• TTS — အကန့်အသတ်မရှိ',
    '• Voice Clone — အကန့်အသတ်မရှိ',
    '• Recap — အကန့်အသတ်မရှိ',
    `• Auto Script — တစ်နေ့ ${limit} ကြိမ်`,
    `• Translate — တစ်နေ့ ${limit} ကြိမ်`,
    '• Watermark — အခမဲ့',
    '• Image Editor — အခမဲ့',
    '• Gemini API key ထည့်သုံးနိုင်',
    '',
    `⏳ သက်တမ်း: ရက် ${days}`,
  ].join('\n');
}

function payPlanDetailsText(plan) {
  return [
    `💳 <b>ငွေချေရန် — ${escapeHtml(planLabel(plan))}</b>`,
    `💰 ပေးချေရမည့်ငွေ: <b>${formatAmount(PLANS[plan]?.price)} Ks</b>`,
    '',
    planFeatures(plan),
    '',
    'ဆက်လုပ်မလား?',
  ].join('\n');
}

function payKpayText(plan) {
  return [
    `💳 <b>KPay ဖြင့် ငွေချေပါ — ${escapeHtml(planLabel(plan))}</b>`,
    `💰 ပမာဏ: <b>${formatAmount(PLANS[plan]?.price)} Ks</b>`,
    '',
    `👤 Name: <code>${escapeHtml(PAYMENT.name)}</code>`,
    `📱 KPay: <code>${escapeHtml(PAYMENT.kpay)}</code>`,
    '',
    'Name နှင့် KPay နံပါတ်ကို နှိပ်ပြီး copy လုပ်နိုင်ပါတယ်။',
    '',
    'ငွေလွှဲပြီးရင် <b>အတည်ပြုမည်</b> ကို နှိပ်ပါ။',
  ].join('\n');
}

function payUsernameText() {
  return '🙍 <b>User Name</b> ကို ရိုက်ပါ။';
}

function payScreenshotText() {
  return '📸 ငွေလွှဲ <b>ပြေစာ ဓာတ်ပုံ</b> ကို ပို့ပါ။';
}

function payLast5Text() {
  return '🔢 ပြေစာ နံပါတ်ရဲ့ <b>နောက်ဆုံး ဂဏန်း ၅ လုံး</b> ကို ရိုက်ပါ။';
}

function paySubmitText(session) {
  return [
    '📋 <b>အတည်ပြုရန် အချက်အလက်</b>',
    `📦 Plan: <b>${escapeHtml(planLabel(session.plan))}</b>`,
    `💰 Amount: <b>${formatAmount(PLANS[session.plan]?.price)} Ks</b>`,
    `🙍 User Name: <b>${escapeHtml(session.username || '—')}</b>`,
    `🔢 Last 5: <code>${escapeHtml(session.last6 || '')}</code>`,
    '📸 ပြေစာ ပုံ — ရောက်ပြီး',
    '',
    'ပို့မယ်ဆိုရင် <b>ပို့မယ်</b> ကို နှိပ်ပါ။',
  ].join('\n');
}

function paymentAdminText(row, session) {
  const price = PLANS[session.plan]?.price;
  const paid = Number(session.amount);
  const mismatch = Number.isFinite(paid) && price != null && paid !== price;
  return [
    '💳 <b>ငွေပေးချေမှု တောင်းဆိုမှု</b>',
    `👤 User ID: <code>${row.user_id}</code>`,
    `🙍 Name: <b>${escapeHtml(session.username)}</b>`,
    `📧 Gmail: <code>${escapeHtml(session.email || row.email)}</code>`,
    `💰 Payment: <b>${Number.isFinite(paid) ? `${formatAmount(paid)} Ks` : '—'}</b>` +
      ` · ${escapeHtml(planLabel(session.plan))} (${formatAmount(price)} Ks)` +
      (mismatch ? ' ⚠️ မကိုက်' : ''),
    `🧾 ပြေစာ နောက် ၅ လုံး: <code>${escapeHtml(session.last6)}</code>`,
    `🕒 ${formatDate(Date.now())} (MMT)`,
    '',
    '📸 ပြေစာပုံနှင့် အထက်ပါအချက်များကို KBZPay မှတ်တမ်းနှင့် စစ်ပြီး Approve / Reject နှိပ်ပါ။',
  ].join('\n');
}

function paymentApprovedAdminText(row, plan, result) {
  const lines = [
    '✅ <b>ငွေပေးချေမှု အတည်ပြု</b>',
    `📧 <code>${escapeHtml(row.email)}</code>`,
    `👤 USER_ID: <code>${row.user_id}</code>`,
    `📦 Plan: <b>${escapeHtml(planLabel(plan))}</b>`,
    `💰 Amount: <b>${result.amount ?? 0}</b> MMK`,
    `🔖 Token: <code>${escapeHtml(result.paymentToken || '—')}</code>`,
    `📅 သက်တမ်းကုန်: <b>${formatDate(result.expiry)}</b> (MMT)`,
  ];
  lines.push('User ကို အသိပေးပြီးပါပြီ။');
  return lines.join('\n');
}

function paymentApprovedUserText(email, userId, plan, expiry) {
  return [
    '🎉 ကျေးဇူးတင်ပါတယ် — <b>ငွေလက်ခံရရှိပါပြီ</b>။',
    '✅ <b>ငွေပေးချေမှု အတည်ပြုပြီး</b>',
    `📦 Plan: <b>${escapeHtml(planLabel(plan))}</b>`,
    `📅 သက်တမ်းကုန်: <b>${formatDate(expiry)}</b> (MMT)`,
    '',
    'သက်တမ်း တိုးပြီးပါပြီ။ App ကို ပြန်ဖွင့်ပါ။',
  ].join('\n');
}

async function sendPayPlanChoices(env, chatId) {
  await sendMessage(env, chatId, payPlanText(), {
    reply_markup: Menus.planKeyboard(),
  });
}

async function startPayment(env, chatId, ident) {
  if (!ident) {
    await putPaymentSession(env, {
      chat_id: String(chatId),
      user_id: 0,
      step: 'identify',
      created_at: Date.now(),
    });
    await sendMessage(
      env,
      chatId,
      '📧 မှတ်ပုံတင်ထားတဲ့ <b>Gmail</b> ကို ရိုက်ပါ။',
    );
    return;
  }
  const row = await findRegistration(env, ident);
  if (!row) {
    await sendMessage(env, chatId, `USER_ID <code>${escapeHtml(ident)}</code> မတွေ့ပါ။`);
    return;
  }
  if (row.status === 'blocked') {
    await sendMessage(env, chatId, 'ဤအကောင့်ကို Admin က ပိတ်ထားပါသည်။');
    return;
  }
  await putPaymentSession(env, {
    chat_id: String(chatId),
    user_id: row.user_id,
    email: row.email,
    step: 'plan',
    created_at: Date.now(),
  });
  await sendPayPlanChoices(env, chatId);
}

async function handlePaymentMessage(env, chatId, message) {
  const session = await getPaymentSession(env, chatId);
  if (!session) return false;
  if (session.step === 'identify') {
    const value = typeof message.text === 'string' ? message.text.trim().toLowerCase() : '';
    if (!EMAIL_RE.test(value)) {
      await sendMessage(env, chatId, '📧 မှန်ကန်တဲ့ Gmail လိပ်စာ ရိုက်ပါ။');
      return true;
    }
    const row = await dbOf(env).prepare(
      'SELECT rowid AS user_id, id, email, status FROM registrations WHERE email_norm = ? ORDER BY created_at DESC LIMIT 1',
    ).bind(normaliseEmail(value)).first();
    if (!row) {
      await sendMessage(
        env,
        chatId,
        'ဤ Gmail ဖြင့် မှတ်ပုံတင်ထားတာ မတွေ့ပါ။ App မှာ အရင်မှတ်ပုံတင်ပါ။',
      );
      return true;
    }
    if (row.status === 'blocked') {
      await clearPaymentSession(env, chatId);
      await sendMessage(env, chatId, 'ဤအကောင့်ကို Admin က ပိတ်ထားပါသည်။');
      return true;
    }
    session.user_id = row.user_id;
    session.email = row.email;
    session.step = 'plan';
    await putPaymentSession(env, session);
    await sendPayPlanChoices(env, chatId);
    return true;
  }
  if (session.step === 'username') {
    const value = typeof message.text === 'string' ? message.text.trim() : '';
    if (!value) {
      await sendMessage(env, chatId, payUsernameText());
      return true;
    }
    session.username = value.slice(0, 80);
    session.step = 'screenshot';
    await putPaymentSession(env, session);
    await sendMessage(env, chatId, payScreenshotText());
    return true;
  }
  if (session.step === 'screenshot') {
    const photo = Array.isArray(message.photo) && message.photo.length > 0
      ? message.photo[message.photo.length - 1].file_id
      : null;
    const doc = message.document?.file_id || null;
    if (!photo && !doc) {
      await sendMessage(env, chatId, payScreenshotText());
      return true;
    }
    session.screenshot = photo || doc;
    session.step = 'last5';
    await putPaymentSession(env, session);
    await sendMessage(env, chatId, payLast5Text());
    return true;
  }
  if (session.step === 'last5') {
    const value = typeof message.text === 'string' ? message.text.trim() : '';
    if (!/^\d{5}$/.test(value)) {
      await sendMessage(env, chatId, 'ဂဏန်း ၅ လုံး ရိုက်ပါ။');
      return true;
    }
    session.last6 = value;
    session.step = 'submit';
    await putPaymentSession(env, session);
    await sendMessage(env, chatId, paySubmitText(session), {
      reply_markup: {
        inline_keyboard: [[{ text: '📤 ပို့မယ်', callback_data: 'paysubmit' }]],
      },
    });
    return true;
  }
  if (session.step === 'submit') {
    await sendMessage(env, chatId, '📤 <b>ပို့မယ်</b> ခလုတ်ကို နှိပ်ပါ။');
    return true;
  }
  return true;
}

async function handlePayPlanCallback(env, chatId, plan, query) {
  const session = await getPaymentSession(env, chatId);
  if (!session) {
    await answerCallback(env, query.id, 'Session သက်တမ်းကုန်ပါပြီ။ /pay ပြန်ရိုက်ပါ။');
    return;
  }
  if (!PLANS[plan]) {
    await answerCallback(env, query.id, 'Plan မမှန်ပါ');
    return;
  }
  session.plan = plan;
  session.amount = PLANS[plan].price;
  session.step = 'plan_details';
  await putPaymentSession(env, session);
  await answerCallback(env, query.id, 'ရွေးပြီး');
  await editMessage(env, query.message, payPlanDetailsText(plan), {
    reply_markup: {
      inline_keyboard: [[
        { text: '➡️ ဆက်သွားမယ်', callback_data: `paycontinue:${plan}` },
        { text: '⛔ ရပ်မယ်', callback_data: 'paystop' },
      ]],
    },
  });
}

async function handlePayContinueCallback(env, chatId, plan, query) {
  const session = await getPaymentSession(env, chatId);
  if (!session || !PLANS[plan]) {
    await answerCallback(env, query.id, 'Session သက်တမ်းကုန်ပါပြီ။ /pay ပြန်ရိုက်ပါ။');
    return;
  }
  session.plan = plan;
  session.amount = PLANS[plan].price;
  session.step = 'kpay';
  await putPaymentSession(env, session);
  await answerCallback(env, query.id, 'KPay အချက်အလက်');
  await editMessage(env, query.message, payKpayText(plan), {
    reply_markup: {
      inline_keyboard: [[
        { text: '✅ အတည်ပြုမည်', callback_data: `payconfirm:${plan}` },
      ]],
    },
  });
}

async function handlePayConfirmCallback(env, chatId, plan, query) {
  const session = await getPaymentSession(env, chatId);
  if (!session || !PLANS[plan]) {
    await answerCallback(env, query.id, 'Session သက်တမ်းကုန်ပါပြီ။ /pay ပြန်ရိုက်ပါ။');
    return;
  }
  session.plan = plan;
  session.amount = PLANS[plan].price;
  session.step = 'username';
  await putPaymentSession(env, session);
  await answerCallback(env, query.id, 'User Name ရိုက်ပါ');
  await editMessage(env, query.message, payUsernameText());
}

async function handlePayStopCallback(env, chatId, query) {
  await clearPaymentSession(env, chatId);
  await answerCallback(env, query.id, 'ရပ်လိုက်ပါပြီ');
  await editMessage(env, query.message, '⛔ ငွေချေခြင်းကို ရပ်လိုက်ပါပြီ။');
}

async function handlePaySubmitCallback(env, chatId, query) {
  const session = await getPaymentSession(env, chatId);
  if (!session || session.step !== 'submit') {
    await answerCallback(env, query.id, 'အချက်အလက် မပြည့်စုံပါ။ /pay ပြန်ရိုက်ပါ။');
    return;
  }
  await answerCallback(env, query.id, 'ပို့နေသည်…');
  await finalizePayment(env, chatId, session);
  await clearPaymentSession(env, chatId);
  await editMessage(env, query.message, '📨 ပြေစာ ပို့ပြီးပါပြီ။ Admin စစ်ဆေးပါမည်။');
}

async function finalizePayment(env, chatId, session) {
  const row = await findRegistration(env, session.user_id);
  if (!row) {
    await sendMessage(env, chatId, 'USER_ID မတွေ့ပါ။ /pay USER_ID ပြန်ရိုက်ပါ။');
    return;
  }
  const now = Date.now();
  await dbOf(env).prepare(
    `UPDATE registrations SET
       payment_status = 'pending',
       plan = ?,
       amount = ?,
       payment_username = ?,
       payment_email = ?,
       payment_last6 = ?,
       payment_screenshot = ?,
       payment_requested_at = ?,
       telegram_chat_id = ?,
       updated_at = ?
     WHERE id = ?`,
  ).bind(
    session.plan,
    Number(session.amount) || 0,
    session.username,
    session.email || null,
    session.last6,
    session.screenshot,
    now,
    String(chatId),
    now,
    row.id,
  ).run();

  const admin = String(env.ADMIN_CHAT_ID || '');
  if (admin) {
    const caption = paymentAdminText(row, session);
    const keyboard = Menus.approveRejectKeyboard(
      `payapprove:${row.user_id}:${session.plan}`,
      `payreject:${row.user_id}`,
    );
    const sent = await sendPhoto(env, admin, session.screenshot, caption, {
      reply_markup: keyboard,
    });
    if (!sent.ok) {
      await sendMessage(
        env,
        admin,
        `${caption}\n\n🖼 <code>${escapeHtml(session.screenshot)}</code>`,
        { reply_markup: keyboard },
      );
    }
  }
  await sendMessage(
    env,
    chatId,
    '📨 ငွေလွှဲပြေစာ ရောက်ပါပြီ။ Admin စစ်ဆေးပြီး အတည်ပြုပါမည်။',
  );
  await logEvent(env, 'payment_request', {
    userId: row.user_id,
    email: row.email,
    actor: 'user',
    detail: `${session.plan} · ${session.username} · ${session.last6}`,
  });
}

async function approvePayment(env, row, plan, { amount = 0, actor = 'admin' } = {}) {
  const spec = PLANS[plan];
  if (!spec) return { ok: false, message: 'Plan မမှန်ပါ။ 1m / 3m / 6m သုံးပါ။' };
  const now = Date.now();
  const base = Math.max(now, Number(row.expiry_date || 0));
  const expiry = base + spec.days * DAY_MS;
  const paymentToken = `pay_${randomHex(8)}`;
  await dbOf(env).prepare(
    `UPDATE registrations SET
       plan = ?,
       amount = ?,
       payment_status = 'approved',
       payment_approved_at = ?,
       payment_token = ?,
       start_date = ?,
       expiry_date = ?,
       subscription_status = 'active',
       notified_expiry = 0,
       updated_at = ?
     WHERE id = ?`,
  ).bind(plan, Number(amount) || 0, now, paymentToken, now, expiry, now, row.id).run();

  if (row.telegram_chat_id) {
    await sendMessage(
      env,
      row.telegram_chat_id,
      paymentApprovedUserText(row.email, row.user_id, plan, expiry),
    );
  }
  await logEvent(env, 'payment_approve', {
    userId: row.user_id,
    email: row.email,
    actor,
    detail: `${plan} · ${formatDate(expiry)}`,
  });
  return { ok: true, expiry, plan, amount: Number(amount) || 0, paymentToken };
}

async function rejectPayment(env, row, { actor = 'admin' } = {}) {
  await dbOf(env).prepare(
    "UPDATE registrations SET payment_status = 'rejected', payment_approved_at = NULL, updated_at = ? WHERE id = ?",
  ).bind(Date.now(), row.id).run();
  if (row.telegram_chat_id) {
    await sendMessage(
      env,
      row.telegram_chat_id,
      '❌ ငွေပေးချေမှုကို Admin က ပယ်ချထားပါသည်။ Admin ကို ဆက်သွယ်ပါ။',
    );
  }
  await logEvent(env, 'payment_reject', {
    userId: row.user_id,
    email: row.email,
    actor,
  });
  return { ok: true };
}

async function adminPayApproveCallback(env, query, ident, plan) {
  const row = await findRegistration(env, ident);
  if (!row) {
    await answerCallback(env, query.id, 'USER_ID မတွေ့ပါ');
    return;
  }
  const result = await approvePayment(env, row, plan, {
    amount: Number(row.amount) || PLANS[plan]?.price || 0,
    actor: 'telegram',
  });
  if (!result.ok) {
    await answerCallback(env, query.id, result.message);
    return;
  }
  await answerCallback(env, query.id, 'အတည်ပြုပြီး');
  await editMessage(env, query.message, paymentApprovedAdminText(row, plan, result));
}

async function adminPayRejectCallback(env, query, ident) {
  const row = await findRegistration(env, ident);
  if (!row) {
    await answerCallback(env, query.id, 'USER_ID မတွေ့ပါ');
    return;
  }
  await rejectPayment(env, row, { actor: 'telegram' });
  await answerCallback(env, query.id, 'ပယ်ချပြီး');
  await editMessage(
    env,
    query.message,
    `❌ ငွေပေးချေမှု ပယ်ချထားသည်\n📧 <code>${escapeHtml(row.email)}</code>\n👤 USER_ID: <code>${row.user_id}</code>`,
  );
}

async function adminPayApprove(env, chatId, ident, plan, amount) {
  if (!ident || !plan || !amount) {
    await sendMessage(env, chatId, usageText('payapprove'));
    return json({ ok: true });
  }
  const row = await findRegistration(env, ident);
  if (!row) {
    await sendMessage(env, chatId, `USER_ID <code>${escapeHtml(ident)}</code> မတွေ့ပါ။`);
    return json({ ok: true });
  }
  const result = await approvePayment(env, row, plan, {
    amount: Number(amount) || Number(row.amount) || PLANS[plan]?.price || 0,
    actor: 'admin',
  });
  if (!result.ok) {
    await sendMessage(env, chatId, result.message);
    return json({ ok: true });
  }
  await sendMessage(env, chatId, paymentApprovedAdminText(row, plan, result));
  return json({ ok: true });
}

async function adminPayReject(env, chatId, ident) {
  if (!ident) {
    await sendMessage(env, chatId, usageText('payreject'));
    return json({ ok: true });
  }
  const row = await findRegistration(env, ident);
  if (!row) {
    await sendMessage(env, chatId, `USER_ID <code>${escapeHtml(ident)}</code> မတွေ့ပါ။`);
    return json({ ok: true });
  }
  await rejectPayment(env, row, { actor: 'admin' });
  await sendMessage(env, chatId, `❌ ငွေပေးချေမှု ပယ်ချပြီး — USER_ID <code>${row.user_id}</code>`);
  return json({ ok: true });
}

async function adminExpiry(env, chatId, ident) {
  if (!ident) {
    await sendMessage(env, chatId, 'အသုံးပြုနည်း: <code>/expiry USER_ID</code>');
    return json({ ok: true });
  }
  const row = await findRegistration(env, ident);
  if (!row) {
    await sendMessage(env, chatId, `USER_ID <code>${escapeHtml(ident)}</code> မတွေ့ပါ။`);
    return json({ ok: true });
  }
  const left = daysLeft(row.expiry_date);
  await sendMessage(
    env,
    chatId,
    [
      `👤 USER_ID: <code>${row.user_id}</code>`,
      `📧 <code>${escapeHtml(row.email)}</code>`,
      `📦 Plan: <b>${escapeHtml(planLabel(row.plan))}</b>`,
      `💰 Amount: <b>${row.amount == null ? '—' : row.amount}</b> MMK`,
      `🔖 Payment token: <code>${escapeHtml(row.payment_token || '—')}</code>`,
      `💳 Payment: ${row.payment_status || 'none'}`,
      `📅 Expiry: <b>${row.expiry_date ? formatDate(row.expiry_date) : '—'}</b>`,
      `⏳ Days left: <b>${left === null ? '—' : left}</b>`,
      `📊 Subscription: ${row.subscription_status || 'none'}`,
    ].join('\n'),
  );
  return json({ ok: true });
}

async function adminDelete(env, chatId, ident) {
  if (!ident) {
    await sendMessage(env, chatId, usageText('delete'));
    return json({ ok: true });
  }
  const row = await findRegistration(env, ident);
  if (!row) {
    await sendMessage(env, chatId, `USER_ID <code>${escapeHtml(ident)}</code> မတွေ့ပါ။`);
    return json({ ok: true });
  }
  await dbOf(env).prepare('DELETE FROM registrations WHERE id = ?').bind(row.id).run();
  await logEvent(env, 'user_delete', {
    userId: row.user_id,
    email: row.email,
    actor: 'admin',
    detail: `${row.status} · ${row.plan || '—'} · ${row.payment_status || 'none'}`,
  });
  await sendMessage(
    env,
    chatId,
    `🗑 ဖျက်ပြီး — USER_ID <code>${row.user_id}</code> · <code>${escapeHtml(row.email)}</code>`,
  );
  return json({ ok: true });
}

async function adminUpdate(env, chatId, arg) {
  const value = String(arg || '').trim();
  if (!value) {
    await env.NARA_KV.put(`update_pending:${chatId}`, '1', { expirationTtl: 600 });
    await sendMessage(
      env,
      chatId,
      '🔗 <b>Update link ထည့်ပါ</b>\nUser အားလုံးရဲ့ App မှာ update dialog ပေါ်လာပါမယ်။\nရပ်ရန် /cancel',
    );
    return json({ ok: true });
  }
  if (/^(off|stop|disable|clear)$/i.test(value)) {
    await env.NARA_KV.delete('app:update');
    await sendMessage(env, chatId, '✅ Update dialog ကို ပိတ်လိုက်ပါပြီ။');
    return json({ ok: true });
  }
  if (!/^https?:\/\/\S+$/i.test(value) || value.length > 500) {
    await sendMessage(env, chatId, 'Link မမှန်ပါ။ <code>https://...</code> ပုံစံ ရိုက်ပါ။');
    return json({ ok: true });
  }
  const payload = {
    enabled: true,
    url: value,
    version: versionFromUrl(value),
    message: 'App အသစ် ထွက်ပါပြီ။ ဆက်သုံးရန် Update လုပ်ပါ။',
    updatedAt: Date.now(),
  };
  await env.NARA_KV.put('app:update', JSON.stringify(payload));
  await sendMessage(
    env,
    chatId,
    `✅ Update link ချပြီး\n<code>${escapeHtml(value)}</code>\nUser အားလုံး App မှာ update dialog မြင်ပါမယ်။`,
  );
  return json({ ok: true });
}

function versionFromUrl(url) {
  const match = String(url || '').match(/v?(\d+\.\d+\.\d+)/i);
  return match ? match[1] : '';
}

async function handleAppUpdate(env) {
  const raw = await env.NARA_KV.get('app:update');
  if (!raw) return json({ ok: true, enabled: false });
  try {
    const data = JSON.parse(raw);
    return json({
      ok: true,
      enabled: data.enabled === true && Boolean(data.url),
      url: data.url || '',
      version: data.version || versionFromUrl(data.url),
      message: data.message || '',
      updatedAt: data.updatedAt || null,
    });
  } catch (_) {
    return json({ ok: true, enabled: false });
  }
}

async function paymentsText(env) {
  const rows = await dbOf(env).prepare(
    `SELECT rowid AS user_id, email, plan, amount, payment_username, payment_email,
            payment_last6, payment_requested_at
       FROM registrations
      WHERE payment_status = 'pending'
      ORDER BY payment_requested_at DESC
      LIMIT 15`,
  ).all();
  const list = rows.results || [];
  if (list.length === 0) return '💳 ငွေပေးချေမှု စောင့်ဆိုင်းနေသူ မရှိပါ။';
  const lines = list.map((row, index) => {
    const when = row.payment_requested_at
      ? formatDate(row.payment_requested_at)
      : '—';
    return (
      `${index + 1}. 👤 #${row.user_id} · ${escapeHtml(row.email)}\n` +
      `   ${escapeHtml(planLabel(row.plan))} · ${escapeHtml(row.payment_username || '—')} · ` +
      `📧 ${escapeHtml(row.payment_email || row.email)} · ` +
      `ပြေစာ ****${escapeHtml(row.payment_last6 || '')} · ${when} · ` +
      `💰 ${row.amount == null ? '—' : formatAmount(row.amount)} Ks\n` +
      `   <code>/payapprove ${row.user_id} ${row.plan || '1m'} [amount]</code>`
    );
  });
  return ['💳 <b>ငွေပေးချေမှု စောင့်ဆိုင်းနေသူများ</b>', '', ...lines].join('\n');
}

async function freeUsersText(env) {
  const rows = await dbOf(env).prepare(
    `SELECT rowid AS user_id, email, created_at, used_at, trial_expires
       FROM registrations
      WHERE (payment_status IS NULL OR payment_status != 'approved')
      ORDER BY created_at DESC
      LIMIT 50`,
  ).all();
  const list = rows.results || [];
  if (list.length === 0) return '🆓 Free/Trial user မရှိပါ။';
  const now = Date.now();
  const lines = list.map((row, index) => {
    const start = Number(row.used_at || row.created_at || 0);
    const expiry = row.trial_expires ? Number(row.trial_expires) : null;
    const active = expiry === null || expiry > now;
    return (
      `${index + 1}. 📧 ${escapeHtml(row.email)}\n` +
      `   start: ${start ? shortDate(start) : '—'} · ` +
      `expiry: ${expiry ? shortDate(expiry) : '—'} · ` +
      `${active ? '🟢 active' : '🔴 offline'}`
    );
  });
  return [`🆓 <b>Free/Trial users</b> (${list.length})`, '', ...lines].join('\n');
}

async function paidUsersText(env) {
  const rows = await dbOf(env).prepare(
    `SELECT rowid AS user_id, email, plan, amount, start_date, expiry_date,
            payment_status, subscription_status
       FROM registrations
      WHERE payment_status = 'approved'
      ORDER BY expiry_date DESC
      LIMIT 50`,
  ).all();
  const list = rows.results || [];
  if (list.length === 0) return '💳 Payment user မရှိပါ။';
  const now = Date.now();
  const lines = list.map((row, index) => {
    const start = row.start_date ? Number(row.start_date) : null;
    const expiry = row.expiry_date ? Number(row.expiry_date) : null;
    const active = expiry === null || expiry > now;
    const amount = row.amount == null ? '—' : `${formatAmount(row.amount)} Ks`;
    return (
      `${index + 1}. 📧 ${escapeHtml(row.email)}` +
      (isAdminEmail(row.email) ? ' 👑' : '') +
      `\n   start: ${start ? shortDate(start) : '—'} · ` +
      `expiry: ${expiry ? shortDate(expiry) : '—'} · 💰 ${amount} · ` +
      `${active ? '🟢 active' : '🔴 offline'}`
    );
  });
  return [`💳 <b>Payment users</b> (${list.length})`, '', ...lines].join('\n');
}

async function notifyStalePayments(env) {
  const cutoff = Date.now() - 2 * 60 * 1000;
  const rows = await dbOf(env).prepare(
    `SELECT id, user_id, email, telegram_chat_id
       FROM registrations
      WHERE payment_status = 'pending'
        AND telegram_chat_id IS NOT NULL
        AND payment_requested_at IS NOT NULL
        AND payment_requested_at <= ?`,
  ).bind(cutoff).all();
  for (const row of rows.results || []) {
    const key = `paynudge:${row.id}`;
    if (await env.NARA_KV.get(key)) continue;
    await sendMessage(
      env,
      row.telegram_chat_id,
      '⏳ Admin က အတည်ပြုမထားသေးပါ။\n' +
        '📞 Admin ကို ဖုန်းဆက်အသိပေးပါ\nPh : <code>09677740154</code>',
    );
    await env.NARA_KV.put(key, '1', { expirationTtl: 7 * 86400 });
  }
}

async function expireSubscriptions(env) {
  await ensureSchema(env);
  const db = dbOf(env);
  const now = Date.now();
  const expired = await db.prepare(
    `SELECT rowid AS user_id, id, email, telegram_chat_id, plan, expiry_date
       FROM registrations
      WHERE expiry_date IS NOT NULL
        AND expiry_date <= ?
        AND subscription_status = 'active'`,
  ).bind(now).all();
  for (const row of expired.results || []) {
    if (isAdminEmail(row.email)) continue;
    await db.prepare(
      "UPDATE registrations SET subscription_status = 'expired', updated_at = ? WHERE id = ?",
    ).bind(now, row.id).run();
    if (row.telegram_chat_id) {
      await sendMessage(
        env,
        row.telegram_chat_id,
        '⏳ သက်တမ်း ကုန်ဆုံးပါပြီ။ ဆက်လက်အသုံးပြုရန် Admin ကို ဆက်သွယ်ပါ။',
      );
    }
    const adminChat = String(env.ADMIN_CHAT_ID || '');
    if (adminChat) {
      await sendMessage(
        env,
        adminChat,
        '⏳ <b>သက်တမ်း ကုန်ဆုံးသွားပါပြီ</b>\n' +
          `📧 <code>${escapeHtml(row.email)}</code>\n` +
          `👤 USER_ID: <code>${row.user_id}</code>\n` +
          `📦 Plan: <b>${escapeHtml(row.plan || '—')}</b>\n` +
          `📅 Expiry: ${formatDate(row.expiry_date)}\n` +
          'ဆက်လက်အသုံးပြုရန် /payapprove ဖြင့် သက်တမ်းတိုးပါ။',
      );
    }
    await logEvent(env, 'subscription_expired', {
      userId: row.user_id,
      email: row.email,
      actor: 'cron',
      detail: formatDate(row.expiry_date),
    });
  }

  const warning = await db.prepare(
    `SELECT rowid AS user_id, id, email, telegram_chat_id, plan, expiry_date
       FROM registrations
      WHERE expiry_date IS NOT NULL
        AND expiry_date > ?
        AND expiry_date <= ?
        AND subscription_status = 'active'
        AND (notified_expiry IS NULL OR notified_expiry = 0)`,
  ).bind(now, now + EXPIRY_WARNING_DAYS * DAY_MS).all();
  for (const row of warning.results || []) {
    if (isAdminEmail(row.email)) continue;
    if (row.telegram_chat_id) {
      await sendMessage(
        env,
        row.telegram_chat_id,
        `⚠️ သက်တမ်း ${daysLeft(row.expiry_date)} ရက်အတွင်း ကုန်ဆုံးပါမည်။\n` +
          `📅 ${formatDate(row.expiry_date)} (MMT)\n` +
          'ဆက်လက်အသုံးပြုရန် Admin ကို ဆက်သွယ်ပါ။',
      );
    }
    const adminChat = String(env.ADMIN_CHAT_ID || '');
    if (adminChat) {
      await sendMessage(
        env,
        adminChat,
        '⚠️ <b>သက်တမ်း ကုန်ခါနီး</b>\n' +
          `📧 <code>${escapeHtml(row.email)}</code>\n` +
          `👤 USER_ID: <code>${row.user_id}</code>\n` +
          `📦 Plan: <b>${escapeHtml(row.plan || '—')}</b>\n` +
          `📅 Expiry: ${formatDate(row.expiry_date)}\n` +
          `⏳ ${daysLeft(row.expiry_date)} ရက် ကျန်ပါသည်။`,
      );
    }
    await db.prepare(
      'UPDATE registrations SET notified_expiry = 1, updated_at = ? WHERE id = ?',
    ).bind(now, row.id).run();
    await logEvent(env, 'subscription_warning', {
      userId: row.user_id,
      email: row.email,
      actor: 'cron',
      detail: formatDate(row.expiry_date),
    });
  }

  const trials = await db.prepare(
    `SELECT rowid AS user_id, id, email, telegram_chat_id, trial_expires
       FROM registrations
      WHERE trial_expires IS NOT NULL
        AND trial_expires <= ?
        AND (payment_status IS NULL OR payment_status != 'approved')
        AND (subscription_status IS NULL OR subscription_status != 'expired')`,
  ).bind(now).all();
  for (const row of trials.results || []) {
    if (isAdminEmail(row.email)) continue;
    await db.prepare(
      "UPDATE registrations SET subscription_status = 'expired', updated_at = ? WHERE id = ?",
    ).bind(now, row.id).run();
    if (row.telegram_chat_id) {
      await sendMessage(
        env,
        row.telegram_chat_id,
        '⏳ ၃ ရက် အခမဲ့ အသုံးပြုခွင့် ကုန်ဆုံးပါပြီ။ ဆက်လက်အသုံးပြုရန် Payment လုပ်ပါ။',
      );
    }
    const adminChat = String(env.ADMIN_CHAT_ID || '');
    if (adminChat) {
      await sendMessage(
        env,
        adminChat,
        '⏳ <b>Free trial ကုန်ဆုံး</b>\n' +
          `📧 <code>${escapeHtml(row.email)}</code>\n` +
          `👤 USER_ID: <code>${row.user_id}</code>\n` +
          'Payment မလုပ်ရသေးပါ။',
      );
    }
    await logEvent(env, 'trial_expired', {
      userId: row.user_id,
      email: row.email,
      actor: 'cron',
    });
  }

  const admin = String(env.ADMIN_CHAT_ID || '');
  if (admin && ((expired.results || []).length || (warning.results || []).length)) {
    await sendMessage(
      env,
      admin,
      `📊 Subscription cron\n` +
        `⏳ Expired: ${(expired.results || []).length}\n` +
        `🎁 Trial expired: ${(trials.results || []).length}\n` +
        `⚠️ 3-day warnings: ${(warning.results || []).length}`,
    );
  }
}

async function sendPhoto(env, chatId, photo, caption, extra) {
  return tg(env, 'sendPhoto', {
    chat_id: chatId,
    photo,
    caption,
    parse_mode: 'HTML',
    ...(extra || {}),
  });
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

function planBadge(row) {
  if (row.status === 'blocked') return '🚫 Blocked';
  if (row.status === 'locked') return '🔒 Locked';
  if (row.payment_status === 'approved') return '💳 Paid';
  if (row.payment_status === 'pending' || row.payment_token) return '💠 Payment pending';
  if (row.trial_expires) return '🎁 Trial';
  return '🆓 Free';
}

function shortDate(value) {
  if (!value) return '';
  return new Date(Number(value)).toLocaleDateString('en-GB', {
    timeZone: 'Asia/Yangon',
  });
}

const USER_COLUMNS =
  'rowid AS user_id, id, email, status, code, code_expires_at, license, device_id, ' +
  'plan, amount, payment_status, payment_token, expiry_date, trial_expires, ' +
  'subscription_status, created_at';

async function usersText(env, statusFilter) {
  const db = dbOf(env);
  const allowed = new Set(['pending', 'approved', 'used', 'rejected', 'locked', 'blocked']);
  const filter = String(statusFilter || '').toLowerCase();
  let sql = `SELECT ${USER_COLUMNS} FROM registrations`;
  const params = [];
  if (allowed.has(filter)) {
    sql += ' WHERE status = ?';
    params.push(filter);
  } else if (filter === 'paid') {
    sql += " WHERE payment_status = 'approved'";
  } else if (filter === 'free') {
    sql +=
      " WHERE (payment_status IS NULL OR payment_status != 'approved') AND trial_expires IS NULL";
  } else if (filter === 'trial') {
    sql +=
      " WHERE (payment_status IS NULL OR payment_status != 'approved') AND trial_expires IS NOT NULL";
  } else if (filter === 'payment_pending') {
    sql += " WHERE payment_status = 'pending'";
  } else if (filter === 'expiring') {
    sql += ' WHERE expiry_date IS NOT NULL AND expiry_date BETWEEN ? AND ?';
    params.push(Date.now(), Date.now() + 7 * 24 * 60 * 60 * 1000);
  }
  sql += ' ORDER BY created_at DESC LIMIT 30';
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
    const extra = [];
    if (row.plan) extra.push(`plan ${escapeHtml(planLabel(row.plan))}`);
    if (row.amount != null) extra.push(`💰 ${formatAmount(row.amount)} MMK`);
    if (row.payment_status && row.payment_status !== 'none') {
      extra.push(`pay ${escapeHtml(row.payment_status)}`);
    }
    if (row.expiry_date) extra.push(`exp ${shortDate(row.expiry_date)}`);
    if (row.trial_expires) extra.push(`trial ${shortDate(row.trial_expires)}`);
    const meta = extra.length ? ` · ${extra.join(' · ')}` : '';
    return (
      `👤 USER_ID: <code>${row.user_id}</code> · ${escapeHtml(row.email)}\n` +
      `   ${planBadge(row)} · ${STATUS_LABELS[row.status] || row.status}` +
      `${meta}${code} · ${when}`
    );
  });
  const title = allowed.has(filter)
    ? filter
    : filter || 'all';
  return `<b>Users</b> (${list.length} · ${title})\n\n${lines.join('\n\n')}`;
}

async function findUserText(env, query) {
  const q = String(query || '').trim();
  if (!q) return 'အသုံးပြုနည်း: /find <email | USER_ID | license>';
  const db = dbOf(env);
  let row = null;
  const numeric = Number(q);
  if (Number.isInteger(numeric) && numeric > 0) {
    row = await db
      .prepare(`SELECT ${USER_COLUMNS} FROM registrations WHERE rowid = ?`)
      .bind(numeric)
      .first();
  }
  if (!row && q.includes('@')) {
    row = await db
      .prepare(
        `SELECT ${USER_COLUMNS} FROM registrations WHERE email_norm = ? ORDER BY created_at DESC LIMIT 1`,
      )
      .bind(normaliseEmail(q))
      .first();
  }
  if (!row) {
    row = await db
      .prepare(`SELECT ${USER_COLUMNS} FROM registrations WHERE license = ?`)
      .bind(q)
      .first();
  }
  if (!row) return 'User မတွေ့ပါ။';
  const day = new Date().toISOString().slice(0, 10);
  const translate = Number(await env.NARA_KV.get(`translate:${row.user_id}:${day}`)) || 0;
  const asr = Number(await env.NARA_KV.get(`asr:${row.user_id}:${day}`)) || 0;
  return [
    '👤 <b>User</b>',
    `ID: <code>${row.user_id}</code>`,
    `Email: ${escapeHtml(row.email)}`,
    `State: ${planBadge(row)} · ${STATUS_LABELS[row.status] || row.status}`,
    `License: ${row.license ? `<code>${row.license}</code>` : '—'}`,
    `Plan: ${escapeHtml(planLabel(row.plan))}${row.amount != null ? ` · 💰 ${formatAmount(row.amount)} MMK` : ''}`,
    `Payment: ${row.payment_status || 'none'}${row.payment_token ? ' · token set' : ''}`,
    `Trial: ${row.trial_expires ? shortDate(row.trial_expires) : '—'}`,
    `Expiry: ${row.expiry_date ? shortDate(row.expiry_date) : '—'}`,
    `Device: ${row.device_id ? `<code>${String(row.device_id).slice(0, 10)}…</code>` : '—'}`,
    `Today: translate ${translate}/10 · ASR ${asr}/5`,
    `Created: ${new Date(row.created_at).toLocaleString('en-GB', { timeZone: 'Asia/Yangon' })}`,
  ].join('\n');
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
  const paid = await db
    .prepare("SELECT COUNT(*) AS c FROM registrations WHERE payment_status = 'approved'")
    .first();
  const trial = await db
    .prepare(
      "SELECT COUNT(*) AS c FROM registrations WHERE (payment_status IS NULL OR payment_status != 'approved') AND trial_expires IS NOT NULL",
    )
    .first();
  const free = await db
    .prepare(
      "SELECT COUNT(*) AS c FROM registrations WHERE (payment_status IS NULL OR payment_status != 'approved') AND trial_expires IS NULL",
    )
    .first();
  const revenue = await db
    .prepare("SELECT COALESCE(SUM(amount), 0) AS s FROM registrations WHERE payment_status = 'approved'")
    .first();
  return [
    '📊 <b>Nara TTS Stats</b>',
    `👥 Total: <b>${total}</b>`,
    `💳 Paid: <b>${paid?.c || 0}</b> · 🎁 Trial: ${trial?.c || 0} · 🆓 Free: ${free?.c || 0}`,
    `💰 Revenue: ${Number(revenue?.s || 0).toLocaleString('en-GB')}`,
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
      payapprove: '/payapprove USER_ID plan AMOUNT  (ဥပမာ /payapprove 12 1m 3000)',
      payreject: '/payreject USER_ID',
      expiry: '/expiry USER_ID',
      delete: '/delete USER_ID (သို့) /delete email',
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
    '/users [paid|free|trial|expiring|pending|used] — Users စာရင်း',
    '/find <email|ID|license> — User အသေးစိတ်',
    '/pending — စောင့်ဆိုင်းနေသူများ',
    '/approve — User list ကြည့်ပြီး ရွေးရန်',
    '/reject — User list ကြည့်ပြီး ရွေးရန်',
    '/code — User list ကြည့်ပြီး Code အသစ်',
    '/block — User list ကြည့်ပြီး ရွေးရန်',
    '/unblock — Blocked user list ကြည့်ပြီး ရွေးရန်',
    '/reset — Reset + Code အသစ် (user list)',
    '/payments — ငွေပေးချေမှု စောင့်ဆိုင်းနေသူများ',
    '/payapprove USER_ID plan [amount] — ငွေပေးချေမှု အတည်ပြု',
    '/payreject USER_ID — ငွေပေးချေမှု ပယ်ချ',
    '/expiry USER_ID — သက်တမ်း ကြည့်ရန်',
    '/update [link|off] — User အားလုံး App update dialog ချရန်',
    '/delete USER_ID — User ကို ဖျက်ရန် (email လည်း ရ)',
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
    '🤖 <b>Zero Recap Offline App — Bot</b>',
    '',
    'App မှာ Gmail နဲ့ မှတ်ပုံတင်ပါ။ Bot က အလိုအလျောက် လက်ခံပါမည်။',
    'အခမဲ့ ၁ လ (၃၀ ရက်) စမ်းသုံးနိုင်ပါသည်။',
    '',
    '💳 <b>ငွေချေရန်</b>',
    '1. <code>/pay</code> ရိုက်ပြီး မှတ်ပုံတင်ထားတဲ့ Gmail ထည့်ပါ။',
    '2. ၁ လ / ၃ လ / ၆ လ ရွေးပါ — ဈေးနှုန်းနဲ့ ရနိုင်တဲ့ အချက်တွေ မြင်ရမည်။',
    '3. ဆက်သွားမယ် → KPay ဖြင့် လွှဲ → အတည်ပြုမည်။',
    '4. User Name၊ ပြေစာပုံ၊ ပြေစာနံပါတ် နောက် ၅ လုံး ထည့်ပြီး ပို့ပါ။',
    '',
    `KBZPay: <code>${escapeHtml(PAYMENT.kpay)}</code>`,
    `အမည်: <b>${escapeHtml(PAYMENT.name)}</b>`,
    `⚠️ ${escapeHtml(PAYMENT.note)}`,
    '',
    `သင့် Chat ID: <code>${chatId}</code>`,
    `Admin: ${Menus.ADMIN_CONTACT_URL}`,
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
    'ဤမှတ်ပုံတင်မှုကို Bot က အလိုအလျောက် လက်ခံပြီးပါပြီ။',
  ].join('\n');
  // Registrations are auto-approved now; no code/approval buttons are needed.
  return sendMessage(env, chatId, text);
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
      commands: USER_COMMANDS.map(([command, description]) => ({
        command,
        description,
      })),
    });
    const adminChatId = Number(env.ADMIN_CHAT_ID);
    if (Number.isFinite(adminChatId) && adminChatId !== 0) {
      await tg(env, 'setMyCommands', {
        commands: ADMIN_COMMANDS.map(([command, description]) => ({
          command,
          description,
        })),
        scope: { type: 'chat', chat_id: adminChatId },
      });
    }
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

async function editMessage(env, message, text, extra = {}) {
  if (!message) return { ok: false };
  return tg(env, 'editMessageText', {
    chat_id: message.chat.id,
    message_id: message.message_id,
    text,
    parse_mode: 'HTML',
    disable_web_page_preview: true,
    ...extra,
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
  await ensureColumn(db, 'registrations', 'plan', 'TEXT');
  await ensureColumn(db, 'registrations', 'amount', 'INTEGER');
  await ensureColumn(db, 'registrations', 'payment_status', "TEXT NOT NULL DEFAULT 'none'");
  await ensureColumn(db, 'registrations', 'payment_username', 'TEXT');
  await ensureColumn(db, 'registrations', 'payment_email', 'TEXT');
  await ensureColumn(db, 'registrations', 'payment_last6', 'TEXT');
  await ensureColumn(db, 'registrations', 'payment_screenshot', 'TEXT');
  await ensureColumn(db, 'registrations', 'payment_requested_at', 'INTEGER');
  await ensureColumn(db, 'registrations', 'payment_approved_at', 'INTEGER');
  await ensureColumn(db, 'registrations', 'payment_token', 'TEXT');
  await ensureColumn(db, 'registrations', 'trial_expires', 'INTEGER');
  await ensureColumn(db, 'registrations', 'start_date', 'INTEGER');
  await ensureColumn(db, 'registrations', 'expiry_date', 'INTEGER');
  await ensureColumn(db, 'registrations', 'subscription_status', "TEXT NOT NULL DEFAULT 'none'");
  await ensureColumn(db, 'registrations', 'notified_expiry', 'INTEGER NOT NULL DEFAULT 0');
  await ensureColumn(db, 'registrations', 'telegram_chat_id', 'TEXT');
  await ensureColumn(db, 'registrations', 'password_hash', 'TEXT');
  await ensureColumn(db, 'registrations', 'pending_password_hash', 'TEXT');
  await ensureColumn(db, 'registrations', 'pending_password_at', 'INTEGER');
  await ensureColumn(db, 'payment_sessions', 'amount', 'INTEGER');
  await ensureColumn(db, 'payment_sessions', 'email', 'TEXT');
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

function toBase64(bytes) {
  let binary = '';
  for (const byte of bytes) binary += String.fromCharCode(byte);
  return btoa(binary);
}

function fromBase64(value) {
  const binary = atob(value);
  const bytes = new Uint8Array(binary.length);
  for (let index = 0; index < binary.length; index += 1) {
    bytes[index] = binary.charCodeAt(index);
  }
  return bytes;
}

async function hashPassword(password) {
  const salt = crypto.getRandomValues(new Uint8Array(16));
  const iterations = 100000;
  const key = await crypto.subtle.importKey(
    'raw',
    new TextEncoder().encode(password),
    'PBKDF2',
    false,
    ['deriveBits'],
  );
  const bits = await crypto.subtle.deriveBits(
    { name: 'PBKDF2', salt, iterations, hash: 'SHA-256' },
    key,
    256,
  );
  return `pbkdf2$${iterations}$${toBase64(salt)}$${toBase64(new Uint8Array(bits))}`;
}

async function verifyPassword(password, stored) {
  const parts = String(stored || '').split('$');
  if (parts.length !== 4 || parts[0] !== 'pbkdf2') return false;
  const iterations = Number(parts[1]) || 0;
  if (iterations < 1000) return false;
  const salt = fromBase64(parts[2]);
  const expected = fromBase64(parts[3]);
  const key = await crypto.subtle.importKey(
    'raw',
    new TextEncoder().encode(password),
    'PBKDF2',
    false,
    ['deriveBits'],
  );
  const bits = new Uint8Array(
    await crypto.subtle.deriveBits(
      { name: 'PBKDF2', salt, iterations, hash: 'SHA-256' },
      key,
      expected.length * 8,
    ),
  );
  if (bits.length !== expected.length) return false;
  let diff = 0;
  for (let index = 0; index < bits.length; index += 1) {
    diff |= bits[index] ^ expected[index];
  }
  return diff === 0;
}

function isAdminEmail(email) {
  return ADMIN_EMAILS.has(normaliseEmail(email));
}

// The approved payment amount sets the daily Auto Script / Translate limit.
const AMOUNT_DAILY_LIMITS = [
  { min: 25000, limit: 15 },
  { min: 5000, limit: 10 },
  { min: 0, limit: 5 },
];

function dailyLimitForAmount(amount) {
  const value = Number(amount) || 0;
  for (const tier of AMOUNT_DAILY_LIMITS) {
    if (value >= tier.min) return tier.limit;
  }
  return 5;
}

function paidAccess(row) {
  if (!row) return { ok: false, admin: false, limit: 0 };
  const admin = isAdminEmail(row.email || '');
  if (admin) return { ok: true, admin: true, limit: Infinity };
  const paid = String(row.payment_status || '') === 'approved';
  const expiry = row.expiry_date == null ? null : Number(row.expiry_date);
  const active = expiry == null || expiry > Date.now();
  return {
    ok: paid && active,
    admin: false,
    limit: dailyLimitForAmount(row.amount),
  };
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

// Exported for the Node test harness; not part of the Worker entrypoint.
export {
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
};
