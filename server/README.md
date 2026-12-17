# Telegram bot menus

`server/bot/menus.js` is the single source for keyboards, plan labels/prices
and the admin contact URL. `worker.js` imports it as `Menus`; nothing in that
module reads secrets or calls the network.

## Menu map

| Role | Button | Type | callback_data / url |
| --- | --- | --- | --- |
| User | 💳 ငွေချေရန် | inline | `paymenu` |
| User | ❓ အကူအညီ | inline | `help` |
| User | 📞 Admin ဆက်သွယ်ရန် | inline url | `https://t.me/amkyawdev` |
| User | plan ၁ လ / ၃ လ / ၆ လ | inline | `payplan:1m` / `payplan:3m` / `payplan:6m` |
| Admin | 📋 စောင့်ဆိုင်းနေသော | reply keyboard | text match |
| Admin | 🆔 Chat ID | reply keyboard | text match |
| Admin notification | ✅ Approve / ❌ Reject | inline | `payapprove:<id>` `payreject:<id>` · `approve:<id>` `reject:<id>` · `pwreset:<id>` `pwresetno:<id>` |

Admin notifications always carry exactly two buttons, and the callback formats
are unchanged so buttons sent before this update keep working.

## Rules

- Never log tokens, chat IDs, emails or codes.
- Prices and the admin contact come from `menus.js` only.
- Plan keys are validated with `isPlanKey()` (own properties only, so
  `__proto__` and `constructor` are rejected).
- Tests: `node --test test/menus.test.js` (also `npm run test:menus`).

## Deploy and rollback

Deploy through `.github/workflows/deploy-worker.yml` after rotating secrets;
never deploy from a laptop with pasted keys. Before deploying a menu change,
note the current version (`npx wrangler deployments list`) so
`npx wrangler rollback` can restore it. After deploy, send `/start` as a user
and as the admin, and approve one test request.

## Open questions

1. Which registration fields should the pending list show (email, user id,
   created date are assumed)?
2. Should the admin also get a password-reset list button?
3. Which admin contact handle should be shown everywhere (`t.me/amkyawdev`
   is the current constant)?
