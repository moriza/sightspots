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
- **Step 4 before the new app is live:** the old app stops showing shared walks and can't share. `undo-02.sql` reverses it.

## Walks recorded before this change

They have no proven owner. A device ID can't prove it, because device IDs used to be public.

- Shared ones stay public, now without a name.
- Unshared ones on the server are visible to nobody in the app.
- To get them back, the person opens their profile in the same browser they recorded with, taps **Ask for my older walks** and sends you the code. Check that it really is them, then run:

```sql
select private.approve_claim('CODE');
```

It returns how many walks moved. A device's walks can only be claimed once.

- Walks saved only on a phone stay there until the person shares them.

## Limits

- The private identity lives in the browser. Someone who clears their browser data or changes phones can't get back to walks on the server. Linking an email would fix that and isn't built.
- Photo links last an hour, so a link that was copied can work for up to an hour after sharing is turned off.
- `01-private-identity.sql` has no undo file. Once people have saved private walks, undoing it would leave those walks without an owner.
