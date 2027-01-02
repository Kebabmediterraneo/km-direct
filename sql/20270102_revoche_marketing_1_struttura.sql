-- ============================================================================
-- REVOCHE DEL CONSENSO MARKETING — 1. STRUTTURA  (proposta del 02/01/2027)
-- Lo lancia ANDREA nell'editor SQL di Supabase. Si lancia UNA VOLTA SOLA.
-- ============================================================================
--
-- PERCHÉ:
--   L'informativa (punto 11.4) dice che si conserva anche la revoca del
--   consenso. Fino a oggi il database non aveva un posto dove scriverla.
--
-- COSA CREA (anche per chi non conosce SQL):
--   1. la tabella `consensi.revoche_marketing`: una riga per ogni revoca —
--      e-mail, quando è stata chiesta, quando è stata registrata, da dove è
--      arrivata, e la copia della data e della versione dell'ultimo consenso.
--      ⚠️ CONTIENE DATI PERSONALI (l'e-mail). È chiusa: il sito non la vede;
--   2. la funzione `consensi.registra_revoca_marketing(email, quando, canale)`:
--      scrive la revoca E spegne il consenso in `customers`, insieme. Se una
--      delle due cose fallisce non resta niente a metà.
--
-- COSA NON FA:
--   Non registra nessuna revoca e non tocca nessun cliente: crea e basta.
--   Non cambia il checkout, la pulizia notturna o il registro del banner.
--
-- COME SI USA DOPO (la riga si scrive nell'editor SQL):
--   select consensi.registra_revoca_marketing(
--     'cliente@example.com', '2027-01-05 18:30 Europe/Rome', 'email');
--   ⚠️ La data è quella in cui È ARRIVATA LA RICHIESTA, con l'ora: non quella
--   in cui la si registra.
--   Canali ammessi: email, disiscrizione, telefono, di_persona.
--   La funzione risponde con una riga di testo. «consensi spenti: 0» vuol dire
--   che la revoca è registrata, ma nessun cliente con quell'e-mail aveva il
--   consenso attivo: controllare se ha ordinato con un'altra e-mail.
--
-- LE REGOLE:
--   * Chi dopo la revoca spunta di nuovo la casella ha dato un consenso NUOVO,
--     con una data successiva: quello vale, e la funzione non lo spegne.
--   * Chi riordina senza spuntare la casella NON finisce qui: il consenso si
--     spegne come oggi, ma non si scrive una revoca che non ha chiesto.
--   * Data e versione del consenso in `customers` non si cancellano: sono la
--     prova (art. 7 GDPR).
--   * La tabella NON è collegata a `customers`, di proposito: la revoca resta
--     anche se la riga del cliente viene tolta, e la pulizia non si blocca.
--   * DECISIONE DI ANDREA (02/01/2027): le revoche si conservano senza
--     scadenza, con un controllo annuale, come proposto dalla parte legale.
--     Nessuna cancellazione automatica.
--
-- SICUREZZA: tutto il file è una transazione. Se la tabella o la funzione
-- esistono già, si ferma con un errore e non cambia niente.
-- ============================================================================

begin;

-- 1. La tabella. Lo schema `consensi` esiste dal 23/11/2026.
create table consensi.revoche_marketing (
  id                bigint generated always as identity primary key,
  email             text not null check (email = lower(btrim(email)) and position('@' in email) > 1),
  revocata_il       timestamptz not null,
  registrata_il     timestamptz not null default now(),
  canale            text not null check (canale in ('email', 'disiscrizione', 'telefono', 'di_persona')),
  consenso_dato_il  timestamptz,
  versione_casella  text,
  unique (email, revocata_il)
);
revoke all on table consensi.revoche_marketing from public, anon, authenticated;
alter table consensi.revoche_marketing enable row level security;

-- 2. La funzione che registra.
create function consensi.registra_revoca_marketing(
  p_email text, p_revocata_il timestamptz, p_canale text
)
returns text
language plpgsql
set search_path = ''
as $$
declare
  v_email      text := lower(btrim(p_email));
  v_consenso   timestamptz;
  v_versione   text;
  v_scritte    bigint;
  v_spenti     bigint;
  v_successivi bigint;
begin
  if v_email is null or position('@' in v_email) < 2 then
    raise exception 'E-mail mancante o non valida. Nulla e'' stato scritto.';
  end if;
  if p_revocata_il is null or p_revocata_il > now() then
    raise exception 'Data della revoca mancante o futura. Nulla e'' stato scritto.';
  end if;
  if p_canale is null or p_canale not in ('email', 'disiscrizione', 'telefono', 'di_persona') then
    raise exception 'Canale non valido: %. Ammessi: email, disiscrizione, telefono, di_persona. Nulla e'' stato scritto.',
      coalesce(p_canale, 'vuoto');
  end if;

  -- La prova dell'ultimo consenso dato prima della revoca.
  select c.marketing_opt_in_at, c.marketing_text_version
    into v_consenso, v_versione
    from public.customers c
   where lower(btrim(c.email)) = v_email
     and c.marketing_opt_in_at <= p_revocata_il
   order by c.marketing_opt_in_at desc
   limit 1;

  insert into consensi.revoche_marketing
    (email, revocata_il, canale, consenso_dato_il, versione_casella)
  values (v_email, p_revocata_il, p_canale, v_consenso, v_versione)
  on conflict (email, revocata_il) do nothing;
  get diagnostics v_scritte = row_count;

  -- Si spegne solo il consenso dato PRIMA della revoca.
  update public.customers c
     set marketing_opt_in = false
   where lower(btrim(c.email)) = v_email
     and c.marketing_opt_in is true
     and (c.marketing_opt_in_at is null or c.marketing_opt_in_at <= p_revocata_il);
  get diagnostics v_spenti = row_count;

  select count(*) into v_successivi
    from public.customers c
   where lower(btrim(c.email)) = v_email
     and c.marketing_opt_in is true;

  return format('Revoca %s | consensi spenti: %s | consensi dati DOPO la revoca, lasciati attivi: %s',
    case when v_scritte = 1 then 'registrata' else 'gia'' presente' end,
    v_spenti, v_successivi);
end;
$$;

revoke execute on function consensi.registra_revoca_marketing(text, timestamptz, text)
  from public, anon, authenticated;

commit;

-- ============================================================================
-- REFERTO ATTESO: «Success. No rows returned». Nessun dato viene toccato.
-- Subito dopo si lancia `20270102_revoche_marketing_2_verifica_sola_lettura.sql`.
-- ============================================================================
