-- ============================================================================
-- IL SIRIANO NEL MENU COMBO, a 14 euro — 18/12/2026
-- ============================================================================
--
-- COSA FA (anche per chi non conosce SQL):
--   Aggiunge in `combo_pricing` la riga del Roll «Il Siriano», con prezzo combo
--   14,00 e attiva, come gli altri sei Roll. Il KM Special resta a 17,00.
--   Decisione di Andrea del 18/12/2026.
--
-- PERCHE' BASTA QUESTA RIGA (letto nel codice il 18/12/2026):
--   * sul sito (app/page.js) un Roll compare al passo «1. Scegli il Roll» se e'
--     nella categoria roll, e' nel menu (is_in_menu), e' disponibile
--     (is_available) e ha una riga ATTIVA in combo_pricing. L'ordine e' quello
--     dei Roll nel menu (sort_order di products);
--   * al pagamento (lib/checkout-resolve.js, resolveCombo) il server rilegge il
--     Roll con is_available e is_in_menu veri, e la sua riga in combo_pricing
--     attiva e dello STESSO NEGOZIO (store_id). Proteine e variazioni del combo
--     sono quelle del Roll, gia' presenti perche' il Siriano si vende da solo.
--   Il Siriano e' gia' un Roll nel menu: manca solo la riga in combo_pricing.
--
-- CHI LO LANCIA E IN CHE ORDINE:
--   Andrea, nel SQL editor di Supabase, UNA PARTE ALLA VOLTA: A0, poi A, poi B.
--   Se una parte non restituisce quello che e' scritto, ci si ferma.
--   Meglio a locale chiuso, come il 29/11: non cambia il prezzo di nessun
--   carrello, ma aggiunge una scelta al Menu Combo.
--
-- COSA DEVE RESTITUIRE OGNI PARTE:
--   A0) 8 RIGHE: gli 8 Roll. 7 con il prezzo combo (sei a 14.00, KM Special a
--       17.00, tutte attive) e «Il Siriano» con le colonne del combo VUOTE.
--       Serve anche a documentare i prezzi attuali dei Roll da soli.
--   A)  nessuna riga: solo l'avviso «Fatto: …». Se un controllo non torna,
--       errore in italiano e NULLA viene scritto. Rilanciarla una seconda volta
--       si ferma sul primo controllo (il Siriano ha gia' la riga): e' voluto.
--   B)  8 RIGHE: sette a 14.00 (compreso Il Siriano) e KM Special a 17.00, tutte
--       attive.
--
-- COSA NON TOCCA:
--   Nessun'altra tabella. In combo_pricing nessuna riga esistente: si aggiunge
--   una riga sola. Niente update, niente delete.
--
-- IL NOME: «Il Siriano» e' scritto come e' nel database, letto dal menu del
-- sito il 24/11/2026 (stessa lettura del file 20261124_foto_roll_image_url.sql).
-- Le sette righe esistenti si controllano PER ID, gli stessi del file del 29/11.
-- ============================================================================


-- ============================================================================
-- A0) SOLA LETTURA — tutti i Roll, con la loro riga in combo_pricing se c'e'.
-- ⚠️ DEVE RESTITUIRE 8 RIGHE: 7 con prezzo combo, «Il Siriano» senza.
-- ============================================================================
select p.id,
       p.name,
       p.base_price        as prezzo_da_solo,
       p.is_in_menu,
       p.is_available,
       p.sort_order,
       cp.combo_base_price as prezzo_combo,
       cp.is_active        as combo_attiva,
       cp.id               as id_riga_combo
from products p
left join combo_pricing cp on cp.roll_product_id = p.id
where p.category = 'roll'
order by p.sort_order, p.name;


-- ============================================================================
-- A) LA SCRITTURA — una sola transazione, con controlli prima e dopo.
-- ⚠️ Non restituisce righe: solo l'avviso «Fatto».
-- ============================================================================
begin;

do $$
declare
  -- Le sette righe che esistono gia': id -> (nome atteso, prezzo atteso).
  -- Stessi id del file 20261129_menu_combo_da_13_a_14_euro.sql.
  v_righe constant text[][] := array[
    array['5576f273-0865-4fd9-a913-22b1c8a387db', 'Il Cipriota', '14.00'],
    array['b8086af4-0339-4b9f-899b-ab053d29d17f', 'Il Greco',    '14.00'],
    array['65af736a-56bc-4463-ae41-931400ce824e', 'Il Libanese', '14.00'],
    array['65084e4f-084a-46a9-bc5b-1e043d5521ca', 'Il Persiano', '14.00'],
    array['110dcdcd-2289-4718-bca5-19f7d7dbac82', 'Il turco',    '14.00'],
    array['33da09a1-dc28-4541-a786-63acb9fcbc3a', 'L''Egiziano', '14.00'],
    array['88d63299-ec98-45bd-929e-b87b769c7aae', 'KM Special',  '17.00']
  ];
  c_nome_siriano constant text    := 'Il Siriano';
  c_prezzo       constant numeric := 14.00;
  v_i            integer;
  v_id           uuid;
  v_nome         text;
  v_atteso       numeric;
  v_letto        numeric;
  v_attiva       boolean;
  v_nome_db      text;
  v_quanti       bigint;
  v_siriano_id   uuid;
  v_store_id     uuid;
  v_totale_prima bigint;
  v_totale_dopo  bigint;
begin
  -- PRE-CHECK 1: combo_pricing ha ancora le sette righe di oggi.
  select count(*) into v_totale_prima from combo_pricing;
  if v_totale_prima <> 7 then
    raise exception 'PRE-CHECK fallito: combo_pricing ha % righe, attese 7. Transazione annullata, nulla e'' stato scritto.', v_totale_prima;
  end if;

  -- PRE-CHECK 2: le sette righe sono quelle attese, per id E per nome, attive,
  -- con il prezzo di oggi.
  for v_i in 1 .. array_length(v_righe, 1) loop
    v_id     := v_righe[v_i][1]::uuid;
    v_nome   := v_righe[v_i][2];
    v_atteso := v_righe[v_i][3]::numeric;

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
    if v_letto <> v_atteso then
      raise exception 'PRE-CHECK fallito: «%» costa % e non % come atteso. Transazione annullata, nulla e'' stato scritto.', v_nome, v_letto, v_atteso;
    end if;
  end loop;

  -- PRE-CHECK 3: le sette righe sono tutte dello stesso negozio. Il Siriano
  -- prende quello: il server accetta il combo solo con lo store_id giusto.
  select count(distinct store_id) into v_quanti from combo_pricing;
  if v_quanti <> 1 then
    raise exception 'PRE-CHECK fallito: le righe di combo_pricing sono di % negozi diversi, atteso 1. Transazione annullata, nulla e'' stato scritto.', v_quanti;
  end if;
  select distinct store_id into v_store_id from combo_pricing;

  -- PRE-CHECK 4: Il Siriano esiste UNA SOLA VOLTA come Roll, ed e' di quel negozio.
  select count(*) into v_quanti from products where name = c_nome_siriano and category = 'roll';
  if v_quanti <> 1 then
    raise exception 'PRE-CHECK fallito: «%» compare % volte fra i Roll, attesa 1. Transazione annullata, nulla e'' stato scritto.', c_nome_siriano, v_quanti;
  end if;
  select id into v_siriano_id from products where name = c_nome_siriano and category = 'roll';
  if (select store_id from products where id = v_siriano_id) <> v_store_id then
    raise exception 'PRE-CHECK fallito: «%» e'' di un altro negozio rispetto alle righe del combo. Transazione annullata, nulla e'' stato scritto.', c_nome_siriano;
  end if;

  -- PRE-CHECK 5: Il Siriano non ha gia' una riga in combo_pricing.
  select count(*) into v_quanti from combo_pricing where roll_product_id = v_siriano_id;
  if v_quanti <> 0 then
    raise exception 'PRE-CHECK fallito: «%» ha gia'' % righe in combo_pricing (lanciato due volte?). Transazione annullata, nulla e'' stato scritto.', c_nome_siriano, v_quanti;
  end if;

  -- SCRITTURA: una riga sola. Stesse colonne delle altre: negozio, Roll,
  -- prezzo, attiva. L'id lo assegna il database.
  insert into combo_pricing (store_id, roll_product_id, combo_base_price, is_active)
  values (v_store_id, v_siriano_id, c_prezzo, true);

  -- POST-CHECK 1: le righe sono otto.
  select count(*) into v_totale_dopo from combo_pricing;
  if v_totale_dopo <> 8 then
    raise exception 'POST-CHECK fallito: combo_pricing ha % righe, attese 8. Transazione annullata.', v_totale_dopo;
  end if;

  -- POST-CHECK 2: Il Siriano ha una riga sola, a 14,00, attiva.
  select count(*) into v_quanti from combo_pricing
   where roll_product_id = v_siriano_id and combo_base_price = c_prezzo and is_active and store_id = v_store_id;
  if v_quanti <> 1 then
    raise exception 'POST-CHECK fallito: «%» non ha esattamente una riga a % attiva. Transazione annullata.', c_nome_siriano, c_prezzo;
  end if;

  -- POST-CHECK 3: le altre sette sono come prima (sei a 14,00, KM Special a 17,00).
  for v_i in 1 .. array_length(v_righe, 1) loop
    v_id     := v_righe[v_i][1]::uuid;
    v_nome   := v_righe[v_i][2];
    v_atteso := v_righe[v_i][3]::numeric;

    select combo_base_price, is_active into v_letto, v_attiva from combo_pricing where id = v_id;
    if v_letto <> v_atteso or v_attiva is not true then
      raise exception 'POST-CHECK fallito: «%» risulta % (attiva: %), atteso % e attiva. Transazione annullata.', v_nome, v_letto, v_attiva, v_atteso;
    end if;
  end loop;

  -- POST-CHECK 4: il supplemento del KM Special mostrato al cliente resta +3.
  if (select max(combo_base_price) - min(combo_base_price) from combo_pricing where is_active) <> 3 then
    raise exception 'POST-CHECK fallito: la differenza fra KM Special e prezzo base non e'' piu'' 3 euro. Transazione annullata.';
  end if;

  raise notice 'Fatto: Il Siriano nel Menu Combo a 14,00. Righe combo: 8. Supplemento KM Special ancora +3.';
end $$;

commit;


-- ============================================================================
-- B) VERIFICA, sola lettura. ⚠️ DEVE RESTITUIRE 8 RIGHE: sette a 14.00
-- (compreso Il Siriano) e KM Special a 17.00, tutte attive.
-- ============================================================================
select p.name as roll, cp.combo_base_price as prezzo_combo, cp.is_active, cp.id
from combo_pricing cp
join products p on p.id = cp.roll_product_id
order by cp.combo_base_price, p.name;
