# Syncing On hold, Dropped and Removed

The app is ready to sync these, but the backend has no field for them yet. Until it does, statuses stay on each device.

## What the backend needs

Add a nullable `status` to each profile's library row, with the allowed values `hidden`, `hold` and `dropped`.

- `GET /track/library/{profile}`: include `status` on **every** row, using `null` when unset. The app turns syncing on when it sees the key.
- `PUT /track/library/{profile}/{movie|show}/{tmdb_id}`: accept an optional `status`. `null` clears it. A missing key leaves it unchanged. Create the row if needed, and do not change `watchlisted` or `rating` when they are missing.
- Treat a change like other library writes: bump `library_version`, so other devices refetch.

Rows must stay in the response while they have a status, even with no rating and `watchlisted: false`.

## What the app does

The first time it sees the field, each device sends the statuses saved on it. After that the server copy is used, except for changes that have not been sent yet.
