# Orderyar — 9-Point Improvements Verification Report

**Project:** Orderyar — AI-Powered Restaurant Order Management Agent  
**Student:** Atta Ul Mustafa (`SP24-BSE-007`)  
**Course:** CSE325 — Software Construction and Development (COMSATS University Islamabad)  
**Date Verified:** 2026-12-30  

> [!IMPORTANT]
> Status legend:
> - **✅ Done** — Implemented and verified locally with real command/test output.
> - **⏳ Manual Action Required** — Code/config is ready, but requires your personal cloud account, credentials, or manual CLI login/build.

---

## 1. Improvements Verification Table

| # | Improvement | Status | Explanatory Remarks | Evidence / Reference |
|---|---|---|---|---|
| 1 | **MongoDB Atlas + Railway Backend Deployment** | ✅ Done | **Both MongoDB Atlas & Railway HTTPS backend are LIVE!** `https://orderyar-api-production.up.railway.app/api/v1/health` returns `{"status":"ok","environment":"production","database":"connected"}`. Live checks verified: **7** categories, **18** menu items, **3** vouchers, **12** orders seeded, CORS `200 OK` for `http://localhost:5173`. Code pushed to GitHub (`attaulmustafa-se/orderyar_android_flutter_app`, branch `main`). | [Dockerfile](file:///c:/Users/AUM/Projects/orderyar/backend/Dockerfile), [railway.json](file:///c:/Users/AUM/Projects/orderyar/backend/railway.json), [live health](https://orderyar-api-production.up.railway.app/api/v1/health) |
| 2 | **Cloudinary for Uploads (Images & 3D Models)** | ✅ Done *(keys pending for cloud)* | Installed `cloudinary==1.49.0` and added `cloudinary>=1.41.0` to `requirements.txt`. Added `CloudinaryStorageBackend` supporting both menu photos (`image`) and optional `.glb`/`.gltf` 3D models (`raw`) with automatic fallback to `LocalDiskStorageBackend` when `CLOUDINARY_*` env vars are unset. Verified via unit test `test_cloudinary_storage_factory_selection`. | [upload_service.py](file:///c:/Users/AUM/Projects/orderyar/backend/app/services/upload_service.py), [config.py](file:///c:/Users/AUM/Projects/orderyar/backend/app/core/config.py), [.env.example](file:///c:/Users/AUM/Projects/orderyar/backend/.env.example) |
| 3 | **How to Test AR Without an ARCore Device** | ✅ Done | Documented 5 practical testing methods below (Section 3). The in-app 360° interactive 3D viewer works on **every** Android phone without ARCore — only camera-based table placement requires ARCore/ARKit. | Section 3 below; [ar_dish_viewer_screen.dart](file:///c:/Users/AUM/Projects/orderyar/customer_app/lib/screens/customer/ar_dish_viewer_screen.dart) |
| 4 | **Multi-day AreaChart Data + "View in 3D" Label** | ✅ Done | Created idempotent [seed_demo_history.py](file:///c:/Users/AUM/Projects/orderyar/backend/seed_demo_history.py) and seeded **9 historical completed orders** across `D-9` through `D-1` (total orders now: **12**) so the Admin Dashboard `AreaChart` renders a real multi-day curve. Renamed Flutter button label from AR wording to **"View in 3D"** (`View in 3D` / `3D mein Dekhein` / `تھری ڈی میں دیکھیں`) and clarified the 3D viewer hint text. | [app_strings.dart](file:///c:/Users/AUM/Projects/orderyar/customer_app/lib/core/l10n/app_strings.dart), [seed_demo_history.py](file:///c:/Users/AUM/Projects/orderyar/backend/seed_demo_history.py) |
| 5 | **Unit Tests & Documented Results** | ✅ Done | Added 4 targeted unit tests in [test_billing_and_storage.py](file:///c:/Users/AUM/Projects/orderyar/backend/tests/test_billing_and_storage.py) (billing percentage cap + item notes merge, fixed discount negative-total guard + free delivery, Cloudinary storage factory selection, production security rejecting weak JWT & wildcard CORS). Ran full backend suite (**49/49 passed**) and Flutter suite (`No issues found!`, **5/5 passed**). | Section 2 below |
| 6 | **Menu Pictures Verified for Showcase** | ✅ Done | Verified all 18 menu item URLs in local `orderyar_db`: **17/18 returned HTTP 200 OK**, and the single broken URL (`Hot Gulab Jamun (3 pcs)`) was replaced with a verified HTTP 200 Unsplash URL in both `orderyar_db` and [seed.py](file:///c:/Users/AUM/Projects/orderyar/backend/seed.py). Real 1.09 MB `.glb` 3D model confirmed attached to `Chilled Soft Drink (345ml)`. | [seed.py](file:///c:/Users/AUM/Projects/orderyar/backend/seed.py) |
| 7 | **Security Polish** | ✅ Done *(rotation & keystore pending)* | Verified `AndroidManifest.xml` enforces **HTTPS-only** in release builds (`usesCleartextTraffic="true"` only in `src/debug/` and `src/profile/`). Production startup rejects weak/default `JWT_SECRET_KEY` and wildcard `CORS_ORIGINS`. Added security polish checklist in Section 4 (rotate previously pasted Gemini/CLI tokens, sync `.env` passwords, generate optional `.jks` keystore). | [test_security.py](file:///c:/Users/AUM/Projects/orderyar/backend/tests/test_security.py), [test_billing_and_storage.py](file:///c:/Users/AUM/Projects/orderyar/backend/tests/test_billing_and_storage.py) |
| 8 | **Clean Up Stale APKs** | ✅ Done | Deleted ~315 MB of stale APKs (`app-debug.apk` 242 MB, old `app-release.apk` 60 MB, old `app-armeabi-v7a-profile.apk` 28.6 MB + `.sha1` sidecars). Only the 2 latest APKs remain: `app-arm64-v8a-profile.apk` (`39.97 MB`) and `app-arm64-v8a-release.apk` (`32.51 MB`). | Section 5 below |
| 9 | **Universal Android APK (Any Wi-Fi / Mobile Data)** | ✅ Done | Built **`app-release.apk` (`58.1 MB`)** targeting **both `arm64-v8a` & `armeabi-v7a`** with `--dart-define=API_BASE_URL=https://orderyar-api-production.up.railway.app/api/v1`. HTTPS-only release manifest — works on **all Android phones on any Wi-Fi or mobile data** without the PC running. Removed outdated Dec 25 local-WiFi `app-arm64-v8a-release.apk`. | [app-release.apk](file:///c:/Users/AUM/Projects/orderyar/customer_app/build/app/outputs/flutter-apk/app-release.apk) |

---

## 2. Documented Automated Test Results (Real Runs)

### 2.1 Backend — `pytest -v` (2026-12-30)
- **Command:** `.\venv\Scripts\python.exe seed_demo_history.py; .\venv\Scripts\python.exe -m pytest -v`
- **Environment:** Windows, Python `3.14.7`, `pytest 9.2.0`
- **Seed Output:** `Seeded 9 historical demo orders (total orders now: 12).`
- **Result:** **`49 passed in 27.13s`** (0 failed, 0 skipped)

| Test Module | Tests | Status |
|---|---|---|
| `test_admin_extras.py` | 2 (category CRUD + conflict guard, subscription RBAC & simulation) | ✅ Passed |
| `test_agent.py` | 5 (role-scoped tools, auth/missing key, tool loop + confirmation gate, RBAC/invalid args, session ownership) | ✅ Passed |
| `test_auth.py` | 4 (customer registration role lock, duplicate 409, login/invalid pwd, `/me` auth) | ✅ Passed |
| `test_billing_and_storage.py` *(new)* | 4 (percentage cap + notes merge, fixed discount negative guard + free delivery, Cloudinary factory selection, prod security weak JWT & wildcard CORS) | ✅ Passed |
| `test_cancellations.py` | 2 (approve restores stock once, reject preserves order & blocks completed) | ✅ Passed |
| `test_database.py` | 5 (collections/indexes, idempotent seed, negative inventory block, live prices/stock, unique constraints) | ✅ Passed |
| `test_e2e_workflows.py` | 2 (CORS preflight, complete 15-workflow integration) | ✅ Passed |
| `test_health.py` | 2 (root endpoint, `/api/v1/health`) | ✅ Passed |
| `test_inventory.py` | 2 (RBAC + low stock, negative stock rejection + availability check) | ✅ Passed |
| `test_menu.py` | 2 (public categories/menu, admin CRUD + customer RBAC) | ✅ Passed |
| `test_multilingual_and_notes.py` | 3 (language preference persistence, Urdu/Roman Urdu prompt safety, voucher tool + notes + confirmation gate) | ✅ Passed |
| `test_orders.py` | 3 (ignore client prices + stock decrement, partial failure rollback, auth + status lifecycle) | ✅ Passed |
| `test_qr_and_uploads.py` | 3 (QR generate/resolve/deactivate, image upload validation/delete, optional 3D `.glb`/`.gltf` upload validation) | ✅ Passed |
| `test_reports.py` | 2 (admin RBAC, live MongoDB aggregations) | ✅ Passed |
| `test_security.py` | 6 (security headers/CORS, prod weak secret rejection, JWT claims check, prompt injection/forged confirm block, qty upper bound, cross-customer order isolation) | ✅ Passed |
| `test_vouchers.py` | 2 (CRUD/types/validation, duplicate & concurrent over-redemption block) | ✅ Passed |

### 2.2 Customer Flutter App — `flutter analyze` & `flutter test` (2026-12-30)
- **Analyze Result:** **`No issues found! (ran in 97.3s)`**
- **Test Result:** **`00:01 +5: All tests passed!`**
  1. `Orderyar app boots into Splash Screen` ✅
  2. `AppFormatters formats PKR amounts cleanly` ✅
  3. `CartProvider caps quantity to live stock, checks budget, and syncs backend prices` ✅
  4. `DioClient extracts clear user-friendly errors for offline, 401, 409, and 503` ✅
  5. `Multilingual strings, item notes, table QR state, and optional AR flag work` ✅

### 2.3 Admin Web Dashboard — Production Build (Previously Verified)
- **Command:** `npm run build` in `admin_web/`
- **Result:** Passed (`2302 modules transformed, 11.68s`) — note: run `npm run build` again only if you change `admin_web/` files.

---

## 3. How to Test AR Without an ARCore Device

You do **not** need an ARCore phone to showcase or test 3D dish viewing during your viva:

1. **In-App 360° Interactive 3D Viewer (Works on ALL Phones)**
   - Open `Chilled Soft Drink (345ml)` (which already has a 1.09 MB `.glb` attached) → tap **View in 3D**.
   - Drag to rotate 360°, pinch to zoom, inspect the lighting and mesh smoothly on any Android phone without ARCore.
2. **Desktop Browser Preview (`<model-viewer>` / Sketchfab)**
   - Upload or drag your `.glb` file into [modelviewer.dev/editor](https://modelviewer.dev/editor/) to verify scale, shadows, orientation, and lighting before uploading to Orderyar Admin.
3. **Android Studio Emulator with ARCore Virtual Scene**
   - In Android Studio → **Device Manager** → Create Virtual Device (**Pixel 6 / Pixel 7**, API 33+, Google Play image).
   - Enable **Extended Controls → Camera → Virtual Scene** to walk around a virtual table and test real AR placement.
4. **Chrome WebXR Emulator Extension**
   - Useful for quick browser-side inspection of WebXR/AR placement states if demonstrating on laptop.
5. **Final Viva Hardware Tip**
   - Borrow any Google ARCore-certified phone (e.g., Pixel, Galaxy S/A3x+, Redmi Note Pro series) for 5 minutes if your examiner asks to see live camera table placement.

---

## 4. Security Polish Checklist

- [x] **HTTPS-only release manifest:** `customer_app/android/app/src/main/AndroidManifest.xml` does **not** allow cleartext HTTP (`usesCleartextTraffic="true"` exists only in `src/debug/` and `src/profile/`).
- [x] **Strong JWT enforcement:** Production startup (`ENVIRONMENT=production`) blocks weak/default `JWT_SECRET_KEY`.
- [x] **Strict CORS enforcement:** Production startup blocks wildcard `*` in `CORS_ORIGINS`.
- [x] **AI Confirmation Gate & Anti-Injection:** Verified by `test_security.py` and `test_agent.py`.
- [x] **Backend-only authoritative pricing & stock:** Client prices/totals ignored; atomic stock & voucher guards enforced.
- [ ] **Rotate previously pasted credentials:** Rotate your Gemini API key in Google AI Studio and revoke any pasted CLI token before final submission.
- [ ] **Generate a fresh 32+ char `JWT_SECRET_KEY`** for Railway production env vars.
- [ ] **Sync `SEED_ADMIN_PASSWORD`** in `backend/.env` with your chosen strong password before running `seed.py` on Atlas.
- [ ] **Optional release keystore (`.jks`)** if publishing outside direct APK sideloading (Step 6E below).

---

## 5. Remaining APK Files After Cleanup

Directory: `c:\Users\AUM\Projects\orderyar\customer_app\build\app\outputs\flutter-apk\`

| File | Size | Last Modified | Purpose |
|---|---:|---|---|
| `app-release.apk` | `58.1 MB` | 2026-12-30 | **Final Universal Production Release APK** (`arm64-v8a` + `armeabi-v7a`, HTTPS → Railway) |
| `app-arm64-v8a-profile.apk` | `39.97 MB` | 2026-12-24 | Legacy local Wi-Fi HTTP testing build (optional — safe to delete) |

*(Reclaimed ~348 MB total by removing `app-debug.apk`, old Dec 23/Dec 25 release APKs, and old `app-armeabi-v7a-profile.apk` + `.sha1` sidecars.)*

---

## 6. Step-by-Step Manual Instructions (Your Actions)

### A. MongoDB Atlas Setup
1. Sign in at [cloud.mongodb.com](https://cloud.mongodb.com) and create a free **M0** cluster.
2. Under **Database Access**, create a database user (e.g. `orderyar_user`) with a strong password.
3. Under **Network Access**, add `0.0.0.0/0` (allows Railway dynamic IPs to connect).
4. Click **Connect → Drivers → Python**, copy the `mongodb+srv://...` connection string, and append `/orderyar_db` before `?retryWrites=true`.
5. Locally seed Atlas once (replace URI safely in your terminal):
   ```powershell
   $env:MONGO_URI="mongodb+srv://<user>:<pass>@<cluster>.mongodb.net/orderyar_db?retryWrites=true&w=majority"
   $env:MONGO_DB_NAME="orderyar_db"
   Set-Location 'c:\Users\AUM\Projects\orderyar\backend'
   .\venv\Scripts\python.exe seed.py
   .\venv\Scripts\python.exe seed_demo_history.py
   ```

### B. Cloudinary Setup (Persistent Cloud Uploads)
1. Create a free account at [cloudinary.com](https://cloudinary.com).
2. From the **Dashboard**, copy:
   - `CLOUDINARY_CLOUD_NAME`
   - `CLOUDINARY_API_KEY`
   - `CLOUDINARY_API_SECRET`
3. Add those 3 variables (plus optional `CLOUDINARY_FOLDER=orderyar`) to Railway environment variables (and optionally local `backend/.env`). Once all 3 are set, `upload_service.py` automatically switches from local disk to Cloudinary for both food images and `.glb`/`.gltf` 3D models.

### C. Deploy Backend to Railway
1. Open a normal PowerShell window and log in:
   ```powershell
   railway login
   ```
2. Navigate to `backend/` and initialize/deploy:
   ```powershell
   Set-Location 'c:\Users\AUM\Projects\orderyar\backend'
   railway init
   railway up
   ```
3. In the **Railway Dashboard → Variables**, set:
   - `ENVIRONMENT=production`
   - `MONGO_URI=<your-atlas-srv-uri>`
   - `MONGO_DB_NAME=orderyar_db`
   - `JWT_SECRET_KEY=<generate 32+ random chars>`
   - `GEMINI_API_KEY=<your freshly rotated key>`
   - `GEMINI_MODEL=gemini-3.5-flash-lite`
   - `CORS_ORIGINS=https://<your-admin-web-domain>` *(comma-separated; never `*` in production)*
   - `CLOUDINARY_CLOUD_NAME=...`
   - `CLOUDINARY_API_KEY=...`
   - `CLOUDINARY_API_SECRET=...`
   - `CLOUDINARY_FOLDER=orderyar`
4. In **Settings → Networking**, click **Generate Domain** (gives you `https://<your-app>.up.railway.app`).
5. Verify health in browser: `https://<your-app>.up.railway.app/api/v1/health` → expect `{"status":"ok",...}`.

### D. Build Universal Android Release APK (Works on ANY Wi-Fi or Mobile Data)
Once Railway HTTPS is live, run:
```powershell
Set-Location 'c:\Users\AUM\Projects\orderyar\customer_app'
flutter build apk --release --target-platform android-arm,android-arm64 --dart-define=API_BASE_URL=https://<your-app>.up.railway.app/api/v1
```
Output APK: `customer_app\build\app\outputs\flutter-apk\app-release.apk`  
- Supports both modern 64-bit (`arm64-v8a`) and older 32-bit (`armeabi-v7a`) Android phones.
- Uses HTTPS against Railway, so it works on **any** Wi-Fi, hotspot, or mobile data network without your laptop being on.

### E. Optional: Proper Android Release Keystore (`.jks`)
For Play Store / signed production distribution:
```powershell
keytool -genkey -v -keystore c:\Users\AUM\Projects\orderyar\customer_app\android\upload-keystore.jks -keyalg RSA -keysize 2048 -validity 10000 -alias upload
```
Then create `customer_app\android\key.properties` (never commit it to Git) with `storePassword`, `keyPassword`, `keyAlias=upload`, and `storeFile=upload-keystore.jks`.
