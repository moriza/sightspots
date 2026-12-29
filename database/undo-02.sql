-- Undoes 02-close-old-access.sql, so the old app can work again.
begin;
create policy "read shared walks" on public.walks for select to anon using (is_shared);
create policy "add shared walks" on public.walks for insert to anon with check (is_shared);
create policy "read photos of shared walks" on public.photos for select to anon
  using (exists (select 1 from public.walks w where w.id = walk_id and w.is_shared));
create policy "add photos to shared walks" on public.photos for insert to anon
  with check (exists (select 1 from public.walks w where w.id = walk_id and w.is_shared));
create policy "Allow anon uploads" on storage.objects for insert to anon
  with check (bucket_id = 'sightspots-photos');
update storage.buckets set public = true where id = 'sightspots-photos';
commit;
