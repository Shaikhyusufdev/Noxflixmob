<?php
require_once __DIR__ . '/common.php';
$method = $_SERVER['REQUEST_METHOD'] ?? 'GET';

/* list: 'ani' = ANI page ka hero (purani table), 'home' = Home page ka alag hero */
function hero_tbl(string $l): string { return $l === 'home' ? 'home_hero' : ($l === 'top10' ? 'home_top10' : 'ani_hero'); }
function hero_list($v): string { $v = (string)$v; return in_array($v, ['home', 'top10'], true) ? $v : 'ani'; }

function hero_schema(): void {
    foreach (['ani_hero', 'home_hero', 'home_top10'] as $tb) {
        db()->exec("CREATE TABLE IF NOT EXISTS $tb (
            title_id INT UNSIGNED NOT NULL PRIMARY KEY,
            sort_order INT NOT NULL DEFAULT 0,
            created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
        ) DEFAULT CHARSET=utf8mb4");
    }
}

/* Sirf wahi jo abhi bhi titles table me hain (delete hue titles apne aap hat jate hain) */
function hero_rows(string $l = 'ani'): array {
    $tb = hero_tbl($l);
    $rows = db()->query("SELECT h.title_id, h.sort_order FROM $tb h JOIN titles t ON t.id=h.title_id ORDER BY h.sort_order, h.title_id")->fetchAll();
    foreach ($rows as &$r) { $r['title_id'] = (int)$r['title_id']; $r['sort_order'] = (int)$r['sort_order']; }
    unset($r);
    return $rows;
}

try {
    ensure_schema();
    hero_schema();
    if ($method === 'GET') {
        $l = hero_list($_GET['list'] ?? '');
        json_out(['hero' => hero_rows($l)]);
    }
    require_admin();
    if ($method !== 'POST') json_out(['error' => 'Method not allowed'], 405);
    $d = body_json();
    $l = hero_list($d['list'] ?? '');
    $tb = hero_tbl($l);
    $a = (string)($d['action'] ?? '');
    $tid = (int)($d['title_id'] ?? 0);
    if ($tid < 1) json_out(['error' => 'Title id nahi mili'], 400);

    if ($a === 'set') {
        if (!empty($d['on'])) {
            if ($l === 'top10') {
    $cnt = (int)db()->query("SELECT COUNT(*) FROM $tb")->fetchColumn();
    $has = db()->prepare("SELECT 1 FROM $tb WHERE title_id=?"); $has->execute([$tid]);
    if ($cnt >= 10 && !$has->fetchColumn()) json_out(['error' => 'Top 10 full hai. Pehle koi title hatao.'], 400);
}
            $mx = (int)db()->query("SELECT COALESCE(MAX(sort_order),0) FROM $tb")->fetchColumn();
            db()->prepare("INSERT IGNORE INTO $tb (title_id, sort_order) VALUES (?,?)")->execute([$tid, $mx + 1]);
        } else {
            db()->prepare("DELETE FROM $tb WHERE title_id=?")->execute([$tid]);
        }
    } elseif ($a === 'move') {
        $ids = array_map('intval', array_column(hero_rows($l), 'title_id'));
        $i = array_search($tid, $ids, true);
        $j = $i === false ? false : $i + (($d['dir'] ?? '') === 'up' ? -1 : 1);
        if ($i !== false && isset($ids[$j])) { [$ids[$i], $ids[$j]] = [$ids[$j], $ids[$i]]; }
        $u = db()->prepare("UPDATE $tb SET sort_order=? WHERE title_id=?");
        foreach ($ids as $k => $id) $u->execute([$k + 1, $id]);
    } else {
        json_out(['error' => 'Unknown action'], 400);
    }
    json_out(['ok' => true]);
} catch (Throwable $e) {
    json_out(['error' => 'Hero request failed: ' . $e->getMessage()], 500);
}