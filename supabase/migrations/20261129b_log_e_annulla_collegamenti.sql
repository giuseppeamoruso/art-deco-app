-- ============================================================
-- Registro degli spostamenti fatti da collega_appuntamenti_admin()
-- e funzione per annullarli (tutto reversibile)
-- ============================================================

create table if not exists public.collegamenti_appuntamenti_log (
  id bigserial primary key,
  tabella text not null,              -- APPUNTAMENTI | user_notifications | notification_queue
  record_id bigint not null,          -- id della riga spostata
  da_user_id bigint not null,         -- segnaposto admin di origine
  a_user_id bigint not null,          -- cliente registrato di destinazione
  nota_originale text,                -- nota dell'appuntamento prima dello spostamento
  creato_il timestamptz not null default now(),
  annullato_il timestamptz
);

-- Nessuna policy: la tabella è leggibile/scrivibile solo dalle funzioni
-- (security definer) e dal service role, non dall'app.
alter table public.collegamenti_appuntamenti_log enable row level security;

-- Stessa funzione di prima, ma registra ogni riga spostata PRIMA di spostarla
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

    -- registro (per poter annullare)
    insert into collegamenti_appuntamenti_log (tabella, record_id, da_user_id, a_user_id, nota_originale)
    select 'APPUNTAMENTI', a.id, s.id, u.id, a.note from "APPUNTAMENTI" a where a.user_id = s.id;
    insert into collegamenti_appuntamenti_log (tabella, record_id, da_user_id, a_user_id)
    select 'user_notifications', x.id, s.id, u.id from user_notifications x where x.user_id = s.id;
    insert into collegamenti_appuntamenti_log (tabella, record_id, da_user_id, a_user_id)
    select 'notification_queue', x.id, s.id, u.id from notification_queue x where x.user_id = s.id;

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

-- Annulla gli spostamenti registrati (non ancora annullati):
--   p_a_user_id: solo quelli verso questo cliente (null = tutti)
--   p_dal:       solo quelli fatti da questo momento in poi (null = tutti)
-- Rimette user_id e nota originali. Ritorna il numero di appuntamenti ripristinati.
-- NON eseguibile dall'app: solo dal database (service role).
create or replace function public.annulla_collegamenti(
  p_a_user_id bigint default null,
  p_dal timestamptz default null
)
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare
  n int;
begin
  update "APPUNTAMENTI" a
     set user_id = l.da_user_id,
         note = l.nota_originale
    from collegamenti_appuntamenti_log l
   where l.tabella = 'APPUNTAMENTI'
     and l.record_id = a.id
     and l.annullato_il is null
     and (p_a_user_id is null or l.a_user_id = p_a_user_id)
     and (p_dal is null or l.creato_il >= p_dal);
  get diagnostics n = row_count;

  update user_notifications x
     set user_id = l.da_user_id
    from collegamenti_appuntamenti_log l
   where l.tabella = 'user_notifications'
     and l.record_id = x.id
     and l.annullato_il is null
     and (p_a_user_id is null or l.a_user_id = p_a_user_id)
     and (p_dal is null or l.creato_il >= p_dal);

  update notification_queue x
     set user_id = l.da_user_id
    from collegamenti_appuntamenti_log l
   where l.tabella = 'notification_queue'
     and l.record_id = x.id
     and l.annullato_il is null
     and (p_a_user_id is null or l.a_user_id = p_a_user_id)
     and (p_dal is null or l.creato_il >= p_dal);

  update collegamenti_appuntamenti_log l
     set annullato_il = now()
   where l.annullato_il is null
     and (p_a_user_id is null or l.a_user_id = p_a_user_id)
     and (p_dal is null or l.creato_il >= p_dal);

  return n;
end;
$$;

revoke execute on function public.annulla_collegamenti(bigint, timestamptz) from public, anon, authenticated;
