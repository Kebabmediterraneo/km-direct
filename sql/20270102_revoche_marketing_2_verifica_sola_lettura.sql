-- ============================================================================
-- REVOCHE DEL CONSENSO MARKETING — 2. VERIFICA (SOLA LETTURA)  (02/01/2027)
-- Non scrive niente. Si lancia dopo il file 1, e di nuovo quando serve.
-- ⚠️ Prima del file 1 si ferma con un errore: la tabella non esiste ancora.
-- ⚠️ Nessun nome e nessuna e-mail: solo numeri e OK / DA GUARDARE.
-- ============================================================================
--
-- REFERTO ATTESO: ESATTAMENTE 10 RIGHE, con la colonna `esito` tutta «OK»
-- (le righe 7 e 8 sono solo informazioni).
--   La riga 9 non è OK se un cliente ha il consenso attivo nonostante una
--   revoca uguale o successiva: può succedere se qualcuno ha cambiato
--   `customers` a mano, o se ha cambiato e-mail dopo la revoca. L'elenco
--   (file 3) lo esclude comunque.
--   La riga 10 controlla `service_role`, il ruolo con cui lavora il server del
--   sito: nemmeno lui deve poter lanciare la funzione o scrivere nella tabella.
-- ============================================================================
with
tabella as (
  select 'consensi.revoche_marketing'::regclass as t
),
funzione as (
  select 'consensi.registra_revoca_marketing(text,timestamptz,text)'::regprocedure as f
)
select 1 as n,
       'la tabella ha le 7 colonne previste'::text as controllo,
       (select count(*) from information_schema.columns
         where table_schema = 'consensi' and table_name = 'revoche_marketing')::text as valore,
       case when (select count(*) from information_schema.columns
                   where table_schema = 'consensi' and table_name = 'revoche_marketing') = 7
            then 'OK' else 'DA GUARDARE' end as esito

union all

select 2, 'protezione delle righe accesa (RLS)',
       (select c.relrowsecurity::text from pg_class c, tabella where c.oid = tabella.t),
       case when (select c.relrowsecurity from pg_class c, tabella where c.oid = tabella.t)
            then 'OK' else 'DA GUARDARE' end

union all

select 3, 'nessuna regola di accesso sulla tabella',
       (select count(*) from pg_policy p, tabella where p.polrelid = tabella.t)::text,
       case when (select count(*) from pg_policy p, tabella where p.polrelid = tabella.t) = 0
            then 'OK' else 'DA GUARDARE' end

union all

select 4, 'i ruoli pubblici non possono entrare nello schema',
       'anon: ' || has_schema_privilege('anon', 'consensi', 'usage')::text
       || ' | authenticated: ' || has_schema_privilege('authenticated', 'consensi', 'usage')::text,
       case when has_schema_privilege('anon', 'consensi', 'usage')
              or has_schema_privilege('authenticated', 'consensi', 'usage')
            then 'DA GUARDARE' else 'OK' end

union all

select 5, 'i ruoli pubblici non possono leggere ne scrivere la tabella',
       'anon: ' || has_table_privilege('anon', tabella.t, 'select, insert, update, delete')::text
       || ' | authenticated: ' || has_table_privilege('authenticated', tabella.t, 'select, insert, update, delete')::text,
       case when has_table_privilege('anon', tabella.t, 'select, insert, update, delete')
              or has_table_privilege('authenticated', tabella.t, 'select, insert, update, delete')
            then 'DA GUARDARE' else 'OK' end
  from tabella

union all

select 6, 'i ruoli pubblici non possono lanciare la funzione',
       'anon: ' || has_function_privilege('anon', funzione.f, 'execute')::text
       || ' | authenticated: ' || has_function_privilege('authenticated', funzione.f, 'execute')::text,
       case when has_function_privilege('anon', funzione.f, 'execute')
              or has_function_privilege('authenticated', funzione.f, 'execute')
            then 'DA GUARDARE' else 'OK' end
  from funzione

union all

select 7, 'revoche registrate finora',
       (select count(*) from consensi.revoche_marketing)::text,
       'informazione (0 appena creata)'

union all

select 8, 'revoche senza la prova di un consenso precedente',
       (select count(*) from consensi.revoche_marketing where consenso_dato_il is null)::text,
       'informazione'

union all

select 9, 'clienti col consenso attivo nonostante una revoca uguale o successiva',
       x.quanti::text,
       case when x.quanti = 0 then 'OK' else 'DA GUARDARE' end
  from (select count(*) as quanti
          from public.customers c
         where c.marketing_opt_in is true
           and exists (select 1 from consensi.revoche_marketing v
                        where v.email = lower(btrim(c.email))
                          and (c.marketing_opt_in_at is null
                               or v.revocata_il >= c.marketing_opt_in_at))) x

union all

select 10, 'nemmeno il server (service_role) puo lanciare la funzione o scrivere la tabella',
       'funzione: ' || has_function_privilege('service_role', funzione.f, 'execute')::text
       || ' | scrittura: ' || has_table_privilege('service_role', tabella.t, 'insert, update, delete, truncate')::text,
       case when has_function_privilege('service_role', funzione.f, 'execute')
              or has_table_privilege('service_role', tabella.t, 'insert, update, delete, truncate')
            then 'DA GUARDARE' else 'OK' end
  from funzione, tabella

 order by n;
