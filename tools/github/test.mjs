// Tests ohne Zugangsdaten. Nichts wird gesendet, nichts geoeffnet.
import { readFileSync } from "fs";
import { spawn } from "child_process";
import { fileURLToPath } from "url";
import { authUrl, configured, redirectUri, SCOPE, clearState } from "./oauth.mjs";

let ok = true;
const check = (name, cond) => {
  console.log(`${cond ? "PASS" : "FAIL"}  ${name}`);
  if (!cond) ok = false;
};

const src = readFileSync(fileURLToPath(new URL("./oauth.mjs", import.meta.url)), "utf8");
check("kein Client-ID-Wert im Code", !/GITHUB_CLIENT_ID\s*=\s*["'][^"']+/.test(src));
check("kein Secret-Wert im Code", !/GITHUB_CLIENT_SECRET\s*=\s*["'][^"']+/.test(src));
check("kein Token im Code", !/gho_[A-Za-z0-9]/.test(src));
check("State aktiv", /state/.test(src));
check("Scope minimal", SCOPE === "read:user");
check("Redirect lokal", /^http:\/\/localhost:/.test(redirectUri()));

process.env.GITHUB_CLIENT_ID = "testclient";
process.env.GITHUB_CLIENT_SECRET = "testsecret";
check("konfiguriert wenn beide da", configured() === true);
const url = authUrl();
check("Auth-URL gebaut", url.startsWith("https://github.com/login/oauth/authorize"));
check("Auth-URL hat client_id", url.includes("client_id=testclient"));
check("Auth-URL hat state", /state=/.test(url));
check("Auth-URL hat scope", decodeURIComponent(url).includes("read:user"));
clearState(); // keine Spuren im lokalen Ordner hinterlassen

const srv = spawn(process.execPath, [fileURLToPath(new URL("./server.mjs", import.meta.url))], {
  env: { ...process.env, PORT: "0" }, stdio: ["ignore", "pipe", "pipe"]
});
srv.stderr.resume();
const port = await new Promise(resolve => {
  let out = "";
  const timer = setTimeout(() => resolve(0), 5000);
  srv.stdout.on("data", c => {
    out += c;
    const m = out.match(/localhost:(\d+)/);
    if (m) { clearTimeout(timer); resolve(Number(m[1])); }
  });
});
check("Server nimmt freien Port (PORT=0)", port > 0);
const page = port > 0 ? await fetch(`http://127.0.0.1:${port}/`).then(r => r.status).catch(() => 0) : 0;
check("Server antwortet auf dynamischem Port", page > 0 && page < 500);
srv.kill();

console.log(ok ? "GITHUB-LOGIN OK" : "GITHUB-LOGIN FAIL");
process.exit(ok ? 0 : 1);
