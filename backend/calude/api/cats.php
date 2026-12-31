<?php
require_once __DIR__ . '/common.php';
$method = $_SERVER['REQUEST_METHOD'] ?? 'GET';

/* Fixed rows: [kind, default name, placement, ANI order, Home order] */
function fixed_rows(): array {
    return [
        ['recent',     'Recently Added', 'ani',  -3,  0],
        ['movies',     'Movies',         'ani',  -2,  0],
        ['series',     'TV Series',      'ani',  -1,  0],
        ['ani_movies', 'ANI Movies',     'home',  0, -2],
        ['ani_series', 'ANI Series',     'home',  0, -1],
    ];
}

function cat_schema(): void {
    db()->exec("CREATE TABLE IF NOT EXISTS ani_cats (
        id INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
        name VARCHAR(60) NOT NULL,
        sort_order INT NOT NULL DEFAULT 0,
        visible TINYINT(1) NOT NULL DEFAULT 1,
        created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
    ) DEFAULT CHARSET=utf8mb4");

    // naye columns (ek ek karke check, taaki beech me fail ho to agli baar phir try ho)
    $cols = [
        'kind'       => ["ALTER TABLE ani_cats ADD COLUMN kind VARCHAR(20) NOT NULL DEFAULT 'custom'", null],
        'placement'  => ["ALTER TABLE ani_cats ADD COLUMN placement VARCHAR(10) NOT NULL DEFAULT 'ani'", null],
        'home_order' => ["ALTER TABLE ani_cats ADD COLUMN home_order INT NOT NULL DEFAULT 0", "UPDATE ani_cats SET home_order=sort_order"],
    ];
    foreach ($cols as $c => $q) {
        $has = db()->query("SHOW COLUMNS FROM ani_cats LIKE '$c'")->fetch();
        if (!$has) {
            db()->exec($q[0]);
            if ($q[1]) db()->exec($q[1]);
        }
    }

    // fixed rows ek baar bana do (jo pehle se hain unko mat chhedo)
    $have = db()->query("SELECT kind FROM ani_cats WHERE kind<>'custom'")->fetchAll(PDO::FETCH_COLUMN);
    $ins = null;
    foreach (fixed_rows() as $f) {
        if (in_array($f[0], $have, true)) continue;
        if ($ins === null) $ins = db()->prepare("INSERT INTO ani_cats (name,kind,placement,sort_order,home_order) VALUES (?,?,?,?,?)");
        $ins->execute([$f[1], $f[0], $f[2], $f[3], $f[4]]);
    }
}

function cat_rows(bool $admin): array {
    $sql = "SELECT id,name,kind,placement,sort_order,home_order,visible FROM ani_cats" . ($admin ? '' : ' WHERE visible=1') . " ORDER BY sort_order,id";
    $rows = db()->query($sql)->fetchAll();
    foreach ($rows as &$r) {
        $r['id'] = (int)$r['id'];
        $r['sort_order'] = (int)$r['sort_order'];
        $r['home_order'] = (int)$r['home_order'];
        $r['visible'] = (int)$r['visible'];
    }
    unset($r);
    return $rows;
}

function cat_kind(int $id): string {
    $k = db()->prepare("SELECT kind FROM ani_cats WHERE id=?");
    $k->execute([$id]);
    return (string)$k->fetchColumn();
}

try {
    ensure_schema();
    cat_schema();
    if ($method === 'GET') {
        start_admin_session();
        json_out(['cats' => cat_rows(!empty($_SESSION['noxflix_admin']))]);
    }
    require_admin();
    if ($method !== 'POST') json_out(['error' => 'Method not allowed'], 405);
    $d = body_json();
    $a = (string)($d['action'] ?? '');
    $id = (int)($d['id'] ?? 0);

    if ($a === 'add') {
        $n = valid_text($d['name'] ?? '', 60);
        if ($n === '') json_out(['error' => 'Category ka naam daalo'], 400);
        $p = (string)($d['placement'] ?? 'ani');
        if (!in_array($p, ['ani', 'home', 'both'], true)) $p = 'ani';
        $mx = (int)db()->query("SELECT COALESCE(MAX(sort_order),0) FROM ani_cats")->fetchColumn();
        $mh = (int)db()->query("SELECT COALESCE(MAX(home_order),0) FROM ani_cats")->fetchColumn();
        db()->prepare("INSERT INTO ani_cats (name,kind,placement,sort_order,home_order) VALUES (?,?,?,?,?)")
            ->execute([$n, 'custom', $p, $mx + 1, $mh + 1]);
    } elseif ($a === 'rename') {
        $n = valid_text($d['name'] ?? '', 60);
        if ($n === '') json_out(['error' => 'Category ka naam daalo'], 400);
        db()->prepare("UPDATE ani_cats SET name=? WHERE id=?")->execute([$n, $id]);
    } elseif ($a === 'toggle') {
        db()->prepare("UPDATE ani_cats SET visible=? WHERE id=?")->execute([!empty($d['visible']) ? 1 : 0, $id]);
    } elseif ($a === 'placement') {
        if (cat_kind($id) !== 'custom') json_out(['error' => 'Fixed row ka Show on nahi badalta'], 400);
        $p = (string)($d['placement'] ?? 'ani');
        if (!in_array($p, ['ani', 'home', 'both'], true)) json_out(['error' => 'Galat Show on'], 400);
        db()->prepare("UPDATE ani_cats SET placement=? WHERE id=?")->execute([$p, $id]);
    } elseif ($a === 'move') {
        $home = (($d['list'] ?? 'ani') === 'home');
        $col = $home ? 'home_order' : 'sort_order';
        $where = $home ? "placement IN ('home','both')" : "placement IN ('ani','both')";
        $ids = array_map('intval', db()->query("SELECT id FROM ani_cats WHERE $where ORDER BY $col,id")->fetchAll(PDO::FETCH_COLUMN));
        $i = array_search($id, $ids, true);
        $j = $i === false ? false : $i + (($d['dir'] ?? '') === 'up' ? -1 : 1);
        if ($i !== false && isset($ids[$j])) { [$ids[$i], $ids[$j]] = [$ids[$j], $ids[$i]]; }
        $u = db()->prepare("UPDATE ani_cats SET $col=? WHERE id=?");
        foreach ($ids as $k => $cid) $u->execute([$k + 1, $cid]);
    } elseif ($a === 'delete') {
        $del = db()->prepare("DELETE FROM ani_cats WHERE id=? AND kind='custom'");
        $del->execute([$id]);
        if ($del->rowCount() < 1) json_out(['error' => 'Fixed row delete nahi hoti (Hide kar sakte ho)'], 400);
        // titles se ye category tag hata do
        $rows = db()->query("SELECT id,cats FROM titles WHERE cats IS NOT NULL")->fetchAll();
        $up = db()->prepare("UPDATE titles SET cats=? WHERE id=?");
        foreach ($rows as $r) {
            $arr = json_decode($r['cats'], true);
            if (!is_array($arr)) continue;
            $new = array_values(array_filter($arr, fn($x) => (int)$x !== $id));
            if (count($new) !== count($arr)) $up->execute([$new ? json_encode($new) : null, (int)$r['id']]);
        }
    } else {
        json_out(['error' => 'Unknown action'], 400);
    }
    json_out(['ok' => true]);
} catch (Throwable $e) {
    json_out(['error' => 'Category request failed: ' . $e->getMessage()], 500);
}