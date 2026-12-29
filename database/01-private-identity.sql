-- STEP 1 of 2. Run BEFORE the new app goes live. The old app keeps working after it.
--
-- What it does
--   * Gives every walk a private owner (a Supabase anonymous user), kept where the API can't read it.
--   * Moves device IDs and old names off the public tables.
--   * Lets owners save privately, share, unshare, rename and delete their own walks.
--   * Adds a private photo bucket. Photos open through short-lived links.
--   * Lets someone ask for walks recorded before this change. You approve each request.
--
-- It is one transaction: if any line fails, nothing changes.

begin;

create schema private;
revoke all on schema private from public;
grant usage on schema private to anon, authenticated;

-- ── Who owns each walk ───────────────────────────────────────────
create table private.walk_owners as
  select id as walk_id,
         null::uuid as owner_id,
         device_id::text as legacy_device_id,
         creator_name::text as legacy_name
  from public.walks;

alter table private.walk_owners
  add primary key (walk_id),
  add foreign key (walk_id) references public.walks (id)
    on delete cascade deferrable initially deferred,
  add foreign key (owner_id) references auth.users (id) on delete set null;
create index on private.walk_owners (owner_id);
alter table private.walk_owners enable row level security;
revoke all on private.walk_owners from public, anon, authenticated;

-- Nothing on a public row may link one person's walks together
alter table public.walks alter column device_id drop not null;
alter table public.walks alter column creator_name drop not null;
update public.walks set device_id = null, creator_name = null;
alter table public.walks
  add constraint username_length check (char_length(creator_name) <= 30) not valid;

-- Every new walk gets its owner here. An old copy of the app still sends a
-- device ID and a name, so those are moved out of the public row too.
create function private.register_walk_owner() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  insert into private.walk_owners (walk_id, owner_id, legacy_device_id, legacy_name)
  values (new.id, auth.uid(), new.device_id::text, new.creator_name);
  new.device_id := null;
  new.creator_name := null;
  return new;
end $$;
revoke all on function private.register_walk_owner() from public;

create trigger register_walk_owner before insert on public.walks
  for each row execute function private.register_walk_owner();

create function private.owns_walk(walk public.walks.id%type) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from private.walk_owners o
    where o.walk_id = walk and o.owner_id = auth.uid()
  );
$$;

-- ── Walk rules ───────────────────────────────────────────────────
-- The stopgap rules now cover only the old app, which never signs in
alter policy "read shared walks" on public.walks to anon;
alter policy "add shared walks" on public.walks to anon;
alter policy "read photos of shared walks" on public.photos to anon;
alter policy "add photos to shared walks" on public.photos to anon;

create policy "owners read their walks" on public.walks
  for select to authenticated using (private.owns_walk(id));
-- A walk is always saved privately first. Sharing it is a separate update.
create policy "save a private walk" on public.walks
  for insert to authenticated with check (not is_shared);
create policy "owners change their walks" on public.walks
  for update to authenticated using (private.owns_walk(id)) with check (private.owns_walk(id));
create policy "owners delete their walks" on public.walks
  for delete to authenticated using (private.owns_walk(id));

revoke update on public.walks from anon, authenticated;
grant update (name, description, photo_count, uploaded, is_shared, creator_name)
  on public.walks to authenticated;

-- ── Photo rules ──────────────────────────────────────────────────
alter table public.photos alter column url drop not null;
alter table public.photos add column bucket text not null default 'sightspots-photos';

create policy "owners read their photos" on public.photos
  for select to authenticated using (private.owns_walk(walk_id));
create policy "owners add photos" on public.photos
  for insert to authenticated with check (
    private.owns_walk(walk_id)
    and url is null
    and bucket = 'walk-photos'
    and storage_path = walk_id::text || '/' || id::text || '.jpg'
  );
create policy "owners delete their photos" on public.photos
  for delete to authenticated using (private.owns_walk(walk_id));
revoke update on public.photos from anon, authenticated;

-- ── What the new app reads ───────────────────────────────────────
-- These list their columns one by one, so owners can never slip into them.
create view public.shared_walks as
  select id, name, description, started_at, ended_at, duration, distance,
         photo_count, route, uploaded, is_shared, creator_name, created_at
  from public.walks where is_shared;

create view public.my_walks as
  select id, name, description, started_at, ended_at, duration, distance,
         photo_count, route, uploaded, is_shared, creator_name, created_at
  from public.walks where private.owns_walk(id);

create view public.visible_photos as
  select p.id, p.walk_id, p.lat, p.lng, p.taken_at, p.bucket, p.storage_path, p.created_at
  from public.photos p join public.walks w on w.id = p.walk_id
  where w.is_shared or private.owns_walk(w.id);

-- Supabase grants full access to new views by default, and these skip the
-- table rules, so reading has to be the only thing allowed.
revoke all on public.shared_walks, public.my_walks, public.visible_photos
  from public, anon, authenticated;
grant select on public.shared_walks, public.visible_photos to anon, authenticated;
grant select on public.my_walks to authenticated;

-- ── Photo files ──────────────────────────────────────────────────
insert into storage.buckets (id, name, public) values ('walk-photos', 'walk-photos', false);

create function private.owns_photo_file(file text) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from private.walk_owners o
    where o.walk_id::text = split_part(file, '/', 1) and o.owner_id = auth.uid()
  );
$$;

create function private.can_see_photo_file(file text) returns boolean
language sql stable security definer set search_path = '' as $$
  select private.owns_photo_file(file) or exists (
    select 1 from public.walks w
    where w.id::text = split_part(file, '/', 1) and w.is_shared
  );
$$;

create policy "see photos of shared or own walks" on storage.objects
  for select to anon, authenticated using (
    bucket_id in ('walk-photos', 'sightspots-photos') and private.can_see_photo_file(name));
create policy "owners upload photos" on storage.objects
  for insert to authenticated with check (
    bucket_id = 'walk-photos' and private.owns_photo_file(name));
create policy "owners delete photo files" on storage.objects
  for delete to authenticated using (
    bucket_id in ('walk-photos', 'sightspots-photos') and private.owns_photo_file(name));

-- ── Walks recorded before this change ────────────────────────────
-- A device ID is not proof of ownership, because it used to be public.
-- So the app only files a request, and nothing moves until you approve it.
create table private.claim_requests (
  code             text primary key default upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 8)),
  user_id          uuid not null unique references auth.users (id) on delete cascade,
  legacy_device_id text not null check (char_length(legacy_device_id) <= 64),
  requested_at     timestamptz not null default now(),
  approved_at      timestamptz
);
alter table private.claim_requests enable row level security;
revoke all on private.claim_requests from public, anon, authenticated;

create function public.request_old_walks(old_device_id text) returns text
language plpgsql security definer set search_path = '' as $$
declare request private.claim_requests;
begin
  if auth.uid() is null then raise exception 'Not signed in'; end if;
  insert into private.claim_requests (user_id, legacy_device_id)
  values (auth.uid(), old_device_id)
  on conflict (user_id) do nothing;
  select * into request from private.claim_requests r where r.user_id = auth.uid();
  return case when request.approved_at is null then request.code else 'approved' end;
end $$;

-- Run by you in the SQL editor: select private.approve_claim('CODE');
create function private.approve_claim(claim_code text) returns integer
language plpgsql security definer set search_path = '' as $$
declare request private.claim_requests; moved integer;
begin
  select * into request from private.claim_requests r where r.code = upper(trim(claim_code));
  if not found then raise exception 'No request with that code'; end if;
  update private.walk_owners o set owner_id = request.user_id
    where o.legacy_device_id = request.legacy_device_id and o.owner_id is null;
  get diagnostics moved = row_count;
  update private.claim_requests r set approved_at = now() where r.code = request.code;
  return moved;
end $$;

-- ── Who may call what ────────────────────────────────────────────
revoke all on function private.owns_walk, private.owns_photo_file, private.can_see_photo_file,
  private.approve_claim, public.request_old_walks from public, anon, authenticated;
grant execute on function private.owns_walk, private.owns_photo_file, private.can_see_photo_file
  to anon, authenticated;
grant execute on function public.request_old_walks to authenticated;

commit;
