-- VYBE database setup for the Supabase project.
-- Run this whole script in Supabase Dashboard -> SQL Editor.
create extension if not exists pgcrypto;

create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  username text not null unique check (char_length(username) between 3 and 24),
  bio text not null default '' check (char_length(bio) <= 160),
  created_at timestamptz not null default now()
);
create table if not exists public.videos (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  video_url text not null,
  storage_path text not null,
  caption text not null default '' check (char_length(caption) <= 500),
  visibility text not null default 'public' check (visibility in ('public','private')),
  created_at timestamptz not null default now()
);
create table if not exists public.likes (
  video_id uuid not null references public.videos(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now(), primary key(video_id,user_id)
);
create table if not exists public.comments (
  id uuid primary key default gen_random_uuid(),
  video_id uuid not null references public.videos(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  body text not null check (char_length(body) between 1 and 300),
  created_at timestamptz not null default now()
);
create table if not exists public.follows (
  follower_id uuid not null references public.profiles(id) on delete cascade,
  following_id uuid not null references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now(), primary key(follower_id,following_id),
  check (follower_id <> following_id)
);
create table if not exists public.reports (
  id uuid primary key default gen_random_uuid(),
  reporter_id uuid not null references public.profiles(id) on delete cascade,
  video_id uuid not null references public.videos(id) on delete cascade,
  reason text not null check (char_length(reason) between 1 and 500),
  created_at timestamptz not null default now()
);

alter table public.profiles enable row level security;
alter table public.videos enable row level security;
alter table public.likes enable row level security;
alter table public.comments enable row level security;
alter table public.follows enable row level security;
alter table public.reports enable row level security;

drop policy if exists "profiles are viewable" on public.profiles;
create policy "profiles are viewable" on public.profiles for select using (true);
drop policy if exists "users create own profile" on public.profiles;
create policy "users create own profile" on public.profiles for insert to authenticated with check (auth.uid() = id);
drop policy if exists "users update own profile" on public.profiles;
create policy "users update own profile" on public.profiles for update to authenticated using (auth.uid() = id) with check (auth.uid() = id);

drop policy if exists "public videos are viewable" on public.videos;
create policy "public videos are viewable" on public.videos for select using (visibility = 'public' or auth.uid() = user_id);
drop policy if exists "users upload own videos" on public.videos;
create policy "users upload own videos" on public.videos for insert to authenticated with check (auth.uid() = user_id);
drop policy if exists "users delete own videos" on public.videos;
create policy "users delete own videos" on public.videos for delete to authenticated using (auth.uid() = user_id);

drop policy if exists "likes viewable" on public.likes;
create policy "likes viewable" on public.likes for select using (true);
drop policy if exists "users like as self" on public.likes;
create policy "users like as self" on public.likes for insert to authenticated with check (auth.uid() = user_id);
drop policy if exists "users remove own likes" on public.likes;
create policy "users remove own likes" on public.likes for delete to authenticated using (auth.uid() = user_id);

drop policy if exists "comments viewable" on public.comments;
create policy "comments viewable" on public.comments for select using (true);
drop policy if exists "users comment as self" on public.comments;
create policy "users comment as self" on public.comments for insert to authenticated with check (auth.uid() = user_id);
drop policy if exists "users delete own comments" on public.comments;
create policy "users delete own comments" on public.comments for delete to authenticated using (auth.uid() = user_id);

drop policy if exists "follows viewable" on public.follows;
create policy "follows viewable" on public.follows for select using (true);
drop policy if exists "users follow as self" on public.follows;
create policy "users follow as self" on public.follows for insert to authenticated with check (auth.uid() = follower_id);
drop policy if exists "users unfollow as self" on public.follows;
create policy "users unfollow as self" on public.follows for delete to authenticated using (auth.uid() = follower_id);

drop policy if exists "users can submit reports" on public.reports;
create policy "users can submit reports" on public.reports for insert to authenticated with check (auth.uid() = reporter_id);

-- Public video bucket. Uploads are limited to authenticated users and their own folder.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('videos','videos',true,104857600,array['video/mp4','video/webm','video/quicktime'])
on conflict (id) do update set public=true, file_size_limit=104857600, allowed_mime_types=excluded.allowed_mime_types;

drop policy if exists "public can view VYBE videos" on storage.objects;
create policy "public can view VYBE videos" on storage.objects for select using (bucket_id='videos');
drop policy if exists "users upload into own VYBE folder" on storage.objects;
create policy "users upload into own VYBE folder" on storage.objects for insert to authenticated with check (bucket_id='videos' and (storage.foldername(name))[1] = auth.uid()::text);
drop policy if exists "users delete own VYBE videos" on storage.objects;
create policy "users delete own VYBE videos" on storage.objects for delete to authenticated using (bucket_id='videos' and (storage.foldername(name))[1] = auth.uid()::text);
