NOXFLIX v2 UPDATE (config.php is NOT included - your existing api/config.php stays untouched)

1. Back up your current site, then upload these files over the old ones:
   index.html, styles.css, app.js, admin.html, admin.js
   api/titles.php, api/providers.php, api/migrate.php
   (api/common.php, auth.php, logout.php are unchanged.)
2. Open admin.html and log in (same browser).
3. (Optional now) api/common.php auto-adds the new columns; migrate.php is no longer required.
   It adds the new columns (seasons, episodes, visible, sandbox). Then DELETE api/migrate.php.
4. In Admin > edit each series and fill "Total seasons" and "Episodes per season".

NEW IN THE PLAYER: player on top -> season/episode chips -> server buttons at bottom,
fullscreen + reload buttons, remembers last season/episode/server per title.
NEW IN ADMIN: stats, search/filter, show/hide titles, edit servers, reorder servers,
per-server sandbox switch, JSON backup export/import, poster preview.
