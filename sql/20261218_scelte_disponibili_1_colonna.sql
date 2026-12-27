-- ============================================================================
-- PROTEINE E GUSTI ACCENDIBILI E SPEGNIBILI — FILE 1 DI 2: LA COLONNA — 18/12/2026
-- ============================================================================
--
-- COSA FA (anche per chi non conosce SQL):
--   Aggiunge a `product_choice_options` (le proteine dei Roll e dei Bowl e i
--   gusti dei dolci) la colonna `is_available`: vero = si puo' scegliere,
--   falso = sul sito compare grigia con «Esaurito». Tutte le righe di oggi
--   partono ACCESE. Decisione di Andrea del 18/12/2026: un tasto unico per
--   proteina (o gusto) nel pannello, che la spegne su tutti gli articoli.
--
--   ⚠️ Il reset delle 08:00 (app/api/cron/reset-availability) aggiorna solo
--   `products.is_available`: questa colonna NON la tocca. Una scelta spenta
--   resta spenta finche' qualcuno non la riaccende.
--
-- CHI LO LANCIA E IN CHE ORDINE:
--   Andrea, nel SQL editor di Supabase, UNA PARTE ALLA VOLTA: A0, poi A, poi B.
--   ⚠️ PRIMA che il codice nuovo vada online: il codice nuovo scrive e legge
--   questa colonna. Il codice di oggi la ignora, quindi lanciarlo prima non
--   cambia niente per i clienti.
--   Il file 2 (il Planted spento) si lancia DOPO, e solo con il codice online.
--
-- COSA DEVE RESTITUIRE OGNI PARTE:
--   A0) 1 RIGA: il numero di righe di oggi in product_choice_options e
--       colonna_esiste = false. Annota il numero: e' quello che la parte B deve
--       ritrovare.
--   A)  nessuna riga: solo l'avviso «Fatto: …». Se un controllo non torna,
--       errore in italiano e NULLA viene scritto. Rilanciarla una seconda volta
--       si ferma sul primo controllo (la colonna c'e' gia'): e' voluto.
--   B)  1 RIGA: lo stesso numero di righe della parte A0, tutte accese
--       (accese = righe, spente = 0).
--
-- COSA NON TOCCA:
--   Nessun'altra tabella. Nessuna riga viene aggiunta o tolta.
-- ============================================================================


-- ============================================================================
-- A0) SOLA LETTURA — quante righe ci sono oggi, e se la colonna esiste gia'.
-- ⚠️ DEVE RESTITUIRE 1 RIGA, con colonna_esiste = false.
-- ============================================================================
select (select count(*) from product_choice_options) as righe_oggi,
       exists (
         select 1 from information_schema.columns
          where table_schema = 'public'
            and table_name   = 'product_choice_options'
            and column_name  = 'is_available'
       ) as colonna_esiste;


-- ============================================================================
-- A) LA COLONNA — una sola transazione, con controlli prima e dopo.
-- ⚠️ Non restituisce righe: solo l'avviso «Fatto».
-- ============================================================================
begin;

do $$
declare
  v_righe_prima  bigint;
  v_righe_dopo   bigint;
  v_accese       bigint;
begin
  -- PRE-CHECK: la colonna non c'e' ancora.
  if exists (
    select 1 from information_schema.columns
     where table_schema = 'public'
       and table_name   = 'product_choice_options'
       and column_name  = 'is_available'
  ) then
    raise exception 'PRE-CHECK fallito: la colonna is_available esiste gia'' (lanciato due volte?). Transazione annullata, nulla e'' stato scritto.';
  end if;

  select count(*) into v_righe_prima from product_choice_options;
  if v_righe_prima = 0 then
    raise exception 'PRE-CHECK fallito: product_choice_options e'' vuota. Transazione annullata, nulla e'' stato scritto.';
  end if;

  -- SCRITTURA: la colonna, accesa per tutte le righe di oggi e per quelle future.
  alter table product_choice_options
    add column is_available boolean not null default true;

  comment on column product_choice_options.is_available is
    'true = la proteina (o il gusto) si puo'' scegliere. false = spenta dal pannello: sul sito grigia con «Esaurito», rifiutata al pagamento. Un tasto unico per choice_key la cambia su tutti gli articoli. Il reset delle 08:00 NON la tocca (18/12/2026).';

  -- POST-CHECK: stesse righe, tutte accese.
  select count(*) into v_righe_dopo from product_choice_options;
  if v_righe_dopo <> v_righe_prima then
    raise exception 'POST-CHECK fallito: le righe erano % e ora sono %. Transazione annullata.', v_righe_prima, v_righe_dopo;
  end if;

  select count(*) into v_accese from product_choice_options where is_available;
  if v_accese <> v_righe_prima then
    raise exception 'POST-CHECK fallito: accese % righe su %. Transazione annullata.', v_accese, v_righe_prima;
  end if;

  raise notice 'Fatto: colonna is_available aggiunta, % righe tutte accese.', v_righe_prima;
end $$;

commit;


-- ============================================================================
-- B) VERIFICA, sola lettura. ⚠️ DEVE RESTITUIRE 1 RIGA: righe = numero della
-- parte A0, accese = righe, spente = 0.
-- ============================================================================
select count(*)                                  as righe,
       count(*) filter (where is_available)      as accese,
       count(*) filter (where not is_available)  as spente
from product_choice_options;
