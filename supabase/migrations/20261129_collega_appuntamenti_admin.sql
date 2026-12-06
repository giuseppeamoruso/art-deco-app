-- ============================================================
-- Collegamento appuntamenti creati dall'admin ai clienti registrati
-- ============================================================
-- Quando l'admin prenota per un numero che non trova, crea un cliente
-- "segnaposto" (is_admin_created = true, uid 'admin_client_...').
-- Se poi il cliente vero si registra con lo stesso numero, prima nasceva un
-- secondo utente e gli appuntamenti restavano sul segnaposto: il cliente non
-- li vedeva e non riceveva le notifiche.
--
-- Queste funzioni NON spostano dati da sole: lo fa solo
-- collega_appuntamenti_admin() quando viene chiamata (dall'app, per il
-- cliente che apre l'app / si registra / salva il numero).

-- Numero di telefono "pulito": solo cifre, senza prefisso +39 / 0039
create or replace function public.normalizza_telefono(t text)
returns text
language sql
immutable
as $$
  select case
    when d like '0039%' then substr(d, 5)
    when d ~ '^39[0-9]{10}$' then substr(d, 3)
    else d
  end
  from (select regexp_replace(coalesce(t, ''), '[^0-9]', '', 'g') as d) x
$$;

-- Numero utilizzabile per abbinare clienti: esclude vuoti, troppo corti/lunghi
-- e numeri finti fatti di una sola cifra ripetuta (es. 0000000000)
create or replace function public.telefono_abbinabile(t text)
returns boolean
language sql
immutable
as $$
  select coalesce(length(t) between 9 and 11 and t !~ '^([0-9])\1+$', false)
$$;

-- Cliente da usare quando l'admin prenota per un numero di telefono:
--   1) il cliente REGISTRATO con quel numero (se ce n'è esattamente uno)
--   2) altrimenti un segnaposto admin già esistente con quel numero
--   3) altrimenti null (l'app ne crea uno nuovo)
create or replace function public.trova_cliente_per_telefono(p_tel text)
returns bigint
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_tel text := normalizza_telefono(p_tel);
  v_n int;
  v_id bigint;
begin
  if not telefono_abbinabile(v_tel) then
    return null;
  end if;

  select count(*), min(id) into v_n, v_id
  from "USERS"
  where not coalesce(is_admin_created, false)
    and normalizza_telefono(telefono) = v_tel;

  if v_n = 1 then
    return v_id;
  end if;

  select id into v_id
  from "USERS"
  where coalesce(is_admin_created, false)
    and normalizza_telefono(telefono) = v_tel
  order by id
  limit 1;

  return v_id;
end;
$$;

-- Sposta sul cliente registrato (p_uid = Firebase UID) gli appuntamenti e le
-- notifiche dei segnaposto admin con lo stesso numero di telefono.
-- Se il nome del segnaposto è diverso (es. un familiare), lo aggiunge alla
-- nota dell'appuntamento ("Per: Nome Cognome") per non perdere l'informazione.
-- I segnaposto non vengono cancellati. Se più clienti registrati hanno lo
-- stesso numero l'abbinamento è ambiguo e non si fa nulla.
-- Ritorna il numero di appuntamenti spostati (0 se non c'era niente da fare).
create or replace function public.collega_appuntamenti_admin(p_uid text)
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare
  u record;
  s record;
  v_tel text;
  v_nome_u text;
  v_nome_s text;
  v_tot int := 0;
  n int;
begin
  select id, nome, cognome, telefono, is_admin_created
    into u
  from "USERS"
  where uid = p_uid;

  if not found or coalesce(u.is_admin_created, false) then
    return 0;
  end if;

  v_tel := normalizza_telefono(u.telefono);
  if not telefono_abbinabile(v_tel) then
    return 0;
  end if;

  if (select count(*) from "USERS"
      where not coalesce(is_admin_created, false)
        and normalizza_telefono(telefono) = v_tel) > 1 then
    return 0;
  end if;

  v_nome_u := lower(trim(coalesce(u.nome, '') || ' ' || coalesce(u.cognome, '')));

  for s in
    select id, nome, cognome
    from "USERS"
    where coalesce(is_admin_created, false)
      and id <> u.id
      and normalizza_telefono(telefono) = v_tel
  loop
    v_nome_s := trim(coalesce(s.nome, '') || ' ' || coalesce(s.cognome, ''));

    update "APPUNTAMENTI" a
       set user_id = u.id,
           note = case
                    when v_nome_s <> '' and lower(v_nome_s) <> v_nome_u
                      then 'Per: ' || v_nome_s || coalesce(' - ' || nullif(a.note, ''), '')
                    else a.note
                  end
     where a.user_id = s.id;
    get diagnostics n = row_count;
    v_tot := v_tot + n;

    update user_notifications set user_id = u.id where user_id = s.id;
    update notification_queue set user_id = u.id where user_id = s.id;
  end loop;

  return v_tot;
end;
$$;
