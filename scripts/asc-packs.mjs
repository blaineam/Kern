// Sets up Kern's in-app purchases in App Store Connect (idempotent, dry run by default).
//   node scripts/asc-packs.mjs [--apply] [--only allworlds] --shot <review screenshot png>
// `--only allworlds` touches Every World and nothing else.
// Creates Every World ($5.99) and the five $1.99 world-pack non-consumables (names + localizations, availability, price, review
// note, review screenshot) and finishes the four Player Won / Ultimate subscriptions the suite script
// created (localizations, review screenshot, 7-day free trial on yearly). Never prints keys.
import { readFileSync } from 'node:fs';
import { createHash } from 'node:crypto';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const ROCKET = process.env.ROCKET_DIR || `${process.env.HOME}/Documents/mine/Personal/Apps/_shared/rocket`;
const { loadConfig, resolveKeyPath } = await import(`${ROCKET}/lib/config.mjs`);
const { makeToken, asc, resolveApp } = await import(`${ROCKET}/lib/asc.mjs`);
const { listProducts, findProductPoint, setProductPrice, pages } = await import(`${ROCKET}/lib/iap-pricing.mjs`);

const APPLY = process.argv.includes('--apply');
const REPLACE = process.argv.includes('--replace-shot');   // delete an existing review screenshot first
const shotArg = process.argv.indexOf('--shot');
const SHOT = shotArg > 0 ? process.argv[shotArg + 1] : null;
const ROOT = join(dirname(fileURLToPath(import.meta.url)), '..');
const BUNDLE = 'com.blainemiller.Kern';

const PACKS = [
  { slug: 'openair', name: 'Open Air', worlds: 'desert, river, park' },
  { slug: 'study', name: 'The Study', worlds: 'library, print shop' },
  { slug: 'fall', name: 'Fall', worlds: 'autumn, Halloween, harvest' },
  { slug: 'winter', name: 'Winter', worlds: 'snowfall, winter, midnight' },
  { slug: 'brightdays', name: 'Bright Days', worlds: 'spring, Easter, summer, Fourth of July' },
];
const PRICE = '1.99';
const onlyArg = process.argv.indexOf('--only');
const ONLY = onlyArg > 0 ? process.argv[onlyArg + 1] : null;
// ASC locale -> xcstrings locale
const LOCALES = { 'en-US': 'en', 'de-DE': 'de', 'es-ES': 'es', 'fr-FR': 'fr', it: 'it', ja: 'ja', ko: 'ko', 'pt-BR': 'pt-BR', 'zh-Hans': 'zh-Hans' };
const BLURB = {
  'en-US': 'Optional scenery and music.', 'de-DE': 'Optionale Kulissen und Musik.', 'es-ES': 'Escenarios y música opcionales.',
  'fr-FR': 'Décors et musique en option.', it: 'Scenari e musica opzionali.', ja: 'オプションの風景と音楽。',
  ko: '선택형 풍경과 음악.', 'pt-BR': 'Cenários e músicas opcionais.', 'zh-Hans': '可选的场景与音乐。',
};
const SUB_BLURB = {
  'en-US': (t, p) => `${t}: optional, billed ${p === 'yearly' ? 'yearly' : 'monthly'}.`,
  'de-DE': (t, p) => `${t}: optional, ${p === 'yearly' ? 'jährlich' : 'monatlich'} abgerechnet.`,
  'es-ES': (t, p) => `${t}: opcional, cobro ${p === 'yearly' ? 'anual' : 'mensual'}.`,
  'fr-FR': (t, p) => `${t} : facultatif, facturé ${p === 'yearly' ? 'chaque année' : 'chaque mois'}.`,
  it: (t, p) => `${t}: facoltativo, addebito ${p === 'yearly' ? 'annuale' : 'mensile'}.`,
  ja: (t, p) => `${t}：任意、${p === 'yearly' ? '年額' : '月額'}請求。`,
  ko: (t, p) => `${t}: 선택 사항, ${p === 'yearly' ? '연간' : '월간'} 결제.`,
  'pt-BR': (t, p) => `${t}: opcional, cobrança ${p === 'yearly' ? 'anual' : 'mensal'}.`,
  'zh-Hans': (t, p) => `${t}：可选，按${p === 'yearly' ? '年' : '月'}计费。`,
};
const REVIEW_NOTE = 'Optional world pack: scenery and music only. It never changes words, rules, scores or the daily board. '
  + 'Open World Packs from the home screen (the World Packs button) or by tapping a locked world, then Unlock. '
  + 'One pack of the player\'s choice is free to claim. Restore Purchases is on the same screen. '
  + 'Optional; it helps fund features and OS/device fixes. One person maintains 24+ apps.';

// Every World: one payment for all five packs and any world added later (owner, 2026-12-31). 45 characters at most.
const ALL_BLURB = {
  'en-US': 'Every world, now and later. One payment.', 'de-DE': 'Alle Welten, auch künftige. Einmal zahlen.', 'es-ES': 'Todos los mundos y los futuros. Un solo pago.',
  'fr-FR': 'Tous les mondes, futurs compris. Un paiement.', it: 'Tutti i mondi, anche futuri. Un pagamento.', ja: '今後の追加分も含む全ワールド。お支払いは1回だけ。',
  ko: '앞으로 나올 월드까지 모두. 한 번만 결제.', 'pt-BR': 'Todos os mundos e os futuros. Pague uma vez.', 'zh-Hans': '所有世界，含日后新增。一次付费。',
};
const ALL_REVIEW_NOTE = 'One-time purchase that unlocks every world in Kern: the fifteen worlds in the five packs, and any world added to Kern later. '
  + 'It is for this app only and is not a subscription. Worlds are scenery and music only; they never change words, rules, scores or the daily board. '
  + 'To find it: tap a locked world on the home screen (for example Desert), or the gem at the top left. Every World is the first card and the first choice in the panel. '
  + 'Restore is on the same screen. Someone who already owns every pack is not offered it. '
  + 'Optional; it helps fund features and OS/device fixes. One person maintains 24+ apps.';

const strings = JSON.parse(readFileSync(join(ROOT, 'Kern/Resources/Localizable.xcstrings'), 'utf8')).strings;
// ASC needs 2+ characters; a one-character translation (Fall in ja/zh) gets the English name appended.
const localizedName = (en, asc) => { const v = strings[en]?.localizations?.[LOCALES[asc]]?.stringUnit?.value || en; return v.length < 2 ? `${v} ${en}` : v; };

const cfg = await loadConfig();
const a = asc(await makeToken({ keyPath: resolveKeyPath(cfg), keyId: cfg.ascKeyId, issuerId: cfg.ascIssuerId }));
const app = cfg.apps.find((x) => x.name === 'Kern');
const rec = await resolveApp(a, BUNDLE);
console.log(`Kern ${rec.id} ${APPLY ? 'APPLY' : 'dry run'}`);
const territories = (await pages(a, '/v1/territories?limit=200')).map((t) => t.id).filter((t) => t !== 'CHN');
const shot = SHOT ? readFileSync(SHOT) : null;

async function uploadShot(kind, ownerRel, ownerType, ownerId, existingPath) {
  if (!shot) { console.log('    (no --shot: review screenshot skipped)'); return; }
  const existing = await a.get(existingPath).catch(() => null);
  if (existing?.data?.id) {
    if (!REPLACE) { console.log('    = review screenshot present'); return; }
    if (APPLY) { await a.del(`/v1/${kind}/${existing.data.id}`); console.log('    - old review screenshot removed'); }
    else { console.log('    ~ would replace the review screenshot'); return; }
  }
  const res = (await a.post(`/v1/${kind}`, { data: { type: kind, attributes: { fileName: 'kern-world-packs.png', fileSize: shot.length },
    relationships: { [ownerRel]: { data: { type: ownerType, id: ownerId } } } } })).data;
  for (const op of res.attributes.uploadOperations || []) {
    const headers = Object.fromEntries((op.requestHeaders || []).map((h) => [h.name, h.value]));
    const r = await fetch(op.url, { method: op.method, headers, body: shot.subarray(op.offset, op.offset + op.length) });
    if (!r.ok) throw new Error(`screenshot PUT → ${r.status}`);
  }
  await a.patch(`/v1/${kind}/${res.id}`, { data: { type: kind, id: res.id, attributes: { uploaded: true, sourceFileChecksum: createHash('md5').update(shot).digest('hex') } } });
  console.log('    + review screenshot uploaded');
}

const have = await listProducts(a, rec.id);

// ---- Every World, then the five packs
const OWN = [
  { slug: 'allworlds', productId: `${BUNDLE}.allworlds`, refName: 'Every World', name: 'Every World', price: '5.99', note: ALL_REVIEW_NOTE, blurb: ALL_BLURB },
  ...PACKS.map((p) => ({ ...p, productId: `${BUNDLE}.pack.${p.slug}`, refName: `${p.name} World Pack`, price: PRICE, note: REVIEW_NOTE, blurb: BLURB })),
].filter((p) => !ONLY || p.slug === ONLY);
if (!OWN.length) throw new Error(`--only ${ONLY}: no such product`);
for (const text of Object.values(ALL_BLURB)) if (text.length > 45) throw new Error(`description over 45 characters: ${text}`);
for (const p of OWN) {
  const productId = p.productId;
  let prod = have.find((h) => h.productId === productId);
  console.log(`\n${productId}: ${prod ? `exists [${prod.state}]` : 'to create'}`);
  if (!APPLY) continue;
  if (!prod) {
    const r = (await a.post('/v2/inAppPurchases', { data: { type: 'inAppPurchases',
      attributes: { name: p.refName, productId, inAppPurchaseType: 'NON_CONSUMABLE', reviewNote: p.note, familySharable: false },
      relationships: { app: { data: { type: 'apps', id: rec.id } } } } })).data;
    prod = { kind: 'iap', id: r.id, productId };
    console.log('  + created');
  }
  const locs = await pages(a, `/v2/inAppPurchases/${prod.id}/inAppPurchaseLocalizations?limit=50`);
  for (const loc of Object.keys(LOCALES)) {
    if (locs.some((l) => l.attributes.locale === loc)) continue;
    await a.post('/v1/inAppPurchaseLocalizations', { data: { type: 'inAppPurchaseLocalizations',
      attributes: { locale: loc, name: localizedName(p.name, loc).slice(0, 30), description: p.blurb[loc].slice(0, 45) },
      relationships: { inAppPurchaseV2: { data: { type: 'inAppPurchases', id: prod.id } } } } });
  }
  try {
    await a.post('/v1/inAppPurchaseAvailabilities', { data: { type: 'inAppPurchaseAvailabilities', attributes: { availableInNewTerritories: true },
      relationships: { inAppPurchase: { data: { type: 'inAppPurchases', id: prod.id } },
        availableTerritories: { data: territories.map((id) => ({ type: 'territories', id })) } } } });
  } catch (e) { if (!/already|exist/i.test(e.message)) throw e; }
  const pt = await findProductPoint(a, prod, 'USA', p.price);
  if (!pt) throw new Error(`no USA price point at $${p.price}`);
  try { await setProductPrice(a, prod, { territory: 'USA', pricePointId: pt.id }); console.log(`  priced $${pt.customerPrice} (proceeds $${pt.proceeds})`); }
  catch (e) { if (!/already|exist|409/i.test(e.message)) throw e; console.log('  = price already set'); }
  await uploadShot('inAppPurchaseAppStoreReviewScreenshots', 'inAppPurchaseV2', 'inAppPurchases', prod.id,
    `/v2/inAppPurchases/${prod.id}/appStoreReviewScreenshot`);
}

// ---- subscriptions: finish metadata
const TITLES = { playerwon: 'Player Won', ultimate: 'Ultimate' };
for (const s of have.filter((h) => h.kind === 'sub' && !ONLY)) {
  const m = s.productId.match(/\.suite\.(playerwon|ultimate)\.(monthly|yearly)$/);
  if (!m) continue;
  const [, tier, period] = m;
  console.log(`\n${s.productId} [${s.state}]`);
  if (!APPLY) continue;
  const locs = await pages(a, `/v1/subscriptions/${s.id}/subscriptionLocalizations?limit=50`);
  for (const loc of Object.keys(LOCALES)) {
    if (locs.some((l) => l.attributes.locale === loc)) continue;
    await a.post('/v1/subscriptionLocalizations', { data: { type: 'subscriptionLocalizations',
      attributes: { locale: loc, name: `${TITLES[tier]} ${period === 'yearly' ? 'Yearly' : 'Monthly'}`.slice(0, 30),
        description: SUB_BLURB[loc](TITLES[tier], period).slice(0, 45) },
      relationships: { subscription: { data: { type: 'subscriptions', id: s.id } } } } });
  }
  await uploadShot('subscriptionAppStoreReviewScreenshots', 'subscription', 'subscriptions', s.id,
    `/v1/subscriptions/${s.id}/appStoreReviewScreenshot`);
  if (tier === 'playerwon' && period === 'yearly') {
    const offers = await pages(a, `/v1/subscriptions/${s.id}/introductoryOffers?limit=50`).catch(() => []);
    if (offers.length) console.log('  = intro offer present');
    else {
      await a.post('/v1/subscriptionIntroductoryOffers', { data: { type: 'subscriptionIntroductoryOffers',
        attributes: { duration: 'ONE_WEEK', offerMode: 'FREE_TRIAL', numberOfPeriods: 1 },
        relationships: { subscription: { data: { type: 'subscriptions', id: s.id } } } } });
      console.log('  + 7-day free trial');
    }
  }
}
if (!APPLY) console.log('\ndry run, add --apply');
