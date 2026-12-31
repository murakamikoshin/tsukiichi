// 審査に要る情報を App Store Connect に入れる。何度動かしても同じ結果になる(入っているものは上書き)。
//   gh workflow run asc.yml -R murakamikoshin/app-builder --ref main -f app=tsukiichi -f script=tools/asc_setup.mjs
// やること(ci/asc_setup.json の steps に書いたものだけ動かす):
//   version  : バージョン番号・著作権・リリースの仕方(審査通過後に自動)
//   info     : サブタイトル・プライバシーポリシーの URL・カテゴリ
//   text     : 説明文・キーワード・プロモーション用テキスト・サポート URL
//   age      : 年齢制限の申告(該当なし)
//   rights   : 他人のコンテンツを使っていない申告
//   price    : アプリの値段(無料)
//   avail    : 配信する国(弾幕メーカーと同じ国)
//   review   : 審査の連絡先(弾幕メーカーから写す。値は表示しない)と審査メモ
//   iap      : Pro の審査メモと審査用の画像(store/iap_pro.png)
//   shots    : スクショ(store/screenshots/1.png …)
//   build    : ci/asc_setup.json の build のビルドをバージョンに選ぶ
// 審査への提出はここではしない。
import { existsSync, readFileSync, readdirSync, statSync } from "node:fs";
import path from "node:path";
import { root, VERSION, PRO_ID, EDITABLE, findApp, get, post, patch, del, tryGet, stateOf, uploadAsset, sleep } from "./asc_lib.mjs";

const req = JSON.parse(readFileSync(path.join(root, "ci/asc_setup.json"), "utf8"));
const STEPS = new Set(req.steps || []);
const step = n => STEPS.has(n);
const copy = JSON.parse(readFileSync(path.join(root, "store/ja.json"), "utf8"));
const SITE = "https://koshinstudio.com/tsukiichi";
const SOURCE_BUNDLE = "com.koshin.danmakumaker";
const COPYRIGHT = "2026 Koshin Murakami";

let failures = 0;
async function attempt(label, fn) {
  try { const r = await fn(); console.log(`  ok  ${label}`); return r; } catch (e) { failures++; console.log(`  !   ${label}: ${e.message}`); return null; }
}

const app = await findApp();
console.log("app", app.id, app.attributes.name);
const versions = (await get(`/v1/apps/${app.id}/appStoreVersions?filter[platform]=IOS&limit=10`)).data;
const version = versions.find(v => EDITABLE.includes(stateOf(v)));
if (!version) { console.log("書き換えられるバージョンが無い:", versions.map(v => `${v.attributes.versionString} ${stateOf(v)}`).join(", ")); process.exit(1); }
console.log("version", version.id, version.attributes.versionString, stateOf(version));
const source = (await get(`/v1/apps?filter[bundleId]=${SOURCE_BUNDLE}`)).data[0];

if (step("version")) {
  console.log("== version");
  await attempt("番号・著作権・自動リリース", () => patch(`/v1/appStoreVersions/${version.id}`, { data: { type: "appStoreVersions", id: version.id,
    attributes: { versionString: VERSION, copyright: COPYRIGHT, releaseType: "AFTER_APPROVAL" } } }));
}

if (step("info")) {
  console.log("== info");
  const infos = (await get(`/v1/apps/${app.id}/appInfos`)).data;
  const info = infos.find(i => EDITABLE.includes(stateOf(i))) || infos[0];
  await attempt("カテゴリ(写真/ビデオ、ライフスタイル)", () => patch(`/v1/appInfos/${info.id}`, { data: { type: "appInfos", id: info.id, relationships: {
    primaryCategory: { data: { type: "appCategories", id: "PHOTO_AND_VIDEO" } },
    secondaryCategory: { data: { type: "appCategories", id: "LIFESTYLE" } } } } }));
  const locs = (await get(`/v1/appInfos/${info.id}/appInfoLocalizations?limit=50`)).data;
  const ja = locs.find(l => l.attributes.locale === "ja");
  const attrs = { name: copy.name, subtitle: copy.subtitle, privacyPolicyUrl: `${SITE}/privacy/` };
  await attempt("名前・サブタイトル・プライバシーポリシー", () => ja
    ? patch(`/v1/appInfoLocalizations/${ja.id}`, { data: { type: "appInfoLocalizations", id: ja.id, attributes: attrs } })
    : post("/v1/appInfoLocalizations", { data: { type: "appInfoLocalizations", attributes: { locale: "ja", ...attrs }, relationships: { appInfo: { data: { type: "appInfos", id: info.id } } } } }));
}

async function versionLoc() {
  return (await get(`/v1/appStoreVersions/${version.id}/appStoreVersionLocalizations?limit=50`)).data.find(l => l.attributes.locale === "ja");
}

if (step("text")) {
  console.log("== text");
  const ja = await versionLoc();
  // 最初のバージョンには「新機能」が無い(入れるとエラーになる)
  const attrs = { description: copy.description, keywords: copy.keywords, promotionalText: copy.promo, supportUrl: `${SITE}/contact/`, marketingUrl: "https://koshinstudio.com/" };
  await attempt("説明文・キーワード・URL", () => ja
    ? patch(`/v1/appStoreVersionLocalizations/${ja.id}`, { data: { type: "appStoreVersionLocalizations", id: ja.id, attributes: attrs } })
    : post("/v1/appStoreVersionLocalizations", { data: { type: "appStoreVersionLocalizations", attributes: { locale: "ja", ...attrs }, relationships: { appStoreVersion: { data: { type: "appStoreVersions", id: version.id } } } } }));
}

if (step("age")) {
  console.log("== age");
  const infos = (await get(`/v1/apps/${app.id}/appInfos`)).data;
  const info = infos.find(i => EDITABLE.includes(stateOf(i))) || infos[0];
  const cur = (await get(`/v1/appInfos/${info.id}/ageRatingDeclaration`)).data;
  // このアプリは、自分で撮った写真を端末の中で見るだけ。広告、チャット、投稿の公開、Web の閲覧、賭けごとなどは無い
  const none = ["alcoholTobaccoOrDrugUseOrReferences", "contests", "gamblingSimulated", "gunsOrOtherWeapons", "medicalOrTreatmentInformation",
    "profanityOrCrudeHumor", "sexualContentGraphicAndNudity", "sexualContentOrNudity", "horrorOrFearThemes", "matureOrSuggestiveThemes",
    "violenceCartoonOrFantasy", "violenceRealisticProlongedGraphicOrSadistic", "violenceRealistic"];
  const no = ["advertising", "datingAndRelationships", "gambling", "healthOrWellnessTopics", "lootBox", "messagingAndChat", "parentalControls",
    "ageAssurance", "sharedLocation", "socialMedia", "socialMediaAgeRestricted", "unrestrictedWebAccess", "userGeneratedContent"];
  const attributes = { ...Object.fromEntries(none.map(k => [k, "NONE"])), ...Object.fromEntries(no.map(k => [k, false])) };
  // API が知らない項目があればエラーになるので、今ある項目だけ送る
  for (const k of Object.keys(attributes)) if (!(k in cur.attributes)) delete attributes[k];
  await attempt("年齢制限(すべて該当なし)", () => patch(`/v1/ageRatingDeclarations/${cur.id}`, { data: { type: "ageRatingDeclarations", id: cur.id, attributes } }));
}

if (step("rights")) {
  console.log("== rights");
  await attempt("他人のコンテンツは使っていない", () => patch(`/v1/apps/${app.id}`, { data: { type: "apps", id: app.id, attributes: { contentRightsDeclaration: "DOES_NOT_USE_THIRD_PARTY_CONTENT" } } }));
}

if (step("price")) {
  console.log("== price");
  await attempt("アプリは無料", async () => {
    // 値段の表は最初から形だけある。手で決めた値段が1つでもあれば、もう入っている
    const cur = await tryGet(`/v1/apps/${app.id}/appPriceSchedule`);
    if (cur.data?.id) {
      const manual = await tryGet(`/v1/appPriceSchedules/${cur.data.id}/manualPrices?limit=5`);
      if (manual.data?.length) { console.log("      もう入っている"); return; }
    }
    let next = `/v1/apps/${app.id}/appPricePoints?filter[territory]=JPN&limit=200`, point = null;
    while (next && !point) { const r = await get(next); point = r.data.find(x => Number(x.attributes.customerPrice) === 0); next = r.links?.next; }
    if (!point) throw new Error("無料の値段が見つからない");
    await post("/v1/appPriceSchedules", { data: { type: "appPriceSchedules", relationships: {
      app: { data: { type: "apps", id: app.id } },
      baseTerritory: { data: { type: "territories", id: "JPN" } },
      manualPrices: { data: [{ type: "appPrices", id: "${p0}" }] } } },
      included: [{ type: "appPrices", id: "${p0}", attributes: { startDate: null },
        relationships: { appPricePoint: { data: { type: "appPricePoints", id: point.id } } } }] });
  });
}

async function availableTerritories(appId) {
  const first = await get(`/v1/apps/${appId}/appAvailabilityV2`);
  const out = [];
  let more = `/v2/appAvailabilities/${first.data.id}/territoryAvailabilities?limit=200&include=territory`;
  while (more) {
    const r = await get(more);
    for (const t of r.data) {
      if (!t.attributes.available) continue;
      let id = t.relationships?.territory?.data?.id;
      if (!id) { try { id = JSON.parse(Buffer.from(t.id, "base64").toString("utf8")).t; } catch { /* 形が違えば飛ばす */ } }
      if (id) out.push(id);
    }
    more = r.links?.next;
  }
  return { id: first.data.id, newTerritories: first.data.attributes.availableInNewTerritories, territories: out };
}

if (step("avail")) {
  console.log("== avail");
  await attempt("配信する国", async () => {
    const cur = await tryGet(`/v1/apps/${app.id}/appAvailabilityV2`);
    if (cur.data?.id) {
      const mine = await availableTerritories(app.id);
      console.log(`      もう入っている: ${mine.territories.length} か国 / 新しい国にも出す=${mine.newTerritories}`);
      return;
    }
    const src = await availableTerritories(source.id);
    console.log(`      弾幕メーカーと同じにする: ${src.territories.length} か国 / 新しい国にも出す=${src.newTerritories}`);
    const all = (await get("/v1/territories?limit=200")).data.map(t => t.id);
    const on = new Set(src.territories);
    console.log("      出さない国:", all.filter(t => !on.has(t)).join(",") || "(なし)");
    await post("/v2/appAvailabilities", { data: { type: "appAvailabilities", attributes: { availableInNewTerritories: !!src.newTerritories },
      relationships: { app: { data: { type: "apps", id: app.id } }, territoryAvailabilities: { data: all.map(t => ({ type: "territoryAvailabilities", id: `\${${t}}` })) } } },
      included: all.map(t => ({ type: "territoryAvailabilities", id: `\${${t}}`, attributes: { available: on.has(t) }, relationships: { territory: { data: { type: "territories", id: t } } } })) });
  });
}

if (step("review")) {
  console.log("== review");
  await attempt("審査の連絡先とメモ", async () => {
    const srcVersions = (await get(`/v1/apps/${source.id}/appStoreVersions?filter[platform]=IOS&limit=5`)).data;
    let contact = null;
    for (const v of srcVersions) {
      const d = await tryGet(`/v1/appStoreVersions/${v.id}/appStoreReviewDetail`);
      if (d.data?.attributes?.contactEmail) { contact = d.data.attributes; break; }
    }
    if (!contact) throw new Error("写す元の連絡先が無い");
    const attrs = { contactFirstName: contact.contactFirstName, contactLastName: contact.contactLastName, contactPhone: contact.contactPhone,
      contactEmail: contact.contactEmail, demoAccountRequired: false, notes: readFileSync(path.join(root, "store/review_notes.txt"), "utf8") };
    const cur = await tryGet(`/v1/appStoreVersions/${version.id}/appStoreReviewDetail`);
    if (cur.data?.id) await patch(`/v1/appStoreReviewDetails/${cur.data.id}`, { data: { type: "appStoreReviewDetails", id: cur.data.id, attributes: attrs } });
    else await post("/v1/appStoreReviewDetails", { data: { type: "appStoreReviewDetails", attributes: attrs, relationships: { appStoreVersion: { data: { type: "appStoreVersions", id: version.id } } } } });
    console.log("      連絡先は弾幕メーカーから写した(値は表示しない)");
  });
}

if (step("iap")) {
  console.log("== iap");
  const iap = (await get(`/v1/apps/${app.id}/inAppPurchasesV2?limit=50`)).data.find(p => p.attributes.productId === PRO_ID);
  if (!iap) { failures++; console.log("  !   Pro が無い"); }
  else {
    await attempt("Pro の審査メモ", () => patch(`/v2/inAppPurchases/${iap.id}`, { data: { type: "inAppPurchases", id: iap.id, attributes: {
      reviewNote: "Non-consumable. Open the gear icon (Settings) > \"Pro(買い切り)\". It unlocks any number of albums (free: one) and removes the app name from exported time-lapse videos. \"以前の購入を復元する\" on the same screen restores the purchase." } } }));
    const file = path.join(root, "store/iap_pro.png");
    if (existsSync(file)) await attempt("Pro の審査用の画像", async () => {
      const cur = await tryGet(`/v2/inAppPurchases/${iap.id}/appStoreReviewScreenshot`);
      if (cur.data?.id) {
        if (cur.data.attributes.fileSize === statSync(file).size) { console.log("      同じ画像がもう入っている"); return; }
        await del(`/v1/inAppPurchaseAppStoreReviewScreenshots/${cur.data.id}`);
      }
      await uploadAsset("/v1/inAppPurchaseAppStoreReviewScreenshots", "inAppPurchaseAppStoreReviewScreenshots", { inAppPurchaseV2: { data: { type: "inAppPurchases", id: iap.id } } }, file);
    });
    else console.log("      store/iap_pro.png が無いので、画像は入れない");
  }
}

if (step("shots")) {
  console.log("== shots");
  const dir = path.join(root, "store/screenshots");
  const files = existsSync(dir) ? readdirSync(dir).filter(f => /^\d+\.png$/.test(f)).sort((a, b) => parseInt(a) - parseInt(b)).map(f => path.join(dir, f)) : [];
  if (files.length < 3) { failures++; console.log(`  !   スクショが ${files.length} 枚しか無い`); }
  else await attempt(`スクショ ${files.length} 枚(6.9インチ)`, async () => {
    const ja = await versionLoc();
    if (!ja) throw new Error("先に text を動かす");
    const sets = (await get(`/v1/appStoreVersionLocalizations/${ja.id}/appScreenshotSets?limit=50`)).data;
    let set = sets.find(s => s.attributes.screenshotDisplayType === "APP_IPHONE_67");
    if (!set) set = (await post("/v1/appScreenshotSets", { data: { type: "appScreenshotSets", attributes: { screenshotDisplayType: "APP_IPHONE_67" },
      relationships: { appStoreVersionLocalization: { data: { type: "appStoreVersionLocalizations", id: ja.id } } } } })).data;
    for (const old of (await get(`/v1/appScreenshotSets/${set.id}/appScreenshots?limit=20`)).data) await del(`/v1/appScreenshots/${old.id}`);
    for (const f of files) await uploadAsset("/v1/appScreenshots", "appScreenshots", { appScreenshotSet: { data: { type: "appScreenshotSets", id: set.id } } }, f);
    await sleep(15e3);
    for (const s of (await get(`/v1/appScreenshotSets/${set.id}/appScreenshots?limit=20`)).data) console.log("     ", s.attributes.fileName, s.attributes.assetDeliveryState?.state, (s.attributes.assetDeliveryState?.errors || []).map(e => e.description).join(" / "));
  });
}

if (step("build")) {
  console.log("== build");
  await attempt(`ビルド ${req.build} を選ぶ`, async () => {
    const want = String(req.build);
    let build;
    for (let i = 0; i < 40; i++) {
      const b = await get(`/v1/builds?filter[app]=${app.id}&limit=20&sort=-uploadedDate&include=preReleaseVersion`);
      const pre = Object.fromEntries((b.included || []).map(p => [p.id, p.attributes.version]));
      build = b.data.find(x => x.attributes.version === want && pre[x.relationships.preReleaseVersion.data.id] === VERSION);
      if (build?.attributes.processingState === "VALID") break;
      if (build && ["FAILED", "INVALID"].includes(build.attributes.processingState)) throw new Error(`ビルド ${want} は ${build.attributes.processingState}`);
      console.log(`      ビルド ${want} を待っている: ${build?.attributes.processingState || "まだ届いていない"}`);
      await sleep(60e3);
    }
    if (build?.attributes.processingState !== "VALID") throw new Error(`ビルド ${want} が40分たっても使えない`);
    await patch(`/v1/appStoreVersions/${version.id}/relationships/build`, { data: { type: "builds", id: build.id } });
  });
}

console.log(failures ? `問題が ${failures} 件` : "全部できた");
process.exit(failures ? 1 : 0);
