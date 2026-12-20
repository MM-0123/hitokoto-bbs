-- Supabase の SQL Editor で一度だけ実行してください（setup.sql とは別）

-- links の中身を検証する関数：最大5件、各200字以内、http(s):// で始まる URL のみ
-- （javascript: などのリンクを保存させないため）
create or replace function public.links_are_valid(l text[])
returns boolean
language sql
immutable
set search_path = ''
as $$
  select cardinality(l) <= 5
     and not exists (
       select 1 from unnest(l) as u
       where u is null
          or u !~ '^https?://[^[:space:]]+$'
          or char_length(u) > 200
     );
$$;

create table public.profiles (
  user_id    uuid primary key references auth.users (id) on delete cascade,
  name       text not null,
  bio        text not null default '',
  links      text[] not null default '{}',
  updated_at timestamptz not null default now(),
  constraint profiles_name_len check (char_length(btrim(name)) between 1 and 30),
  constraint profiles_bio_len  check (char_length(bio) <= 500),
  constraint profiles_links_ok check (public.links_are_valid(links))
);

-- updated_at は常にサーバー側で更新する（クライアントからの偽装を防ぐ）
create or replace function public.profiles_touch()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.updated_at := now();
  return new;
end;
$$;

create trigger profiles_touch
  before insert or update on public.profiles
  for each row execute function public.profiles_touch();

alter table public.profiles enable row level security;

-- 本人の行だけ select / insert / update できる。delete のポリシーは作らない。
create policy "own profile select" on public.profiles
  for select to authenticated
  using ((select auth.uid()) = user_id);

create policy "own profile insert" on public.profiles
  for insert to authenticated
  with check ((select auth.uid()) = user_id);

create policy "own profile update" on public.profiles
  for update to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

-- 二重の防御：テーブル権限も絞る
revoke all on public.profiles from anon, authenticated;
grant select on public.profiles to authenticated;
grant insert (user_id, name, bio, links) on public.profiles to authenticated;
grant update (name, bio, links) on public.profiles to authenticated;  -- user_id は変更不可
