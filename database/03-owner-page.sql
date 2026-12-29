-- Owner page. Needs 01-private-identity.sql. Works before or after 02-close-old-access.sql.
--
-- What it does
--   * Keeps a list of who runs this site. It starts empty, so nobody gets in until you add yourself.
--   * Lets a site owner list walks, stop sharing them, share them again and delete them.
--   * Keeps a walk hidden once you hide it. Its recorder can't share it again, only you can.
--
-- What it does not do
--   * Show or open walks someone saved privately and never shared. The app promises
--     "Only you can see them". The owner page only gets a count of them.
--
-- It is one transaction: if any line fails, nothing changes. Running it changes no walk.

begin;

-- ── Who runs this site ───────────────────────────────────────────
create table private.site_owners (
  user_id  uuid primary key references auth.users (id) on delete cascade,
  added_at timestamptz not null default now()
);
alter table private.site_owners enable row level security;
revoke all on private.site_owners from public, anon, authenticated;

create function private.is_site_owner() returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from private.site_owners s where s.user_id = auth.uid());
$$;

-- Run by you in the SQL editor: select private.add_site_owner('YOUR EMAIL');
create function private.add_site_owner(owner_email text) returns text
language plpgsql security definer set search_path = '' as $$
declare found_id uuid;
begin
  select u.id into found_id from auth.users u
    where lower(u.email) = lower(trim(owner_email)) and u.email_confirmed_at is not null;
  if found_id is null then raise exception 'No confirmed user with that email'; end if;
  insert into private.site_owners (user_id) values (found_id) on conflict do nothing;
  return 'added';
end $$;

-- ── Walks you have hidden ────────────────────────────────────────
create table private.hidden_walks as
  select id as walk_id, now() as hidden_at from public.walks with no data;
alter table private.hidden_walks
  add primary key (walk_id),
  alter column hidden_at set default now(),
  add foreign key (walk_id) references public.walks (id) on delete cascade;
alter table private.hidden_walks enable row level security;
revoke all on private.hidden_walks from public, anon, authenticated;

create function private.keep_hidden_walks_hidden() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if exists (select 1 from private.hidden_walks h where h.walk_id = new.id) then
    raise exception 'This walk was hidden by the site owner' using errcode = '42501';
  end if;
  return new;
end $$;

create trigger keep_hidden_walks_hidden before update on public.walks
  for each row when (new.is_shared and not coalesce(old.is_shared, false))
  execute function private.keep_hidden_walks_hidden();

-- ── Which walks the owner page reaches ───────────────────────────
-- Shared walks, walks you hid, and walks nobody owns (recorded before private saving).
-- Every rule below goes through this one function.
create function private.site_owner_can_manage(walk text) returns boolean
language sql stable security definer set search_path = '' as $$
  select private.is_site_owner() and exists (
    select 1 from public.walks w
    left join private.walk_owners o on o.walk_id = w.id
    where w.id::text = walk
      and (w.is_shared or o.owner_id is null
           or exists (select 1 from private.hidden_walks h where h.walk_id = w.id))
  );
$$;

-- ── What the owner page calls ────────────────────────────────────
create function public.owner_list_walks() returns jsonb
language plpgsql stable security definer set search_path = '' as $$
begin
  if not private.is_site_owner() then
    raise exception 'Not the site owner' using errcode = '42501';
  end if;
  return jsonb_build_object(
    'walks', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', w.id, 'name', w.name, 'description', w.description, 'username', w.creator_name,
        'started_at', w.started_at, 'duration', w.duration, 'distance', w.distance,
        'is_shared', coalesce(w.is_shared, false),
        'hidden_by_you', exists (select 1 from private.hidden_walks h where h.walk_id = w.id),
        'photos', coalesce((
          select jsonb_agg(jsonb_build_object('bucket', p.bucket, 'path', p.storage_path) order by p.taken_at)
          from public.photos p where p.walk_id = w.id), '[]'::jsonb)
      ) order by w.started_at desc)
      from public.walks w where private.site_owner_can_manage(w.id::text)), '[]'::jsonb),
    'private_count', (
      select count(*) from public.walks w where not private.site_owner_can_manage(w.id::text))
  );
end $$;

-- Hiding also clears the username, the same as Stop sharing in the app.
create function public.owner_set_shared(walk text, shared boolean) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if shared is null or not private.site_owner_can_manage(walk) then
    raise exception 'Not allowed' using errcode = '42501';
  end if;
  if shared then
    delete from private.hidden_walks h where h.walk_id::text = walk;
    update public.walks w set is_shared = true where w.id::text = walk;
  else
    insert into private.hidden_walks (walk_id)
      select w.id from public.walks w where w.id::text = walk on conflict do nothing;
    update public.walks w set is_shared = false, creator_name = null where w.id::text = walk;
  end if;
end $$;

-- The page deletes the photo files first. This refuses while any are left,
-- so a walk can't disappear and leave its photos behind.
create function public.owner_delete_walk(walk text) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if not private.site_owner_can_manage(walk) then
    raise exception 'Not allowed' using errcode = '42501';
  end if;
  if exists (select 1 from storage.objects f
             where f.bucket_id in ('walk-photos', 'sightspots-photos')
               and split_part(f.name, '/', 1) = walk) then
    raise exception 'This walk still has photo files';
  end if;
  delete from public.photos p where p.walk_id::text = walk;
  delete from public.walks w where w.id::text = walk;
end $$;

-- ── Photo files ──────────────────────────────────────────────────
create policy "site owner sees photo files" on storage.objects
  for select to authenticated using (
    bucket_id in ('walk-photos', 'sightspots-photos')
    and private.site_owner_can_manage(split_part(name, '/', 1)));
create policy "site owner deletes photo files" on storage.objects
  for delete to authenticated using (
    bucket_id in ('walk-photos', 'sightspots-photos')
    and private.site_owner_can_manage(split_part(name, '/', 1)));

-- ── Who may call what ────────────────────────────────────────────
-- Phones are "authenticated" too, so each function checks the owner list itself.
revoke all on function private.is_site_owner, private.add_site_owner, private.keep_hidden_walks_hidden,
  private.site_owner_can_manage, public.owner_list_walks, public.owner_set_shared, public.owner_delete_walk
  from public, anon, authenticated;
grant execute on function private.site_owner_can_manage, public.owner_list_walks,
  public.owner_set_shared, public.owner_delete_walk to authenticated;

commit;
