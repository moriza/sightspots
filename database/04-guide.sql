-- Public guide: anyone can share street art with an Instagram tag, and you monitor it.
-- Needs 01-private-identity.sql and 03-owner-page.sql. Changes no walk and no walk photo.
--
-- What it does
--   * Adds guide places and their photos, apart from the walks.
--   * Lets a phone's private identity share a place, and delete its own.
--   * Shows a new place at once. The site owner can remove it, put it back or delete it for good.
--   * Limits how much one phone can add in an hour, and lets the owner pause new places.
--   * Lets anyone report a place. A report changes nothing by itself.
--
-- What it does not do
--   * Check that an Instagram tag belongs to the person typing it. Only its spelling is checked.
--
-- Nobody can add a place until there is a site owner, so there is always someone who can remove one.
-- It is one transaction: if any line fails, nothing changes.

begin;

-- ── Tables. The app never touches them directly, only the functions below. ──
create table private.guide_places (
  id         uuid primary key,
  owner_id   uuid references auth.users (id) on delete set null,
  status     text not null default 'draft' check (status in ('draft', 'live', 'removed')),
  lat        double precision not null check (lat between -90 and 90),
  lng        double precision not null check (lng between -180 and 180),
  posted_by  text not null,
  artist     text,
  note       text check (char_length(note) <= 300),
  created_at timestamptz not null default now(),
  constraint posted_by_is_a_tag check (posted_by ~ '^@(?!\.)(?!.*\.\.)[a-z0-9._]{0,29}[a-z0-9_]$'),
  constraint artist_is_a_tag    check (artist    ~ '^@(?!\.)(?!.*\.\.)[a-z0-9._]{0,29}[a-z0-9_]$')
);
create index on private.guide_places (status, created_at desc);
create index on private.guide_places (owner_id, created_at);

create table private.guide_photos (
  id       uuid primary key,
  place_id uuid not null references private.guide_places (id) on delete cascade,
  taken_at timestamptz not null,
  position smallint not null
);
create index on private.guide_photos (place_id, position);

create table private.guide_reports (
  place_id   uuid not null references private.guide_places (id) on delete cascade,
  user_id    uuid not null references auth.users (id) on delete cascade,
  reason     text not null check (reason in ('gone', 'wrong-place', 'not-street-art', 'please-remove')),
  created_at timestamptz not null default now(),
  primary key (place_id, user_id)
);

-- Counts attempts, so deleting a place doesn't reset the hourly limit
create table private.guide_hits (
  user_id uuid not null references auth.users (id) on delete cascade,
  what    text not null,
  at      timestamptz not null default now()
);
create index on private.guide_hits (user_id, what, at);

create table private.guide_settings (
  one_row boolean primary key default true check (one_row),
  paused  boolean not null default false,
  seen_at timestamptz not null default now()
);
insert into private.guide_settings default values;

alter table private.guide_places   enable row level security;
alter table private.guide_photos   enable row level security;
alter table private.guide_reports  enable row level security;
alter table private.guide_hits     enable row level security;
alter table private.guide_settings enable row level security;
revoke all on private.guide_places, private.guide_photos, private.guide_reports,
  private.guide_hits, private.guide_settings from public, anon, authenticated;

-- ── Small helpers ────────────────────────────────────────────────
create function private.guide_is_open() returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from private.site_owners)
     and not (select s.paused from private.guide_settings s);
$$;

-- The lock makes two requests from one phone wait for each other, so neither slips past the count
create function private.guide_limit(action text, most integer) returns void
language plpgsql security definer set search_path = '' as $$
begin
  perform pg_advisory_xact_lock(hashtextextended(auth.uid()::text || action, 0));
  delete from private.guide_hits h where h.at < now() - interval '1 day';
  if (select count(*) from private.guide_hits h
      where h.user_id = auth.uid() and h.what = action and h.at > now() - interval '1 hour') >= most then
    raise exception 'slow-down' using errcode = 'P0001';
  end if;
  insert into private.guide_hits (user_id, what) values (auth.uid(), action);
end $$;

create function private.guide_photos_missing(place uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from private.guide_photos f cross join (values ('.jpg'), ('-thumb.jpg')) as v (ending)
    where f.place_id = place and not exists (
      select 1 from storage.objects o
      where o.bucket_id = 'guide-photos' and o.name = place || '/' || f.id || v.ending));
$$;

-- ── What anyone can see ──────────────────────────────────────────
-- Never says which phone shared a place, only whether it was yours.
create function public.guide_list() returns jsonb
language sql stable security definer set search_path = '' as $$
  select jsonb_build_object(
    'open', private.guide_is_open(),
    'places', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', p.id, 'lat', p.lat, 'lng', p.lng, 'posted_by', p.posted_by, 'artist', p.artist,
        'note', p.note, 'created_at', p.created_at,
        'is_mine', coalesce(p.owner_id = auth.uid(), false),
        'photos', (select jsonb_agg(jsonb_build_object('id', f.id, 'taken_at', f.taken_at) order by f.position)
                   from private.guide_photos f where f.place_id = p.id)
      ) order by p.created_at desc)
      from (select * from private.guide_places g where g.status = 'live'
            order by g.created_at desc limit 1000) p), '[]'::jsonb));
$$;

-- ── Sharing a place: add, upload the photos, publish ─────────────
create function public.guide_add(place jsonb) returns void
language plpgsql security definer set search_path = '' as $$
declare
  me uuid := auth.uid();
  new_id uuid := (place ->> 'id')::uuid;
  photos jsonb := place -> 'photos';
  had private.guide_places;
begin
  if me is null then raise exception 'Not signed in' using errcode = '42501'; end if;
  if not private.guide_is_open() then raise exception 'paused' using errcode = 'P0001'; end if;

  if photos is null or jsonb_typeof(photos) <> 'array' or jsonb_array_length(photos) not between 1 and 8 then
    raise exception 'bad-photos' using errcode = 'P0001';
  end if;

  -- The same place again is another try after something failed. It may have been edited meanwhile.
  select * into had from private.guide_places g where g.id = new_id for update;
  if found then
    if had.owner_id is distinct from me or had.status <> 'draft' then
      raise exception 'taken' using errcode = 'P0001';
    end if;
    delete from private.guide_photos f where f.place_id = new_id;
  else
    if (select count(*) from private.guide_places) >= 5000 then
      raise exception 'full' using errcode = 'P0001';
    end if;
    perform private.guide_limit('add', 10);
  end if;

  insert into private.guide_places as g (id, owner_id, lat, lng, posted_by, artist, note)
  values (new_id, me, (place ->> 'lat')::float8, (place ->> 'lng')::float8,
          place ->> 'posted_by', nullif(place ->> 'artist', ''), nullif(trim(place ->> 'note'), ''))
  on conflict (id) do update set lat = excluded.lat, lng = excluded.lng, posted_by = excluded.posted_by,
    artist = excluded.artist, note = excluded.note;

  -- A clock that is wrong can't put a photo in the future
  insert into private.guide_photos (id, place_id, taken_at, position)
  select (f.value ->> 'id')::uuid, new_id, least((f.value ->> 'taken_at')::timestamptz, now()), f.ordinality
  from jsonb_array_elements(photos) with ordinality f;
end $$;

create function public.guide_publish(place uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare now_status text;
begin
  select g.status into now_status from private.guide_places g
    where g.id = place and g.owner_id = auth.uid() for update;
  if not found or now_status = 'removed' then raise exception 'gone' using errcode = 'P0001'; end if;
  if now_status = 'live' then return; end if;
  if not private.guide_is_open() then raise exception 'paused' using errcode = 'P0001'; end if;
  if private.guide_photos_missing(place) then raise exception 'photos-missing' using errcode = 'P0001'; end if;
  update private.guide_places g set status = 'live', created_at = now() where g.id = place;
end $$;

-- The photo files go first. This refuses while any are left.
create function private.guide_drop(place uuid) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if exists (select 1 from storage.objects o
             where o.bucket_id = 'guide-photos' and split_part(o.name, '/', 1) = place::text) then
    raise exception 'files-left' using errcode = 'P0001';
  end if;
  delete from private.guide_places g where g.id = place;
end $$;

-- Out of view at once, so nothing half-deleted stays public
create function public.guide_unpublish(place uuid) returns void
language plpgsql security definer set search_path = '' as $$
begin
  update private.guide_places g set status = 'draft'
    where g.id = place and g.owner_id = auth.uid() and g.status = 'live';
end $$;

create function public.guide_delete(place uuid) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if not exists (select 1 from private.guide_places g
                 where g.id = place and g.owner_id = auth.uid() and g.status = 'draft') then
    raise exception 'gone' using errcode = 'P0001';
  end if;
  perform private.guide_drop(place);
end $$;

create function public.guide_report(place uuid, reason text) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if auth.uid() is null then raise exception 'Not signed in' using errcode = '42501'; end if;
  if not exists (select 1 from private.guide_places g where g.id = place and g.status = 'live') then
    raise exception 'gone' using errcode = 'P0001';
  end if;
  perform private.guide_limit('report', 20);
  insert into private.guide_reports as r (place_id, user_id, reason) values (place, auth.uid(), reason)
    on conflict (place_id, user_id) do update set reason = excluded.reason, created_at = now();
end $$;

-- ── What the owner page calls ────────────────────────────────────
create function private.must_be_site_owner() returns void
language plpgsql stable security definer set search_path = '' as $$
begin
  if not private.is_site_owner() then
    raise exception 'Not the site owner' using errcode = '42501';
  end if;
end $$;

create function public.owner_guide_list() returns jsonb
language plpgsql stable security definer set search_path = '' as $$
begin
  perform private.must_be_site_owner();
  return jsonb_build_object(
    'paused', (select s.paused from private.guide_settings s),
    'places', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', p.id, 'status', p.status, 'lat', p.lat, 'lng', p.lng, 'posted_by', p.posted_by,
        'artist', p.artist, 'note', p.note, 'created_at', p.created_at,
        'is_new', p.created_at > (select s.seen_at from private.guide_settings s),
        'photos', (select jsonb_agg(f.id order by f.position) from private.guide_photos f where f.place_id = p.id),
        'reports', coalesce((select jsonb_object_agg(c.reason, c.n) from (
            select r.reason, count(*) as n from private.guide_reports r where r.place_id = p.id group by r.reason) c), '{}'::jsonb)
      ) order by p.created_at desc)
      from private.guide_places p
      -- a draft is someone still uploading, or an upload that stopped halfway
      where p.status <> 'draft' or p.created_at < now() - interval '1 hour'), '[]'::jsonb));
end $$;

create function public.owner_guide_set_live(place uuid, live boolean) returns void
language plpgsql security definer set search_path = '' as $$
begin
  perform private.must_be_site_owner();
  -- an upload that stopped halfway can be removed and deleted, but not shown
  if live and private.guide_photos_missing(place) then
    raise exception 'photos-missing' using errcode = 'P0001';
  end if;
  -- putting a place back also settles its reports
  if live then delete from private.guide_reports r where r.place_id = place; end if;
  update private.guide_places g set status = case when live then 'live' else 'removed' end
    where g.id = place and (not live or g.status = 'removed');
end $$;

create function public.owner_guide_clear_reports(place uuid) returns void
language plpgsql security definer set search_path = '' as $$
begin
  perform private.must_be_site_owner();
  delete from private.guide_reports r where r.place_id = place;
end $$;

create function public.owner_guide_delete(place uuid) returns void
language plpgsql security definer set search_path = '' as $$
begin
  perform private.must_be_site_owner();
  if exists (select 1 from private.guide_places g where g.id = place and g.status <> 'removed') then
    raise exception 'Remove it first' using errcode = 'P0001';
  end if;
  perform private.guide_drop(place);
end $$;

create function public.owner_guide_pause(pause boolean) returns void
language plpgsql security definer set search_path = '' as $$
begin
  perform private.must_be_site_owner();
  update private.guide_settings set paused = pause where one_row;
end $$;

-- Only up to the newest place that was on screen, so one that arrives meanwhile stays new
create function public.owner_guide_seen(up_to timestamptz) returns void
language plpgsql security definer set search_path = '' as $$
begin
  perform private.must_be_site_owner();
  update private.guide_settings set seen_at = greatest(seen_at, least(up_to, now())) where one_row;
end $$;

-- ── Photo files ──────────────────────────────────────────────────
-- Private bucket: photos open through links that stop working after an hour.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('guide-photos', 'guide-photos', false, 3000000, array['image/jpeg']);

create function private.can_see_guide_file(file text) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from private.guide_places g
    where g.id::text = split_part(file, '/', 1)
      and (g.status = 'live' or (g.status = 'draft' and g.owner_id = auth.uid()) or private.is_site_owner()));
$$;

-- Only the exact files of a place you are still sharing
create function private.can_add_guide_file(file text) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from private.guide_places g join private.guide_photos f on f.place_id = g.id
    where g.status = 'draft' and g.owner_id = auth.uid()
      and file in (g.id || '/' || f.id || '.jpg', g.id || '/' || f.id || '-thumb.jpg'));
$$;

create function private.can_delete_guide_file(file text) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from private.guide_places g
    where g.id::text = split_part(file, '/', 1)
      and ((g.status = 'draft' and g.owner_id = auth.uid())
           or (g.status = 'removed' and private.is_site_owner())));
$$;

create policy "see guide photos" on storage.objects for select to anon, authenticated
  using (bucket_id = 'guide-photos' and private.can_see_guide_file(name));
create policy "add guide photos" on storage.objects for insert to authenticated
  with check (bucket_id = 'guide-photos' and private.can_add_guide_file(name));
create policy "delete guide photos" on storage.objects for delete to authenticated
  using (bucket_id = 'guide-photos' and private.can_delete_guide_file(name));

-- ── Who may call what ────────────────────────────────────────────
revoke all on function private.guide_is_open, private.guide_limit, private.guide_drop, private.guide_photos_missing, private.must_be_site_owner,
  private.can_see_guide_file, private.can_add_guide_file, private.can_delete_guide_file,
  public.guide_list, public.guide_add, public.guide_publish, public.guide_unpublish, public.guide_delete, public.guide_report,
  public.owner_guide_list, public.owner_guide_set_live, public.owner_guide_clear_reports,
  public.owner_guide_delete, public.owner_guide_pause, public.owner_guide_seen
  from public, anon, authenticated;
grant execute on function public.guide_list, private.can_see_guide_file to anon, authenticated;
grant execute on function private.can_add_guide_file, private.can_delete_guide_file,
  public.guide_add, public.guide_publish, public.guide_unpublish, public.guide_delete, public.guide_report,
  public.owner_guide_list, public.owner_guide_set_live, public.owner_guide_clear_reports,
  public.owner_guide_delete, public.owner_guide_pause, public.owner_guide_seen to authenticated;

commit;
