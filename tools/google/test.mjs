// Tests ohne echte Zugangsdaten. Es wird nichts gesendet und nichts geoeffnet.
import { readFileSync } from "fs";
import { spawn } from "child_process";
import { fileURLToPath } from "url";
import { authUrl, configured, redirectUri, SCOPES, clearState } from "./oauth.mjs";

let ok = true;
const check = (name, cond) => {
  console.log(`${cond ? "PASS" : "FAIL"}  ${name}`);
  if (!cond) ok = false;
};

const src = readFileSync(fileURLToPath(new URL("./oauth.mjs", import.meta.url)), "utf8");
check("kein Client-ID-Wert im Code", !/GOOGLE_CLIENT_ID\s*=\s*["'][^"']+/.test(src));
check("kein Token im Code", !/ya29\./.test(src));
check("PKCE aktiv", /S256/.test(src) && /code_challenge/.test(src));
check("State aktiv", /state/.test(src));
check("Scope enthaelt gmail.send", SCOPES.includes("gmail.send"));
check("Redirect ist localhost", /^http:\/\/localhost:/.test(redirectUri()));

process.env.GOOGLE_CLIENT_ID = "test-client.apps.googleusercontent.com";
check("konfiguriert wenn ID da", configured() === true);
const url = authUrl();
check("Auth-URL gebaut", url.startsWith("https://accounts.google.com/"));
check("Auth-URL hat client_id", url.includes("test-client.apps.googleusercontent.com"));
check("Auth-URL hat PKCE", url.includes("code_challenge_method=S256"));
check("Auth-URL hat state", /state=/.test(url));
check("Auth-URL hat gmail.send", decodeURIComponent(url).includes("gmail.send"));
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

console.log(ok ? "GOOGLE-LOGIN OK" : "GOOGLE-LOGIN FAIL");
process.exit(ok ? 0 : 1);
