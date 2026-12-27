// PROTEINE E GUSTI ACCENDIBILI E SPEGNIBILI (18/12/2026) — il cuore del tasto
// del pannello e le letture che servono all'editor e alla creazione.
//
// Decisione 1 di Andrea: UN TASTO PER SCELTA, non uno per articolo. Spegnendo
// il Planted si spengono insieme tutte le sue righe di `product_choice_options`
// (una per articolo). Vale anche per i gusti dei dolci (Cheesecake, Yogurt
// turco), che stanno nella stessa tabella.
//
// La forma è quella degli altri cuori del menu (`lib/menu-visibility.js`,
// `lib/menu-options-editor.js`): il client del database ARRIVA DA FUORI (`db`),
// così una prova può passarne uno finto; il ritorno è `{ status, body }`.
//
// ⚠️ Questo modulo non scrive MAI su `products`: «tutte le scelte spente» non è
// «articolo esaurito» (decisione 5), e `products.is_available` lo rimetterebbe
// a vero il reset delle 08:00. Una scelta spenta resta spenta finché qualcuno
// non la riaccende (decisione 7): il reset non tocca questa tabella.
import { PROTEIN_KEYS } from "./menu-options.js";

const TABELLA = "product_choice_options";

function errore(status, messaggio) {
  return { status, body: { error: messaggio } };
}

// Le chiavi delle scelte spente, per far nascere spenta una scelta spenta che
// si aggiunge a un articolo (editor e creazione). Basta UNA riga spenta: dopo il
// tasto le righe di una chiave sono tutte uguali, e se non lo fossero vale
// «spenta», come mostra il riquadro del pannello.
// ⚠️ Si ricontrolla `is_available === false` anche dopo il filtro: una riga
// senza la colonna vale accesa.
export async function readOffChoiceKeys(db) {
  const { data, error } = await db.from(TABELLA).select("choice_key, is_available").eq("is_available", false);
  if (error) {
    console.error("[choice-availability] Errore lettura scelte spente:", error);
    return { ok: false };
  }
  const keys = new Set(
    (data ?? []).filter((r) => r?.is_available === false && typeof r?.choice_key === "string").map((r) => r.choice_key)
  );
  return { ok: true, keys };
}

// Il riquadro «Varianti» del pannello: una voce per scelta, in due gruppi —
// le proteine (le chiavi del tipo chiuso `protein_key`) e i gusti dei dolci
// (tutte le altre). Ogni voce: chiave, etichetta, su quanti articoli sta, se è
// accesa (tutte le righe accese) e se le righe sono in stato misto.
// L'ordine: la posizione più bassa in cui la scelta compare nei suoi articoli,
// poi l'ordine di lettura — Pollo, Adana, Planted come nel menu.
export async function readChoiceAvailabilityCore({ db }) {
  const { data, error } = await db
    .from(TABELLA)
    .select("choice_key, label, is_available, sort_order")
    .order("sort_order");
  if (error) {
    console.error("[choice-availability] Errore lettura:", error);
    return errore(500, "Errore nel caricamento delle proteine. Riprova.");
  }
  const perChiave = new Map();
  let arrivo = 0;
  for (const r of data ?? []) {
    if (typeof r?.choice_key !== "string") continue;
    const voce = perChiave.get(r.choice_key) ?? {
      key: r.choice_key,
      label: r.label,
      articoli: 0,
      spente: 0,
      posizione: Number(r.sort_order ?? 0),
      arrivo: arrivo++,
    };
    voce.articoli += 1;
    if (r.is_available === false) voce.spente += 1;
    voce.posizione = Math.min(voce.posizione, Number(r.sort_order ?? 0));
    perChiave.set(r.choice_key, voce);
  }
  const voci = [...perChiave.values()]
    .sort((a, b) => a.posizione - b.posizione || a.arrivo - b.arrivo)
    .map((v) => ({
      key: v.key,
      label: v.label,
      articoli: v.articoli,
      available: v.spente === 0,
      mixed: v.spente > 0 && v.spente < v.articoli,
    }));
  return {
    status: 200,
    body: {
      proteine: voci.filter((v) => PROTEIN_KEYS.includes(v.key)),
      gusti: voci.filter((v) => !PROTEIN_KEYS.includes(v.key)),
    },
  };
}

// Il tasto: accende o spegne una scelta su TUTTI gli articoli che l'hanno.
export async function setChoiceAvailabilityCore({ user, payload, db }) {
  const key = typeof payload?.key === "string" ? payload.key.trim() : "";
  const isAvailable = payload?.isAvailable;
  if (key === "" || typeof isAvailable !== "boolean") {
    return errore(400, "Richiesta non valida.");
  }

  const { data: righe, error: errLettura } = await db
    .from(TABELLA)
    .select("id, label, is_available")
    .eq("choice_key", key);
  if (errLettura) {
    console.error("[choice-availability] Errore lettura prima del tasto:", errLettura);
    return errore(500, "Errore nella lettura della scelta. Riprova.");
  }
  if (!righe || righe.length === 0) {
    return errore(400, `La scelta "${key}" non c'è in nessun articolo.`);
  }

  const spente = righe.filter((r) => r.is_available === false).length;
  const accesaPrima = spente === 0;
  const misto = spente > 0 && spente < righe.length;
  // Niente da fare: già tutte nello stato chiesto. Nessuna scrittura, nessun registro.
  if ((isAvailable && spente === 0) || (!isAvailable && spente === righe.length)) {
    return { status: 200, body: { key, isAvailable, articoli: righe.length } };
  }

  const { error: errScrittura } = await db.from(TABELLA).update({ is_available: isAvailable }).eq("choice_key", key);
  if (errScrittura) {
    console.error("[choice-availability] Errore scrittura:", errScrittura);
    return errore(500, "Errore nell'aggiornamento. Riprova.");
  }

  // §66: una riga nel registro delle azioni. Il registro non fa fallire il tasto.
  const { error: errLog } = await db.from("staff_action_log").insert({
    staff_identifier: `staff:${user?.email ?? "sconosciuto"}`,
    order_id: null,
    action: "modifica_disponibilita_scelta",
    detail: {
      choice_key: key,
      label: righe[0].label,
      articoli: righe.length,
      ...(misto ? { stato_misto_prima: true } : {}),
      changes: [{ field: "is_available", before: accesaPrima, after: isAvailable }],
    },
  });
  if (errLog) {
    console.error("[choice-availability] Errore staff_action_log:", errLog);
  }

  return { status: 200, body: { key, isAvailable, articoli: righe.length } };
}
