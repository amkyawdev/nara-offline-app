/**
 * Bot menus and plan constants.
 *
 * Pure data and pure functions only: no secrets, no network, no imports from
 * worker.js. The worker imports these so the user and admin keyboards stay in
 * one place and prices/contacts have a single source of truth.
 */

export const ADMIN_CONTACT_URL = 'https://t.me/amkyawdev';

/** Reply-keyboard labels; matched exactly in worker.js. */
export const ADMIN_BUTTON_PENDING = '📋 စောင့်ဆိုင်းနေသော';
export const ADMIN_BUTTON_CHAT_ID = '🆔 Chat ID';

export const PLANS = {
  '1m': { label: '၁ လ', price: 3000 },
  '3m': { label: '၃ လ', price: 5000 },
  '6m': { label: '၆ လ', price: 25000 },
};

function withThousands(value) {
  return String(value).replace(/\B(?=(\d{3})+(?!\d))/g, ',');
}

/** "၁ လ · 3,000 Ks" for a known plan key, otherwise null. */
export function planName(key) {
  if (!isPlanKey(key)) return null;
  const plan = PLANS[key];
  return `${plan.label} · ${withThousands(plan.price)} Ks`;
}

/** Own-property check: rejects __proto__, constructor and unknown keys. */
export function isPlanKey(key) {
  return typeof key === 'string' && Object.prototype.hasOwnProperty.call(PLANS, key);
}

/** User menu: pay, help, contact admin. Three rows. */
export function userKeyboard() {
  return {
    inline_keyboard: [
      [{ text: '💳 ငွေချေရန်', callback_data: 'paymenu' }],
      [{ text: '❓ အကူအညီ', callback_data: 'help' }],
      [{ text: '📞 Admin ဆက်သွယ်ရန်', url: ADMIN_CONTACT_URL }],
    ],
  };
}

/** One row with the three plans. */
export function planKeyboard() {
  return {
    inline_keyboard: [
      Object.keys(PLANS).map((key) => ({
        text: planName(key),
        callback_data: `payplan:${key}`,
      })),
    ],
  };
}

/** Admin reply keyboard: pending list and chat id. Two rows. */
export function adminKeyboard() {
  return {
    keyboard: [
      [{ text: ADMIN_BUTTON_PENDING }],
      [{ text: ADMIN_BUTTON_CHAT_ID }],
    ],
    resize_keyboard: true,
  };
}

/** Exactly two buttons for every admin notification. */
export function approveRejectKeyboard(approveData, rejectData) {
  return {
    inline_keyboard: [
      [
        { text: '✅ Approve', callback_data: approveData },
        { text: '❌ Reject', callback_data: rejectData },
      ],
    ],
  };
}
