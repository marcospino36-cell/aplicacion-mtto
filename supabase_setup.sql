-- App Mantenimiento planificado: ejecuta este script UNA vez en Supabase > SQL Editor > New query > Run

-- 1. Tabla compartida con todos los registros (planes, mantenimientos e intervenciones)
create table if not exists public.pm_records (
  id          text primary key,
  kind        text not null check (kind in ('templates','executions','interventions')),
  data        jsonb not null default '{}'::jsonb,
  deleted     boolean not null default false,
  client_upd  bigint not null default 0,
  updated_by  text,
  updated_at  timestamptz not null default now()
);
create index if not exists pm_records_updated_at_idx on public.pm_records (updated_at);

-- La hora de actualización la pone el servidor (sirve para saber qué es nuevo)
create or replace function public.pm_touch() returns trigger language plpgsql as $$
begin
  new.updated_at := clock_timestamp();
  return new;
end $$;
drop trigger if exists pm_touch on public.pm_records;
create trigger pm_touch before insert or update on public.pm_records
  for each row execute function public.pm_touch();

-- 2. Seguridad: solo usuarios con sesión iniciada pueden leer y escribir. Nadie puede borrar filas
--    (los borrados en la app quedan marcados como deleted = true, así nada se pierde por error).
alter table public.pm_records enable row level security;
grant select, insert, update on public.pm_records to authenticated;
drop policy if exists "pm leer" on public.pm_records;
drop policy if exists "pm crear" on public.pm_records;
drop policy if exists "pm editar" on public.pm_records;
create policy "pm leer"   on public.pm_records for select to authenticated using (true);
create policy "pm crear"  on public.pm_records for insert to authenticated with check (true);
create policy "pm editar" on public.pm_records for update to authenticated using (true) with check (true);

-- 3. Carpeta privada para las fotos
insert into storage.buckets (id, name, public) values ('pm-fotos', 'pm-fotos', false)
  on conflict (id) do nothing;
drop policy if exists "pm fotos leer" on storage.objects;
drop policy if exists "pm fotos subir" on storage.objects;
create policy "pm fotos leer"  on storage.objects for select to authenticated using (bucket_id = 'pm-fotos');
create policy "pm fotos subir" on storage.objects for insert to authenticated with check (bucket_id = 'pm-fotos');
