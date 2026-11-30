// CI's built page served as the gateway serves it (WebMvcConfig), for
// scripts/dev/repro.sh: /app and /app/ go to /app/plan, a file under /app/
// is that file of the build, any other /app/ path the index (the page's
// own routes). Everything else is the HAR's (e2e/test.ts's replay), so
// here it is a 404 that says so.
//   node repro_page.mjs <dist> [port]
import { createReadStream, statSync } from "node:fs";
import { createServer } from "node:http";
import { extname, join, normalize } from "node:path";

const [dist, port = "8080"] = process.argv.slice(2);
const TYPES = {
  ".html": "text/html; charset=utf-8",
  ".js": "text/javascript",
  ".mjs": "text/javascript",
  ".css": "text/css",
  ".json": "application/json",
  ".webmanifest": "application/manifest+json",
  ".wasm": "application/wasm",
  ".svg": "image/svg+xml",
  ".png": "image/png",
  ".jpg": "image/jpeg",
  ".webp": "image/webp",
  ".ico": "image/x-icon",
  ".woff2": "font/woff2",
  ".txt": "text/plain",
  ".pmtiles": "application/octet-stream",
};

function isFile(path) {
  try {
    return statSync(path).isFile();
  } catch {
    return false;
  }
}

createServer((req, res) => {
  const path = decodeURIComponent(new URL(req.url, "http://page").pathname);
  if (path === "/app" || path === "/app/") {
    res.writeHead(302, { location: "/app/plan" }).end();
    return;
  }
  if (!path.startsWith("/app/")) {
    res.writeHead(404, { "content-type": "text/plain" }).end(`not the page's, and not in the HAR: ${path}`);
    return;
  }
  const asked = join(dist, normalize(path.slice("/app/".length)).replace(/^(\.\.[/\\])+/, ""));
  const file = isFile(asked) ? asked : join(dist, "index.html");
  res.writeHead(200, { "content-type": TYPES[extname(file)] ?? "application/octet-stream" });
  createReadStream(file).pipe(res);
}).listen(Number(port), "127.0.0.1");
