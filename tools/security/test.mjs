// Sicherheits- und Stabilitätstests. Startet die echten Server auf eigenen Ports.
// Start: node tools/security/test.mjs
import { spawn, spawnSync } from "child_process";
import { request } from "http";
import { fileURLToPath } from "url";
import { mkdtempSync, writeFileSync, rmSync } from "fs";
import { tmpdir } from "os";
import { join } from "path";

const root = fileURLToPath(new URL("../../", import.meta.url));

const tmp = mkdtempSync(join(tmpdir(), "er-sec-"));
const cgiData = join(tmp, "messages.jsonl");

let ok = true;
const check = (name, cond) => {
  console.log(`${cond ? "PASS" : "FAIL"}  ${name}`);
  if (!cond) ok = false;
};

function start(script, extraEnv = {}) {
  const child = spawn(process.execPath, [join(root, script)], {
    cwd: root,
    env: { ...process.env, PORT: "0", CGI_DATA: cgiData, ...extraEnv },
    stdio: ["ignore", "pipe", "pipe"]
  });
  const ready = new Promise((resolve, reject) => {
    let output = "";
    const timer = setTimeout(() => reject(new Error("Server start timeout: " + script)), 5000);
    child.once("error", err => { clearTimeout(timer); reject(err); });
    child.once("exit", code => { clearTimeout(timer); reject(new Error("Server exited: " + code)); });
    child.stdout.on("data", chunk => {
      output += chunk;
      const match = output.match(/(?:localhost:|serving on )(\d+)/);
      if (match) { clearTimeout(timer); resolve(Number(match[1])); }
    });
    child.stderr.resume();
  });
  return { child, ready };
}

async function waitFor(port) {
  for (let i = 0; i < 50; i++) {
    try {
      await fetch(`http://127.0.0.1:${port}/`);
      return true;
    } catch (e) {
      await new Promise(r => setTimeout(r, 100));
    }
  }
  return false;
}

// Rohe Anfrage, damit ungültige Pfade unverändert gesendet werden.
function raw(port, path, method = "GET", body = "") {
  return new Promise((resolve, reject) => {
    import("http").then(({ request }) => {
      const req = request({ host: "127.0.0.1", port, path, method,
        headers: { "Content-Type": "application/x-www-form-urlencoded",
          "Content-Length": Buffer.byteLength(body) } }, res => {
        let text = "";
        res.on("data", c => text += c);
        res.on("end", () => resolve({ status: res.statusCode, text }));
      });
      req.setTimeout(5000, () => req.destroy(new Error("Request timeout")));
      req.on("error", reject);
      req.end(body);
    });
  });
}

// Ohne Content-Length gesendet: Die Anfrage bleibt offen, der Server muss trotzdem früh mit 413 antworten.
function chunkedPost(port, chunks) {
  return new Promise((resolve, reject) => {
    const req = request({ host: "127.0.0.1", port, path: "/", method: "POST",
      headers: { "Content-Type": "application/x-www-form-urlencoded" } }, res => {
      let text = "";
      res.on("data", c => text += c);
      res.on("end", () => { req.destroy(); resolve({ status: res.statusCode, text }); });
    });
    req.setTimeout(5000, () => req.destroy(new Error("Request timeout")));
    req.on("error", err => reject(err));
    for (const c of chunks) req.write(c);
  });
}

const cgi = start("tools/cgi/server.mjs");
const ch = start("tools/ch-server.mjs");
const broken = start("tools/cgi/server.mjs", { CGI_HANDLER: join(tmp, "fehlt.mjs") });
try {
  const [cgiPort, chPort, brokenPort] = await Promise.all([cgi.ready, ch.ready, broken.ready]);
  const cgiUp = await waitFor(cgiPort);
  const chUp = await waitFor(chPort);
  check("CGI-Server startet", cgiUp);
  check("Vorschau-Server startet", chUp);

  if (await waitFor(brokenPort)) {
    const first = await raw(brokenPort, "/");
    check("CGI-Prozessfehler gibt 500 statt Absturz", first.status === 500);
    const second = await raw(brokenPort, "/");
    check("Server läuft nach CGI-Prozessfehler weiter", second.status === 500);
  }

  if (cgiUp) {
    const early = await chunkedPost(cgiPort, Array.from({ length: 5 }, () => "x".repeat(16 * 1024)));
    check("zu große Nachricht ohne Content-Length gibt früh 413", early.status === 413);
  }

  if (cgiUp) {
    const bad = await raw(cgiPort, "/%E0%A4%A");
    check("ungültige Kodierung gibt 400 statt Absturz", bad.status === 400);
    const alive = await raw(cgiPort, "/");
    check("Server läuft nach ungültiger Anfrage weiter", alive.status === 200);

    const big = await raw(cgiPort, "/", "POST", "message=" + "x".repeat(70 * 1024));
    check("zu große Nachricht gibt 413", big.status === 413);

    const trav = await raw(cgiPort, "/%2e%2e/%2e%2e/package.json");
    check("Pfad mit .. wird nicht ausgeliefert", trav.status !== 200);

    const good = await raw(cgiPort, "/", "POST", "name=Test&message=Hallo");
    check("normale Nachricht wird angenommen", good.status === 200 && /Danke/.test(good.text));
  }

  if (chUp) {
    const trav = await raw(chPort, "/%2e%2e/tools/ch-server.mjs");
    check("Vorschau: Pfad außerhalb docs/ gesperrt", trav.status === 403 || trav.status === 404);
    const home = await raw(chPort, "/");
    check("Vorschau: docs/index.html wird ausgeliefert", home.status === 200);
  }
} finally {
  cgi.child.kill();
  ch.child.kill();
  broken.child.kill();
}

const mailFile = join(tmp, "mail.json");
writeFileSync(mailFile, JSON.stringify({
  to: "anna@example.de\r\nBcc: spion@example.de", subject: "Test", body: "Hallo"
}));
const injected = spawnSync(process.execPath, [join(root, "tools/email/send.mjs"), mailFile], {
  cwd: root, encoding: "utf8", env: { ...process.env, GMAIL_ACCESS_TOKEN: "" }
});
check("Mail: Zeilenumbruch im Empfänger wird abgelehnt", injected.status === 1 &&
  /Zeilenumbruch/.test(injected.stderr));

writeFileSync(mailFile, JSON.stringify({ to: "anna@example.de", subject: "Test", body: "Hallo" }));
const normal = spawnSync(process.execPath, [join(root, "tools/email/send.mjs"), mailFile], {
  cwd: root, encoding: "utf8", env: { ...process.env, GMAIL_ACCESS_TOKEN: "" }
});
check("Mail: normale Nachricht bleibt Trockenlauf ohne --send", normal.status === 0 &&
  /NICHTS gesendet/.test(normal.stdout));

rmSync(tmp, { recursive: true, force: true });
console.log(ok ? "SECURITY OK" : "SECURITY FAIL");
process.exit(ok ? 0 : 1);
