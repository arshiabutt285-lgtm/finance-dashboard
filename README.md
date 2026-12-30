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
