import { readFileSync } from "node:fs";
import type { Plugin, ServerOptions } from "vite";

// The dev server. On its own (`npx vite`) it forwards the API to a gateway
// on this machine, so the same relative URLs work in both and nothing has
// to know where it runs. As the live stack's page (docker-compose.dev.yml,
// `go-live.sh --dev`) it is the phone's https://<Mac>:8443 itself, with the
// gateway's certificate, and forwards everything outside /app/ to the
// gateway, which sees the request as the HTTPS one it was (X-Forwarded-*,
// read by its forward-headers-strategy). Vite's own paths (/app/@vite,
// /app/@fs, the hot-reload socket) all sit under the base, so stay here.
export function devServer(env: NodeJS.ProcessEnv = process.env): ServerOptions {
  const gateway = env.DEV_GATEWAY;
  if (!gateway) {
    // Everything outside /app/ goes to the gateway, as on the live stack
    // below: not /api alone, since the gateway also answers /logout (Spring
    // Security's), and a preview that passed only /api answered Sign Out
    // with its own 404 (signin.spec on branch-specs.sh, 2026-12-04).
    return { port: 5173, proxy: { "^/(?!app(/|$))": { target: "http://localhost:8080", changeOrigin: true } } };
  }
  const https = !!(env.DEV_HTTPS_CERT && env.DEV_HTTPS_KEY);
  return {
    port: 8443,
    strictPort: true,
    host: "0.0.0.0",
    ...(https ? { https: { cert: readFileSync(env.DEV_HTTPS_CERT!), key: readFileSync(env.DEV_HTTPS_KEY!) } } : {}),
    // Over HTTPS Vite serves HTTP/2, whose requests http-proxy's xfwd reads
    // as plain HTTP, so the gateway redirected every API call to an HTTPS
    // port it does not know (500s on the live stack): the scheme said here.
    proxy: { "^/(?!app(/|$))": { target: gateway, xfwd: true, ws: true, ...(https ? { headers: { "X-Forwarded-Proto": "https" } } : {}) } },
  };
}

// A phone that has used the production build keeps its service worker,
// which answers /app/ from the build it cached, so the dev server's page
// would never be seen. The browser asks for /app/sw.js again on each visit;
// here it gets a worker that empties the caches, unregisters itself and,
// when it found a cache, reloads the page once, now from the dev server.
// The dev build registers none (vite-plugin-pwa's dev stub), and the next
// production build registers its own again.
const RETIRING_WORKER = `self.addEventListener("install", () => self.skipWaiting());
self.addEventListener("activate", (event) => event.waitUntil((async () => {
  const keys = await caches.keys();
  await Promise.all(keys.map((key) => caches.delete(key)));
  await self.registration.unregister();
  if (keys.length === 0) return;
  for (const page of await self.clients.matchAll({ type: "window" })) page.navigate(page.url);
})()));
`;

export const retireServiceWorker: Plugin = {
  name: "retire-service-worker",
  apply: "serve",
  configureServer(server) {
    server.middlewares.use("/app/sw.js", (_req, res) => {
      res.setHeader("Content-Type", "text/javascript");
      res.setHeader("Cache-Control", "no-store");
      res.end(RETIRING_WORKER);
    });
  },
};
