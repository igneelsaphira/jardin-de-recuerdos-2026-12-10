-- Jardin de Huellas: public memorials with live updates.
create table if not exists public.memorials (
  id uuid primary key default gen_random_uuid(),
  pet_name text not null check (char_length(pet_name) between 1 and 60),
  species text not null check (species in ('Perro', 'Gato', 'Ave', 'Conejo', 'Otro')),
  birth_date date,
  passing_date date,
  story text not null check (char_length(story) between 1 and 600),
  created_at timestamptz not null default now()
);

alter table public.memorials enable row level security;
grant select, insert on public.memorials to anon, authenticated;

create policy "Anyone can read public memorials"
  on public.memorials for select to anon, authenticated using (true);
create policy "Anyone can plant a memorial"
  on public.memorials for insert to anon, authenticated with check (true);

alter publication supabase_realtime add table public.memorials;
