/* Finance Dashboard service worker — offline SHELL only.
   HTML is NETWORK-FIRST (no-cache) so a new deploy is never masked by a
   stale cached index.html; cache is only an offline fallback.
   Login and all finance data live in Supabase and need network.
   No finance data is cached here. */
const CACHE = "finance-shell-v6";
const SHELL = ["./manifest.webmanifest", "./icon.svg", "./icon-192.png", "./icon-512.png"];

self.addEventListener("install", (event) => {
  event.waitUntil(
    caches.open(CACHE).then((cache) => cache.addAll(SHELL)).then(() => self.skipWaiting())
  );
});

self.addEventListener("activate", (event) => {
  event.waitUntil(
    caches.keys()
      .then((keys) => Promise.all(keys.filter((k) => k !== CACHE).map((k) => caches.delete(k))))
      .then(() => self.clients.claim())
  );
});

self.addEventListener("fetch", (event) => {
  const url = new URL(event.request.url);
  /* Never cache API / auth / storage traffic — data must stay live. */
  if (event.request.method !== "GET" || url.origin !== self.location.origin) return;
  const isHTML = event.request.mode === "navigate" ||
    url.pathname.endsWith("/") || url.pathname.endsWith(".html");
  if (isHTML) {
    /* Network-first, bypass HTTP cache; cached copy only when offline. */
    event.respondWith(
      fetch(event.request, { cache: "no-cache" })
        .then((res) => {
          const copy = res.clone();
          caches.open(CACHE).then((cache) => cache.put("./index.html", copy));
          return res;
        })
        .catch(() => caches.match("./index.html"))
    );
    return;
  }
  event.respondWith(
    fetch(event.request)
      .then((res) => {
        const copy = res.clone();
        caches.open(CACHE).then((cache) => cache.put(event.request, copy));
        return res;
      })
      .catch(() => caches.match(event.request))
  );
});
