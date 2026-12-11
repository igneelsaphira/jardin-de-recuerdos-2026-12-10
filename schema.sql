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
end $$;

alter table public.memorials alter column status set default 'pending';
create index if not exists memorials_public_order on public.memorials (created_at desc) where status = 'approved';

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
grant select (id, pet_name, species, birth_date, passing_date, story, created_at, status)
  on public.memorials to anon, authenticated;
grant insert (pet_name, species, birth_date, passing_date, story, status)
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

