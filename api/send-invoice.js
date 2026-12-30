/* Vercel serverless: send invoice email via Resend.
   Env vars (Vercel > Settings > Environment Variables):
     RESEND_API_KEY  — Resend API key (server-only, NEVER in frontend)
     EMAIL_FROM      — e.g. "Finance Dashboard <invoices@yourdomain.com>"
   Without RESEND_API_KEY returns {code:"not_configured"} and the
   frontend falls back to a mailto draft.
   Note: Resend free plan can only send to real recipients after you
   verify a domain you own (SPF/DKIM DNS records); the onboarding
   sender onboarding@resend.dev only delivers to your own account email. */
module.exports = async (req, res) => {
  if (req.method !== "POST") {
    return res.status(405).json({ ok: false, error: "Method not allowed" });
  }
  const apiKey = process.env.RESEND_API_KEY;
  if (!apiKey) {
    return res.status(501).json({
      ok: false,
      code: "not_configured",
      error: "RESEND_API_KEY is not set in Vercel environment variables",
    });
  }
  let body = req.body;
  if (typeof body === "string") {
    try { body = JSON.parse(body); } catch (e) { body = {}; }
  }
  body = body || {};
  const to = String(body.to || "").trim();
  const subject = String(body.subject || "Invoice").slice(0, 200);
  const text = String(body.text || "").slice(0, 20000);
  if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(to)) {
    return res.status(400).json({ ok: false, error: "Valid recipient email required" });
  }
  if (!text) {
    return res.status(400).json({ ok: false, error: "Invoice text required" });
  }
  const from = process.env.EMAIL_FROM || "Finance Dashboard <onboarding@resend.dev>";
  const esc = (s) => s.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");
  try {
    const r = await fetch("https://api.resend.com/emails", {
      method: "POST",
      headers: {
        Authorization: "Bearer " + apiKey,
        "Content-Type": "application/json",
      },
      body: JSON.stringify({
        from,
        to: [to],
        subject,
        text,
        html: "<pre style=\"font-family:Arial,sans-serif;font-size:15px;line-height:1.6\">" +
          esc(text) + "</pre>",
      }),
    });
    const data = await r.json().catch(() => ({}));
    if (!r.ok) {
      return res.status(502).json({
        ok: false,
        error: (data && (data.message || data.name)) || ("Resend error " + r.status),
      });
    }
    return res.status(200).json({ ok: true, id: data.id || null });
  } catch (e) {
    return res.status(502).json({ ok: false, error: "Email send failed: " + e.message });
  }
};
