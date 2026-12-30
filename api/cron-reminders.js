/* Vercel Cron: daily auto late-payment reminders (background, no login needed).
   Schedule is declared in vercel.json ("crons": daily 09:00 UTC).
   Env vars (Vercel > Settings > Environment Variables, server-only):
     CRON_SECRET               — random secret; Vercel Cron sends it as
                                 "Authorization: Bearer <CRON_SECRET>"
     SUPABASE_URL              — https://<project>.supabase.co
     SUPABASE_SERVICE_ROLE_KEY — service_role key (server ONLY, never frontend/chat)
     RESEND_API_KEY            — Resend key (same as /api/send-invoice)
     EMAIL_FROM                — e.g. "Finance Dashboard <invoices@yourdomain.com>"
   Logic mirrors the in-app agent: overdue sent/partial invoices with a customer
   email, schedule from profiles.reminder_days (default 1,7,14 days after due),
   max one reminder per invoice per day, reminder_count capped at schedule length.
   Without env vars returns {code:"not_configured"} and sends nothing. */
module.exports = async (req, res) => {
  const secret = process.env.CRON_SECRET;
  if (secret && req.headers.authorization !== "Bearer " + secret) {
    return res.status(401).json({ ok: false, error: "Unauthorized" });
  }
  const supaUrl = process.env.SUPABASE_URL;
  const serviceKey = process.env.SUPABASE_SERVICE_ROLE_KEY;
  const resendKey = process.env.RESEND_API_KEY;
  if (!supaUrl || !serviceKey || !resendKey) {
    return res.status(501).json({
      ok: false,
      code: "not_configured",
      error: "Set SUPABASE_URL, SUPABASE_SERVICE_ROLE_KEY and RESEND_API_KEY in Vercel env vars",
    });
  }
  const from = process.env.EMAIL_FROM || "Finance Dashboard <onboarding@resend.dev>";
  const headers = {
    apikey: serviceKey,
    Authorization: "Bearer " + serviceKey,
    "Content-Type": "application/json",
  };
  const today = new Date().toISOString().slice(0, 10);
  const daysBetween = (a, b) =>
    Math.floor((new Date(a) - new Date(b)) / 86400000);
  try {
    const invRes = await fetch(
      supaUrl + "/rest/v1/invoices?select=id,owner_id,client,amount,amount_paid,due_date,status,currency,customer_id,last_reminder_at,reminder_count,business_id" +
        "&status=in.(sent,partial,overdue)&due_date=lt." + today,
      { headers }
    );
    if (!invRes.ok) throw new Error("Supabase invoices read failed: " + invRes.status);
    const invoices = await invRes.json();

    const [custRes, profRes, bizRes] = await Promise.all([
      fetch(supaUrl + "/rest/v1/customers?select=id,email,name", { headers }),
      fetch(supaUrl + "/rest/v1/profiles?select=id,reminder_enabled,reminder_days", { headers }),
      fetch(supaUrl + "/rest/v1/businesses?select=id,name", { headers }),
    ]);
    const customers = custRes.ok ? await custRes.json() : [];
    const profiles = profRes.ok ? await profRes.json() : [];
    const businesses = bizRes.ok ? await bizRes.json() : [];
    const custById = Object.fromEntries(customers.map((c) => [c.id, c]));
    const profById = Object.fromEntries(profiles.map((p) => [p.id, p]));
    const bizById = Object.fromEntries(businesses.map((b) => [b.id, b]));

    let sent = 0, skipped = 0;
    for (const inv of invoices) {
      const balance = Math.round(((+inv.amount || 0) - (+inv.amount_paid || 0)) * 100) / 100;
      const cust = custById[inv.customer_id];
      const prof = profById[inv.owner_id] || {};
      const days = String(prof.reminder_days || "1,7,14")
        .split(",").map(Number).filter((n) => n > 0).sort((a, b) => a - b);
      const count = +inv.reminder_count || 0;
      const overdue = daysBetween(today, inv.due_date);
      const due =
        prof.reminder_enabled !== false &&
        balance > 0 &&
        cust && /^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(cust.email || "") &&
        days.length > 0 &&
        count < days.length &&
        overdue >= days[count] &&
        String(inv.last_reminder_at || "").slice(0, 10) !== today;
      if (!due) { skipped++; continue; }

      const biz = bizById[inv.business_id];
      const cur = inv.currency || "PKR";
      const subject = "Payment reminder — " + (biz ? biz.name + " — " : "") +
        inv.client + " — balance " + cur + " " + balance.toLocaleString("en-US") +
        " overdue since " + inv.due_date;
      const text = "Assalam-o-Alaikum " + inv.client + ",\n\n" +
        "Ye ek friendly reminder hai: invoice balance " + cur + " " +
        balance.toLocaleString("en-US") + " due date " + inv.due_date +
        " se overdue hai (" + overdue + " din).\n\n" +
        "Please payment bhej kar inform kar dein. Shukriya!" +
        (biz ? "\n\n— " + biz.name : "");
      const mail = await fetch("https://api.resend.com/emails", {
        method: "POST",
        headers: { Authorization: "Bearer " + resendKey, "Content-Type": "application/json" },
        body: JSON.stringify({ from, to: [cust.email], subject, text }),
      });
      if (!mail.ok) { skipped++; continue; }

      await fetch(supaUrl + "/rest/v1/invoices?id=eq." + inv.id, {
        method: "PATCH",
        headers,
        body: JSON.stringify({
          last_reminder_at: new Date().toISOString(),
          reminder_count: count + 1,
        }),
      });
      await fetch(supaUrl + "/rest/v1/audit_log", {
        method: "POST",
        headers,
        body: JSON.stringify({
          owner_id: inv.owner_id,
          business_id: inv.business_id || null,
          actor_email: "cron-reminders",
          action: "create",
          entity: "invoice_reminder",
          entity_id: String(inv.id),
          summary: "Auto reminder #" + (count + 1) + " to " + cust.email,
        }),
      }).catch(() => {});
      sent++;
    }
    return res.status(200).json({ ok: true, checked: invoices.length, sent, skipped });
  } catch (e) {
    return res.status(502).json({ ok: false, error: "Cron reminders failed: " + e.message });
  }
};
