-- Undoes 04-guide.sql, and 05-spot-details.sql if it has run. This permanently removes every guide place and report. Walks are not touched.
-- First empty and delete the guide-photos bucket in the Supabase dashboard, under Storage.
-- Photo files can't be deleted from SQL.
begin;
drop policy "see guide photos" on storage.objects;
drop policy "add guide photos" on storage.objects;
drop policy "delete guide photos" on storage.objects;
drop function public.guide_list, public.guide_add, public.guide_publish, public.guide_unpublish, public.guide_delete, public.guide_report,
  public.owner_guide_list, public.owner_guide_set_live, public.owner_guide_clear_reports,
  public.owner_guide_delete, public.owner_guide_pause, public.owner_guide_seen;
drop function private.can_see_guide_file, private.can_add_guide_file, private.can_delete_guide_file,
  private.guide_is_open, private.guide_limit, private.guide_drop, private.guide_photos_missing, private.must_be_site_owner;
drop function if exists private.guide_details;
drop table private.guide_reports, private.guide_photos, private.guide_places, private.guide_hits, private.guide_settings;
commit;
