-- ============================================================================
-- PROTEINE E GUSTI ACCENDIBILI E SPEGNIBILI — FILE 2 DI 2: IL PLANTED TORNA,
-- SPENTO — 18/12/2026
-- ============================================================================
--
-- COSA FA (anche per chi non conosce SQL):
--   Il 18/12 il Planted Kebab e' stato tolto da tutti gli articoli (era finito).
--   Questo file lo rimette, SPENTO: sul sito si vedra' grigio con «Esaurito»
--   finche' Andrea non lo riaccende dal riquadro «Proteine» del pannello.
--   Dati di Andrea del 18/12/2026:
--     * etichetta «Planted Kebab», chiave planted, MAI preselezionato;
--     * +1,50 su Il turco, Il Greco, Il Libanese, Il Persiano, Il Siriano e sui
--       loro Bowl (compreso il Siriano Bowl); +0,00 su KM Special e KM Special Bowl;
--     * NON su L'Egiziano e Il Cipriota, ne' Roll ne' Bowl;
--     * terzo, dopo Pollo e tacchino (preselezionato) e Adana;
--     * titolo del gruppo uguale alle altre proteine dello stesso articolo;
--     * extra_dose_included falso (riga del Persiano del 18/12; spec §19 per i
--       KM Special: la dose extra vale con Pollo e Adana, non con il Planted).
--
-- COME TROVA GLI ARTICOLI (i nomi dei Bowl non sono scritti nel progetto):
--   gli articoli di categoria roll o bowl che hanno OGGI esattamente due
--   proteine, Pollo e tacchino e Adana. Devono essere 12: 6 Roll e 6 Bowl.
--   I 6 Roll si controllano PER NOME ESATTO; i due KM Special (+0,00) si
--   riconoscono per nome, «KM Special» e «KM Special Bowl». Se L'Egiziano o
--   Il Cipriota fossero fra gli articoli trovati, si ferma.
--   La posizione del Planted e' «la prima dopo le altre proteine dell'articolo»
--   (la piu' alta + 1): cosi' risulta terzo senza indovinare i numeri di oggi.
--
-- CHI LO LANCIA E IN CHE ORDINE:
--   Andrea, nel SQL editor di Supabase, UNA PARTE ALLA VOLTA: A0, poi A, poi B.
--   ⚠️ SOLO DOPO il file 1 (la colonna) E con il codice nuovo ONLINE: il codice
--   di oggi non conosce lo stato «spento» e mostrerebbe il Planted acceso.
--
-- COSA DEVE RESTITUIRE OGNI PARTE:
--   A0) i Roll e i Bowl con le loro proteine. Controlla a occhio: 12 righe con
--       «pollo_tacchino» e «adana» (6 Roll e 6 Bowl, i due KM Special compresi),
--       L'Egiziano e Il Cipriota (Roll e Bowl) senza proteine, e NESSUNA riga
--       con «planted». Controlla anche che i due KM Special si chiamino
--       «KM Special» e «KM Special Bowl»: se il Bowl ha un altro nome, fermati.
--   A)  nessuna riga: solo l'avviso «Fatto: …». Se un controllo non torna,
--       errore in italiano e NULLA viene scritto. Rilanciarla una seconda volta
--       si ferma sul primo controllo (il Planted c'e' gia'): e' voluto.
--   B)  12 RIGHE: il Planted su ogni articolo, spento, terzo; +1,50 su dieci e
--       +0,00 sui due KM Special.
--
-- COSA NON TOCCA:
--   Solo aggiunte in product_choice_options: 12 righe. Nessuna riga esistente
--   cambia, nessun'altra tabella.
-- ============================================================================


-- ============================================================================
-- A0) SOLA LETTURA — i Roll e i Bowl, con le proteine che hanno oggi.
-- ============================================================================
select p.name,
       p.category,
       p.is_in_menu,
       string_agg(o.choice_key || ' (pos. ' || o.sort_order || ', ' || o.price_delta
                  || case when o.is_default then ', preselezionata' else '' end || ')',
                  ', ' order by o.sort_order) as proteine_oggi,
       count(distinct o.choice_label) as titoli_diversi,
       min(o.choice_label) as titolo
from products p
left join product_choice_options o on o.product_id = p.id
where p.category in ('roll', 'bowl')
group by p.id, p.name, p.category, p.is_in_menu
order by p.category desc, p.name;


-- ============================================================================
-- A) LA SCRITTURA — una sola transazione, con controlli prima e dopo.
-- ⚠️ Non restituisce righe: solo l'avviso «Fatto».
-- ============================================================================
begin;

do $$
declare
  c_roll_attesi constant text[] := array['Il turco', 'Il Greco', 'Il Libanese', 'Il Persiano', 'Il Siriano', 'KM Special'];
  c_km_special  constant text[] := array['KM Special', 'KM Special Bowl'];
  v_quanti       bigint;
  v_righe_prima  bigint;
  v_righe_dopo   bigint;
  v_art          record;
  v_titolo       text;
  v_posizione    integer;
  v_nomi_roll    text[];
  v_ids          uuid[];
begin
  -- PRE-CHECK 1: il file 1 e' stato lanciato (la colonna esiste).
  if not exists (
    select 1 from information_schema.columns
     where table_schema = 'public' and table_name = 'product_choice_options' and column_name = 'is_available'
  ) then
    raise exception 'PRE-CHECK fallito: la colonna is_available non esiste. Lancia prima il file 1. Transazione annullata, nulla e'' stato scritto.';
  end if;

  -- PRE-CHECK 2: il Planted non c'e' su nessun articolo.
  select count(*) into v_quanti from product_choice_options where choice_key = 'planted';
  if v_quanti <> 0 then
    raise exception 'PRE-CHECK fallito: il Planted c''e'' gia'' su % righe (lanciato due volte?). Transazione annullata, nulla e'' stato scritto.', v_quanti;
  end if;

  select count(*) into v_righe_prima from product_choice_options;

  -- Gli articoli: roll o bowl con ESATTAMENTE due proteine, Pollo e Adana.
  -- Si tengono i loro id in una variabile: ogni controllo li rilegge da li'.
  select array_agg(p.id) into v_ids
    from products p
   where p.category in ('roll', 'bowl')
     and exists (select 1 from product_choice_options o where o.product_id = p.id and o.choice_key = 'pollo_tacchino')
     and exists (select 1 from product_choice_options o where o.product_id = p.id and o.choice_key = 'adana')
     and (select count(*) from product_choice_options o where o.product_id = p.id) = 2;
  v_ids := coalesce(v_ids, array[]::uuid[]);

  -- PRE-CHECK 3: dodici articoli, sei Roll e sei Bowl.
  v_quanti := cardinality(v_ids);
  if v_quanti <> 12 then
    raise exception 'PRE-CHECK fallito: trovati % articoli con Pollo e Adana (e nient''altro), attesi 12. Controlla la parte A0. Transazione annullata, nulla e'' stato scritto.', v_quanti;
  end if;
  select count(*) into v_quanti from products where id = any(v_ids) and category = 'roll';
  if v_quanti <> 6 then
    raise exception 'PRE-CHECK fallito: % Roll fra gli articoli trovati, attesi 6. Transazione annullata, nulla e'' stato scritto.', v_quanti;
  end if;

  -- PRE-CHECK 4: i sei Roll sono esattamente quelli attesi, per nome.
  select array_agg(name order by name) into v_nomi_roll from products where id = any(v_ids) and category = 'roll';
  if v_nomi_roll is distinct from (select array_agg(n order by n) from unnest(c_roll_attesi) n) then
    raise exception 'PRE-CHECK fallito: i Roll trovati sono % e non quelli attesi %. Transazione annullata, nulla e'' stato scritto.', v_nomi_roll, c_roll_attesi;
  end if;

  -- PRE-CHECK 5: L'Egiziano e Il Cipriota non ci sono.
  select count(*) into v_quanti from products where id = any(v_ids) and (name ilike '%egiziano%' or name ilike '%cipriota%');
  if v_quanti <> 0 then
    raise exception 'PRE-CHECK fallito: L''Egiziano o Il Cipriota sono fra gli articoli trovati (% righe). Transazione annullata, nulla e'' stato scritto.', v_quanti;
  end if;

  -- PRE-CHECK 6: i due KM Special, per nome esatto.
  select count(*) into v_quanti from products where id = any(v_ids) and name = any(c_km_special);
  if v_quanti <> 2 then
    raise exception 'PRE-CHECK fallito: trovati % articoli chiamati «KM Special» o «KM Special Bowl», attesi 2. Transazione annullata, nulla e'' stato scritto.', v_quanti;
  end if;

  -- SCRITTURA: una riga per articolo.
  for v_art in select id, name, category from products where id = any(v_ids) order by category desc, name loop
    -- PRE-CHECK 7 (per articolo): un titolo solo fra le proteine di oggi.
    select count(distinct choice_label) into v_quanti from product_choice_options where product_id = v_art.id;
    if v_quanti <> 1 then
      raise exception 'PRE-CHECK fallito: «%» ha % titoli diversi sulle proteine, atteso 1. Transazione annullata, nulla e'' stato scritto.', v_art.name, v_quanti;
    end if;
    select min(choice_label), max(sort_order) + 1
      into v_titolo, v_posizione
      from product_choice_options where product_id = v_art.id;

    insert into product_choice_options
      (product_id, choice_label, choice_key, label, price_delta, is_default, extra_dose_included, sort_order, is_available)
    values
      (v_art.id, v_titolo, 'planted', 'Planted Kebab',
       case when v_art.name = any(c_km_special) then 0.00 else 1.50 end,
       false, false, v_posizione, false);
  end loop;

  -- POST-CHECK 1: dodici righe in piu', tutte del Planted.
  select count(*) into v_righe_dopo from product_choice_options;
  if v_righe_dopo <> v_righe_prima + 12 then
    raise exception 'POST-CHECK fallito: le righe erano % e ora sono %, attese %. Transazione annullata.', v_righe_prima, v_righe_dopo, v_righe_prima + 12;
  end if;

  -- POST-CHECK 2: il Planted su dodici articoli, tutto spento, mai preselezionato.
  select count(*) into v_quanti from product_choice_options
   where choice_key = 'planted' and label = 'Planted Kebab' and is_available = false and is_default = false and extra_dose_included = false;
  if v_quanti <> 12 then
    raise exception 'POST-CHECK fallito: % righe del Planted spente e non preselezionate, attese 12. Transazione annullata.', v_quanti;
  end if;

  -- POST-CHECK 3: dieci a +1,50 e due a +0,00.
  select count(*) into v_quanti from product_choice_options where choice_key = 'planted' and price_delta = 1.50;
  if v_quanti <> 10 then
    raise exception 'POST-CHECK fallito: % righe del Planted a +1,50, attese 10. Transazione annullata.', v_quanti;
  end if;
  select count(*) into v_quanti from product_choice_options where choice_key = 'planted' and price_delta = 0.00;
  if v_quanti <> 2 then
    raise exception 'POST-CHECK fallito: % righe del Planted a +0,00, attese 2. Transazione annullata.', v_quanti;
  end if;

  -- POST-CHECK 4: su ogni articolo il Planted e' terzo (dopo le altre due).
  select count(*) into v_quanti
    from products a
   where a.id = any(v_ids)
     and ((select count(*) from product_choice_options o where o.product_id = a.id) <> 3
      or (select o.sort_order from product_choice_options o where o.product_id = a.id and o.choice_key = 'planted')
         <= (select max(o.sort_order) from product_choice_options o where o.product_id = a.id and o.choice_key <> 'planted'));
  if v_quanti <> 0 then
    raise exception 'POST-CHECK fallito: su % articoli il Planted non e'' la terza proteina. Transazione annullata.', v_quanti;
  end if;

  raise notice 'Fatto: Planted Kebab rimesso SPENTO su 12 articoli (10 a +1,50, i due KM Special a +0,00).';
end $$;

commit;


-- ============================================================================
-- B) VERIFICA, sola lettura. ⚠️ DEVE RESTITUIRE 12 RIGHE: il Planted spento
-- (disponibile = false), mai preselezionato, terzo; +1,50 su dieci, +0,00 sui
-- due KM Special.
-- ============================================================================
select p.name, p.category, o.label, o.price_delta, o.is_default, o.extra_dose_included,
       o.sort_order, o.choice_label, o.is_available as disponibile
from product_choice_options o
join products p on p.id = o.product_id
where o.choice_key = 'planted'
order by p.category desc, p.name;
