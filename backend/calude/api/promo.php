<?php
require_once __DIR__ . '/common.php';
$method = $_SERVER['REQUEST_METHOD'] ?? 'GET';

function promo_schema(): void {
    db()->exec("CREATE TABLE IF NOT EXISTS ani_promo (
        id TINYINT UNSIGNED NOT NULL PRIMARY KEY,
        on_flag TINYINT NOT NULL DEFAULT 0,
        img VARCHAR(500) NOT NULL DEFAULT '',
        url VARCHAR(500) NOT NULL DEFAULT '',
        title VARCHAR(120) NOT NULL DEFAULT ''
    ) DEFAULT CHARSET=utf8mb4");
}

try {
    ensure_schema();
    promo_schema();
    if ($method === 'GET') {
        $r = db()->query("SELECT on_flag, img, url, title FROM ani_promo WHERE id=1")->fetch();
        json_out(['on' => $r ? (int)$r['on_flag'] : 0, 'img' => $r['img'] ?? '', 'url' => $r['url'] ?? '', 'title' => $r['title'] ?? '']);
    }
    require_admin();
    if ($method !== 'POST') json_out(['error' => 'Method not allowed'], 405);
    $d = body_json();
    $on = empty($d['on']) ? 0 : 1;
    $img = trim((string)($d['img'] ?? ''));
    $url = trim((string)($d['url'] ?? ''));
    $title = trim((string)($d['title'] ?? ''));
    if ($img !== '' && !preg_match('~^https?://~', $img)) json_out(['error' => 'Banner image link https:// se shuru hona chahiye'], 400);
    if ($url !== '' && !preg_match('~^https?://~', $url)) json_out(['error' => 'Player link https:// se shuru hona chahiye'], 400);
    if ($on && ($img === '' || $url === '')) json_out(['error' => 'ON karne ke liye image aur player link dono daalo'], 400);
    db()->prepare("REPLACE INTO ani_promo (id,on_flag,img,url,title) VALUES (1,?,?,?,?)")->execute([$on, $img, $url, $title]);
    json_out(['ok' => true]);
} catch (Throwable $e) {
    json_out(['error' => 'Promo request failed: ' . $e->getMessage()], 500);
}