# Orderyar — Development Log

## Final Release-Readiness & External Integration Phase

**Date:** 2026-12-23  
**Architecture:** `customer_app/` (Flutter + Dart) + `admin_web/` (React + Vite) + `backend/` (FastAPI + PyMongo + Gemini)

### Verification Matrix (Strict Distinction)

| Capability | Verification Tier | Evidence / Notes |
|---|---|---|
| Backend unit/API/DB/RBAC/security tests (35 tests) | **Locally tested** | `pytest -q` → `35 passed` against isolated temp MongoDB DBs |
| AI tool loop, budget check, alternatives, confirmation gate, duplicate lock | **Locally tested** | Verified via real MongoDB + scripted `google-genai` client substitute |
| Admin Web production build (`admin_web/dist`) | **Locally tested** | `vite build` → clean (`2299` modules) |
| Flutter static analysis, unit/widget tests, debug & release APKs | **Locally tested** | `flutter analyze` (0 issues), `flutter test` (4/4), `app-debug.apk` & `app-release.apk` (57.2 MB) built cleanly |
| FastAPI ↔ Local MongoDB (`orderyar_db`) | **Live API tested** | Live `uvicorn` checks: health, register/login/me, menu/search, `/inventory/check`, order create/status, reports, subscription, settings |
| Admin Web production build (`http://localhost:5173`) ↔ Live FastAPI | **Live API tested** | **Real browser QA passed all 10 pages** (protected route redirect, 401 error message, KPIs, charts, menu CRUD + delete dialog, inventory filters, order source filter & details, reports, subscription modal cancel, settings/health). Temporary `Browser QA Roll` cleaned up. |
| **Google Gemini Cloud API** (`GEMINI_API_KEY`) | **Real external integration tested — PASS** | Switched from deprecated `gemini-2.5-flash` to **`gemini-3.5-flash-lite`**. Verified live connectivity (`READY`), real multi-step tool calling (`get_menu` → `check_stock` → `calculate_bill`), exact `Rs. 1,430` over-budget calculation & grounded alternatives, out-of-stock *Mutton Karahi* substitution (*Chicken Karahi* / *Chicken Makhni Handi*), prompt-injection refusal, and confirmation gate (`Orders before: 3 | Orders after: 3`). |
| **MongoDB Atlas Cloud URI** | **Not yet tested** | `backend/.env` currently points to local MongoDB (`mongo_mode: local`). Switch `MONGO_URI` to Atlas SRV URI to test cloud connectivity. |
| **Android Emulator / Physical Device Run** | **Not yet tested** | No Android AVD image or USB device is connected on this host (`flutter emulators` reported none). |
| **Play Store Signed Release Keystore** | **Not yet tested** | `android/key.properties` config & example added; real `.jks` keystore must be generated locally before public release. |

### Release Security Hardening Completed (Task 5)
- Removed `android:usesCleartextTraffic="true"` from `customer_app/android/app/src/main/AndroidManifest.xml` (**production release enforces HTTPS-only**).
- Moved `android:usesCleartextTraffic="true"` strictly into `customer_app/android/app/src/debug/AndroidManifest.xml` so local emulator development (`http://10.0.2.2:8000`) continues working.
- Updated `customer_app/android/app/build.gradle.kts` to load signing credentials from gitignored `android/key.properties` (with safe fallback to debug signing only when absent).
- Added `customer_app/android/key.properties.example` documenting `keytool` generation.
- Updated root & `customer_app/.gitignore` to ignore `key.properties`, `*.jks`, and `*.keystore`.
- Verified `flutter build apk --release` → `build/app/outputs/flutter-apk/app-release.apk` (`57.2MB`).

### Minor UI Observations from Browser QA
- On `/`, the transient `"Welcome back, Restaurant!"` toast briefly overlaps the top-right controls until auto-dismissed. (**FIXED 2026-12-24:** moved toast stack to `bottom-5 right-5`.)
- When all orders share a single calendar day (`22 Dec 2026`), the `Sales Revenue` `AreaChart` renders the point/axis cleanly without a multi-day connecting line path.
- On `/inventory` at narrow widths (~649px), status badges wrap and the `Save` column scrolls horizontally.

---

## Feature Expansion & UI/UX Enhancement Phase (2026-12-24)

Added across `backend/`, `admin_web/`, and `customer_app/` without breaking existing contracts:

1. **Multilingual Support (`en`, `ur` RTL, `roman_ur` LTR):** `AppStrings`, `LocaleProvider`, `PATCH /users/me/language`, `flutter_localizations`, segmented switcher in Flutter Profile, and multilingual Gemini system prompt.
2. **Voice-to-Text Ordering (Flutter):** Microphone button inside `AssistantScreen` via `speech_to_text` with `RECORD_AUDIO` permission, pulse animation, Urdu/English locale fallback, and **editable transcription** (never auto-sends or auto-orders).
3. **Admin-Controlled Order Cancellation:** `cancellation_service.py` + `cancellation_requests` collection (unique pending partial index), customer request dialog on Flutter `OrdersScreen`, Admin `/cancellations` approval/rejection UI, atomic `stock_restored` guard ensuring **exactly-once** inventory restoration even under concurrent admin clicks.
4. **Custom Item-Level & Order-Level Notes:** Preserved through `FoodDetailScreen`, `CartProvider`, `CartScreen`, `CheckoutScreen`, AI `calculate_bill` drafts, MongoDB `orders`, and Admin `OrderDetailPage`.
5. **Secure QR Table Ordering:** Opaque `oyqr_*` tokens (no ObjectIds/JWTs), Admin `/qr` page (generate, PNG download, print, deactivate, scan count), Flutter `QrScannerScreen` (`mobile_scanner`) with mandatory table confirmation dialog, plus `dine_in`/`takeaway`/`delivery` order types.
6. **Voucher & Discount Management:** Deterministic `billing_service.py`, `voucher_service.py` (`percentage`, `fixed_pkr`, `free_delivery`), atomic `used_count` reservation, negative-total prevention, Admin `/vouchers` CRUD, Flutter home voucher strip + cart/checkout apply/remove, and Gemini `get_available_vouchers()` tool.
7. **Local Menu Image Uploads:** Clean `ImageStorageBackend` abstraction (`LocalDiskStorageBackend`), JPG/JPEG/PNG/WebP MIME + extension + Pillow magic-byte validation (5 MB cap), static `/uploads/menu/`, Admin drag-and-drop uploader, Flutter `DishImage` (`cached_network_image`) resolving LAN host URLs automatically.
8. **Optional 3D / AR Dish View (Restaurant Discretion):** Per-dish `ar_enabled` + `model_3d_url` fields, secure `.glb`/`.gltf` upload endpoint (15 MB cap, GLB magic-byte check), Admin optional 3D/AR section in `MenuItemFormPage`, Flutter `ArDishViewerScreen` (`model_viewer_plus`) with `3D` badge and button shown strictly when enabled by the restaurant.
9. **UI/UX Enhancements:** Grouped SaaS sidebar in `AdminLayout.jsx` (10 pages including Cancellation Requests, Vouchers, QR Management), bottom-right toast stack, `Cancelled` badge styling across Admin & Flutter, redesigned Flutter Home with vouchers/QR/AI Voice CTA.

### Latest Verification Results (2026-12-24)
- **Backend `pytest -q`:** **`45 passed in 27.39s`** (includes concurrent cancellation & voucher race tests, QR, image/GLB uploads, multilingual prompts, notes, vouchers tool, and confirmation gate).
- **Admin Web `npm run build`:** **`✓ 2302 modules transformed`, built in `11.68s`** (0 errors).
- **Local MongoDB `seed.py`:** Seeded cleanly (`vouchers: 3`, `qr_codes: 5`, existing collections preserved).
- **Requires physical device / external setup:** Camera QR scanning, on-device Urdu speech recognition pack, ARCore/ARKit 3D placement, MongoDB Atlas URI, and production HTTPS deployment.
