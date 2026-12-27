-- =====================================================================
-- MAHUR TAKIP · Supabase kurulumu
-- Supabase > SQL Editor > New query: bu dosyanin tamamini yapistirip RUN.
-- Hicbir degeri degistirmeniz gerekmez. Tekrar calistirmak zarar vermez.
-- =====================================================================

create extension if not exists pg_cron;
create extension if not exists pg_net;

-- ---------------------------------------------------------------------
-- 1) KAYITLAR
--    'mahur'            : ayarlar, zamanlayicilar, buyume, gelisim, silinenler
--    'mahur:2026-12-27' : o gunun kayitlari (uyku, beslenme, bez...)
-- ---------------------------------------------------------------------
create table if not exists public.mahur_state (
  id          text primary key check (id = 'mahur' or id like 'mahur:%'),
  payload     jsonb not null default '{}'::jsonb,
  updated_at  timestamptz not null default now()
);

-- ---------------------------------------------------------------------
-- 2) AILE LISTESI: yalnizca buradaki e-postalar kayitlari gorebilir
--    (e-postalari 2. adimdaki kucuk sorguyla ekleyeceksiniz)
-- ---------------------------------------------------------------------
create table if not exists public.mahur_family (
  email       text primary key check (email = lower(email)),
  added_at    timestamptz not null default now()
);

create or replace function public.mahur_is_family()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.mahur_family f
    where f.email = lower(coalesce(auth.jwt() ->> 'email', ''))
  );
$$;

revoke all on function public.mahur_is_family() from public, anon;
grant execute on function public.mahur_is_family() to authenticated;

-- ---------------------------------------------------------------------
-- 3) GUVENLIK (RLS)
--    Giris yapmamis kimse hicbir sey goremez.
--    Giris yapmis ama aile listesinde olmayan biri de goremez.
--    Uygulama kayit silmez; silme yetkisi kimseye verilmez.
-- ---------------------------------------------------------------------
alter table public.mahur_state  enable row level security;
alter table public.mahur_family enable row level security;

revoke all on public.mahur_state, public.mahur_family from public, anon, authenticated;
grant select, insert, update on public.mahur_state to authenticated;
grant all on public.mahur_state, public.mahur_family to service_role;

drop policy if exists "aile okur"      on public.mahur_state;
drop policy if exists "aile ekler"     on public.mahur_state;
drop policy if exists "aile gunceller" on public.mahur_state;

create policy "aile okur" on public.mahur_state
  for select to authenticated
  using ((select public.mahur_is_family()));

create policy "aile ekler" on public.mahur_state
  for insert to authenticated
  with check ((select public.mahur_is_family()));

create policy "aile gunceller" on public.mahur_state
  for update to authenticated
  using ((select public.mahur_is_family()))
  with check ((select public.mahur_is_family()));

-- mahur_family icin politika yok: telefonlar bu listeyi okuyamaz, degistiremez.

-- ---------------------------------------------------------------------
-- 4) BILDIRIM TABLOLARI (yalnizca sunucu fonksiyonu erisir)
-- ---------------------------------------------------------------------
create table if not exists public.mahur_push_config (
  id            int primary key default 1 check (id = 1),
  public_key    text,
  private_jwk   jsonb,
  function_url  text,   -- fonksiyon ilk calistiginda kendisi yazar
  cron_secret   text not null default replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', '')
);
alter table public.mahur_push_config add column if not exists function_url text;
insert into public.mahur_push_config (id) values (1) on conflict do nothing;

create table if not exists public.mahur_push_subs (
  endpoint      text primary key,
  p256dh        text not null,
  auth          text not null,
  user_id       uuid not null references auth.users (id) on delete cascade,
  last_wake_ts  bigint,
  created_at    timestamptz not null default now()
);

alter table public.mahur_push_config enable row level security;
alter table public.mahur_push_subs   enable row level security;
revoke all on public.mahur_push_config, public.mahur_push_subs from public, anon, authenticated;
grant select, insert, update, delete on public.mahur_push_config, public.mahur_push_subs to service_role;

-- ---------------------------------------------------------------------
-- 5) ZAMANLAYICI: dakikada bir uyku vaktini denetler
--    Bildirimi acan telefon yoksa hic istek gonderilmez.
-- ---------------------------------------------------------------------
select cron.schedule('mahur-uyku-bildirimi', '* * * * *', $$
  select net.http_post(
    url := function_url,
    headers := jsonb_build_object('Content-Type', 'application/json', 'x-cron-secret', cron_secret),
    body := '{}'::jsonb,
    timeout_milliseconds := 20000
  )
  from public.mahur_push_config
  where function_url is not null
    and exists (select 1 from public.mahur_push_subs);
$$);

-- Zamanlayici gunlugu birikmesin
select cron.schedule('mahur-bildirim-temizlik', '15 3 * * *', $$
  delete from cron.job_run_details
  where end_time < now() - interval '3 days'
    and jobid in (select jobid from cron.job where jobname like 'mahur-%');
$$);

select 'Kurulum tamam' as sonuc,
       (select count(*) from cron.job where jobname like 'mahur-%') as zamanlayici_sayisi;
