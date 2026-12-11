-- Jardín de Huellas: historias públicas solo después de moderación.
-- Para un proyecto existente, esta versión conserva los recuerdos actuales
-- como aprobados y deja los nuevos envíos pendientes.

create table if not exists public.memorials (
  id uuid primary key default gen_random_uuid(),
  pet_name text not null check (char_length(pet_name) between 1 and 60),
  species text not null check (species in ('Perro', 'Gato', 'Ave', 'Conejo', 'Otro')),
  birth_date date,
  passing_date date,
  story text not null check (char_length(story) between 1 and 600),
  created_at timestamptz not null default now(),
  status text not null default 'pending' constraint memorial_status_allowed check (status in ('pending', 'approved', 'rejected')),
  author_id uuid references auth.users(id) on delete set null,
  constraint memorial_dates_are_ordered check (birth_date is null or passing_date is null or birth_date <= passing_date)
);

-- Compatibilidad con la tabla original: las filas que ya existían siguen visibles.
do $$
begin
  if not exists (
    select 1 from pg_attribute
    where attrelid = 'public.memorials'::regclass
      and attname = 'status' and not attisdropped
  ) then
    alter table public.memorials add column status text not null default 'approved';
  end if;
  if not exists (
    select 1 from pg_attribute
    where attrelid = 'public.memorials'::regclass
      and attname = 'author_id' and not attisdropped
  ) then
    alter table public.memorials add column author_id uuid references auth.users(id) on delete set null;
  end if;
  if not exists (select 1 from pg_constraint where conname = 'memorial_status_allowed' and conrelid = 'public.memorials'::regclass) then
    alter table public.memorials add constraint memorial_status_allowed check (status in ('pending', 'approved', 'rejected'));
  end if;
  if not exists (select 1 from pg_constraint where conname = 'memorial_dates_are_ordered' and conrelid = 'public.memorials'::regclass) then
    alter table public.memorials add constraint memorial_dates_are_ordered check (birth_date is null or passing_date is null or birth_date <= passing_date);
  end if;
end $$;

alter table public.memorials alter column status set default 'pending';
create index if not exists memorials_public_order on public.memorials (created_at desc) where status = 'approved';
create index if not exists memorials_author_rate_limit on public.memorials (author_id, created_at desc);

create or replace function public.enforce_memorial_submission_limits()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.author_id is null or auth.uid() is distinct from new.author_id then
    raise exception 'Debes iniciar una sesión anónima para enviar un recuerdo.' using errcode = '42501';
  end if;

  -- Serializa envíos del mismo usuario para que dos peticiones simultáneas
  -- tampoco puedan saltarse el límite.
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(new.author_id::text, 0));

  if exists (
    select 1 from public.memorials
    where author_id = new.author_id and created_at > now() - interval '10 minutes'
  ) then
    raise exception 'Espera 10 minutos antes de enviar otro recuerdo.' using errcode = 'P0001';
  end if;
  if (
    select count(*) from public.memorials
    where author_id = new.author_id and created_at > now() - interval '24 hours'
  ) >= 5 then
    raise exception 'Alcanzaste el límite de 5 recuerdos en 24 horas.' using errcode = 'P0001';
  end if;
  if new.pet_name ~* '(https?://|www[.]|[[:alnum:]._%+-]+@[[:alnum:].-]+[.][[:alpha:]]{2,})'
     or new.story ~* '(https?://|www[.]|[[:alnum:]._%+-]+@[[:alnum:].-]+[.][[:alpha:]]{2,})' then
    raise exception 'Por ahora no se permiten enlaces ni correos en los recuerdos.' using errcode = '23514';
  end if;

  new.status := 'pending';
  return new;
end;
$$;

drop trigger if exists memorial_submission_limits on public.memorials;
create trigger memorial_submission_limits
before insert on public.memorials
for each row execute function public.enforce_memorial_submission_limits();
revoke all on function public.enforce_memorial_submission_limits() from public;

alter table public.memorials enable row level security;
drop policy if exists "Anyone can read public memorials" on public.memorials;
drop policy if exists "Anyone can plant a memorial" on public.memorials;
drop policy if exists "Public can read approved memorials" on public.memorials;
drop policy if exists "Signed users can submit pending memorials" on public.memorials;
create policy "Public can read approved memorials"
  on public.memorials for select to anon, authenticated using (status = 'approved');
create policy "Signed users can submit pending memorials"
  on public.memorials for insert to authenticated
  with check (status = 'pending' and author_id = (select auth.uid()));

revoke all on public.memorials from anon, authenticated;
grant select (id, pet_name, species, birth_date, passing_date, story, created_at, status)
  on public.memorials to anon, authenticated;
grant insert (pet_name, species, birth_date, passing_date, story, status, author_id)
  on public.memorials to authenticated;

do $$
begin
  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'memorials'
  ) then
    alter publication supabase_realtime add table public.memorials;
  end if;
end $$;

