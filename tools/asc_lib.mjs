// App Store Connect API を呼ぶための共通部分。鍵は環境変数で受け取る(app-builder の asc.yml が渡す)。
//   ASC_KEY_ID / ASC_ISSUER_ID / ASC_KEY_PATH(.p8 のパス)
// このリポジトリは公開なので、ログに個人の情報(審査の連絡先の名前・電話・メール)を出さない。
import { createSign, createHash } from "node:crypto";
import { readFileSync } from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

export const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
export const BUNDLE = "com.koshin.tsukiichi";
export const PRO_ID = "com.koshin.tsukiichi.pro";
export const VERSION = "1.0.0";
export const EDITABLE = ["PREPARE_FOR_SUBMISSION", "DEVELOPER_REJECTED", "REJECTED", "METADATA_REJECTED"];

const { ASC_KEY_ID: kid, ASC_ISSUER_ID: iss, ASC_KEY_PATH: keyPath } = process.env;
if (!kid || !iss || !keyPath) { console.log("ASC の鍵がない"); process.exit(1); }

function token() {
  const b64 = o => Buffer.from(typeof o === "string" ? o : JSON.stringify(o)).toString("base64url");
  const now = Math.floor(Date.now() / 1000);
  const h = b64({ alg: "ES256", kid, typ: "JWT" }), b = b64({ iss, iat: now, exp: now + 1100, aud: "appstoreconnect-v1" });
  const sig = createSign("SHA256").update(`${h}.${b}`).sign({ key: readFileSync(keyPath, "utf8"), dsaEncoding: "ieee-p1363" }).toString("base64url");
  return `${h}.${b}.${sig}`;
}
let tok = token(), tokAt = Date.now();

export async function api(method, p, body) {
  if (Date.now() - tokAt > 15 * 60e3) { tok = token(); tokAt = Date.now(); }
  const url = p.startsWith("http") ? p : `https://api.appstoreconnect.apple.com${p}`;
  for (let attempt = 0; attempt < 4; attempt++) {
    const r = await fetch(url, { method, headers: { Authorization: `Bearer ${tok}`, "Content-Type": "application/json" }, body: body ? JSON.stringify(body) : undefined });
    if (r.status === 429 || r.status >= 500) { await sleep(2000 * (attempt + 1)); continue; }
    const text = await r.text();
    let json = {};
    try { json = text ? JSON.parse(text) : {}; } catch { json = { raw: text.slice(0, 300) }; }
    if (!r.ok) {
      const e = new Error(`${method} ${p.split("?")[0]} -> ${r.status}: ${(json.errors || []).map(x => x.detail || x.title).join(" / ") || json.raw || ""}`);
      e.status = r.status;
      throw e;
    }
    return json;
  }
  throw new Error(`${method} ${p}: 何度やっても失敗`);
}
export const get = p => api("GET", p), post = (p, b) => api("POST", p, b), patch = (p, b) => api("PATCH", p, b), del = p => api("DELETE", p);
export const sleep = ms => new Promise(r => setTimeout(r, ms));
/// 失敗しても 404 などは null にして先へ進む(読むだけの用途)
export const tryGet = async p => { try { return await get(p); } catch (e) { return { error: e.message }; } };

export async function findApp(bundle = BUNDLE) {
  const app = (await get(`/v1/apps?filter[bundleId]=${bundle}`)).data[0];
  if (!app) throw new Error(`アプリが見つからない: ${bundle}`);
  return app;
}
export const stateOf = x => x?.attributes?.appVersionState || x?.attributes?.appStoreState || x?.attributes?.state;

/// 画像を1枚上げる(スクショと、課金の審査用画像で同じ手順)
export async function uploadAsset(createPath, type, relationships, file) {
  const bytes = readFileSync(file);
  const res = (await post(createPath, { data: { type, attributes: { fileName: path.basename(file), fileSize: bytes.length }, relationships } })).data;
  for (const op of res.attributes.uploadOperations) {
    const headers = Object.fromEntries((op.requestHeaders || []).map(h => [h.name, h.value]));
    const r = await fetch(op.url, { method: op.method, headers, body: bytes.subarray(op.offset, op.offset + op.length) });
    if (!r.ok) throw new Error(`アップロードに失敗 ${r.status}`);
  }
  await patch(`${createPath}/${res.id}`, { data: { type, id: res.id, attributes: { uploaded: true, sourceFileChecksum: createHash("md5").update(bytes).digest("hex") } } });
  return res.id;
}
