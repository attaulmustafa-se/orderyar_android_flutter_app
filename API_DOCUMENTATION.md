# Orderyar — REST API Documentation

Base URL (local dev): `http://localhost:8000/api/v1`  
Android Emulator URL: `http://10.0.2.2:8000/api/v1`  
Interactive Swagger UI: `http://localhost:8000/docs`

**Authentication:** Bearer JWT (`Authorization: Bearer <token>`) issued by `/auth/login` or `/auth/register`.  
**Roles:** `customer` (default on registration) and `admin`.

---

## 1. Health & Root

| Method | Path | Access | Description |
|---|---|---|---|
| `GET` | `/` | Public | Service metadata, version, docs & health URLs |
| `GET` | `/api/v1/health` | Public | Live API status & MongoDB connectivity (`connected` / `unreachable`) |

## 2. Authentication (`/api/v1/auth`)

| Method | Path | Access | Description |
|---|---|---|---|
| `POST` | `/auth/register` | Public | Registers a customer (`role` always forced to `customer`); returns `{access_token, token_type, user}` |
| `POST` | `/auth/login` | Public | Verifies bcrypt password hash; returns JWT + user profile |
| `GET` | `/auth/me` | Auth | Returns the authenticated user's public profile |

## 3. Categories (`/api/v1/categories`)

| Method | Path | Access | Description |
|---|---|---|---|
| `GET` | `/categories` | Public | Lists categories ordered by `display_order` (`?active_only=true`) |
| `POST` | `/categories` | Admin | Creates a menu category |
| `PATCH` | `/categories/{category_id}` | Admin | Updates category name, description, order, or active flag |
| `DELETE` | `/categories/{category_id}` | Admin | Deletes an empty category (`409` if menu items reference it) |

## 4. Menu Management (`/api/v1/menu`)

| Method | Path | Access | Description |
|---|---|---|---|
| `GET` | `/menu` | Public | Lists menu items joined with category name & live stock. Filters: `category_id`, `search`, `available_only`, `max_price` |
| `GET` | `/menu/{item_id}` | Public | Returns a single menu item with live price & stock |
| `POST` | `/menu` | Admin | Creates a menu item and initializes its linked `inventory` document |
| `PATCH` | `/menu/{item_id}` | Admin | Partial update (name, description, category, price, image, tags, prep time) |
| `PATCH` | `/menu/{item_id}/availability` | Admin | Toggles availability (omit body to flip, or pass `{"is_available": bool}`) |
| `DELETE` | `/menu/{item_id}` | Admin | Deletes a menu item and its linked `inventory` document |

## 5. Inventory (`/api/v1/inventory`)

| Method | Path | Access | Description |
|---|---|---|---|
| `GET` | `/inventory` | Admin | Returns live stock records (`?low_stock_only=true`) |
| `PATCH` | `/inventory/{menu_item_id}` | Admin | Sets non-negative `stock_quantity` & optional `low_stock_threshold` / `unit` |
| `GET` | `/inventory/check/{menu_item_id}` | Public | Live availability & price check for a single item (`?quantity=1`) |
| `POST` | `/inventory/check` | Public | Batch live availability & price check (`{items: [{menu_item_id, quantity}]}`) |

## 6. Orders (`/api/v1/orders`)

Order lifecycle: **`Pending → Preparing → Ready → Completed`**.  
Client-supplied prices/totals are **ignored**; totals are always calculated from live MongoDB `menu_items`.

| Method | Path | Access | Description |
|---|---|---|---|
| `POST` | `/orders` | Auth | Creates order with atomic stock decrement & rollback on partial failure |
| `GET` | `/orders/my` | Auth | Lists the current customer's orders (`?limit=50`) |
| `GET` | `/orders/{order_ref}` | Owner / Admin | Fetches order by MongoDB ID or `order_number` (`403` for other customers) |
| `GET` | `/orders` | Admin | Lists all restaurant orders (`?status=Pending&limit=100`) |
| `PATCH` | `/orders/{order_id}/status` | Admin | Advances status strictly along valid transitions (`409` on invalid jumps) |

## 7. Sales Reports (`/api/v1/reports` — Admin Only)

| Method | Path | Description |
|---|---|---|
| `GET` | `/reports/daily-sales?days=7` | MongoDB aggregation of daily order count & revenue |
| `GET` | `/reports/monthly-sales?months=6` | MongoDB aggregation of monthly order count & revenue |
| `GET` | `/reports/total-orders` | Total revenue, total orders, AOV, and status breakdown |
| `GET` | `/reports/best-selling-items?limit=5` | Top dishes by quantity sold & revenue |

## 8. AI Ordering Agent (`/api/v1/agent` — Auth Required)

| Method | Path | Access | Description |
|---|---|---|---|
| `POST` | `/agent/chat` | Auth | Runs one bounded Gemini tool-calling turn (`{message, session_id}`); returns `{session_id, reply, draft, tools_used, awaiting_confirmation}` |
| `POST` | `/agent/confirm-draft` | Owner | **Explicit confirmation gate:** atomically locks `draft_id`, re-validates live stock & prices, creates order (`source: "ai_agent"`), prevents duplicates (`409`) |
| `GET` | `/agent/sessions/{session_id}` | Owner | Restores persisted conversation history & active draft |
| `DELETE` | `/agent/sessions/{session_id}/draft` | Owner | Discards a pending order draft |

### Structured Gemini Backend Tools (`app/agent/tools.py`)
1. `get_menu(search?, category?, available_only?, max_price?)` — Customer & Admin
2. `check_stock(item_id, quantity)` — Customer & Admin
3. `calculate_bill(items, budget?)` — Customer & Admin (saves `active_draft` + grounded alternatives)
4. `create_order(items, customer_id?)` — **Confirmation-gated** (blocked autonomously in chat)
5. `get_order_status(order_id)` — Owner & Admin
6. `get_sales_report(period, limit_or_window?)` — **Admin only**
7. `update_order_status(order_id, status)` — **Admin only**

## 9. Settings & Simulated SaaS Subscription (`/api/v1/settings` — Admin Only)

| Method | Path | Description |
|---|---|---|
| `GET` | `/settings/plans` | Lists illustrative plans (`Basic` Rs. 1,499, `Standard` Rs. 2,999, `Premium` Rs. 5,999) |
| `GET` | `/settings/subscription` | Returns current simulated subscription record |
| `PATCH` | `/settings/subscription` | Simulates activating or starting a 14-day trial |
| `GET` | `/settings/restaurant` | Returns restaurant settings & currency/tax defaults |
| `PATCH` | `/settings/restaurant` | Updates restaurant display name in MongoDB |

## 10. Multilingual Preferences, Cancellations, Vouchers, QR & Uploads (Expanded)

| Method | Path | Access | Description |
|---|---|---|---|
| `PATCH` | `/users/me/language` | Auth | Persists `en`, `ur` (RTL), or `roman_ur` preference |
| `POST` | `/orders/{order_number}/cancellation-request` | Owner / Admin | Submits customer cancellation request (never cancels immediately) |
| `GET` | `/orders/my/cancellations` | Auth | Lists signed-in customer's cancellation requests |
| `GET` | `/admin/cancellations` | Admin | Lists all cancellation requests (`?status=Pending Approval`) |
| `PATCH` | `/admin/cancellations/{request_id}/approve` | Admin | Atomically approves cancellation, marks order `Cancelled`, restores stock **exactly once** |
| `PATCH` | `/admin/cancellations/{request_id}/reject` | Admin | Rejects request while preserving original order status |
| `GET` | `/vouchers/available` | Public | Lists active, non-expired vouchers within limits |
| `POST` | `/vouchers/validate` | Auth | Deterministic bill & discount breakdown via `billing_service.py` |
| `POST` / `GET` | `/admin/vouchers` | Admin | Create or list all vouchers (`percentage`, `fixed_pkr`, `free_delivery`) |
| `PATCH` / `DELETE` | `/admin/vouchers/{voucher_id}` | Admin | Edit/toggle or delete unused vouchers (`409` if already redeemed) |
| `POST` / `GET` | `/admin/qr/generate`, `/admin/qr` | Admin | Generate opaque restaurant or table QR codes (zero sensitive IDs/JWTs) |
| `GET` | `/qr/{token}/image` | Public | Serves printable PNG QR image |
| `PATCH` | `/admin/qr/{qr_id}/deactivate` | Admin | Deactivates a QR code |
| `POST` | `/qr/resolve` | Public | Validates scanned QR token and returns restaurant/table details |
| `POST` / `DELETE` | `/admin/uploads/menu-image` | Admin | Secure JPG/JPEG/PNG/WebP upload (max 5 MB, magic-byte verified) served under `/uploads/menu/` |
| `POST` / `DELETE` | `/admin/uploads/menu-model` | Admin | Optional `.glb`/`.gltf` 3D dish model upload (max 15 MB) for AR view served under `/uploads/models/` |

**Gemini Agent Tool Addition:** `get_available_vouchers()` (8 tools total). `calculate_bill()` now accepts `items[].notes`, `order_notes`, `voucher_code`, `order_type`, and `table_number`.

## Standard HTTP Error Codes
- `400` — Domain validation error (`ObjectId`, expired voucher, deactivated QR, invalid file bytes, malformed request)
- `401` — Missing, invalid, or expired JWT
- `403` — Insufficient role or cross-customer order/session access
- `404` — Resource not found
- `409` — Duplicate record, unavailable item, insufficient stock (includes `requested` & `available`), duplicate draft confirmation, concurrent voucher/cancellation conflict, or invalid status transition
- `422` — Pydantic schema validation error (e.g., negative stock, quantity > 100)
- `503` — Gemini API unavailable or `GEMINI_API_KEY` not configured

---

## Verification Status
- **Locally tested:** `45/45 pytest` passing against isolated temp MongoDB (including concurrent cancellation & voucher race tests, QR, image/GLB uploads, multilingual prompts, notes, and confirmation gate).
- **Live API tested:** Health, Auth, Categories, Menu, Inventory, Orders, Reports, Subscription, Restaurant Settings, and live Gemini tool calling (`gemini-3.5-flash-lite`) verified.
- **Not yet tested on this host:** Physical Android camera QR scan, live device microphone Urdu speech recognition pack, ARCore/ARKit 3D placement on a real phone, and MongoDB Atlas cloud URI.
