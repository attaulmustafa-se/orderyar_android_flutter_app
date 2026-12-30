# Orderyar — AI-Powered Restaurant Order Management System

Final Year Project (FYP) — **Three-component architecture**:
1. **`customer_app/`** — Cross-platform Customer Mobile App (**Flutter + Dart**, Material 3, Android/iOS, Provider, Dio, GoRouter, `flutter_secure_storage`, `shared_preferences`)
2. **`admin_web/`** — Restaurant Admin Web Dashboard (**React + Vite**, Tailwind CSS v4, Axios, React Router, Lucide React, Recharts)
3. **`backend/`** — Shared REST API & Gemini Tool-Calling Agent (**Python FastAPI**, PyMongo, MongoDB / MongoDB Atlas, JWT + bcrypt, `google-genai` SDK)

> **Security & Scope:** Gemini API keys and AI orchestration live **exclusively in `backend/`**. Kotlin is reserved for Android-native `MainActivity.kt`. Single restaurant, simulated payments & SaaS subscriptions, no live GPS tracking.

---

## Documentation Links
- [API_DOCUMENTATION.md](API_DOCUMENTATION.md) — Complete reference for all 37 endpoints & 7 AI tools
- [VIVA_DEMO_GUIDE.md](VIVA_DEMO_GUIDE.md) — Scripted FYP defense demonstration scenarios
- [DEVELOPMENT_LOG.md](DEVELOPMENT_LOG.md) — Architecture evolution & release-readiness status

---

## Quick Start

### 1. Shared Backend (`backend/`)
```powershell
cd c:\Users\AUM\Projects\orderyar\backend
Copy-Item .env.example .env       # Set MONGO_URI (local or Atlas), JWT_SECRET_KEY (>=32 chars), GEMINI_API_KEY
.\venv\Scripts\python.exe seed.py
.\venv\Scripts\uvicorn.exe app.main:app --reload --port 8000
```
- Swagger docs: `http://localhost:8000/docs`
- Health check: `http://localhost:8000/api/v1/health`

### 2. Admin Web Dashboard (`admin_web/`)
```powershell
cd c:\Users\AUM\Projects\orderyar\admin_web
npm install
Copy-Item .env.example .env       # VITE_API_BASE_URL=http://localhost:8000/api/v1
npm run dev                       # http://localhost:5173
```

### 3. Customer Mobile App (`customer_app/`)
```powershell
cd c:\Users\AUM\Projects\orderyar\customer_app
flutter pub get

# Android Emulator (auto-targets http://10.0.2.2:8000/api/v1 — never localhost!)
flutter run

# Physical Android Device (replace with your PC's LAN IP or deployed HTTPS backend)
flutter run --dart-define=API_BASE_URL=http://<YOUR_PC_IP>:8000/api/v1

# Build Debug APK (dev HTTP allowed for 10.0.2.2:8000 emulator)
flutter build apk --debug
# Output: customer_app\build\app\outputs\flutter-apk\app-debug.apk

# Build Release APK (HTTPS-only manifest; configure android/key.properties for real signing)
Copy-Item android\key.properties.example android\key.properties
flutter build apk --release --dart-define=API_BASE_URL=https://your-api-host/api/v1
# Output: customer_app\build\app\outputs\flutter-apk\app-release.apk
```

## Verification Status Snapshot
- **Locally tested:** `pytest` (35/35), `flutter analyze` (0 issues), `flutter test` (4/4), `admin_web` Vite build, Android debug & release APK builds.
- **Live API tested:** FastAPI + local MongoDB (`orderyar_db`) across all modules + **real browser QA of all 10 production Admin Web pages**.
- **Not yet tested (external prerequisites):** Live `GEMINI_API_KEY` cloud calls, **MongoDB Atlas** cloud URI, physical Android device / AVD interactive run, and signed production keystore upload. See [DEVELOPMENT_LOG.md](DEVELOPMENT_LOG.md).
