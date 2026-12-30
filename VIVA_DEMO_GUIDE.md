# Orderyar — Viva Demonstration Guide

Run all three tiers before your defense:
1. **Backend:** `cd backend && .\venv\Scripts\uvicorn.exe app.main:app --reload --port 8000` (with valid `GEMINI_API_KEY` in `backend/.env`)
2. **Admin Web:** `cd admin_web && npm run dev` (`http://localhost:5173`)
3. **Customer App:** `cd customer_app && flutter run` (Android emulator or USB device with `--dart-define=API_BASE_URL=http://<LAN_IP>:8000/api/v1`)

---

### Scenario 1: Budget-Aware AI Ordering & Alternative Suggestions
1. Open the **Flutter Customer App** → sign in with `customer@orderyar.local`.
2. Go to the **AI Chef** tab and send:
   > *"I want 2 Zinger Burgers and 1 Loaded Fries under Rs. 1,000."*
3. **Highlight to examiners:**
   - Tool trace labels show real backend calls: `get_menu()` → `check_stock()` → `calculate_bill()`.
   - Exact PKR total (`Rs. 1,430`) comes strictly from MongoDB—never guessed by Gemini.
   - Budget progress bar turns **amber (Over Budget)** and surfaces cheaper **in-stock MongoDB alternatives**.
   - **No order exists in the database yet** (verify in Admin Web `/orders`).

### Scenario 2: Out-of-Stock Substitution
1. Send to AI Chef:
   > *"I want 1 Mutton Karahi (Half)."*
2. **Highlight:** Live MongoDB shows `stock_quantity: 0, is_available: false`; the **Confirm Order** button stays disabled and the agent suggests real in-stock Karahi/Handi alternatives (*Chicken Karahi (Half)*, *Chicken Makhni Handi*).

### Scenario 3: Explicit Confirmation Gate & Cross-App Live Sync
1. Send: *"Give me 2 Special Chicken Biryani under Rs. 1,200."*
2. Show the verified **Order Summary Card** (`Rs. 960`, *Within Budget*).
3. Tap **Confirm Order** → backend locks `draft_id`, atomically decrements Biryani stock by 2, creates `ORD-...` (`source: "ai_agent"`).
4. Switch to **React Admin Web** (`/orders`):
   - Filter by **AI Assistant** — show the new order with its **`AI Assistant`** badge.
   - Open **Order Details** (`/orders/ORD-...`), click **Mark as Preparing** → **Ready** → **Completed**.
5. Switch back to **Flutter Order Tracking** tab (auto-polls every 8s) — watch the progress bar advance live without manual edits.

### Scenario 4: Duplicate-Order & Security Defense
- Attempt to replay the same `draft_id` confirmation in Swagger (`/docs` → `POST /api/v1/agent/confirm-draft`) → returns **`409 Conflict`**.
- Attempt to spoof `price: 1` on `POST /api/v1/orders` → backend ignores it and bills live MongoDB price.
- Attempt to set `stock_quantity: -5` in Admin Inventory or MongoDB → rejected by Pydantic (`422`) and MongoDB `$jsonSchema` validator.
- Show customer JWT calling `GET /api/v1/reports/total-orders` → **`403 Forbidden`**.

### Scenario 5: Admin SaaS Reports & Simulated Subscription
1. Open **Sales Reports** (`/reports`) in Admin Web → show **Daily**, **Weekly (7d)**, **Monthly** revenue charts, **Best-Selling Products**, and **AI-Assisted Orders** vs Cart Checkout revenue.
2. Open **Subscription** (`/subscription`) → simulate activating **Premium (Rs. 5,999/month)** and point out it persists live to MongoDB with `is_simulated: true`.

### Scenario 6: End-to-End Multilingual Voice + QR + Voucher + Notes + Cancellation + Optional AR
1. **Language:** Open Flutter **Profile** → switch to **Roman Urdu** (or **اردو** to show full RTL layout).
2. **QR Table Association:** Tap **Scan QR** → scan a table QR generated in Admin `/qr` (or enter its token) → confirm **Table #**.
3. **Voice Ordering:** Open **AI Agent** tab → tap the microphone and say:
   > *"Mujhe do zinger burger chahiye, ek mein mayonnaise mat dalna, aur budget 2000 rupay hai."*
   Show that recognized speech lands in the **editable** input box first (never auto-submitting).
4. **Draft & Voucher:** Tap Send → Gemini calls `get_menu()`, `check_stock()`, and `calculate_bill()` with item note. Apply `WELCOME10` or `SAVE200` voucher and add an order note (e.g., *"Pack tissues separately"*).
5. **Confirm & Inspect:** Tap **Confirm Order** → open Admin `/orders/ORD-...` to show the **item-level note**, **order note**, **Table #**, and **voucher discount**.
6. **Cancellation Approval:** Request cancellation from Flutter **Orders** → show it stays `Pending` until approved in Admin `/cancellations` → click **Approve** → verify order becomes `Cancelled` and inventory is restored **exactly once**.
7. **Optional 3D / AR Dish View:** In Admin `/menu/:id/edit`, optionally enable **3D / AR Dish View** and upload a `.glb`/`.gltf` model (max 15 MB) → in Flutter, that dish displays a `3D` badge and **View Dish in 3D / AR** button (dishes without models stay clean with no broken AR button).

---

### Pre-Demo Checklist
- [ ] Add real `GEMINI_API_KEY` to `backend/.env` and verify one live chat prompt returns grounded PKR prices.
- [ ] Optionally switch `MONGO_URI` in `backend/.env` to your MongoDB Atlas SRV URI and run `python seed.py`.
- [ ] Create/boot an Android AVD (or connect a USB Android phone) and verify `customer_app/` connects using `10.0.2.2:8000` (emulator) or `--dart-define=API_BASE_URL=http://<LAN_IP>:8000/api/v1` (phone).
