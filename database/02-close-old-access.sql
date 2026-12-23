-- STEP 2 of 2. Run AFTER the new app is live and checked on a phone.
--
-- What it does
--   * Removes the access the old app used, so strangers can't add walks or photos.
--   * Makes the old photo bucket private, so old direct photo links stop opening.
--
-- A tab still showing the old app will stop loading shared walks until it is reloaded.
-- Copies kept by browsers or caches can outlive this for a while.

begin;

drop policy "read shared walks" on public.walks;
drop policy "add shared walks" on public.walks;
drop policy "read photos of shared walks" on public.photos;
drop policy "add photos to shared walks" on public.photos;
drop policy "Allow anon uploads" on storage.objects;
update storage.buckets set public = false where id = 'sightspots-photos';

commit;
