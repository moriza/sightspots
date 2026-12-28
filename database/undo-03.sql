-- Undoes 03-owner-page.sql. Walks you hid stay unshared, but their recorders can share them again.
begin;
drop policy "site owner sees photo files" on storage.objects;
drop policy "site owner deletes photo files" on storage.objects;
drop function public.owner_list_walks, public.owner_set_shared, public.owner_delete_walk;
drop trigger keep_hidden_walks_hidden on public.walks;
drop function private.keep_hidden_walks_hidden, private.site_owner_can_manage,
  private.add_site_owner, private.is_site_owner;
drop table private.hidden_walks, private.site_owners;
commit;
