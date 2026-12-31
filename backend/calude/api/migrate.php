<?php
// One-time upgrade. Log in at admin.html first (same browser), then open /api/migrate.php. Delete this file afterwards.
require_once __DIR__ . '/common.php';
require_admin();
$cols = [
    ['titles', 'seasons', 'SMALLINT UNSIGNED NULL'],
    ['titles', 'episodes', 'SMALLINT UNSIGNED NULL'],
    ['titles', 'visible', 'TINYINT(1) NOT NULL DEFAULT 1'],
    ['providers', 'sandbox', 'TINYINT(1) NOT NULL DEFAULT 1'],
];
try {
    $added = [];
    foreach ($cols as [$t, $c, $def]) {
        if (!db()->query("SHOW COLUMNS FROM `$t` LIKE '$c'")->fetch()) {
            db()->exec("ALTER TABLE `$t` ADD COLUMN `$c` $def");
            $added[] = "$t.$c";
        }
    }
    json_out(['ok' => true, 'added' => $added, 'message' => 'Done. Delete api/migrate.php now.']);
} catch (Throwable $e) {
    json_out(['error' => 'Migration failed. Check database permissions.'], 500);
}
