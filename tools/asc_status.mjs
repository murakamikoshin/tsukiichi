// App Store Connect の今の状態を読むだけ(何も書き換えない)。
//   gh workflow run asc.yml -R murakamikoshin/app-builder --ref main -f app=tsukiichi -f script=tools/asc_status.mjs
// 審査の連絡先は「入っているか」だけを出す(名前・電話・メールは出さない)。
import { findApp, get, tryGet, stateOf, PRO_ID } from "./asc_lib.mjs";

const filled = o => Object.fromEntries(Object.entries(o || {}).map(([k, v]) => [k, v == null || v === "" ? "(空)" : typeof v === "string" && v.length > 40 ? `${v.length}文字` : v]));

const app = await findApp();
console.log("== アプリ", app.id, JSON.stringify(filled(app.attributes)));

console.log("== アプリの情報");
const infos = (await get(`/v1/apps/${app.id}/appInfos?include=primaryCategory,secondaryCategory,primarySubcategoryOne`)).data;
for (const i of infos) {
  console.log(" info", i.id, JSON.stringify(i.attributes), "カテゴリ", i.relationships?.primaryCategory?.data?.id ?? "(なし)", "/", i.relationships?.secondaryCategory?.data?.id ?? "(なし)");
  const locs = (await get(`/v1/appInfos/${i.id}/appInfoLocalizations?limit=50`)).data;
  for (const l of locs) console.log("  ", JSON.stringify(l.attributes));
  const age = await tryGet(`/v1/appInfos/${i.id}/ageRatingDeclaration`);
  console.log("  年齢制限の申告", age.error ?? JSON.stringify(age.data?.attributes));
}

console.log("== バージョン");
const versions = (await get(`/v1/apps/${app.id}/appStoreVersions?filter[platform]=IOS&limit=10&include=build`)).data;
for (const v of versions) {
  console.log(" version", v.id, JSON.stringify(v.attributes), "build", v.relationships?.build?.data?.id ?? "(なし)");
  const locs = (await get(`/v1/appStoreVersions/${v.id}/appStoreVersionLocalizations?limit=50`)).data;
  for (const l of locs) {
    console.log("  ", JSON.stringify(filled(l.attributes)));
    const sets = (await get(`/v1/appStoreVersionLocalizations/${l.id}/appScreenshotSets?limit=50&include=appScreenshots`)).data;
    for (const s of sets) console.log("    スクショ", s.attributes.screenshotDisplayType, (s.relationships?.appScreenshots?.data || []).length, "枚");
  }
  const rd = await tryGet(`/v1/appStoreVersions/${v.id}/appStoreReviewDetail`);
  const a = rd.data?.attributes;
  console.log("  審査の連絡先", rd.error ?? (a ? `名前${a.contactFirstName ? "あり" : "なし"} 電話${a.contactPhone ? "あり" : "なし"} メール${a.contactEmail ? "あり" : "なし"} デモアカウント要=${a.demoAccountRequired} メモ${(a.notes || "").length}文字` : "(まだない)"));
}

console.log("== ビルド");
const builds = await get(`/v1/builds?filter[app]=${app.id}&limit=10&sort=-uploadedDate&include=preReleaseVersion`);
const pre = Object.fromEntries((builds.included || []).map(p => [p.id, p.attributes.version]));
for (const b of builds.data) console.log(" build", b.id, pre[b.relationships.preReleaseVersion.data.id], `(${b.attributes.version})`, b.attributes.processingState, "暗号の申告", b.attributes.usesNonExemptEncryption, "期限切れ", b.attributes.expired);

console.log("== 課金");
const iaps = (await get(`/v1/apps/${app.id}/inAppPurchasesV2?limit=50`)).data;
for (const p of iaps) {
  console.log(" iap", p.id, JSON.stringify(p.attributes));
  const locs = (await get(`/v2/inAppPurchases/${p.id}/inAppPurchaseLocalizations?limit=50`)).data;
  for (const l of locs) console.log("  ", JSON.stringify(l.attributes));
  const shot = await tryGet(`/v2/inAppPurchases/${p.id}/appStoreReviewScreenshot`);
  console.log("   審査用の画像", shot.error ?? (shot.data ? JSON.stringify({ fileName: shot.data.attributes.fileName, state: shot.data.attributes.assetDeliveryState?.state }) : "(まだない)"));
  const av = await tryGet(`/v2/inAppPurchases/${p.id}/inAppPurchaseAvailability?include=availableTerritories&limit[availableTerritories]=50`);
  console.log("   販売する国", av.error ?? `${av.data?.relationships?.availableTerritories?.meta?.paging?.total ?? "?"} か国 / 新しい国にも出す=${av.data?.attributes?.availableInNewTerritories}`);
  const ps = await tryGet(`/v2/inAppPurchases/${p.id}/iapPriceSchedule?include=baseTerritory,manualPrices`);
  console.log("   値段の基準", ps.error ?? ps.data?.relationships?.baseTerritory?.data?.id);
}
if (!iaps.find(p => p.attributes.productId === PRO_ID)) console.log(" ! Pro が見つからない");

console.log("== アプリの値段と配信する国");
const price = await tryGet(`/v1/apps/${app.id}/appPriceSchedule?include=baseTerritory,manualPrices`);
console.log(" 値段", price.error ?? `基準 ${price.data?.relationships?.baseTerritory?.data?.id ?? "(なし)"} 手で決めた値段 ${(price.included || []).filter(x => x.type === "appPrices").length} 件`);
const avail = await tryGet(`/v1/apps/${app.id}/appAvailabilityV2`);
if (avail.error) console.log(" 配信", avail.error);
else {
  let on = 0, off = [], next = `/v2/appAvailabilities/${avail.data.id}/territoryAvailabilities?limit=200&include=territory`;
  while (next) {
    const r = await get(next);
    for (const t of r.data) { if (t.attributes.available) on++; else off.push(t.relationships?.territory?.data?.id ?? "?"); }
    next = r.links?.next;
  }
  console.log(` 配信 ${on} か国 / 出していない国: ${off.join(",") || "(なし)"} / 新しい国にも出す=${avail.data.attributes.availableInNewTerritories}`);
}

console.log("== 審査への提出");
const subs = (await get(`/v1/reviewSubmissions?filter[app]=${app.id}&limit=10&include=items`)).data;
for (const s of subs) console.log(" submission", s.id, JSON.stringify(s.attributes), "項目", (s.relationships?.items?.data || []).length);
if (!subs.length) console.log(" (まだない)");

console.log("== 写しの元にするアプリ(弾幕メーカー)");
const src = (await get("/v1/apps?filter[bundleId]=com.koshin.danmakumaker")).data[0];
if (src) {
  const sv = (await get(`/v1/apps/${src.id}/appStoreVersions?filter[platform]=IOS&limit=3`)).data;
  for (const v of sv) {
    const rd = await tryGet(`/v1/appStoreVersions/${v.id}/appStoreReviewDetail`);
    console.log(" ", v.attributes.versionString, stateOf(v), "著作権", v.attributes.copyright, "連絡先", rd.data?.attributes?.contactEmail ? "あり" : "なし");
  }
  const si = (await get(`/v1/apps/${src.id}/appInfos`)).data[0];
  const age = await tryGet(`/v1/appInfos/${si.id}/ageRatingDeclaration`);
  console.log("  年齢制限の申告(項目の名前を見るため)", age.error ?? JSON.stringify(age.data?.attributes));
  const sp = await tryGet(`/v1/apps/${src.id}/appPriceSchedule?include=baseTerritory,manualPrices`);
  console.log("  値段の基準", sp.error ?? sp.data?.relationships?.baseTerritory?.data?.id);
} else console.log(" (見つからない)");
console.log("読むだけで終わり");
