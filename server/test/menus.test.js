import test from 'node:test';
import assert from 'node:assert/strict';

import {
  ADMIN_BUTTON_CHAT_ID,
  ADMIN_BUTTON_PENDING,
  ADMIN_CONTACT_URL,
  PLANS,
  adminKeyboard,
  approveRejectKeyboard,
  isPlanKey,
  planKeyboard,
  planName,
  userKeyboard,
} from '../bot/menus.js';

const callbacks = (markup) => {
  const rows = markup.inline_keyboard || markup.keyboard || [];
  return rows.flat().map((button) => button.callback_data).filter(Boolean);
};

test('plans carry the published labels and prices', () => {
  assert.deepEqual(PLANS, {
    '1m': { label: '၁ လ', price: 3000 },
    '3m': { label: '၃ လ', price: 5000 },
    '6m': { label: '၆ လ', price: 25000 },
  });
});

test('planName formats a known plan and rejects unknown keys', () => {
  assert.equal(planName('1m'), '၁ လ · 3,000 Ks');
  assert.equal(planName('6m'), '၆ လ · 25,000 Ks');
  assert.equal(planName('9m'), null);
  assert.equal(planName('__proto__'), null);
});

test('isPlanKey only accepts own plan keys', () => {
  for (const key of ['1m', '3m', '6m']) assert.equal(isPlanKey(key), true);
  for (const key of ['__proto__', 'constructor', '', '9m', 'toString']) {
    assert.equal(isPlanKey(key), false);
  }
});

test('user menu has three rows and no admin actions', () => {
  const markup = userKeyboard();
  assert.equal(markup.inline_keyboard.length, 3);
  assert.equal(markup.inline_keyboard[2][0].url, ADMIN_CONTACT_URL);
  const data = callbacks(markup);
  assert.ok(data.includes('paymenu'));
  assert.ok(data.includes('help'));
  assert.ok(!data.some((value) => value.startsWith('approve')));
});

test('plan keyboard is one row of three payplan buttons', () => {
  const markup = planKeyboard();
  assert.equal(markup.inline_keyboard.length, 1);
  assert.deepEqual(
    markup.inline_keyboard[0].map((button) => button.callback_data),
    ['payplan:1m', 'payplan:3m', 'payplan:6m'],
  );
});

test('admin keyboard has two rows and no payment buttons', () => {
  const markup = adminKeyboard();
  assert.equal(markup.keyboard.length, 2);
  assert.equal(markup.resize_keyboard, true);
  assert.deepEqual(markup.keyboard[0], [{ text: ADMIN_BUTTON_PENDING }]);
  assert.deepEqual(markup.keyboard[1], [{ text: ADMIN_BUTTON_CHAT_ID }]);
  assert.ok(!JSON.stringify(markup).includes('paymenu'));
});

test('approve/reject keyboard has exactly two buttons', () => {
  const markup = approveRejectKeyboard('approve:42', 'reject:42');
  assert.equal(markup.inline_keyboard.length, 1);
  assert.equal(markup.inline_keyboard[0].length, 2);
  assert.deepEqual(
    markup.inline_keyboard[0].map((button) => button.callback_data),
    ['approve:42', 'reject:42'],
  );
});

test('every callback_data stays under 64 bytes', () => {
  const data = [
    ...callbacks(userKeyboard()),
    ...callbacks(planKeyboard()),
    ...callbacks(approveRejectKeyboard('pwreset:1234567890', 'pwresetno:1234567890')),
  ];
  for (const value of data) {
    assert.ok(Buffer.byteLength(value, 'utf8') < 64, value);
  }
});
