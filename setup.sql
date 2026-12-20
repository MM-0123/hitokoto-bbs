-- Supabase の SQL Editor で一度だけ実行してください

create table public.messages (
  id         bigint generated always as identity primary key,
  name       text not null,
  body       text not null,
  created_at timestamptz not null default now(),
  -- 空白だけの投稿や極端に長い投稿は DB 側でも拒否する（ブラウザ側の検証は迂回できるため）
  constraint messages_name_len check (char_length(btrim(name)) between 1 and 30),
  constraint messages_body_len check (char_length(btrim(body)) between 1 and 500)
);

alter table public.messages enable row level security;

-- 匿名（anon）に許可するのは「読む」と「投稿する」だけ。
-- update / delete 用のポリシーは作らない = RLS により他人の投稿は変更も削除もできない。
create policy "anyone can read"   on public.messages for select to anon using (true);
create policy "anyone can insert" on public.messages for insert to anon with check (true);

-- 二重の防御：テーブル権限そのものも絞る。
-- （RLS を誤って外しても、anon は更新・削除できない）
revoke all on public.messages from anon, authenticated;
grant select on public.messages to anon;
-- insert できる列を name と body に限定（created_at / id の偽装を防ぐ）
grant insert (name, body) on public.messages to anon;
