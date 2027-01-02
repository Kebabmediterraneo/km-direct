-- ============================================================================
-- I CONSENSI MARKETING ACCESI, IN NUMERI — SENZA DATI PERSONALI  (02/01/2027)
-- Sola lettura: una sola interrogazione che legge e conta. Non scrive niente.
-- ============================================================================
--
-- COSA FA (anche per chi non conosce SQL):
--   Dice quanti clienti hanno il consenso marketing acceso oggi, divisi per
--   versione della casella (v1 / v2), quanti di loro hanno un ordine pagato, e
--   fra quali date stanno i consensi. Nessun nome, nessuna e-mail, nessun
--   telefono: solo numeri e date.
--
-- ⚠️ QUESTI NUMERI NON SONO QUELLI DELL'ELENCO. Qui «cliente» è una riga di
--   `customers`, cioè un numero di telefono, e si contano anche chi non ha
--   lasciato l'e-mail e gli ordini di prova. L'elenco li toglie, quindi può
--   averne di meno.
--
-- "ORDINE PAGATO" vuol dire succeeded, refunded, partially_refunded: un ordine
--   pagato e poi rimborsato conta (decisione P2 di Andrea, 02/01/2027).
--
-- LE DUE DATE, alla mezzanotte italiana:
--   * 04/08/2026: il giorno in cui è andata online l'informativa (/privacy);
--   * 01/09/2026: il giorno in cui sono stati cancellati tutti i clienti.
--
-- COME SI ESEGUE:
--   Si incolla tutto nell'editor SQL di Supabase e si preme Run. Non ha bisogno
--   della tabella delle revoche: si può lanciare anche prima del file 1.
--   ⚠️ IL REFERTO DEVE AVERE ESATTAMENTE 15 RIGHE, numerate da 1 a 15.
--   ⚠️ Le righe 11, 12, 13, 14 e 15 hanno un valore atteso: se l'esito non è
--   «OK», fermarsi e riportarlo.
-- ============================================================================
with accesi as (
  select c.marketing_opt_in_at as quando,
         c.marketing_text_version as versione,
         exists (
           select 1 from public.orders o
            where o.customer_id = c.id
              and o.payment_status in ('succeeded', 'refunded', 'partially_refunded')
         ) as ha_pagato
    from public.customers c
   where c.marketing_opt_in is true
),
n as (
  select count(*)                                                    as tutti,
         count(*) filter (where versione = 'v1')                     as v1,
         count(*) filter (where versione = 'v2')                     as v2,
         count(*) filter (where ha_pagato)                           as pagato_tutti,
         count(*) filter (where ha_pagato and versione = 'v1')       as pagato_v1,
         count(*) filter (where ha_pagato and versione = 'v2')       as pagato_v2,
         min(quando) filter (where versione = 'v1')                  as primo_v1,
         max(quando) filter (where versione = 'v1')                  as ultimo_v1,
         min(quando) filter (where versione = 'v2')                  as primo_v2,
         max(quando) filter (where versione = 'v2')                  as ultimo_v2,
         count(*) filter (where quando < timestamp '2026-08-04 00:00' at time zone 'Europe/Rome') as prima_informativa,
         count(*) filter (where quando < timestamp '2026-09-01 00:00' at time zone 'Europe/Rome') as prima_pulizia,
         count(*) filter (where versione is null or versione not in ('v1', 'v2')) as altra_versione,
         count(*) filter (where quando is null)                      as senza_data
    from accesi
)
select r.riga, r.misura, r.valore, r.esito
  from n
 cross join lateral (values
   (1,  'consensi accesi oggi, in tutto',                       n.tutti::text,        ''),
   (2,  'consensi accesi con la casella v1',                    n.v1::text,           ''),
   (3,  'consensi accesi con la casella v2',                    n.v2::text,           ''),
   (4,  'di tutti: con almeno un ordine pagato',                n.pagato_tutti::text, ''),
   (5,  'dei v1: con almeno un ordine pagato',                  n.pagato_v1::text,    ''),
   (6,  'dei v2: con almeno un ordine pagato',                  n.pagato_v2::text,    ''),
   (7,  'v1: consenso più vecchio (ora italiana)',
        coalesce(to_char(n.primo_v1 at time zone 'Europe/Rome', 'DD/MM/YYYY HH24:MI'), 'nessuno'), ''),
   (8,  'v1: consenso più recente (ora italiana)',
        coalesce(to_char(n.ultimo_v1 at time zone 'Europe/Rome', 'DD/MM/YYYY HH24:MI'), 'nessuno'), ''),
   (9,  'v2: consenso più vecchio (ora italiana)',
        coalesce(to_char(n.primo_v2 at time zone 'Europe/Rome', 'DD/MM/YYYY HH24:MI'), 'nessuno'), ''),
   (10, 'v2: consenso più recente (ora italiana)',
        coalesce(to_char(n.ultimo_v2 at time zone 'Europe/Rome', 'DD/MM/YYYY HH24:MI'), 'nessuno'), ''),
   (11, 'consensi accesi con data prima del 04/08/2026 (atteso 0)',
        n.prima_informativa::text, case when n.prima_informativa = 0 then 'OK' else 'DA GUARDARE' end),
   (12, 'consensi accesi con data prima del 01/09/2026 (atteso 0)',
        n.prima_pulizia::text,     case when n.prima_pulizia = 0 then 'OK' else 'DA GUARDARE' end),
   (13, 'consensi accesi senza versione, o con una versione diversa da v1 e v2 (atteso 0)',
        n.altra_versione::text,    case when n.altra_versione = 0 then 'OK' else 'DA GUARDARE' end),
   (14, 'consensi accesi senza data: le righe 11 e 12 non li vedrebbero (atteso 0)',
        n.senza_data::text,        case when n.senza_data = 0 then 'OK' else 'DA GUARDARE' end),
   (15, 'controllo: v1 + v2 + riga 13 deve dare il totale della riga 1',
        (n.v1 + n.v2 + n.altra_versione)::text,
        case when n.v1 + n.v2 + n.altra_versione = n.tutti then 'OK' else 'DA GUARDARE' end)
 ) as r(riga, misura, valore, esito)
 order by r.riga;
