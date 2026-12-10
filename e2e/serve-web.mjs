// Static server for the Flutter web build (S48). Serves build/web on 127.0.0.1 with an SPA fallback:
// any path that is not a file gets index.html, as netlify.toml does in production.
// Usage (started by playwright.config.ts): node e2e/serve-web.mjs. Env: E2E_WEB_PORT (default 3100).
import { createServer } from "node:http";
import { existsSync, readFileSync, statSync } from "node:fs";
import { extname, join, normalize, resolve, sep } from "node:path";
import { fileURLToPath } from "node:url";

const here = fileURLToPath(new URL(".", import.meta.url));
const root = resolve(here, "..", "build", "web");
const port = Number(process.env.E2E_WEB_PORT ?? 3100);

if (!existsSync(join(root, "index.html"))) {
  console.error(`serve-web: ${join(root, "index.html")} not found. Run scripts/run_e2e.sh (it builds the web app).`);
  process.exit(1);
}

const types = {
  ".html": "text/html; charset=utf-8",
  ".js": "text/javascript; charset=utf-8",
  ".mjs": "text/javascript; charset=utf-8",
  ".css": "text/css; charset=utf-8",
  ".json": "application/json; charset=utf-8",
  ".wasm": "application/wasm",
  ".png": "image/png",
  ".jpg": "image/jpeg",
  ".svg": "image/svg+xml",
  ".ico": "image/x-icon",
  ".otf": "font/otf",
  ".ttf": "font/ttf",
  ".woff2": "font/woff2",
  ".txt": "text/plain; charset=utf-8",
};

// Resolves a request path to a file under root, or null when it is outside root or missing.
function fileFor(urlPath) {
  let decoded;
  try {
    decoded = decodeURIComponent(urlPath.split("?")[0]);
  } catch {
    return null;
  }
  const target = normalize(join(root, decoded));
  if (target !== root && !target.startsWith(root + sep)) return null;
  if (!existsSync(target) || !statSync(target).isFile()) return null;
  return target;
}

createServer((req, res) => {
  if (req.method !== "GET" && req.method !== "HEAD") {
    res.writeHead(405).end();
    return;
  }
  const file = fileFor(req.url ?? "/") ?? join(root, "index.html");
  const type = types[extname(file)] ?? "application/octet-stream";
  res.writeHead(200, { "Content-Type": type, "Cache-Control": "no-store" });
  if (req.method === "HEAD") {
    res.end();
    return;
  }
  res.end(readFileSync(file));
}).listen(port, "127.0.0.1", () => {
  console.log(`serve-web: ${root} on http://127.0.0.1:${port}`);
});
