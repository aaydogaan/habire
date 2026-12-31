-- Habire bulut kaydı. Supabase > SQL Editor'e yapıştırıp bir kez çalıştır. Yeniden çalıştırmak zarar vermez.

create table if not exists public.backups (
  user_id    uuid primary key references auth.users (id) on delete cascade,
  data       jsonb not null,
  rev        bigint not null default 1,
  updated_at timestamptz not null default now()
);

-- Her günün son hali: yanlışlıkla silinen kayıt geri bulunabilsin.
create table if not exists public.backup_days (
  user_id uuid not null references auth.users (id) on delete cascade,
  day     date not null,
  data    jsonb not null,
  primary key (user_id, day)
);

alter table public.backups     enable row level security;
alter table public.backup_days enable row level security;

drop policy if exists "kendi kaydini okur"   on public.backups;
drop policy if exists "kendi kaydini ekler"  on public.backups;
drop policy if exists "kendi kaydini yazar"  on public.backups;
drop policy if exists "kendi gunlerini okur" on public.backup_days;
create policy "kendi kaydini okur"   on public.backups     for select to authenticated using ((select auth.uid()) = user_id);
create policy "kendi kaydini ekler"  on public.backups     for insert to authenticated with check ((select auth.uid()) = user_id);
create policy "kendi kaydini yazar"  on public.backups     for update to authenticated using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);
create policy "kendi gunlerini okur" on public.backup_days for select to authenticated using ((select auth.uid()) = user_id);

revoke all on public.backups, public.backup_days from anon, authenticated;
grant select, insert, update on public.backups to authenticated;
grant select on public.backup_days to authenticated;

alter table public.backup_days add column if not exists meals int not null default 0;

-- Büyük bir silmeden hemen önceki hal
create table if not exists public.backup_safe (
  id      bigint generated always as identity primary key,
  user_id uuid not null references auth.users (id) on delete cascade,
  at      timestamptz not null default now(),
  data    jsonb not null,
  meals   int not null default 0
);
create index if not exists backup_safe_user on public.backup_safe (user_id, at desc);
alter table public.backup_safe enable row level security;
drop policy if exists "kendi eskisini okur" on public.backup_safe;
create policy "kendi eskisini okur" on public.backup_safe for select to authenticated using ((select auth.uid()) = user_id);
revoke all on public.backup_safe from anon, authenticated;
grant select on public.backup_safe to authenticated;

-- Fotoğraflar: kapalı alan, herkes yalnızca kendi klasörü
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('ogun', 'ogun', false, 8388608, array['image/jpeg','image/png','image/webp','image/heic'])
on conflict (id) do nothing;
drop policy if exists "ogun kendi okur"  on storage.objects;
drop policy if exists "ogun kendi ekler" on storage.objects;
drop policy if exists "ogun kendi yazar" on storage.objects;
drop policy if exists "ogun kendi siler" on storage.objects;
create policy "ogun kendi okur"  on storage.objects for select to authenticated using (bucket_id = 'ogun' and (storage.foldername(name))[1] = (select auth.uid())::text);
create policy "ogun kendi ekler" on storage.objects for insert to authenticated with check (bucket_id = 'ogun' and (storage.foldername(name))[1] = (select auth.uid())::text);
create policy "ogun kendi yazar" on storage.objects for update to authenticated using (bucket_id = 'ogun' and (storage.foldername(name))[1] = (select auth.uid())::text) with check (bucket_id = 'ogun' and (storage.foldername(name))[1] = (select auth.uid())::text);
create policy "ogun kendi siler" on storage.objects for delete to authenticated using (bucket_id = 'ogun' and (storage.foldername(name))[1] = (select auth.uid())::text);

create or replace function public.habire_gunu_sakla() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  yeni int := jsonb_array_length(coalesce(new.data->'entries', '[]'::jsonb));
  eski int;
  bugun date := (now() at time zone 'Europe/Istanbul')::date;
begin
  if tg_op = 'UPDATE' then
    eski := jsonb_array_length(coalesce(old.data->'entries', '[]'::jsonb));
    if eski - yeni >= 3 or (select count(*) from jsonb_object_keys(coalesce(old.data->'weights', '{}'::jsonb)))
                         - (select count(*) from jsonb_object_keys(coalesce(new.data->'weights', '{}'::jsonb))) >= 2 then
      insert into public.backup_safe (user_id, data, meals) values (old.user_id, old.data, eski);
    end if;
  end if;
  insert into public.backup_days (user_id, day, data, meals) values (new.user_id, bugun, new.data, yeni)
  on conflict (user_id, day) do update set data = excluded.data, meals = excluded.meals;
  -- Son 90 günün hepsi, daha eskide her ayın ilk kopyası kalır.
  delete from public.backup_days d where d.user_id = new.user_id and d.day < bugun - 90
    and exists (select 1 from public.backup_days e where e.user_id = d.user_id and e.day < d.day
                and date_trunc('month', e.day::timestamp) = date_trunc('month', d.day::timestamp));
  return new;
end $$;
revoke all on function public.habire_gunu_sakla() from public, anon, authenticated;

create or replace function public.habire_zaman() returns trigger
language plpgsql set search_path = '' as $$
begin
  new.updated_at := now();
  return new;
end $$;

drop trigger if exists habire_zaman on public.backups;
create trigger habire_zaman before insert or update on public.backups for each row execute function public.habire_zaman();
drop trigger if exists habire_gun on public.backups;
create trigger habire_gun after insert or update on public.backups for each row execute function public.habire_gunu_sakla();
