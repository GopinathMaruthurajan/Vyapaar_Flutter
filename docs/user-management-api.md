# User Management APIs – proposed contract

Status: **proposed by the app team, not yet agreed with the backend.** Based on the User Management BRD, Phase 1 (v1.3.0).

All paths are under the app's existing `BASE_URL` and use the logged-in user's `Authorization: Bearer` token. Responses keep the existing `{status, message, data}` envelope.

## User APIs (Owner only)

A Manager calling any of these must get HTTP 403.

| Method and path | Request body | `data` in the response |
|---|---|---|
| `GET auth/merchant-users` | – | `{limit, users: [User]}`, deleted users excluded |
| `POST auth/merchant-users` | `{name, mobileNo, accessType, tidList, vpaList}` | `User` |
| `PUT auth/merchant-users/{id}` | `{name, accessType, tidList, vpaList}` | `User` |
| `POST auth/merchant-users/{id}/deactivate` | – | `User` |
| `POST auth/merchant-users/{id}/activate` | – | `User` |
| `DELETE auth/merchant-users/{id}` | – | `User` (soft delete) |

`User`:

```json
{
  "id": "17",
  "name": "Ravi Kumar",
  "mobileNo": "9876543210",
  "role": "MANAGER",
  "accessType": "SELECTED",
  "tidList": ["BEQ08544", "BEQ08545"],
  "vpaList": ["shop@bank"],
  "status": "ACTIVE",
  "addedOn": "2026-12-09T11:20:00",
  "addedBy": "Vasanth & Co"
}
```

- `accessType` is `ALL` or `SELECTED`. For `ALL`, both lists are empty and new TIDs / VPAs are included automatically.
- `status` is `ACTIVE` or `INACTIVE`. Both count towards `limit`.

### Errors

Use **HTTP 400** with `{status, code, message}`. The app shows `message` as it is.

| `code` | `message` |
|---|---|
| `OWNER_NUMBER` | This is your registered number. Please use another number |
| `DUPLICATE_USER` | This number is already added as a user |
| `REGISTERED_ELSEWHERE` | This number is already registered with Bijlipay. Please use another number |
| `NO_ACCESS_SELECTED` | Select at least one Terminal ID or VPA |
| `USER_LIMIT_REACHED` | You can add up to 10 users. Delete a user to add a new one |

## Additions to existing APIs

All are optional, so the app works with today's backend.

| API | Addition |
|---|---|
| verify-user | `data.pinSet`: `false` when the user must set a PIN (new, or re-activated). Missing means `true`. The app then sends an OTP with `auth/otp/password-reset/send-otp` and saves the PIN with `auth/update-password`, so both must accept a user without a PIN |
| `auth/signin` | `refresh_token` |
| `auth/user/profile` | `role` (`MANAGER`; missing means Owner), `userName`, `accessType` |
| Ticket list | `raisedBy: {name, role}` |

For a Manager, `auth/user/profile` must return only the assigned `tidList` / `vpaList`, the Manager's own `mobileNo`, the merchant's `merchantName`, and no bank details, email or address.

## Token refresh

`POST auth/refresh` with `{"refresh_token": "..."}` returns `{"access_token": "...", "refresh_token": "..."}`.

- Refuse with HTTP 401, or with the blocked response below.
- The app calls it once when an API returns 401. Without a refresh token, a 401 logs the user out, as today.
- Do not shorten access tokens to 15 minutes until this API is live **and** users have an app version that supports it.

## Blocked users

Every API, including verify-user, signin, refresh and the OTP APIs, returns **HTTP 403**:

```json
{
  "status": "FAILED",
  "code": "USER_BLOCKED",
  "message": "Your access has been removed",
  "data": {"reason": "DELETED", "merchantName": "Vasanth & Co"}
}
```

`reason` is `INACTIVE` or `DELETED`. On deactivate or delete, also send a **data-only** FCM push, with high priority and no `notification` block:

```json
{"type": "USER_BLOCKED", "mobileNo": "9876543210", "reason": "DELETED", "merchantName": "Vasanth & Co"}
```

## Needed before release

1. **Risk APIs need a user-aware token.** `dev/token` gives a merchant-wide token to anyone who sends a merchant ID, so a Manager could read every risk case of the merchant. The app sends an assigned TID, but that is not access control.
2. **Filter every data API by the user's current access**: summary, transactions, chargeslip, downloads, reports, settlements, notifications and tickets.
3. **Leave merchant-level settlements out** of a Manager's settlement lists and notifications. The app cannot tell them apart.
4. End all sessions and revoke refresh tokens on deactivate and delete.
5. DLT approval for the SMS sent when a user is added.
6. Audit who added, changed or deleted each user, and when.
