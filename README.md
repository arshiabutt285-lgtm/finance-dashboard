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

## Phase 4 — Inventory, Payroll Runs, Projects, Notifications, Backup (v5)

Naye modules: **Products & Inventory**, **Projects / Cost Centers**.
Payroll upgrade: salary structure (basic + allowances − deductions = net),
**payslip print/PDF**, **payroll run** per month (duplicate month blocked).
Bell icon ab **notifications center** hai. Settings mein **full JSON backup
export/import**.

### Upgrade steps
1. Supabase → **SQL Editor** → `supabase-schema-v5.sql` Run karo.
   (Nayi tables: `products`, `stock_movements`, `projects`, `payroll_runs`,
   `payslips`. Transactions/invoices/bills mein `project_id`, items mein
   `product_id`, payroll mein allowances/deductions columns. Safe to re-run,
   purana data delete nahi hota.)
2. Naya code deploy karo — is dafa **`index.html` ke saath
   `manifest.webmanifest`, `sw.js`, `icon.svg` bhi push karna hai** (PWA).
3. Hard refresh + login. Chart mein Inventory, Cost of Goods Sold aur
   Payroll Deductions Payable accounts khud add ho jayenge.

### Test checklist
1. **Products**: product add karo (price, cost, opening stock, reorder level).
   Opening stock × cost ka Dr Inventory / Cr Owner Equity journal banna chahiye.
   Stock reorder level se neeche jaye to Overview banner + bell notification.
2. **Invoice sale**: invoice line mein product select karo (price khud ayega) →
   **Create & send** → stock kam, movement "sale", COGS journal
   Dr Cost of Goods Sold / Cr Inventory (qty × cost). Draft par stock nahi ghatta.
   Invoice delete/edit par stock wapas + COGS journal reverse.
3. **Restock bill**: bill mein product lines + **Purchase/restock** tick →
   stock zyada, journal mein product hissa Dr Inventory, baaki Dr Expense.
4. **Adjust stock**: in/out/adjust reason ke saath, movement history + journal.
5. **Payroll**: employee basic/allowances/deductions ke saath add → net check →
   month select karke **Run payroll** → payslips + Dr Salaries (gross) /
   Cr Cash (net) / Cr Payroll Deductions Payable journal. Wahi month dobara
   run karne par duplicate blocked message. **Payslip** print/PDF check karo.
   Employee Edit/Delete pehle se hai, ab structure fields bhi edit hotay hain.
6. **Projects**: project banao, transaction/invoice/bill par project tag karo →
   Projects module + Reports mein Project P&L (income, expense, profit).
7. **Notifications**: bell dabao — overdue invoices/bills, low stock, recurring
   due, budget 90%+ alerts; click par seedha us module mein jata hai.
8. **Backup**: Settings → Export full backup (JSON) download →
   Import backup se wahi file do (admin only, confirm ke baad current data
   replace). Attachments files, team aur audit log backup mein nahi hain.

### Notes
- Stock negative ja sakta hai agar invoice qty stock se zyada ho — system
  block nahi karta, low-stock alert bata deta hai. Pehle restock karna behtar hai.
- COGS product cost (base currency) se banta hai; invoice currency alag ho
  to bhi COGS base currency mein rehta hai.
- Manual stock in = Dr Inventory / Cr Owner Equity, out = Dr Other Expense /
  Cr Inventory (cost value par).
- Project P&L: income = tagged income transactions + sent invoices (ex-tax),
  expense = tagged expense transactions + bills (ex-tax). Payments double
  count nahi hotay.
- Import IDs remap karke naye UUIDs banata hai, taake doosre workspace se
  takrao na ho. Import ke baad attachments ke purane records saaf ho jatay
  hain (files Storage mein reh sakti hain, dobara attach karna hoga).

## Phase 5 — Email Invoice, PWA, Dashboard Polish (final)

### Email invoice
- Invoice row par **✉ Email** button: customer email (agar saved hai) ke saath
  mail app mein draft khulta hai — invoice summary, items, total, paid,
  balance aur reminder text ready hota hai. **Server email service connected
  nahi hai** — bhejna mail app se khud dabana hai.
- **Copy text** button wahi summary clipboard par deta hai (WhatsApp waghera ke liye).

### PWA (installable app)
- Files: `manifest.webmanifest`, `sw.js`, `icon.svg` — teeno `index.html` ke
  saath deploy honay chahiyein.
- Browser install prompt de to header mein **📲 Install App** button ayega;
  warna browser menu se "Add to Home Screen / Install".
- Service worker sirf **app shell** (page, manifest, icon) cache karta hai —
  installed app offline khul jayegi, lekin **login aur data ke liye network
  lazmi hai** (Supabase). Koi finance data cache nahi hota.
- Kuch browsers SVG icon par install prompt nahi dete; wahan menu se install
  phir bhi ho jata hai.

### Dashboard polish
- Overview par **This month vs last month** (income/expense/profit + change),
  **Top customers** (invoiced total) aur **14-day expense trend sparkline**.
- Charts pehle se hain: 6-month cashflow bars, expenses donut.

### Final QA notes
- Saare modules empty state mein bhi render hotay hain, koi dummy/sample
  data code mein nahi hai — live account khaali start hota hai, numbers
  sirf asal entries se bantay hain.
- Role gating: viewer read-only (buttons hidden + inputs disabled + RLS),
  accountant write lekin business-record delete nahi, admin full.
  Backup import sirf admin.
- Phase 4/5 live Supabase par test nahi hua — pehle v5 SQL run karke
  upar wali checklist live par chalao, khaas taur par invoice stock/COGS,
  payroll duplicate guard aur backup import (import se pehle export lazmi).

## Bug fixes — Payroll button, Install App, Server email

### Payroll Run button
- Payroll page par **▶ Run Payroll panel sab se upar** hai, bara button
  admin/accountant ko hamesha dikhta hai (viewer ko disabled + note).
- Service worker cache `finance-shell-v6` hai aur HTML **network-first
  (no-cache)** hai, taake purana cached page naya deploy na chhupaye.
  Ek dafa hard refresh (Ctrl+Shift+R) kar lo taake naya SW activate ho.

### Install App
- Header mein **📲 Install App button hamesha** dikhta hai. Browser prompt
  de to direct install, warna click par Chrome/Edge/Android/iPhone ke
  steps dikhtay hain.
- Asal PNG icons `icon-192.png` + `icon-512.png` manifest mein hain
  (SVG ke saath) — install prompt eligibility ke liye.

### Invoice Email — server se bhejna (Resend)
1. resend.com par free account banao, API key lo.
2. Vercel project > Settings > Environment Variables mein add karo:
   - `RESEND_API_KEY` = tumhari Resend key (sirf server par, code/frontend
     mein kabhi nahi)
   - `EMAIL_FROM` = `Finance Dashboard <invoices@tumharadomain.com>`
3. Vercel par **Redeploy** karo.
4. Invoice par **✉ Email** dabao — email server se chali jayegi.
   Key set na ho to saaf toast ke saath mail-app draft khul jayega
   (fallback).
- **Honest limit:** Resend free plan par asal customers ko email bhejne
  ke liye apna domain verify karna hoga (DNS SPF/DKIM records). Domain
  verify kiye baghair `onboarding@resend.dev` se sirf apni account
  wali email par test email jati hai.

## Receipt Scanner Agent

Overview > Agent panel mein **🧾 Receipt Scanner Agent** hai: receipt ki
photo do (upload ya phone camera), agent vendor, total, date, category
aur currency parh kar fields bhar deta hai. Fields editable hain —
**Confirm & Add expense** dabane par expense transaction + balanced
journal banta hai, receipt photo transaction ke saath attach ho jati
hai, aur Overview totals foran update hotay hain. Viewer role scan/add
nahi kar sakta.

### Setup (ek dafa)
1. console.groq.com par free account banao, API key lo (wahi free Groq
   key type jo Elementor tool mein use hui thi — wahi key dobara use
   kar sakte ho).
2. Vercel project > Settings > Environment Variables mein add karo:
   - `GROQ_API_KEY` = tumhari Groq key (sirf server par, code/frontend
     mein kabhi nahi, chat mein bhi nahi)
   - `GROQ_MODEL` = optional, default `qwen/qwen3.8-27b` (vision)
3. Vercel par **Redeploy** karo.

### Test checklist
- [ ] Saaf receipt photo scan karo — vendor/total/date/category sahi
      bharay, confidence dikhe
- [ ] Ek field ghalat ho to theek karke Confirm karo — expense +
      journal bane, totals foran badlein (reload ke baghair)
- [ ] Transactions mein us entry par 📎 Receipts (1) dikhe, photo khule
- [ ] Dhundli photo par confidence kam aye aur check karne ka note aye
- [ ] Cancel dabane par kuch add na ho
- [ ] Viewer login se Scan/Confirm buttons na dikhein

**Honest limits:** Scan Groq vision AI se hota hai — handwriting,
dhundli ya kati hui receipt par amount/date ghalat parh sakta hai, is
liye Confirm se pehle fields check karna lazmi hai. Key set na ho to
scanner saaf bata deta hai aur fields khud bhar kar entry ban sakti
hai. Photo max 5 MB. Groq free tier ki daily limits apply hoti hain.

## Phase 6 — Multi-business + Auto late-payment reminders

### Multi-business (ek purchase, kai businesses)
Client ke 2-3 businesses hon — restaurant, clinic, agency, shop ya general —
sab ek hi dashboard mein, har business ka data bilkul alag.

1. `supabase-schema-v6.sql` Supabase SQL Editor mein run karo (safe re-run).
   Purana data khud "My Business" mein chala jayega, kuch delete nahi hoga.
2. Hard refresh karo. Left sidebar mein **Business switcher** ayega.
3. Settings > **Businesses** > **+ Add business**: naam, type
   (restaurant/clinic/agency/shop/general/other) aur currency do.
   Type ke hisaab se extra chart accounts khud ban jate hain
   (restaurant: Food Cost, Delivery Income; clinic: Patient Fees,
   Medicine Cost; agency: Client Retainer, Ad Spend).
4. Sidebar se business switch karo — transactions, invoices, journal,
   products, payroll, reports sab sirf usi business ke dikhenge.
   Rename/Delete Settings se hai (delete admin-only, us business ka
   saara data cascade delete hota hai, aakhri business delete nahi hota).
- Team roles (Admin/Accountant/Viewer) poore workspace par lagte hain,
  har business ke liye alag nahi.

### Auto late-payment reminders (agent)
- Settings > **Auto late-payment reminders**: on/off aur schedule
  (default due date ke 1, 7, 14 din baad).
- Login par agent overdue invoices (customer email ke saath) check karke
  Overview par **"Reminders due"** list dikhata hai — **Send reminder**
  ya **Send all** dabao, email Resend se chali jayegi, record
  (`last_reminder_at`, `reminder_count`) save ho jata hai taake ek din
  mein duplicate na jaye. Audit log mein bhi entry banti hai.
- Customer ka email Customers module mein lazmi hai, warna reminder
  list mein nahi ayega.

### Background auto-send (Vercel Cron) — optional
Login kiye baghair roz khud reminder bhejne ke liye:
1. Vercel > Settings > Environment Variables mein add karo (sab
   server-only, frontend/chat mein kabhi nahi):
   - `CRON_SECRET` = koi lamba random secret
   - `SUPABASE_URL` = `https://<project>.supabase.co`
   - `SUPABASE_SERVICE_ROLE_KEY` = Supabase service_role key
     (Dashboard > Settings > API se; ye sab se powerful key hai,
     sirf Vercel env mein rakho)
   - `RESEND_API_KEY` + `EMAIL_FROM` (pehle se lage hon to wahi)
2. Redeploy karo. `vercel.json` mein cron pehle se hai: roz 09:00 UTC
   `/api/cron-reminders` chalta hai, wahi schedule/duplicate rules
   apply hote hain.
- Env vars set na hon to cron kuch nahi bhejta, saaf
  `not_configured` jawab deta hai. In-app agent Send phir bhi chalta hai.

### Test checklist
- [ ] SQL v6 run ke baad purana data "My Business" mein dikhe
- [ ] Naya business (restaurant) banao — dashboard khaali ho, Food Cost
      chart account dikhe; entry daalo
- [ ] Wapas pehle business par switch karo — nayi entry wahan NA dikhe
- [ ] Overdue invoice + customer email par Overview mein reminder due
      aye; Send karo, email jaye, list se hat jaye (duplicate nahi)
- [ ] Settings se schedule badlo, save ho
- [ ] Viewer login se business add/delete aur reminder send na ho

**Honest limits:** Background auto-send sirf Vercel Cron + service_role
key ke saath hota hai; baghair us ke agent login par list dikhata hai
aur Send tum dabate ho. Email Resend se jati hai — asal customers ke
liye domain verify lazmi hai (upar wala note). Business delete us ka
saara data delete kar deta hai — pehle backup export kar lo.

## Phase 7 — Multi-business fix (run SQL v7 first)

**Pehle `supabase-schema-v7.sql` Supabase SQL Editor mein run karo, phir
hard refresh.** Dusre business mein entry par
`duplicate key chart_accounts_owner_id_code_key` error ata tha kyunke
chart codes sirf owner par unique thay; ab har business ke apne codes
hain (product SKU aur payroll month bhi per-business). Isi error se
business switch ruk jata tha, is liye Overview totals aur Transactions
list purane business ki reh jati thi — ab switch par data foran clear
hoke naye business ka load hota hai.

### Test checklist
- [ ] SQL v7 run, dusre business mein entry add ho, error na aye
- [ ] Business switch par Overview totals foran badlein
- [ ] Transactions list switch par naye business ki ho
- [ ] Wapas pehle business par usi ka data dikhe
