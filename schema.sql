-- Jardín de Huellas: recuerdos visibles solo después de moderación.
-- Reejecutable en el proyecto existente: conserva los recuerdos actuales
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
  photo_path text,
  constraint memorial_dates_are_ordered check (birth_date is null or passing_date is null or birth_date <= passing_date)
);

-- Si la tabla ya existía, los registros previos permanecen visibles.
do $$
begin
  if not exists (
    select 1 from pg_attribute
    where attrelid = 'public.memorials'::regclass
      and attname = 'status' and not attisdropped
  ) then
    alter table public.memorials add column status text not null default 'approved';
  end if;
  if not exists (select 1 from pg_constraint where conname = 'memorial_status_allowed' and conrelid = 'public.memorials'::regclass) then
    alter table public.memorials add constraint memorial_status_allowed check (status in ('pending', 'approved', 'rejected'));
  end if;
  if not exists (select 1 from pg_constraint where conname = 'memorial_dates_are_ordered' and conrelid = 'public.memorials'::regclass) then
    alter table public.memorials add constraint memorial_dates_are_ordered check (birth_date is null or passing_date is null or birth_date <= passing_date);
  end if;
  if not exists (select 1 from pg_attribute where attrelid = 'public.memorials'::regclass and attname = 'photo_path' and not attisdropped) then
    alter table public.memorials add column photo_path text;
  end if;
  if not exists (select 1 from pg_constraint where conname = 'memorial_photo_path_matches_id' and conrelid = 'public.memorials'::regclass) then
    alter table public.memorials add constraint memorial_photo_path_matches_id check (photo_path is null or photo_path in (id::text || '.jpg', id::text || '.png', id::text || '.webp'));
  end if;
end $$;

alter table public.memorials alter column status set default 'pending';
create index if not exists memorials_public_order on public.memorials (created_at desc) where status = 'approved';
create unique index if not exists memorials_photo_path_unique on public.memorials (photo_path) where photo_path is not null;

-- Un envío jamás puede publicarse directo. Los enlaces y correos no se permiten.
drop trigger if exists memorial_submission_limits on public.memorials;
drop function if exists public.enforce_memorial_submission_limits();
create or replace function public.enforce_memorial_submission_safety()
returns trigger
language plpgsql
as $$
begin
  if new.pet_name ~* '(https?://|www[.]|[[:alnum:]._%+-]+@[[:alnum:].-]+[.][[:alpha:]]{2,})'
     or new.story ~* '(https?://|www[.]|[[:alnum:]._%+-]+@[[:alnum:].-]+[.][[:alpha:]]{2,})' then
    raise exception 'Por ahora no se permiten enlaces ni correos en los recuerdos.' using errcode = '23514';
  end if;
  new.status := 'pending';
  return new;
end;
$$;
drop trigger if exists memorial_submission_safety on public.memorials;
create trigger memorial_submission_safety
before insert on public.memorials
for each row execute function public.enforce_memorial_submission_safety();

-- Storage usa este chequeo para permitir subir solo la foto de un recuerdo
-- pendiente reciente y crear enlaces temporales solo para fotos aprobadas.
create schema if not exists private;
create or replace function private.memorial_photo_is_pending(object_name text)
returns boolean
language sql
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.memorials
    where photo_path = object_name and status = 'pending'
      and created_at > pg_catalog.now() - interval '1 hour'
  );
$$;
create or replace function private.memorial_photo_is_approved(object_name text)
returns boolean
language sql
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.memorials
    where photo_path = object_name and status = 'approved'
  );
$$;
revoke all on function private.memorial_photo_is_pending(text) from public;
revoke all on function private.memorial_photo_is_approved(text) from public;
grant usage on schema private to anon, authenticated;
grant execute on function private.memorial_photo_is_pending(text) to anon, authenticated;
grant execute on function private.memorial_photo_is_approved(text) to anon, authenticated;

drop policy if exists "Upload photo for a pending memorial" on storage.objects;
drop policy if exists "Read photos for approved memorials" on storage.objects;
create policy "Upload photo for a pending memorial"
  on storage.objects for insert to anon, authenticated
  with check (bucket_id = 'memorial-photos' and private.memorial_photo_is_pending(name));
create policy "Read photos for approved memorials"
  on storage.objects for select to anon, authenticated
  using (bucket_id = 'memorial-photos' and private.memorial_photo_is_approved(name));

alter table public.memorials enable row level security;
drop policy if exists "Anyone can read public memorials" on public.memorials;
drop policy if exists "Anyone can plant a memorial" on public.memorials;
drop policy if exists "Public can read approved memorials" on public.memorials;
drop policy if exists "Signed users can submit pending memorials" on public.memorials;
drop policy if exists "Anyone can submit pending memorials" on public.memorials;
create policy "Public can read approved memorials"
  on public.memorials for select to anon, authenticated using (status = 'approved');
create policy "Anyone can submit pending memorials"
  on public.memorials for insert to anon, authenticated with check (status = 'pending');

revoke all on public.memorials from anon, authenticated;
do $$
begin
  if exists (select 1 from pg_attribute where attrelid = 'public.memorials'::regclass and attname = 'author_id' and not attisdropped) then
    execute 'revoke select (author_id) on public.memorials from anon, authenticated';
    execute 'revoke insert (author_id) on public.memorials from anon, authenticated';
  end if;
end $$;
grant select (id, pet_name, species, birth_date, passing_date, story, created_at, status, photo_path)
  on public.memorials to anon, authenticated;
grant insert (id, pet_name, species, birth_date, passing_date, story, status, photo_path)
  on public.memorials to anon, authenticated;

do $$
begin
  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'memorials'
  ) then
    alter publication supabase_realtime add table public.memorials;
  end if;
end $$;

