-- ============================================================================
-- MENU COMBO: da 13 a 14 euro (e il KM Special da 16 a 17) — 29/11/2026
-- ============================================================================
--
-- COSA FA (anche per chi non conosce SQL):
--   Alza di 1 euro il prezzo del Menu Combo, in `combo_pricing`:
--     sei Roll        13,00 -> 14,00
--     KM Special      16,00 -> 17,00
--   Il «+3 €» che il cliente legge accanto al KM Special il sito lo calcola
--   come differenza dal prezzo piu' basso (spec §25): 17 - 14 = 3, resta uguale.
--   Decisione di Andrea del 29/11/2026.
--
-- QUANDO SI ESEGUE:
--   ⚠️ A LOCALE CHIUSO. Chi ha un combo nel carrello mentre il prezzo cambia
--   riceve «Abbiamo aggiornato il listino, controlla il tuo carrello» (§46):
--   non paga la cifra vecchia, ma deve ripassare dal carrello.
--
-- COME E' FATTO:
--   Una sola transazione. Le righe si toccano PER ID, i sette id letti da
--   Andrea con la SELECT del 29/11/2026. Prima di scrivere si verifica che
--   ogni riga abbia ancora il prezzo vecchio atteso e sia attiva; dopo, che
--   abbia il prezzo nuovo e che le righe della tabella siano ancora sette. Se
--   un solo controllo non torna, errore in italiano e NULLA viene scritto.
--   Rilanciarlo una seconda volta si ferma sul primo controllo (i prezzi non
--   sono piu' quelli vecchi): e' voluto.
--
-- COSA NON TOCCA:
--   Nessun'altra tabella e nessun'altra colonna: solo `combo_base_price` delle
--   sette righe qui sotto. Niente insert, niente delete.
--
-- IL REFERTO:
--   Il blocco di scrittura non restituisce righe. La SELECT in fondo, di sola
--   lettura, ⚠️ DEVE RESTITUIRE 7 RIGHE: sei a 14.00 e il KM Special a 17.00.
-- ============================================================================

begin;

do $$
declare
  -- id -> (nome atteso, prezzo vecchio, prezzo nuovo), dalla SELECT del 29/11.
  v_righe constant text[][] := array[
    array['5576f273-0865-4fd9-a913-22b1c8a387db', 'Il Cipriota', '13.00', '14.00'],
    array['b8086af4-0339-4b9f-899b-ab053d29d17f', 'Il Greco',    '13.00', '14.00'],
    array['65af736a-56bc-4463-ae41-931400ce824e', 'Il Libanese', '13.00', '14.00'],
    array['65084e4f-084a-46a9-bc5b-1e043d5521ca', 'Il Persiano', '13.00', '14.00'],
    array['110dcdcd-2289-4718-bca5-19f7d7dbac82', 'Il turco',    '13.00', '14.00'],
    array['33da09a1-dc28-4541-a786-63acb9fcbc3a', 'L''Egiziano', '13.00', '14.00'],
    array['88d63299-ec98-45bd-929e-b87b769c7aae', 'KM Special',  '16.00', '17.00']
  ];
  v_i         integer;
  v_id        uuid;
  v_nome      text;
  v_vecchio   numeric;
  v_nuovo     numeric;
  v_letto     numeric;
  v_attiva    boolean;
  v_nome_db   text;
  v_toccate   integer;
  v_totale_prima bigint;
  v_totale_dopo  bigint;
begin
  select count(*) into v_totale_prima from combo_pricing;
  if v_totale_prima <> 7 then
    raise exception 'PRE-CHECK fallito: combo_pricing ha % righe, attese 7. Transazione annullata, nulla e'' stato scritto.', v_totale_prima;
  end if;

  -- PRE-CHECK: ogni riga esiste, appartiene al Roll atteso, e' attiva, e ha
  -- ancora il prezzo vecchio. Si controlla l'id E il nome (metodo `o`: la
  -- fedelta', non solo il conteggio).
  for v_i in 1 .. array_length(v_righe, 1) loop
    v_id      := v_righe[v_i][1]::uuid;
    v_nome    := v_righe[v_i][2];
    v_vecchio := v_righe[v_i][3]::numeric;

    select cp.combo_base_price, cp.is_active, p.name
      into v_letto, v_attiva, v_nome_db
      from combo_pricing cp
      join products p on p.id = cp.roll_product_id
     where cp.id = v_id;

    if not found then
      raise exception 'PRE-CHECK fallito: la riga % (%) non esiste. Transazione annullata, nulla e'' stato scritto.', v_id, v_nome;
    end if;
    if v_nome_db <> v_nome then
      raise exception 'PRE-CHECK fallito: la riga % doveva essere «%» ed e'' «%». Transazione annullata, nulla e'' stato scritto.', v_id, v_nome, v_nome_db;
    end if;
    if v_attiva is not true then
      raise exception 'PRE-CHECK fallito: la riga di «%» non e'' attiva. Transazione annullata, nulla e'' stato scritto.', v_nome;
    end if;
    if v_letto <> v_vecchio then
      raise exception 'PRE-CHECK fallito: «%» costa % e non % come atteso (lanciato due volte?). Transazione annullata, nulla e'' stato scritto.', v_nome, v_letto, v_vecchio;
    end if;
  end loop;

  -- SCRITTURA: una riga per volta, per id, solo se il prezzo e' ancora quello
  -- vecchio. Ogni update deve toccare esattamente una riga.
  for v_i in 1 .. array_length(v_righe, 1) loop
    v_id      := v_righe[v_i][1]::uuid;
    v_nome    := v_righe[v_i][2];
    v_vecchio := v_righe[v_i][3]::numeric;
    v_nuovo   := v_righe[v_i][4]::numeric;

    update combo_pricing
       set combo_base_price = v_nuovo
     where id = v_id
       and combo_base_price = v_vecchio;
    get diagnostics v_toccate = row_count;

    if v_toccate <> 1 then
      raise exception 'SCRITTURA fallita: per «%» toccate % righe invece di 1. Transazione annullata, nulla e'' stato scritto.', v_nome, v_toccate;
    end if;
  end loop;

  -- POST-CHECK: ogni riga ha il prezzo nuovo, ed e' ancora attiva.
  for v_i in 1 .. array_length(v_righe, 1) loop
    v_id    := v_righe[v_i][1]::uuid;
    v_nome  := v_righe[v_i][2];
    v_nuovo := v_righe[v_i][4]::numeric;

    select combo_base_price, is_active into v_letto, v_attiva from combo_pricing where id = v_id;
    if v_letto <> v_nuovo or v_attiva is not true then
      raise exception 'POST-CHECK fallito: «%» risulta % (attiva: %), atteso % e attiva. Transazione annullata.', v_nome, v_letto, v_attiva, v_nuovo;
    end if;
  end loop;

  -- POST-CHECK: le righe della tabella sono ancora sette, e il supplemento
  -- del KM Special mostrato al cliente resta +3.
  select count(*) into v_totale_dopo from combo_pricing;
  if v_totale_dopo <> v_totale_prima then
    raise exception 'POST-CHECK fallito: combo_pricing aveva % righe e ora ne ha %. Transazione annullata.', v_totale_prima, v_totale_dopo;
  end if;

  if (select max(combo_base_price) - min(combo_base_price) from combo_pricing where is_active) <> 3 then
    raise exception 'POST-CHECK fallito: la differenza fra KM Special e prezzo base non e'' piu'' 3 euro. Transazione annullata.';
  end if;

  raise notice 'Fatto: sei Roll da 13,00 a 14,00 e KM Special da 16,00 a 17,00. Supplemento KM Special ancora +3.';
end $$;

commit;

-- ============================================================================
-- VERIFICA, sola lettura. ⚠️ Il referto DEVE avere 7 righe: sei a 14.00 e il
-- KM Special a 17.00, tutte attive.
-- ============================================================================
select p.name as roll, cp.combo_base_price as prezzo_combo, cp.is_active, cp.id
from combo_pricing cp
join products p on p.id = cp.roll_product_id
order by cp.combo_base_price, p.name;
