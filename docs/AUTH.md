# Authentication states and flows

## State table

| State | Controller signal | Screen | Notes |
| --- | --- | --- | --- |
| Loading | `ActivationStage.checking` | `_CheckingScreen` | Logo + account skeleton + `openingEngine` label |
| Signed out | `ActivationStage.inactive` | `_SignedOutScreen` → `GetStartedPage` | Register / sign in / Google |
| Code pending | `ActivationStage.awaitingCode` | `_CodePendingScreen` → `GetStartedPage` | 6-digit code step |
| Device locked | activation reports a locked device | `_LockNotice` inside the register page | Contact admin only |
| Trial active | `active` + trial plan | `_ActiveScreen` → `MainShell` | Status shown in Account |
| Subscription active | `active` + paid plan | `_ActiveScreen` | Status shown in Account |
| Payment pending / rejected | activation payment state | Account page banners | One banner at a time |
| Expired | activation expiry | Account page banner + sign-out | |
| Update required | `AppUpdateGate` | `_UpdateScreen` | Wraps every state above |
| Error | controller error | `NaraInlineNotice` | Only when the controller has a retry |

The controller exposes only `checking`, `inactive`, `awaitingCode` and
`active`; trial/subscription/payment/expired are derived inside the Account
page from the activation snapshot, and the forced update is a wrapper. The
brief's ten-state table is therefore implemented as four gate screens plus
the Account states and the update wrapper.

## Register flow

1. Step 1 (`stepRegister`): email + password, live minimum-length check,
   Create account / Sign in segmented control, Google sign-in, forgot
   password link.
2. Step 2 (`stepCode`): six-digit code field (`oneTimeCode` autofill), helper
   line explaining where the code comes from; the controller receives the same
   six-character string as before.
3. Success → `ActivationStage.active` → `MainShell`. The update gate can block
   any step.

## Password reset flow (current, UI only)

`Forgot password` opens a bottom sheet, the user types a new password, and the
request is sent with the same body as before (`requestPasswordReset`). The
admin approves it. The sheet disposes the controller on close.

## Security rules

- Passwords, codes, tokens and full emails are never logged, printed or shown.
- Account email is masked (`a***@domain`) and the user id shows six characters.
- Errors show a localized message; raw exception text is debug-only.
- The Gemini key helper text says "stored on this device", not "encrypted",
  until the security phase moves it to Keystore.

## Open questions

1. Password reset: send a reset link by email, or have the admin set a
   temporary password? Today the new password travels with the request.
2. Should Google sign-in stay on step 1 only?
3. Does the 6-digit code need a resend action, and who issues it?
