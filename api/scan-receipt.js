/* Vercel serverless: Receipt Scanner Agent (Groq vision).
   Env vars (Vercel > Settings > Environment Variables):
     GROQ_API_KEY  — free Groq API key, server-only, NEVER in frontend
     GROQ_MODEL    — optional override, default qwen/qwen3.8-27b (vision)
   POST { imageBase64, mimeType } -> { ok:true, receipt:{vendor,total,date,
   category,currency,items[],tax,confidence} }
   Without GROQ_API_KEY returns 501 {code:"not_configured"} and the
   frontend keeps manual entry fields editable. */

const PROMPT = `You are a receipt scanner for a finance dashboard. Look at the receipt image and return ONLY valid JSON with this exact shape:
{
  "vendor": "shop/company name exactly as shown, or empty string",
  "total": number, the final total amount paid (grand total, not subtotal), or 0 if unreadable,
  "date": "YYYY-MM-DD receipt date, or empty string if not shown",
  "category": one of "Food","Utilities","Rent","Software","Marketing","Transport","Shopping","Health","General",
  "currency": one of "PKR","USD","EUR","GBP" (Rs/Rupees = PKR, $ = USD, euro sign = EUR, pound sign = GBP; default PKR),
  "items": [ { "name": "item name", "amount": number } ],
  "tax": number, tax amount if shown separately, else 0,
  "confidence": number 0 to 1, how confident you are in vendor+total+date
}
Rules:
- total is the final amount actually paid, including tax.
- Do not invent values. Unreadable total = 0, unreadable date = empty string, confidence low.
- items: list the main line items you can read, max 20. Empty array if none readable.
- Return JSON only, no markdown fences, no explanation.`;

function cleanReceipt(raw) {
  const r = raw && typeof raw === "object" ? raw : {};
  const cats = ["Food", "Utilities", "Rent", "Software", "Marketing", "Transport", "Shopping", "Health", "General"];
  const curs = ["PKR", "USD", "EUR", "GBP"];
  const num = (v) => {
    const n = parseFloat(String(v == null ? "" : v).replace(/[^0-9.\-]/g, ""));
    return isFinite(n) && n > 0 ? Math.round(n * 100) / 100 : 0;
  };
  let date = String(r.date || "").trim();
  if (!/^\d{4}-\d{2}-\d{2}$/.test(date)) date = "";
  let conf = parseFloat(r.confidence);
  if (!isFinite(conf)) conf = 0;
  conf = Math.max(0, Math.min(1, conf));
  const items = Array.isArray(r.items)
    ? r.items.slice(0, 20).map((it) => ({
        name: String((it && it.name) || "").slice(0, 120),
        amount: num(it && it.amount),
      })).filter((it) => it.name)
    : [];
  return {
    vendor: String(r.vendor || "").trim().slice(0, 120),
    total: num(r.total),
    date,
    category: cats.includes(r.category) ? r.category : "General",
    currency: curs.includes(String(r.currency || "").toUpperCase())
      ? String(r.currency).toUpperCase() : "PKR",
    items,
    tax: num(r.tax),
    confidence: Math.round(conf * 100) / 100,
  };
}

module.exports = async (req, res) => {
  if (req.method !== "POST") {
    return res.status(405).json({ ok: false, error: "Method not allowed" });
  }
  const apiKey = process.env.GROQ_API_KEY;
  if (!apiKey) {
    return res.status(501).json({
      ok: false,
      code: "not_configured",
      error: "GROQ_API_KEY is not set in Vercel environment variables",
    });
  }
  let body = req.body;
  if (typeof body === "string") {
    try { body = JSON.parse(body); } catch (e) { body = {}; }
  }
  body = body || {};
  const imageBase64 = body.imageBase64;
  const mimeType = /^image\/(png|jpe?g|webp)$/.test(body.mimeType || "")
    ? body.mimeType : "image/jpeg";
  if (!imageBase64 || typeof imageBase64 !== "string") {
    return res.status(400).json({ ok: false, error: "Missing imageBase64" });
  }
  if (imageBase64.length > 6 * 1024 * 1024) {
    return res.status(413).json({ ok: false, error: "Image too large — use a photo under ~4.5 MB" });
  }
  try {
    const r = await fetch("https://api.groq.com/openai/v1/chat/completions", {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        Authorization: "Bearer " + apiKey,
      },
      body: JSON.stringify({
        model: process.env.GROQ_MODEL || "qwen/qwen3.8-27b",
        temperature: 0.1,
        max_tokens: 1200,
        messages: [{
          role: "user",
          content: [
            { type: "text", text: PROMPT },
            { type: "image_url", image_url: { url: "data:" + mimeType + ";base64," + imageBase64 } },
          ],
        }],
      }),
    });
    const data = await r.json().catch(() => ({}));
    if (!r.ok) {
      return res.status(502).json({
        ok: false,
        error: (data && data.error && data.error.message) || ("Groq error " + r.status),
      });
    }
    const text = data && data.choices && data.choices[0] &&
      data.choices[0].message && data.choices[0].message.content;
    if (!text) {
      return res.status(502).json({ ok: false, error: "Scanner returned no result — try a clearer photo" });
    }
    let parsed = null;
    try { parsed = JSON.parse(text); } catch (e) {
      const m = String(text).match(/\{[\s\S]*\}/);
      if (m) { try { parsed = JSON.parse(m[0]); } catch (e2) { parsed = null; } }
    }
    if (!parsed) {
      return res.status(502).json({ ok: false, error: "Could not read receipt — fill the fields manually" });
    }
    return res.status(200).json({ ok: true, receipt: cleanReceipt(parsed) });
  } catch (e) {
    return res.status(502).json({ ok: false, error: "Receipt scan failed: " + e.message });
  }
};
