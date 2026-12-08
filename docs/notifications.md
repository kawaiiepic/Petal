# Notifications

On desktop, the upper-right bell opens a scrollable notification popover.
On mobile, the bell opens a scrollable bottom sheet with New and Earlier
sections, plus Play, Follow back, or View actions where available. Dismiss it
by swiping down or tapping outside. Unread state is saved locally per profile
on that device. Watch-party invites can be joined or dismissed through
**Account → Notifications**. New releases are the titles
Petal tracks for the profile that release today; they appear here regardless of
whether device release alerts are enabled.

Watchlist additions and incoming/outgoing follows come from
`GET /social/notifications/:profile_id`. This endpoint requires the backend's
`0045_profile_notifications.sql` migration. It keeps the 50 most recent events
per profile, starting when the migration is applied. Earlier watchlist and
follow history is not backfilled. Older backends still show releases and invites.

To verify locally, run `flutter test test/desktop_notifications_test.dart
 test/mobile_notifications_test.dart test/notifications_page_test.dart
 test/settings_navigation_test.dart` in the client and
`node --test tests/profile-notifications.node.mjs` in the backend.
