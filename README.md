# Finance Dashboard — General (Live Version)

Admin-panel style finance dashboard: Overview, Agent Entry, Transactions, Accounts,
Invoices, Bills, Budgets, Reports (CSV), Tax estimate, Payroll, Settings.
Login ke baad data Supabase database mein save hota hai, har user ko sirf apna data dikhta hai.

## Setup (ek dafa)

### 1. Supabase
1. supabase.com par naya project banao (region: Asia / Singapore qareeb hai, fast rahega).
2. **SQL Editor** kholo, `supabase-schema.sql` ka poora content paste karke **Run** karo.
3. **Project Settings → API** se ye do cheezein copy karo:
   - Project URL
   - Publishable / anon key (ye frontend wali key hai, safe hai)
   - ⚠️ `service_role` key kabhi code ya chat mein mat daalna.

### 2. Keys code mein lagao
`index.html` ke top par ye lines hain:
```js
const SUPABASE_URL = "PASTE_SUPABASE_URL_HERE";
const SUPABASE_ANON_KEY = "PASTE_SUPABASE_PUBLISHABLE_KEY_HERE";
```
Apni values paste karke save/commit kar do. Jab tak ye placeholders hain,
dashboard local sample mode mein chalega (browser localStorage, koi login nahi).

### 3. Vercel deploy
1. vercel.com → **Add New → Project** → GitHub se `finance-dashboard` repo import karo.
2. **Deploy** dabao. Live link ban jayega.
3. Supabase → **Authentication → URL Configuration** mein Site URL apna Vercel link set karo
   (warna confirmation email ka link ghalat jagah jayega).

### 4. Test
1. Live link kholo → **Login** → **Register** (email + password).
2. Email mein confirmation link click karo (spam/junk bhi check karo), phir login.
3. Agent Entry mein likho: `bijli ka bill 8000` — entry add honi chahiye.
4. Page refresh karo — login aur data dono rehne chahiye.
5. Phone par wahi link khol kar login karo — wahi data dikhna chahiye.

## Notes
- Har user ka data alag hai (owner-only RLS). Koi doosra tumhari entries nahi dekh sakta.
- Bank connection nahi hai; entries haath se ya Agent Entry se daalni hain.
- Currency setting sirf symbol badalti hai, values convert nahi hoti.
- Tax module sirf simple estimate hai, tax advice nahi.
- Sample data sirf local mode mein hai. Live mode mein koi demo data nahi ata —
  account khaali start hota hai.

## Phase 1 — Real Accounting Core (v2)

Naye modules: **Chart of Accounts, Journal (double-entry), General Ledger**,
aur Reports mein **Profit & Loss, Balance Sheet, Trial Balance, Cash Flow** —
sab journal lines se calculate hotay hain, dummy numbers nahi.

### Upgrade steps (existing live dashboard ke liye)
1. Supabase → **SQL Editor** → `supabase-schema-v2.sql` ka poora content paste karke **Run** karo.
   (Sirf nayi tables banti hain: `chart_accounts`, `journal_entries`, `journal_lines`.
   Purana data delete nahi hota. Safe to re-run.)
2. Naya `index.html` deploy karo (GitHub push → Vercel auto-deploy).
3. Login karo — pehli dafa standard Chart of Accounts khud seed ho jayega
   (Cash, Bank, Accounts Receivable/Payable, Owner Equity, Sales/Service Revenue,
   Rent, Utilities, Salaries, Software, Marketing, Food, Other Expense).
4. Test: Agent Entry mein `bijli ka bill 8000` likho → Journal mein balanced entry
   (Dr Utilities / Cr Cash) banegi, Overview Total Balance foran ghatega.
   `client ne 500 dollar bheje` → Dr Cash / Cr Sales Revenue.
5. Reports kholo — P&L, Balance Sheet (Assets = Liabilities + Equity),
   Trial Balance (debit = credit) check karo.

### Notes
- Journal entry tabhi post hoti hai jab total debit = total credit ho, warna block.
- Manual transaction, invoice paid, bill paid aur salary paid bhi balanced journal banatay hain.
- Naya account opening balance ke saath banao to Dr Cash/Bank, Cr Owner Equity entry banti hai.
- Purani transactions (Phase 1 se pehle wali) ka journal nahi hai, is liye wo
  accounting reports mein nahi ayengi — reports sirf journal lines se banti hain.
- Har module mein Edit/Delete hai, delete par confirmation ata hai.
