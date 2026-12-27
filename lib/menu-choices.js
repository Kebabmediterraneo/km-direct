// PROTEINE E GUSTI ACCENDIBILI E SPEGNIBILI (18/12/2026) — le regole PURE,
// senza database, usate dal sito (app/page.js), dal carrello e dal pagamento.
//
// Una «scelta» è una riga di `product_choice_options`: le proteine di Roll e
// Bowl e i gusti dei dolci (Cheesecake, Yogurt turco). La colonna
// `is_available` (file sql/20261218_scelte_disponibili_1_colonna.sql) dice se
// si può scegliere. Il pannello la cambia con un tasto unico per scelta, su
// tutti gli articoli insieme (lib/choice-availability.js).
//
// Decisioni di Andrea del 18/12/2026:
//  * una scelta spenta si VEDE, grigia con «Esaurito», e non si può scegliere;
//  * se è spenta la preselezionata, nessuna resta preselezionata;
//  * un articolo con TUTTE le scelte spente resta visibile con «Esaurito» e non
//    si ordina — senza toccare `products.is_available`, che il reset delle 08:00
//    rimetterebbe a vero;
//  * il pagamento rifiuta una scelta spenta.
//
// ⚠️ Una riga SENZA la colonna (il codice online prima del file 1) vale ACCESA:
// si guarda solo `is_available === false`, mai la sua assenza.

// La scelta è spenta solo se lo dice esplicitamente.
export function isChoiceOff(riga) {
  return riga?.is_available === false;
}

// Le righe del database nella forma che il sito usa già da prima (id col
// trattino, chiave grezza, etichetta, prezzo come numero, preselezione), più
// `isAvailable`. La preselezione vale solo se la scelta è accesa.
export function mapChoiceRows(righe) {
  return (righe ?? []).map((c) => ({
    // choice_key in DB arriva dall'ex enum protein_key (underscore, es.
    // "pollo_tacchino"); normalizzato a trattino per l'`id` già atteso dal
    // resto del codice (radio, stato, nota Planted).
    id: c.choice_key.replace(/_/g, "-"),
    // §22: la chiave grezza (underscore) si conserva per il confronto con
    // `requires_protein` dell'addon — stesso confronto del server.
    choiceKey: c.choice_key,
    label: c.label,
    priceDelta: Number(c.price_delta),
    included: c.is_default === true && !isChoiceOff(c),
    isAvailable: !isChoiceOff(c),
  }));
}

// Vero se l'articolo HA scelte e sono tutte spente. Un articolo senza scelte
// (L'Egiziano, Il Cipriota, le salse) non è mai «tutte spente».
export function allChoicesOff(righe) {
  const elenco = righe ?? [];
  return elenco.length > 0 && elenco.every(isChoiceOff);
}

// Per il pagamento: la riga con quell'etichetta, se esiste ED è accesa.
// Altrimenti null, che chi chiama tratta come oggi un'etichetta inesistente.
export function findChoosableChoice(righe, etichetta) {
  const trovata = (righe ?? []).find((c) => c.label === etichetta);
  if (!trovata || isChoiceOff(trovata)) return null;
  return trovata;
}
