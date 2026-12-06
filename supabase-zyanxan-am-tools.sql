-- ZYANXAN AM TOOLS — jalankan di Supabase SQL Editor.
-- Migrasi aman: tabel global_chat_messages lama dipertahankan dan role lama disesuaikan.

create extension if not exists pgcrypto;

-- Jika project lama memakai ejaan global_chat_massages, pindahkan tabelnya.
do $$ begin
  if to_regclass('public.global_chat_massages') is not null and to_regclass('public.global_chat_messages') is null then
    alter table public.global_chat_massages rename to global_chat_messages;
  end if;
end $$;

create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  username text unique not null check (char_length(username) between 3 and 24),
  avatar_url text,
  premium boolean not null default false,
  is_suspended boolean not null default false,
  created_at timestamptz not null default now()
);

create table if not exists public.user_roles (
  user_id uuid primary key references auth.users(id) on delete cascade,
  role text not null default 'USER' check (role in ('OWNER','USER'))
);
create unique index if not exists one_zyanxan_owner on public.user_roles ((role)) where role = 'OWNER';
-- Migrasi role lama: ADMIN diturunkan menjadi USER. Hanya OWNER dan USER yang valid.
alter table public.user_roles drop constraint if exists user_roles_role_check;
update public.user_roles set role='USER' where role not in ('OWNER','USER') or role='ADMIN';
alter table public.user_roles add constraint user_roles_role_check check (role in ('OWNER','USER'));


-- Migrasikan role dari tabel Global Chat versi awal (VIP menjadi status PREMIUM).
do $$ begin
  if to_regclass('public.chat_user_roles') is not null then
    execute $q$insert into public.user_roles(user_id,role) select user_id, 'USER' from public.chat_user_roles on conflict(user_id) do nothing$q$;
    execute $q$update public.profiles p set premium=true from public.chat_user_roles r where p.id=r.user_id and r.role='VIP'$q$;
  end if;
end $$;

create or replace function public.current_app_role()
returns text language sql stable security definer set search_path=public
as $$ select coalesce((select role from public.user_roles where user_id=auth.uid()),'USER') $$;
create or replace function public.is_owner()
returns boolean language sql stable security definer set search_path=public
as $$ select public.current_app_role()='OWNER' $$;
create or replace function public.is_admin_or_owner()
returns boolean language sql stable security definer set search_path=public
as $$ select public.is_owner() $$;

create or replace function public.handle_new_zyan_user()
returns trigger language plpgsql security definer set search_path=public
as $$
declare uname text;
begin
  uname := coalesce(new.raw_user_meta_data->>'username', split_part(new.email,'@',1), 'user');
  uname := regexp_replace(lower(uname), '[^a-z0-9_]', '', 'g');
  if char_length(uname)<3 then uname := 'user_' || substr(replace(new.id::text,'-',''),1,8); end if;
  if exists(select 1 from public.profiles where username=uname) then uname := uname || '_' || substr(replace(new.id::text,'-',''),1,5); end if;
  insert into public.profiles(id,username) values(new.id,uname) on conflict(id) do nothing;
  insert into public.user_roles(user_id,role) values(new.id,'USER') on conflict(user_id) do nothing;
  return new;
end $$;
drop trigger if exists on_auth_user_created_zyan on auth.users;
create trigger on_auth_user_created_zyan after insert on auth.users for each row execute procedure public.handle_new_zyan_user();

create table if not exists public.global_chat_messages (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  username text not null default 'User',
  role text not null default 'USER',
  premium boolean not null default false,
  message text not null check(char_length(message) between 1 and 500),
  created_at timestamptz not null default now()
);
alter table public.global_chat_messages add column if not exists premium boolean not null default false;
alter table public.global_chat_messages add column if not exists username text not null default 'User';
alter table public.global_chat_messages add column if not exists role text not null default 'USER';
alter table public.global_chat_messages drop constraint if exists global_chat_messages_role_check;
update public.global_chat_messages set role='USER' where role='ADMIN';
alter table public.global_chat_messages add constraint global_chat_messages_role_check check(role in ('OWNER','USER'));
create index if not exists global_chat_messages_created_at_idx on public.global_chat_messages(created_at desc);

create or replace function public.guard_zyan_chat_message()
returns trigger language plpgsql security definer set search_path=public
as $$
declare p public.profiles%rowtype; r text;
begin
  if auth.uid() is null or new.user_id <> auth.uid() then raise exception 'Sesi login tidak valid.'; end if;
  select * into p from public.profiles where id=new.user_id;
  if not found or p.is_suspended then raise exception 'Akun tidak diizinkan mengirim pesan.'; end if;
  select role into r from public.user_roles where user_id=new.user_id;
  new.username := p.username;
  new.role := coalesce(r,'USER');
  new.premium := p.premium;
  new.message := trim(new.message);
  if char_length(new.message)=0 then raise exception 'Pesan tidak boleh kosong.'; end if;
  if exists(select 1 from public.global_chat_messages where user_id=new.user_id and created_at>now()-interval '2 seconds') then raise exception 'Tunggu 2 detik sebelum mengirim pesan.'; end if;
  return new;
end $$;
drop trigger if exists global_chat_message_guard on public.global_chat_messages;
drop trigger if exists zyan_chat_guard on public.global_chat_messages;
create trigger zyan_chat_guard before insert on public.global_chat_messages for each row execute function public.guard_zyan_chat_message();

create table if not exists public.site_settings (
  key text primary key,
  value jsonb not null default '{}'::jsonb,
  updated_by uuid references auth.users(id),
  updated_at timestamptz not null default now()
);
insert into public.site_settings(key,value) values
 ('daily_limit','{"limit":10}'::jsonb),('announcement','{}'::jsonb),('banner_url','{}'::jsonb),('owner_contact','{}'::jsonb)
on conflict(key) do nothing;

create table if not exists public.feature_requests (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  title text not null check(char_length(title) between 3 and 80),
  description text not null check(char_length(description) between 5 and 1000),
  status text not null default 'PENDING' check(status in ('PENDING','REVIEWED','ACCEPTED','REJECTED')),
  reply text,
  handled_by uuid references auth.users(id),
  created_at timestamptz not null default now()
);
create index if not exists feature_requests_created_at_idx on public.feature_requests(created_at desc);

create table if not exists public.daily_usage (
  user_id uuid not null references auth.users(id) on delete cascade,
  usage_date date not null default (now() at time zone 'utc')::date,
  used integer not null default 0,
  primary key(user_id,usage_date)
);

-- Storage bucket untuk foto profil.
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
values('avatars','avatars',true,2097152,array['image/jpeg','image/png','image/webp'])
on conflict(id) do nothing;
drop policy if exists avatar_public_read on storage.objects;
create policy avatar_public_read on storage.objects for select using(bucket_id='avatars');
drop policy if exists avatar_owner_upload on storage.objects;
create policy avatar_owner_upload on storage.objects for insert to authenticated with check(bucket_id='avatars' and (storage.foldername(name))[1]=auth.uid()::text);
drop policy if exists avatar_owner_update on storage.objects;
create policy avatar_owner_update on storage.objects for update to authenticated using(bucket_id='avatars' and (storage.foldername(name))[1]=auth.uid()::text) with check(bucket_id='avatars' and (storage.foldername(name))[1]=auth.uid()::text);

alter table public.profiles enable row level security;
alter table public.user_roles enable row level security;
alter table public.global_chat_messages enable row level security;
alter table public.site_settings enable row level security;
alter table public.feature_requests enable row level security;
alter table public.daily_usage enable row level security;

revoke all on public.profiles from anon, authenticated;
revoke all on public.user_roles from anon, authenticated;
revoke all on public.global_chat_messages from anon, authenticated;
revoke all on public.site_settings from anon, authenticated;
revoke all on public.feature_requests from anon, authenticated;
revoke all on public.daily_usage from anon, authenticated;
grant select on public.profiles to authenticated;
grant update(username,avatar_url) on public.profiles to authenticated;
grant select on public.user_roles to authenticated;
grant select,insert on public.global_chat_messages to authenticated;
grant select on public.site_settings to anon,authenticated;
grant select,insert on public.feature_requests to authenticated;
grant select on public.daily_usage to authenticated;

drop policy if exists profiles_read on public.profiles;
create policy profiles_read on public.profiles for select to authenticated using(id=auth.uid() or public.is_admin_or_owner());
drop policy if exists profiles_update_self on public.profiles;
create policy profiles_update_self on public.profiles for update to authenticated using(id=auth.uid() and not is_suspended) with check(id=auth.uid());
drop policy if exists roles_read on public.user_roles;
create policy roles_read on public.user_roles for select to authenticated using(true);
drop policy if exists chat_read on public.global_chat_messages;
create policy chat_read on public.global_chat_messages for select to authenticated using(true);
drop policy if exists chat_insert on public.global_chat_messages;
drop policy if exists "Signed-in users can post as USER" on public.global_chat_messages;
drop policy if exists "Anyone can read global chat" on public.global_chat_messages;
create policy chat_insert on public.global_chat_messages for insert to authenticated with check(user_id=auth.uid());
drop policy if exists settings_read on public.site_settings;
create policy settings_read on public.site_settings for select to anon,authenticated using(true);
drop policy if exists requests_insert on public.feature_requests;
create policy requests_insert on public.feature_requests for insert to authenticated with check(user_id=auth.uid());
drop policy if exists requests_read on public.feature_requests;
create policy requests_read on public.feature_requests for select to authenticated using(user_id=auth.uid() or public.is_admin_or_owner());
drop policy if exists usage_read on public.daily_usage;
create policy usage_read on public.daily_usage for select to authenticated using(user_id=auth.uid() or public.is_admin_or_owner());

create or replace function public.owner_set_setting(setting_key text, setting_value jsonb)
returns void language plpgsql security definer set search_path=public
as $$ begin if not public.is_owner() then raise exception 'Akses OWNER diperlukan.'; end if; insert into public.site_settings(key,value,updated_by,updated_at) values(setting_key,setting_value,auth.uid(),now()) on conflict(key) do update set value=excluded.value,updated_by=auth.uid(),updated_at=now(); end $$;

create or replace function public.owner_set_user_premium(target_user uuid,enabled boolean)
returns void language plpgsql security definer set search_path=public
as $$ begin if not public.is_owner() then raise exception 'Akses OWNER diperlukan.'; end if; update public.profiles set premium=enabled where id=target_user; if not found then raise exception 'Pengguna tidak ditemukan.'; end if; end $$;
create or replace function public.owner_set_user_suspended(target_user uuid,suspended boolean)
returns void language plpgsql security definer set search_path=public
as $$ begin if not public.is_owner() then raise exception 'Akses OWNER diperlukan.'; end if; if (select role from public.user_roles where user_id=target_user)='OWNER' then raise exception 'Akun OWNER tidak dapat dinonaktifkan.'; end if; update public.profiles set is_suspended=suspended where id=target_user; end $$;
create or replace function public.owner_reply_feature_request(request_id uuid,reply_text text)
returns void language plpgsql security definer set search_path=public
as $$ begin if not public.is_owner() then raise exception 'Akses OWNER diperlukan.'; end if; update public.feature_requests set reply=left(trim(reply_text),1000),status='REVIEWED',handled_by=auth.uid() where id=request_id; if not found then raise exception 'Request tidak ditemukan.'; end if; end $$;
create or replace function public.consume_daily_usage()
returns jsonb language plpgsql security definer set search_path=public
as $$
declare lim integer; cnt integer; prem boolean; r text; d date := (now() at time zone 'utc')::date;
begin
  if auth.uid() is null then raise exception 'Login diperlukan.'; end if;
  if exists(select 1 from public.profiles where id=auth.uid() and is_suspended) then raise exception 'Akun dinonaktifkan.'; end if;
  select premium into prem from public.profiles where id=auth.uid(); select role into r from public.user_roles where user_id=auth.uid();
  select coalesce((value->>'limit')::integer,10) into lim from public.site_settings where key='daily_limit'; lim:=coalesce(lim,10);
  insert into public.daily_usage(user_id,usage_date,used) values(auth.uid(),d,0) on conflict(user_id,usage_date) do nothing;
  select used into cnt from public.daily_usage where user_id=auth.uid() and usage_date=d for update;
  if coalesce(prem,false) or coalesce(r,'USER') = 'OWNER' then
    update public.daily_usage set used=used+1 where user_id=auth.uid() and usage_date=d returning used into cnt;
    return jsonb_build_object('allowed',true,'used',cnt,'limit',lim,'unlimited',true);
  end if;
  if cnt>=lim then return jsonb_build_object('allowed',false,'used',cnt,'limit',lim,'unlimited',false); end if;
  update public.daily_usage set used=used+1 where user_id=auth.uid() and usage_date=d returning used into cnt;
  return jsonb_build_object('allowed',true,'used',cnt,'limit',lim,'unlimited',false);
end $$;

grant execute on function public.owner_set_setting(text,jsonb) to authenticated;
grant execute on function public.owner_set_user_premium(uuid,boolean) to authenticated;
drop function if exists public.owner_set_user_role(uuid,text);
drop function if exists public.admin_set_user_suspended(uuid,boolean);
drop function if exists public.admin_reply_feature_request(uuid,text);
grant execute on function public.owner_set_user_suspended(uuid,boolean) to authenticated;
grant execute on function public.owner_reply_feature_request(uuid,text) to authenticated;
grant execute on function public.consume_daily_usage() to authenticated;

-- REALTIME
 do $$ begin if not exists(select 1 from pg_publication_tables where pubname='supabase_realtime' and schemaname='public' and tablename='global_chat_messages') then alter publication supabase_realtime add table public.global_chat_messages; end if; end $$;

-- BOOTSTRAP OWNER (WAJIB SEKALI):
-- 1) Aktifkan Anonymous Sign-Ins di Supabase Authentication.
-- 2) Buka website dari perangkat owner agar sesi anonim dibuat.
-- 3) Supabase Dashboard > Authentication > Users, salin UUID sesi anonim owner.
-- 4) Jalankan perintah ini dengan UUID tersebut:
-- insert into public.user_roles(user_id,role) values('UUID-AKUN-OWNER','OWNER') on conflict(user_id) do update set role='OWNER';
-- Jangan pernah memberikan role OWNER melalui frontend atau membagikan service_role key.
