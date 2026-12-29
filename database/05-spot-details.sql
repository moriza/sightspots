-- Details for people who paste: room, ladder, surface and paste time.
-- Needs 04-guide.sql. Changes no walk, and no place that is already in the guide.
--
-- These details are private. The guide gives them back only to the phone that added the spot
-- and to the site owner. Everyone else gets the spot without them.
--
-- The app version before this one keeps working after it.
-- It is one transaction: if any line fails, nothing changes.

begin;

alter table private.guide_places
  add column room         text[] not null default '{}' check (room <@ array['sticker', 'paste', 'spray']),
  add column needs_ladder boolean not null default false,
  add column surface      text check (surface in ('rough', 'smooth')),
  add column paste_time   text check (paste_time in ('night', 'day'));

create function private.guide_details(p private.guide_places) returns jsonb
language sql immutable set search_path = '' as $$
  select jsonb_build_object('room', p.room, 'needs_ladder', p.needs_ladder,
                            'surface', p.surface, 'paste_time', p.paste_time);
$$;
revoke all on function private.guide_details from public, anon, authenticated;

-- The three functions below are the ones from 04-guide.sql with the details added.
create or replace function public.guide_list() returns jsonb
language sql stable security definer set search_path = '' as $$
  select jsonb_build_object(
    'open', private.guide_is_open(),
    'takes_details', true,
    'places', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', p.id, 'lat', p.lat, 'lng', p.lng, 'posted_by', p.posted_by, 'artist', p.artist,
        'note', p.note, 'created_at', p.created_at,
        'is_mine', coalesce(p.owner_id = auth.uid(), false),
        -- private: only the phone that added the spot gets these back
        'details', case when p.owner_id = auth.uid() then private.guide_details(p) end,
        'photos', (select jsonb_agg(jsonb_build_object('id', f.id, 'taken_at', f.taken_at) order by f.position)
                   from private.guide_photos f where f.place_id = p.id)
      ) order by p.created_at desc)
      from (select * from private.guide_places g where g.status = 'live'
            order by g.created_at desc limit 1000) p), '[]'::jsonb));
$$;

create or replace function public.guide_add(place jsonb) returns void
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

  insert into private.guide_places as g (id, owner_id, lat, lng, posted_by, artist, note, room, needs_ladder, surface, paste_time)
  values (new_id, me, (place ->> 'lat')::float8, (place ->> 'lng')::float8,
          place ->> 'posted_by', nullif(place ->> 'artist', ''), nullif(trim(place ->> 'note'), ''),
          case when jsonb_typeof(place -> 'room') = 'array'
               then array(select distinct jsonb_array_elements_text(place -> 'room') order by 1) else '{}' end,
          coalesce((place ->> 'needs_ladder')::boolean, false),
          nullif(place ->> 'surface', ''), nullif(place ->> 'paste_time', ''))
  on conflict (id) do update set lat = excluded.lat, lng = excluded.lng, posted_by = excluded.posted_by,
    artist = excluded.artist, note = excluded.note, room = excluded.room,
    needs_ladder = excluded.needs_ladder, surface = excluded.surface, paste_time = excluded.paste_time;

  -- A clock that is wrong can't put a photo in the future
  insert into private.guide_photos (id, place_id, taken_at, position)
  select (f.value ->> 'id')::uuid, new_id, least((f.value ->> 'taken_at')::timestamptz, now()), f.ordinality
  from jsonb_array_elements(photos) with ordinality f;
end $$;

create or replace function public.owner_guide_list() returns jsonb
language plpgsql stable security definer set search_path = '' as $$
begin
  perform private.must_be_site_owner();
  return jsonb_build_object(
    'paused', (select s.paused from private.guide_settings s),
    'places', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', p.id, 'status', p.status, 'lat', p.lat, 'lng', p.lng, 'posted_by', p.posted_by,
        'artist', p.artist, 'note', p.note, 'created_at', p.created_at,
        'details', private.guide_details(p),
        'is_new', p.created_at > (select s.seen_at from private.guide_settings s),
        'photos', (select jsonb_agg(f.id order by f.position) from private.guide_photos f where f.place_id = p.id),
        'reports', coalesce((select jsonb_object_agg(c.reason, c.n) from (
            select r.reason, count(*) as n from private.guide_reports r where r.place_id = p.id group by r.reason) c), '{}'::jsonb)
      ) order by p.created_at desc)
      from private.guide_places p
      -- a draft is someone still uploading, or an upload that stopped halfway
      where p.status <> 'draft' or p.created_at < now() - interval '1 hour'), '[]'::jsonb));
end $$;

commit;
