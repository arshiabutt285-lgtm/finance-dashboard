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

## Phase 2 — Business Features (v3)

Naye modules: **Customers, Vendors, Recurring, Bank Reconciliation**.
Invoices/Bills upgrade: line items, tax %, discount, draft/sent/partial/paid/overdue
status (auto), partial payments, printable invoice (Print / Save PDF).
Reports mein **Aged Receivables / Aged Payables** buckets
(Current, 1–30, 31–60, 61–90, 90+ days).

### Upgrade steps (existing live dashboard ke liye)
1. Supabase → **SQL Editor** → `supabase-schema-v3.sql` ka poora content paste karke **Run** karo.
   (Nayi tables: `customers`, `vendors`, `invoice_items`, `bill_items`, `payments`,
   `recurring_templates`. Invoices/bills/transactions mein naye columns add hotay hain.
   Purana data delete nahi hota. Safe to re-run.)
2. Naya `index.html` deploy karo (GitHub push → Vercel auto-deploy), hard refresh karo.
3. Login karo — "Tax Payable" chart account khud add ho jayega agar missing hai.

### Test checklist
1. **Customers** mein customer add karo → **Invoices** mein us customer ke liye
   2 line items, tax % aur discount ke saath invoice **Create & send** karo.
   Journal mein Dr Accounts Receivable / Cr Sales Revenue (+ Cr Tax Payable) banna chahiye.
2. **Record payment** se aadhi payment daalo → status **partial**, balance kam,
   journal Dr Cash / Cr Accounts Receivable. Baaki payment par status **paid**.
3. **Print / PDF** dabao → saaf invoice print view, browser se Save as PDF.
4. **Vendors** + **Bills**: bill banao (Dr Expense / Cr Accounts Payable),
   partial payment daalo (Dr AP / Cr Cash), status partial → paid.
5. **Recurring**: monthly rent template banao next date aaj ki → banner/toast ayega →
   **Post due** dabao → transaction + journal banega, next date agle mahine chali jayegi.
   Kuch bhi khud-ba-khud post nahi hota, Post due dabana lazmi hai.
6. **Bank Reconciliation**: CSV paste/upload karo
   (`date,description,amount`, credit +, debit −; ya alag debit/credit columns) →
   **Match statement** → matched list dekho → **Mark matched as reconciled**.
   Matching: same amount, same direction, date 3 din ke andar.
7. **Reports** → Aged Receivables/Payables buckets check karo.

### Notes
- Invoice **draft** par journal nahi banta; **Send** par receivable journal banta hai.
  Draft invoice aged receivables mein shamil nahi.
- Discount tax se pehle lagta hai: tax = (subtotal − discount) × tax%.
- Payment balance se zyada nahi ho sakti.
- Overview Income/Expenses ab Profit & Loss (journal) se atay hain, taake invoice/bill
  accrual entries bhi shamil hon. Pending Invoices / Overdue Bills balance dikhatay hain.
- Invoice edit mein due date, tax % aur discount badalta hai aur journal dobara post hota hai;
  line items edit karne ke liye invoice delete karke dobara banao.
- Delete invoice/bill us ke payments aur journals bhi delete karta hai (confirmation ke baad).
- "Delete all my entries" chart accounts aur customers/vendors ko rehne deta hai.

## Phase 3 — Team/Roles, Audit Log, Attachments, Multi-Currency, Tax Report (v4)

Naye modules: **Team** (admin only), **Audit Log**. Transactions/Invoices/Bills par
**📎 Receipts** attachments. Har entry par currency (PKR/USD/EUR/GBP) + exchange rate,
reports/journal base currency mein. Bills par tax % (input tax), Reports/Tax mein
**Tax Report**: output tax − input tax = net payable.

### Upgrade steps (existing live dashboard ke liye)
1. Supabase → **SQL Editor** → `supabase-schema-v4.sql` ka poora content paste karke **Run** karo.
   (Nayi tables: `team_members`, `audit_log`, `attachments`. Currency/tax columns add hotay hain,
   purani entries base currency rate 1 par backfill hoti hain. Private Storage bucket
   **`receipts`** bhi SQL se ban jata hai. Purana data delete nahi hota. Safe to re-run.)
2. Naya `index.html` deploy karo (GitHub push → Vercel auto-deploy), hard refresh karo.
3. Login karo — header mein role badge ayega (`admin · your workspace`).

### Team / roles — zaroori baatein
- **Owner hamesha admin hai** apne workspace mein; RLS owner ko kabhi lock out nahi karta.
- Invite: Team module mein email + role daalo. **Koi invite email nahi jati** (email service
  connected nahi) — dashboard ka link member ko khud bhejo. Member usi email se
  register/login kare to invite pending → active ho jata hai, aur shared workspace
  **Settings → Workspace** se khulta hai.
- Roles: **admin** full (delete + team), **accountant** read/write entries (business records
  delete nahi kar sakta; journal/item lines sirf edit-repost ke liye delete hoti hain),
  **viewer** read-only (add/edit/delete buttons hidden + database bhi block karta hai).
- Har row ka `owner_id` workspace owner hai; member ki entries bhi owner ke workspace mein
  save hoti hain. `profiles.role` sirf current workspace ke role ka mirror hai —
  asal permission `team_members` + RLS se ati hai.
- ⚠️ Team/RLS live par abhi test nahi hua — pehle ek test email invite karke viewer aur
  accountant dono login se check karo ke data dikhta hai, viewer kuch change nahi kar sakta,
  aur owner ka apna data bilkul waisa hi hai.

### Test checklist
1. **Team**: test email ko viewer invite karo → us email se register/login → Settings →
   Workspace se shared workspace kholo → data dikhe, add/edit/delete buttons na hon.
   Phir role accountant karo (owner login se) → entry add ho, delete button na ho.
2. **Audit Log**: entry add/edit/delete karo → Audit Log mein user, action, entity, time aye.
   Entity/action filter aur search check karo.
3. **Receipts**: kisi transaction/invoice/bill par 📎 Receipts → image/PDF (max 5 MB)
   upload → View signed link se khule → admin delete kare. Bucket missing ho to
   v4 SQL run karne ka message ayega.
4. **Multi-currency**: Settings mein rates set karo (1 USD = kitne base). USD invoice banao
   rate ke saath → journal/reports base currency mein converted, invoice par dono amounts.
   Agent Entry: `client ne 500 dollar bheje` → USD entry rate ke saath convert hogi.
5. **Tax**: tax % wala invoice Send karo + tax % wala bill banao → Reports/Tax mein
   output tax, input tax aur net payable month-wise check karo.

### Notes
- Exchange rates manual hain, live rate feed connected nahi. Base currency badalne se purani
  entries/rates auto-convert nahi hotay — switch ke baad rates review karo.
- Audit log app se likha jata hai har successful change ke baad; seedha database se ki gayi
  changes audit mein nahi ayengi. Latest 500 entries dikhti hain.
- Attachment delete sirf admin; upload admin/accountant; view sab roles (signed URL, 1 ghanta).
- Tax report summary hai, tax filing nahi. Draft invoices output tax mein shamil nahi.
