// PROTEINE E GUSTI ACCENDIBILI E SPEGNIBILI (18/12/2026).
// Esegui con: node tests/scelte-disponibili.test.mjs   (exit code 0 = tutti PASS)
//
// Decisioni di Andrea del 18/12/2026:
//  1. un tasto unico per scelta (proteina o gusto dei dolci): spegnendola si
//     spegne su tutti gli articoli insieme;
//  2. sul sito una scelta spenta è grigia con «Esaurito» e non si può scegliere;
//  3. nel Menu Combo vale lo stesso; un Roll con TUTTE le proteine spente non
//     compare fra i Roll del combo, come i Roll esauriti;
//  4. se si spegne la preselezionata, nessuna resta preselezionata;
//  5. un articolo con tutte le scelte spente resta visibile con «Esaurito» e
//     non si ordina; products.is_available NON si tocca;
//  6. carrello salvato con una scelta spenta: la riga si toglie con «una scelta
//     non è più disponibile»;
//  7. una scelta spenta resta spenta: il reset delle 08:00 non la tocca.
// In più: il pagamento rifiuta una scelta spenta; l'editor non perde lo stato
// quando cancella e riscrive; il catalogo del pannello vede anche le spente;
// una scelta spenta aggiunta a un articolo nasce spenta.
//
// ⚠️ NON si prova qui: come appare a schermo (prova di Andrea); le letture vere
// del pagamento su Supabase (la loro rete è la fotografia della route). Qui si
// prova la regola pura che il pagamento usa, e che la usi.
import { readFileSync, existsSync } from "node:fs";

let failures = 0;
function assert(cond, msg) {
  console.log(`${cond ? "PASS" : "FAIL"} — ${msg}`);
  if (!cond) failures++;
}
const leggi = (p) => { try { return readFileSync(new URL(`../${p}`, import.meta.url), "utf8"); } catch { return ""; } };
// Import dinamici: prima del codice i moduli nuovi non esistono, e le prove
// devono fallire una per una invece di fermarsi alla prima riga.
async function importa(p) { try { return await import(p); } catch { return {}; } }
const scelte = await importa("../lib/menu-choices.js");
const disp = await importa("../lib/choice-availability.js");
const carrello = await import("../lib/cart-persistence.js");
const { updateProductOptionsCore } = await import("../lib/menu-options-editor.js");
const { createProductCore } = await import("../lib/menu-create.js");
const { readProteinCatalog } = await import("../lib/protein-catalog.js");

const TITOLO = "Come preferisci il tuo kebab?";
const riga = (id, key, label, extra = {}) => ({
  id, product_id: "roll-1", choice_label: TITOLO, choice_key: key, label,
  price_delta: "0.00", is_default: false, extra_dose_included: false, sort_order: 0, ...extra,
});
const POLLO = riga("op-1", "pollo_tacchino", "Pollo e tacchino", { is_default: true, sort_order: 0 });
const ADANA = riga("op-2", "adana", "Adana di manzo ed agnello", { price_delta: "4.50", sort_order: 1 });
const PLANTED = riga("op-3", "planted", "Planted Kebab", { price_delta: "1.50", sort_order: 2 });
const spenta = (r) => ({ ...r, is_available: false });
const accesa = (r) => ({ ...r, is_available: true });

// ===========================================================================
// a) IL SITO: la scelta spenta è grigia, con «Esaurito», non sceglibile (decisione 2)
// ===========================================================================
const mappa = scelte.mapChoiceRows ?? (() => []);
assert(typeof scelte.mapChoiceRows === "function", "a1) esiste la regola che porta le scelte al sito (lib/menu-choices.js)");
{
  const p = mappa([accesa(POLLO), accesa(ADANA), spenta(PLANTED)]);
  assert(p.length === 3, "a2) una scelta spenta NON sparisce: resta nell'elenco (si vede, grigia)");
  assert(p.find((x) => x.choiceKey === "planted")?.isAvailable === false, "a3) …ed è segnata spenta");
  assert(p.find((x) => x.choiceKey === "pollo_tacchino")?.isAvailable === true, "a4) le altre restano accese");
  const vecchie = mappa([POLLO, ADANA, PLANTED]);
  assert(vecchie.every((x) => x.isAvailable === true), "a5) una riga senza la colonna (codice online prima del file 1) vale ACCESA");
  const forma = p.find((x) => x.choiceKey === "adana");
  assert(forma?.id === "adana" && forma?.label === "Adana di manzo ed agnello" && forma?.priceDelta === 4.5, "a6) la forma di oggi resta uguale (id col trattino, etichetta, prezzo numero)");
  assert(mappa([riga("x", "pollo_tacchino", "P")])[0]?.id === "pollo-tacchino", "a7) id: choice_key con il trattino, come prima");
}
const pagina = leggi("app/page.js");
const config = pagina.slice(pagina.indexOf("function ProductConfigurator("), pagina.indexOf("\nfunction ", pagina.indexOf("function ProductConfigurator(") + 10));
const combo = pagina.slice(pagina.indexOf("function ComboBuilder("), pagina.indexOf("\nfunction ", pagina.indexOf("function ComboBuilder(") + 10));
assert(/disabled=\{protein\.isAvailable === false\}/.test(config), "a8) scheda Roll/Bowl: la scelta spenta ha la casella spenta");
assert(/onChange=\{\(\) => protein\.isAvailable !== false && setProteinId\(protein\.id\)\}/.test(config), "a9) …e toccarla non la sceglie");
assert(/function ProteinOptionLabel[\s\S]*?protein\.isAvailable === false[\s\S]*?Esaurito/.test(pagina), "a10) l'etichetta della scelta spenta dice «Esaurito»");
assert(/import \{ mapChoiceRows, allChoicesOff \} from "\.\.\/lib\/menu-choices";/.test(pagina), "a11) il sito importa le due regole (nome esatto: la build non se ne accorgerebbe)");
assert(/proteins:\s*\n?\s*choices\.length > 0 \? mapChoiceRows\(choices\) : undefined,/.test(pagina), "a12) le scelte del sito passano dalla regola");

// ===========================================================================
// b) NEL MENU COMBO (decisione 3)
// ===========================================================================
assert(combo.length > 0 && /disabled=\{protein\.isAvailable === false\}/.test(combo), "b1) Menu Combo: la scelta spenta ha la casella spenta");
assert(/onChange=\{\(\) => protein\.isAvailable !== false && setProteinId\(protein\.id\)\}/.test(combo), "b2) …e toccarla non la sceglie");
assert(/\(r\) => r\.isAvailable && !r\.choicesSoldOut && comboPricingByRoll\[r\.id\] !== undefined/.test(pagina), "b3) un Roll con TUTTE le proteine spente non compare fra i Roll del combo");

// ===========================================================================
// c) LA PRESELEZIONATA SPENTA (decisione 4)
// ===========================================================================
{
  const p = mappa([spenta(POLLO), accesa(ADANA), accesa(PLANTED)]);
  assert(p.every((x) => x.included === false), "c1) Pollo preselezionato ma spento → nessuna resta preselezionata");
  const q = mappa([accesa(POLLO), accesa(ADANA)]);
  assert(q.find((x) => x.choiceKey === "pollo_tacchino")?.included === true, "c2) CONTROPROVA: acceso, resta preselezionato");
  assert(q.find((x) => x.choiceKey === "adana")?.included === false, "c3) …e nessun'altra diventa preselezionata al suo posto");
}

// ===========================================================================
// d) TUTTE SPENTE: l'articolo resta visibile con «Esaurito» (decisione 5)
// ===========================================================================
const tutte = scelte.allChoicesOff ?? (() => undefined);
assert(tutte([spenta(POLLO), spenta(ADANA)]) === true, "d1) tutte spente → l'articolo non si può ordinare");
assert(tutte([accesa(POLLO), spenta(ADANA)]) === false, "d2) una accesa basta");
assert(tutte([]) === false, "d3) un articolo SENZA scelte (L'Egiziano) non è «tutte spente»");
assert(tutte([POLLO]) === false, "d4) una riga senza la colonna vale accesa");
assert(/choicesSoldOut: allChoicesOff\(choices\),/.test(pagina), "d5) il catalogo del sito segna l'articolo con tutte le scelte spente…");
assert(/isAvailable: product\.is_available,/.test(pagina), "d6) …SENZA cambiare la sua disponibilità (products.is_available, che il reset riaccende)");
const scheda = pagina.slice(pagina.indexOf("function ProductCard("), pagina.indexOf("function SimpleProductCard("));
assert(/const soldOut = product\.isAvailable === false \|\| product\.choicesSoldOut === true;/.test(scheda), "d7) la scheda Roll/Bowl mostra «Esaurito» anche con tutte le scelte spente");
assert(!/product\.isAvailable === false/.test(scheda.replace("const soldOut = product.isAvailable === false", "")), "d8) …in tutti i punti della scheda, nessuno dimenticato");
const libDisp = leggi("lib/choice-availability.js");
assert(libDisp !== "" && !/from\("products"\)/.test(libDisp), "d9) il tasto delle scelte non scrive mai su products");

// ===========================================================================
// e) IL CARRELLO SALVATO (decisione 6)
// ===========================================================================
function catalogoCon(righe, extra = {}) {
  const proteins = mappa(righe);
  const roll = {
    id: "roll-1", name: "Il Greco", isInMenu: true, isAvailable: true, basePriceValue: 8,
    choicesSoldOut: tutte(righe) === true,
    config: { basePrice: 8, proteins },
    ...extra,
  };
  return { productsById: { "roll-1": roll }, comboPricingByRoll: { "roll-1": 14 } };
}
const salvato = (ref) => ({ v: 1, items: [{ ref, quantity: 1 }] });
{
  const ref = { kind: "product", id: "roll-1", proteinLabel: "Planted Kebab", removals: [] };
  const r = carrello.restoreCart(salvato(ref), catalogoCon([accesa(POLLO), accesa(ADANA), spenta(PLANTED)]));
  assert(r.items.length === 0 && r.removed[0]?.reason === "una scelta non è più disponibile", `e1) prodotto con il Planted spento → riga tolta con «una scelta non è più disponibile» (${JSON.stringify(r.removed)})`);
  const ok = carrello.restoreCart(salvato(ref), catalogoCon([accesa(POLLO), accesa(ADANA), accesa(PLANTED)]));
  assert(ok.items.length === 1, "e2) CONTROPROVA: con il Planted acceso la riga resta");
  const tutteSpente = carrello.restoreCart(salvato(ref), catalogoCon([spenta(POLLO), spenta(ADANA), spenta(PLANTED)]));
  assert(tutteSpente.removed[0]?.reason === "una scelta non è più disponibile", "e3) tutte spente: stesso messaggio della decisione 6, non «non è più disponibile» dell'articolo");
  const refCombo = { kind: "combo", rollProductId: "roll-1", proteinLabel: "Planted Kebab", removals: [], sideLabel: "Patatine", drinkProductId: "d-1" };
  const c = carrello.restoreCart(salvato(refCombo), catalogoCon([accesa(POLLO), spenta(PLANTED)]));
  assert(c.items.length === 0 && c.removed[0]?.reason === "una scelta non è più disponibile", "e4) Menu Combo con il Planted spento → stessa regola");
}

// ===========================================================================
// f) IL PAGAMENTO rifiuta una scelta spenta
// ===========================================================================
const sceglibile = scelte.findChoosableChoice ?? (() => undefined);
assert(sceglibile([accesa(POLLO), spenta(PLANTED)], "Planted Kebab") === null, "f1) la scelta spenta non si trova: il pagamento la rifiuta");
assert(sceglibile([accesa(POLLO), spenta(PLANTED)], "Pollo e tacchino")?.id === "op-1", "f2) CONTROPROVA: quella accesa si trova");
assert(sceglibile([POLLO], "Pollo e tacchino")?.id === "op-1", "f3) una riga senza la colonna vale accesa");
assert(sceglibile([accesa(POLLO)], "Inventata") === null, "f4) un'etichetta che non c'è resta rifiutata come oggi");
const risoluzione = leggi("lib/checkout-resolve.js");
assert(/import \{ findChoosableChoice \} from "\.\/menu-choices\.js";/.test(risoluzione), "f5) il pagamento importa la regola");
const usi = risoluzione.match(/const choice = findChoosableChoice\(choices, ref\.proteinLabel\);/g) ?? [];
assert(usi.length === 2, `f6) …e la usa sia nel prodotto sia nel combo (${usi.length} su 2)`);
assert(!/choices\.find\(\(c\) => c\.label === ref\.proteinLabel\)/.test(risoluzione), "f7) non resta nessuna ricerca che ignora lo stato");

// ===========================================================================
// g) IL TASTO DEL PANNELLO: uno per scelta, su tutti gli articoli (decisione 1)
// ===========================================================================
function fakeDb(righe, { errori = {} } = {}) {
  const scritture = [];
  function esegui(st) {
    const chiave = `${st.table}.${st.op}`;
    if (errori[chiave]) return { data: null, error: errori[chiave] };
    if (st.op === "insert") { scritture.push({ tabella: st.table, op: "insert", righe: [].concat(st.payload) }); return { data: null, error: null }; }
    if (st.op === "update") { scritture.push({ tabella: st.table, op: "update", patch: st.payload, filtri: st.filters }); return { data: null, error: null }; }
    if (st.op === "delete") { scritture.push({ tabella: st.table, op: "delete", filtri: st.filters }); return { data: null, error: null }; }
    const dati = (st.table === "product_choice_options" ? righe : []).filter((r) => Object.entries(st.filters).every(([k, v]) => r[k] === v));
    return { data: dati, error: null };
  }
  function from(table) {
    const st = { table, op: "select", payload: null, filters: {} };
    const api = {
      select() { return api; },
      insert(p) { st.op = "insert"; st.payload = p; return api; },
      update(p) { st.op = "update"; st.payload = p; return api; },
      delete() { st.op = "delete"; return api; },
      eq(c, v) { st.filters[c] = v; return api; },
      order() { return api; },
      then(res, rej) { return Promise.resolve(esegui(st)).then(res, rej); },
    };
    return api;
  }
  return { from, scritture };
}
const GUSTO = { id: "g-1", product_id: "dolce-1", choice_label: "Gusto", choice_key: "baklava", label: "Baklava", price_delta: "0.00", is_default: false, extra_dose_included: false, sort_order: 0, is_available: true };
const MONDO = [
  accesa(POLLO), accesa(ADANA), accesa(PLANTED),
  { ...accesa(POLLO), id: "op-4", product_id: "bowl-1" }, { ...accesa(PLANTED), id: "op-5", product_id: "bowl-1" },
  GUSTO,
];
const UTENTE = { email: "andrea@esempio.it" };
const imposta = disp.setChoiceAvailabilityCore ?? (async () => ({ status: 0, body: {} }));
{
  const db = fakeDb(MONDO);
  const esito = await imposta({ user: UTENTE, payload: { key: "planted", isAvailable: false }, db });
  const upd = db.scritture.filter((s) => s.op === "update");
  assert(esito.status === 200, `g1) spegnere il Planted riesce (status ${esito.status}${esito.body?.error ? ": " + esito.body.error : ""})`);
  assert(upd.length === 1 && upd[0].tabella === "product_choice_options" && upd[0].filtri.choice_key === "planted" && Object.keys(upd[0].filtri).length === 1, "g2) UNA scrittura per tutti gli articoli: filtrata solo sulla scelta, non sull'articolo");
  assert(JSON.stringify(upd[0]?.patch) === '{"is_available":false}', "g3) …che cambia solo is_available");
  const log = db.scritture.find((s) => s.tabella === "staff_action_log");
  const d = log?.righe?.[0]?.detail;
  assert(log && log.righe[0].action === "modifica_disponibilita_scelta" && log.righe[0].staff_identifier === "staff:andrea@esempio.it", "g4) una riga nel registro delle azioni, con chi l'ha fatto");
  assert(d?.choice_key === "planted" && d?.label === "Planted Kebab" && d?.articoli === 2 && JSON.stringify(d?.changes) === '[{"field":"is_available","before":true,"after":false}]', `g5) …con scelta, etichetta, quanti articoli, prima e dopo (${JSON.stringify(d)})`);
}
{
  const db = fakeDb(MONDO);
  const esito = await imposta({ user: UTENTE, payload: { key: "baklava", isAvailable: false }, db });
  assert(esito.status === 200 && db.scritture.some((s) => s.op === "update" && s.filtri.choice_key === "baklava"), "g6) vale anche per i gusti dei dolci");
}
for (const [payload, msg] of [
  [{ key: "planted", isAvailable: "no" }, "g7) isAvailable non booleano"],
  [{ key: "", isAvailable: false }, "g8) scelta vuota"],
  [{ key: "inventata", isAvailable: false }, "g9) scelta che non esiste in nessun articolo"],
  [null, "g10) nessun corpo"],
]) {
  const db = fakeDb(MONDO);
  const esito = await imposta({ user: UTENTE, payload, db });
  assert(esito.status === 400 && db.scritture.length === 0, `${msg} → 400 e nessuna scrittura (status ${esito.status}, scritture ${db.scritture.length})`);
}
{
  const db = fakeDb(MONDO.map((r) => (r.choice_key === "planted" ? spenta(r) : r)));
  const esito = await imposta({ user: UTENTE, payload: { key: "planted", isAvailable: false }, db });
  assert(esito.status === 200 && db.scritture.length === 0, "g11) spegnere ciò che è già spento: nessuna scrittura e nessuna riga nel registro");
}
{
  const db = fakeDb(MONDO.map((r) => (r.id === "op-5" ? spenta(r) : r)));
  const esito = await imposta({ user: UTENTE, payload: { key: "planted", isAvailable: true }, db });
  assert(esito.status === 200 && db.scritture.some((s) => s.op === "update" && s.patch.is_available === true), "g12) stato misto (una riga spenta e una accesa): accendere le accende tutte");
}
{
  const db = fakeDb(MONDO, { errori: { "product_choice_options.update": { message: "x" } } });
  const esito = await imposta({ user: UTENTE, payload: { key: "planted", isAvailable: false }, db });
  assert(esito.status === 500 && !db.scritture.some((s) => s.tabella === "staff_action_log"), "g13) guasto nella scrittura → 500, e il registro non mente");
}

// Il riquadro «Varianti»: gruppi Roll e Bowl (proteine) e Gusti dei dolci.
const elenco = disp.readChoiceAvailabilityCore ?? (async () => ({ status: 0, body: {} }));
{
  const db = fakeDb(MONDO.map((r) => (r.id === "op-5" ? spenta(r) : r)));
  const esito = await elenco({ db });
  const pro = esito.body?.proteine ?? [], gus = esito.body?.gusti ?? [];
  assert(esito.status === 200 && JSON.stringify(pro.map((x) => x.key)) === '["pollo_tacchino","adana","planted"]', `g14) gruppo Proteine: le tre proteine, nell'ordine del menu (${JSON.stringify(pro.map((x) => x.key))})`);
  assert(JSON.stringify(gus.map((x) => x.key)) === '["baklava"]', "g15) gruppo Gusti: i gusti dei dolci");
  const pl = pro.find((x) => x.key === "planted");
  assert(pl?.available === false && pl?.mixed === true && pl?.articoli === 2 && pl?.label === "Planted Kebab", `g16) stato misto: risulta SPENTA, ed è segnalato (${JSON.stringify(pl)})`);
  assert(pro.find((x) => x.key === "pollo_tacchino")?.available === true, "g17) CONTROPROVA: tutte accese → accesa");
}

// Il riquadro nel pannello, e la rotta.
const staff = leggi("app/staff/page.js");
const menuSez = staff.slice(staff.indexOf("function MenuSection("), staff.indexOf("\nfunction ", staff.indexOf("function MenuSection(") + 10));
const ritorno = menuSez.slice(menuSez.indexOf("  return ("));
assert(/<ChoiceAvailabilityPanel \/>/.test(ritorno), "g18) la sezione Menu mostra il riquadro");
assert(ritorno.indexOf("<ChoiceAvailabilityPanel />") >= 0 && ritorno.indexOf("<ChoiceAvailabilityPanel />") < ritorno.indexOf("Nuovo articolo"), "g19) …in cima, prima di «Nuovo articolo»");
// 18/12 — decisione di Andrea: il riquadro si chiama «Varianti», non più «Proteine».
// Prima la prova diceva: il riquadro si chiama «Proteine».
const titoloRiquadro = (staff.slice(staff.indexOf("function ChoiceAvailabilityPanel()")).match(/<h2[^>]*>\s*([^<]*?)\s*<\/h2>/) ?? [])[1];
assert(titoloRiquadro === "Varianti", `g20) il riquadro si chiama «Varianti» (trovato «${titoloRiquadro}»)`);
assert(titoloRiquadro !== "Proteine", "g20b) CONTROPROVA: il titolo non è più «Proteine»");
assert(/>\s*Roll e Bowl\s*</.test(staff) && /Gusti dei dolci/.test(staff), "g20c) …e i due gruppi restano «Roll e Bowl» e «Gusti dei dolci»");
assert(/fetch\("\/api\/staff\/menu\/choice-availability"/.test(staff), "g21) …e parla con la sua rotta");
const rotta = leggi("app/api/staff/menu/choice-availability/route.js");
assert(/requireStaffSession\(\)/.test(rotta) && /export async function GET/.test(rotta) && /export async function POST/.test(rotta), "g22) la rotta esiste, legge e scrive, dietro la sessione staff");
assert(/setChoiceAvailabilityCore/.test(rotta) && /readChoiceAvailabilityCore/.test(rotta), "g23) …e usa i due cuori provati qui");

// ===========================================================================
// h) L'EDITOR NON PERDE LO STATO, e la scelta spenta aggiunta nasce spenta
// ===========================================================================
const CATALOGO = [
  { key: "pollo_tacchino", label: "Pollo e tacchino" },
  { key: "adana", label: "Adana di manzo ed agnello" },
  { key: "planted", label: "Planted Kebab" },
];
function fakeEditor(opzioniProdotto, globali) {
  const base = fakeDb(globali);
  const prodotto = { id: "roll-1", name: "Il Greco", category: "roll", is_in_menu: true, is_available: true };
  return {
    scritture: base.scritture,
    from(table) {
      const api = base.from(table);
      const sel = api.select.bind(api);
      let filtri = {};
      const eq = api.eq.bind(api);
      api.eq = (c, v) => { filtri[c] = v; return eq(c, v); };
      const maybe = () => { api.then = (res, rej) => Promise.resolve({ data: prodotto.id === filtri.id ? prodotto : null, error: null }).then(res, rej); return api; };
      if (table === "products") { api.maybeSingle = maybe; api.single = maybe; api.select = () => api; }
      else if (table !== "product_choice_options" && table !== "staff_action_log") {
        const then = api.then.bind(api);
        api.then = (res, rej) => (filtri.product_id ? Promise.resolve({ data: opzioniProdotto[table] ?? [], error: null }).then(res, rej) : then(res, rej));
      } else if (table === "product_choice_options") {
        const then = api.then.bind(api);
        api.then = (res, rej) => (filtri.product_id ? Promise.resolve({ data: opzioniProdotto[table] ?? [], error: null }).then(res, rej) : then(res, rej));
      }
      void sel;
      return api;
    },
  };
}
{
  // Il Greco ha Pollo e Adana; il Planted è spento su tutti gli altri articoli.
  const globali = [accesa(POLLO), accesa(ADANA), { ...spenta(PLANTED), id: "x-1", product_id: "bowl-1" }];
  const db = fakeEditor({ product_choice_options: [accesa(POLLO), accesa(ADANA)] }, globali);
  const esito = await updateProductOptionsCore({
    user: UTENTE,
    payload: { id: "roll-1", choiceLabel: TITOLO, proteins: [
      { key: "pollo_tacchino", price_delta: "0.00", is_default: true },
      { key: "adana", price_delta: "4.50" },
      { key: "planted", price_delta: "1.50" },
    ] },
    db,
    proteinCatalog: CATALOGO,
  });
  const ins = db.scritture.find((s) => s.op === "insert" && s.tabella === "product_choice_options")?.righe ?? [];
  assert(esito.status === 200, `h1) aggiungere il Planted al Greco riesce (status ${esito.status}${esito.body?.error ? ": " + esito.body.error : ""})`);
  assert(ins.find((r) => r.choice_key === "planted")?.is_available === false, "h2) il Planted, spento altrove, nasce SPENTO sul Greco");
  assert(ins.find((r) => r.choice_key === "pollo_tacchino")?.is_available === true && ins.find((r) => r.choice_key === "adana")?.is_available === true, "h3) Pollo e Adana, accesi, restano accesi dopo la riscrittura");
}
{
  // Si cambia solo il prezzo dell'Adana: il Pollo era spento, deve restare spento.
  const globali = [spenta(POLLO), accesa(ADANA)];
  const db = fakeEditor({ product_choice_options: [spenta(POLLO), accesa(ADANA)] }, globali);
  const esito = await updateProductOptionsCore({
    user: UTENTE,
    payload: { id: "roll-1", choiceLabel: TITOLO, proteins: [
      { key: "pollo_tacchino", price_delta: "0.00", is_default: true },
      { key: "adana", price_delta: "5.00" },
    ] },
    db,
    proteinCatalog: CATALOGO,
  });
  const ins = db.scritture.find((s) => s.op === "insert" && s.tabella === "product_choice_options")?.righe ?? [];
  assert(esito.status === 200 && ins.find((r) => r.choice_key === "pollo_tacchino")?.is_available === false, "h4) l'editor cancella e riscrive, ma il Pollo spento resta SPENTO");
}
{
  const db = fakeEditor({ product_choice_options: [accesa(POLLO), accesa(ADANA)] }, [accesa(POLLO), accesa(ADANA)]);
  const orig = db.from;
  db.from = (t) => { const api = orig(t); if (t === "product_choice_options") { const eq = api.eq; let pid = false; api.eq = (c, v) => { if (c === "product_id") pid = true; return eq(c, v); }; const th = api.then; api.then = (res, rej) => (pid ? th(res, rej) : Promise.resolve({ data: null, error: { message: "guasto" } }).then(res, rej)); } return api; };
  const esito = await updateProductOptionsCore({
    user: UTENTE,
    payload: { id: "roll-1", choiceLabel: TITOLO, proteins: [{ key: "pollo_tacchino", price_delta: "0.00", is_default: true }, { key: "adana", price_delta: "5.00" }] },
    db,
    proteinCatalog: CATALOGO,
  });
  assert(esito.status === 500 && db.scritture.length === 0, `h5) se lo stato delle scelte non si può leggere, l'editor non scrive niente (status ${esito.status}, scritture ${db.scritture.length})`);
}
{
  // Creazione di un articolo nuovo con il Planted, che è spento.
  // Database finto della creazione: nessun articolo con lo stesso nome, un
  // allergene, le righe delle proteine (il Planted spento su un altro articolo).
  const globali = [{ ...spenta(PLANTED), id: "x-1", product_id: "bowl-1" }];
  const scritture = [];
  const db = {
    scritture,
    from(table) {
      const st = { op: "select", payload: null, filters: {}, mode: null };
      const api = {
        select() { return api; }, order() { return api; }, limit() { return api; },
        eq(c, v) { st.filters[c] = v; return api; },
        insert(p) { st.op = "insert"; st.payload = p; return api; },
        update(p) { st.op = "update"; st.payload = p; return api; },
        maybeSingle() { st.mode = "maybeSingle"; return api; },
        single() { st.mode = "single"; return api; },
        then(res, rej) {
          let r = { data: null, error: null };
          if (st.op === "insert") {
            const righe = [].concat(st.payload);
            scritture.push({ tabella: table, op: "insert", righe });
            r = { data: st.mode === "single" ? { id: "nuovo-1", ...righe[0] } : righe, error: null };
          } else if (st.op === "update") {
            scritture.push({ tabella: table, op: "update", patch: st.payload });
          } else if (table === "allergens") {
            r = { data: [{ id: "a-1", label: "Glutine" }], error: null };
          } else if (table === "product_choice_options") {
            r = { data: globali.filter((g) => Object.entries(st.filters).every(([k, v]) => g[k] === v)), error: null };
          } else {
            r = { data: st.mode ? null : [], error: null };
          }
          return Promise.resolve(r).then(res, rej);
        },
      };
      return api;
    },
  };
  const esito = await createProductCore({
    user: UTENTE, storeId: "s-1", now: () => new Date("2026-12-18T10:00:00Z"), db, proteinCatalog: CATALOGO,
    payload: { category: "roll", name: "Il Nuovo", base_price: "8.00", allergenIds: ["a-1"], options: { proteins: [
      { key: "pollo_tacchino", price_delta: "0.00", is_default: true }, { key: "planted", price_delta: "1.50" },
    ], choiceLabel: TITOLO } },
  });
  const ins = db.scritture.find((s) => s.op === "insert" && s.tabella === "product_choice_options")?.righe ?? [];
  assert(ins.find((r) => r.choice_key === "planted")?.is_available === false && ins.find((r) => r.choice_key === "pollo_tacchino")?.is_available === true, `h6) un articolo NUOVO con il Planted spento: il Planted nasce spento, il Pollo acceso (status ${esito.status}${esito.body?.error ? ": " + esito.body.error : ""})`);
}

// ===========================================================================
// i) IL CATALOGO DEL PANNELLO vede anche le scelte spente
// ===========================================================================
{
  const db = fakeDb([accesa(POLLO), spenta(PLANTED)]);
  const c = await readProteinCatalog(db);
  assert(c.ok && c.catalog.some((x) => x.key === "planted"), "i1) il Planted spento resta nel catalogo: si può ancora aggiungere a un articolo");
}

// ===========================================================================
// l) IL RESET DELLE 08:00 non tocca le scelte (decisione 7)
// ===========================================================================
const reset = leggi("app/api/cron/reset-availability/route.js").replace(/\/\/.*$/gm, "");
assert(/\.from\("products"\)\s*\.update\(\{ is_available: true \}\)/.test(reset) && !/product_choice_options/.test(reset), "l1) il reset aggiorna solo products.is_available, mai le scelte");

// ===========================================================================
// m) I DUE FILE SQL
// ===========================================================================
const senzaCommenti = (s) => s.replace(/--.*$/gm, "");
const sql1 = leggi("sql/20261218_scelte_disponibili_1_colonna.sql");
assert(/alter table product_choice_options\s+add column is_available boolean not null default true;/.test(senzaCommenti(sql1)), "m1) file 1: la colonna, accesa per tutte le righe");
assert(!/\b(delete|drop|truncate|insert|update)\b/i.test(senzaCommenti(sql1)), "m2) file 1: nessuna riga aggiunta, tolta o cambiata");
const sql2 = leggi("sql/20261218_scelte_disponibili_2_planted_spento.sql");
const corpo2 = senzaCommenti(sql2);
assert(sql2 !== "" && /insert into product_choice_options/.test(corpo2), "m3) file 2: rimette il Planted");
assert(!/\b(delete|drop|alter|truncate|update)\b/i.test(corpo2), "m4) file 2: solo aggiunte, niente cancellazioni né modifiche");
assert(/'planted'/.test(corpo2) && /'Planted Kebab'/.test(corpo2) && /is_available[\s\S]{0,200}false/.test(corpo2), "m5) file 2: chiave planted, etichetta «Planted Kebab», SPENTO");
for (const nome of ["Il turco", "Il Greco", "Il Libanese", "Il Persiano", "Il Siriano", "KM Special"]) {
  assert(corpo2.includes(`'${nome}'`), `m6) file 2: «${nome}» è fra i Roll attesi`);
}
assert(/'KM Special', 'KM Special Bowl'|'KM Special Bowl', 'KM Special'/.test(corpo2) || (/'KM Special'/.test(corpo2) && /'KM Special Bowl'/.test(corpo2)), "m7) file 2: i due KM Special hanno il loro prezzo (+0,00)");
assert(/egiziano/i.test(corpo2) && /cipriota/i.test(corpo2) && /raise exception[^;]*(Egiziano|Cipriota)/i.test(corpo2), "m8) file 2: L'Egiziano e Il Cipriota sono controllati: se fossero fra gli articoli scelti, si ferma");
assert(existsSync(new URL("../sql/20261218_scelte_disponibili_2_planted_spento.sql", import.meta.url)), "m9) il file 2 esiste");

console.log(failures === 0 ? "\nTUTTI I TEST PASSATI" : `\n${failures} TEST FALLITI`);
process.exitCode = failures === 0 ? 0 : 1;
