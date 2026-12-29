# Database changes for private identity

Nothing here runs by itself. Paste each file into the Supabase SQL editor, in this order.

| Order | What | Notes |
|---|---|---|
| 1 | Run `01-private-identity.sql` | The old app keeps working. Old device IDs and names leave the public tables. |
| 2 | Turn on **Allow anonymous sign-ins** under Authentication in the Supabase dashboard | This gives each browser its private identity. New sign-ins are rate limited per network. |
| 3 | Put the new `index.html` on the live site | Check it on a real phone: record, save, share, stop sharing, delete. |
| 4 | Run `02-close-old-access.sql` | Strangers can no longer add walks or photos, and old direct photo links stop opening. |

## If the steps happen at different times

- **Database first (steps 1 and 2), app later:** safe. The old app can still show shared walks and share new ones. Those are stored without a device ID or name.
- **App first:** no walks are lost, but shared walks don't load. The app says it can't reach SightSpots and keeps new walks on the phone. They upload by themselves once steps 1 and 2 are done.
- **Going back to the old `index.html` after step 3:** walks kept on a phone stay there and open in both versions. Private walks already saved to the server don't show in the old app, but come back with the new one. If step 4 has run, run `undo-02.sql` too.
- **Step 4 before the new app is live:** the old app stops showing shared walks and can't share. `undo-02.sql` reverses it.

## Trying the new app next to the old one

Two copies on the same site share one storage on each phone, whatever folder they are in. Sharing or deleting a phone-only walk in one copy affects the other, and opening the new copy ends any walk the old one hasn't finished. Test in a browser that has never opened the old app, or on another web address.

## Walks recorded before this change

They have no proven owner. A device ID can't prove it, because device IDs used to be public.

- Shared ones stay public, now without a name.
- Unshared ones on the server are visible to nobody in the app.
- Walks saved only on a phone stay there until the person shares them.

Once a person owns their old walks, shared or not, they can stop sharing and delete them in the app like any other walk. Deleting also removes the photo files: the original, any smaller copy, and the thumbnail (`<photo>-thumb.jpg`, next to the photo in `walk-photos`).

### The person still has the browser they recorded with

They open their profile there, tap **Ask for my older walks** and send you the code. First see which walks the code covers, and ask the person something only the owner would know, such as where or when they walked:

```sql
select w.id, w.name, w.started_at, w.photo_count, w.is_shared
from private.claim_requests r
join private.walk_owners o on o.legacy_device_id = r.legacy_device_id and o.owner_id is null
join public.walks w on w.id = o.walk_id
where r.code = 'CODE';
```

If it's them:

```sql
select private.approve_claim('CODE');
```

It returns how many walks moved. A walk can only be claimed once.

### The old browser is gone

Make up a name, such as `Test 4821`, and give it to the person. They record a short walk with that name in the new app and don't share it. Find both walks:

```sql
select w.id, w.name, w.started_at, w.photo_count, w.is_shared, o.owner_id is not null as has_owner
from public.walks w join private.walk_owners o on o.walk_id = w.id
order by w.started_at desc;
```

Then move the old walk to them, along with every unclaimed walk from the same old browser:

```sql
update private.walk_owners old
set owner_id = new.owner_id
from private.walk_owners new
where new.walk_id = 'THEIR NEW WALK ID'
  and new.owner_id is not null
  and old.owner_id is null
  and old.legacy_device_id = (
    select legacy_device_id from private.walk_owners where walk_id = 'OLD WALK ID')
returning old.walk_id;
```

### Hiding or removing an old walk yourself

To hide it (set it to `true` to show it again):

```sql
update public.walks set is_shared = false where id = 'OLD WALK ID';
```

To remove it for good, use the owner page below. Don't delete the row in SQL, because that leaves the photo files behind.

## The owner page

`owner.html` lets you stop sharing, share again and delete walks. To set it up:

1. In the Supabase dashboard, open Authentication, then Users, and choose **Add user**. Enter your email and a long password you use nowhere else, and turn on **Auto Confirm User**.
2. Run `03-owner-page.sql` in the SQL editor. It changes no walk.
3. Run this with the same email. It prints `added`.

   ```sql
   select private.add_site_owner('YOUR EMAIL');
   ```

4. Put `owner.html` next to `index.html` on the site and open it. `index.html` doesn't have to change.

How it behaves:

- The database checks the owner list on every request. Finding the page, or signing in with another account, gives no access.
- It reaches shared walks, walks you hid, and walks nobody owns. It shows only a count of other people's private walks, because the app promises "Only you can see them".
- Once you stop sharing a walk, its recorder can't share it again. The app tells them "This walk isn't shared yet. Check your connection and try again." You can share it again from the owner page.
- Stop sharing removes the Instagram tag (or old username) from the walk, as it does in the app. Sharing it again doesn't bring it back.
- Delete removes the photo files (originals, smaller copies and thumbnails) and then the walk. It can't be undone.
- You are signed out when the tab closes.

To remove someone's owner access, delete their user in the Supabase dashboard. To remove the whole feature, run `undo-03.sql` and take `owner.html` off the site.

## The street art guide

Anyone can add a place to the public guide with an Instagram name. It shows at once, and you monitor it from the Guide part of `owner.html`.

1. The owner page must be set up first (above). The guide takes no places until there is a site owner.
2. Run `04-guide.sql` in the SQL editor. It changes no walk.
3. Put the new `index.html` and `owner.html` on the site. If they go first, the guide only says it isn't open yet.

How it behaves:

- The database checks everything: the spelling of the Instagram name, who may change a place, and a limit of 10 new places an hour for each phone. Nothing checks that an Instagram name belongs to the person typing it.
- The database never tells the app which phone added a place, only whether it was yours.
- Someone can delete the places they added, from the same browser.
- A report never hides a place. It only shows on the owner page.
- **Remove** hides a place and its photos. Its poster can't bring it back. **Delete for good** can't be undone.
- Photos are cleaned of hidden data on the phone before they are sent. The server checks only that they are declared as JPEG and are under 3 MB.

Then run `05-spot-details.sql`. It adds room (sticker, paste, spray), surface, paste time and ladder to a spot. The app shows those fields only once it has run. The database gives them back only to the phone that added the spot and to the site owner. The app before this version keeps working with it.

`undo-04.sql` removes the guide and everything in it.

## Limits

- The private identity lives in the browser. Someone who clears their browser data or changes phones can't get back to walks on the server. Linking an email would fix that and isn't built.
- Photo links last an hour, so a link that was copied can work for up to an hour after sharing is turned off.
- `01-private-identity.sql` has no undo file. Once people have saved private walks, undoing it would leave those walks without an owner.
