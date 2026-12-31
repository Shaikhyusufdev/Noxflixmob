<?php
require_once __DIR__ . '/common.php';
$method = $_SERVER['REQUEST_METHOD'] ?? 'GET';

function ep_schema(): void {
    db()->exec("CREATE TABLE IF NOT EXISTS episodes (
        id INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
        title_id INT UNSIGNED NOT NULL,
        season SMALLINT UNSIGNED NOT NULL,
        ep SMALLINT UNSIGNED NOT NULL,
        name VARCHAR(255) NULL,
        server_mode VARCHAR(10) NOT NULL DEFAULT 'all',
        servers TEXT NULL,
        visible TINYINT(1) NOT NULL DEFAULT 1,
        created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
        UNIQUE KEY uq_ep (title_id, season, ep),
        KEY k_title (title_id)
    ) DEFAULT CHARSET=utf8mb4");
}
if (!function_exists('ani_okid')) {
    function ani_okid($v): ?string {
        $s = trim((string)$v);
        if ($s === '') return null;
        if (preg_match('~^\d{6,20}$~', $s)) return $s;
        if (preg_match('~ok\.ru/(?:video|videoembed|live)/(\d{6,20})~i', $s, $m)) return $m[1];
        return null;
    }
}
function ep_col(): void {
    try {
        $s = db()->query("SHOW COLUMNS FROM episodes LIKE 'ok_id'");
        if (!$s->fetch()) db()->exec("ALTER TABLE episodes ADD COLUMN ok_id VARCHAR(40) NULL");
    } catch (Throwable $e) {}
}
function ep_servers($v): ?string {
    if (is_string($v)) { $t = json_decode($v, true); if (is_array($t)) $v = $t; }
    if (!is_array($v)) return null;
    $keys = [];
    foreach ($v as $k) { $k = preg_replace('/[^A-Za-z0-9_\-]/', '', (string)$k); if ($k !== '') $keys[] = $k; }
    return $keys ? json_encode(array_values(array_unique($keys))) : null;
}
function ep_decode(array $r): array {
    $r['id'] = (int)$r['id']; $r['title_id'] = (int)$r['title_id'];
    $r['season'] = (int)$r['season']; $r['ep'] = (int)$r['ep']; $r['visible'] = (int)$r['visible'];
    $r['servers'] = json_decode($r['servers'] ?? 'null', true);
    return $r;
}
function ep_tid(int $id): int {
    $s = db()->prepare("SELECT title_id FROM episodes WHERE id=?"); $s->execute([$id]);
    return (int)$s->fetchColumn();
}
function ep_sync(int $tid): void {
    if ($tid <= 0) return;
    $s = db()->prepare("SELECT season, COUNT(*) c FROM episodes WHERE title_id=? GROUP BY season ORDER BY season");
    $s->execute([$tid]); $rows = $s->fetchAll();
    if (!$rows) return;
    $arr = []; foreach ($rows as $r) $arr[] = (int)$r['c'];
    db()->prepare("UPDATE titles SET seasons=?, episodes=? WHERE id=?")->execute([count($arr), max($arr), $tid]);
    try { db()->prepare("UPDATE titles SET season_eps=? WHERE id=?")->execute([json_encode($arr), $tid]); } catch (Throwable $e) {}
}

try {
    ensure_schema();
    ep_schema();
    ep_col();
    if ($method === 'GET') {
        start_admin_session();
        $admin = !empty($_SESSION['noxflix_admin']);
        $tid = (int)($_GET['title_id'] ?? 0);
        if ($tid <= 0) json_out(['error' => 'title_id required'], 400);
        $sql = "SELECT id,title_id,season,ep,name,server_mode,servers,visible,ok_id FROM episodes WHERE title_id=?" . ($admin ? '' : ' AND visible=1') . " ORDER BY season,ep";
        $s = db()->prepare($sql); $s->execute([$tid]);
        json_out(['episodes' => array_map('ep_decode', $s->fetchAll())]);
    }
    require_admin();
    if ($method !== 'POST') json_out(['error' => 'Method not allowed'], 405);
    $d = body_json();
    $a = (string)($d['action'] ?? '');
    $tid = (int)($d['title_id'] ?? 0);

    if ($a === 'add') {
        $sn = max(1, min(100, (int)($d['season'] ?? 1)));
        $cnt = max(1, min(200, (int)($d['count'] ?? 1)));
        $m = db()->prepare("SELECT COALESCE(MAX(ep),0) FROM episodes WHERE title_id=? AND season=?"); $m->execute([$tid, $sn]);
        $max = (int)$m->fetchColumn();
        $ins = db()->prepare("INSERT INTO episodes (title_id,season,ep) VALUES (?,?,?)");
        for ($i = 1; $i <= $cnt; $i++) $ins->execute([$tid, $sn, $max + $i]);
    } elseif ($a === 'generate') {
        $se = $d['season_eps'] ?? [];
        if (!is_array($se)) json_out(['error' => 'season_eps missing'], 400);
        $ins = db()->prepare("INSERT IGNORE INTO episodes (title_id,season,ep) VALUES (?,?,?)");
        foreach (array_slice(array_values($se), 0, 100) as $i => $n) {
            for ($e = 1; $e <= max(0, min((int)$n, 500)); $e++) $ins->execute([$tid, $i + 1, $e]);
        }
    } elseif ($a === 'save') {
        $id = (int)($d['id'] ?? 0); $tid = ep_tid($id);
        $sv = ep_servers($d['servers'] ?? null);
        $mode = (($d['server_mode'] ?? 'all') === 'selected' && $sv) ? 'selected' : 'all';
        $okRaw = trim((string)($d['ok_id'] ?? ''));
        $okId = $okRaw === '' ? null : ani_okid($okRaw);
        if ($okRaw !== '' && !$okId) json_out(['error' => 'ok.ru link galat hai (jaise https://ok.ru/video/123456789)'], 400);
        try {
            db()->prepare("UPDATE episodes SET ep=?, name=?, server_mode=?, servers=?, visible=? WHERE id=?")
              ->execute([max(1, (int)($d['ep'] ?? 1)), valid_text($d['name'] ?? '', 255) ?: null, $mode, $mode === 'selected' ? $sv : null, !empty($d['visible']) ? 1 : 0, $id]);
        } catch (PDOException $e) {
            if ($e->getCode() === '23000') json_out(['error' => 'Is season me ye episode number pehle se hai'], 409);
            throw $e;
        }
        if (array_key_exists('ok_id', $d)) db()->prepare("UPDATE episodes SET ok_id=? WHERE id=?")->execute([$okId, $id]);
    } elseif ($a === 'delete') {
        $id = (int)($d['id'] ?? 0); $tid = ep_tid($id);
        db()->prepare("DELETE FROM episodes WHERE id=?")->execute([$id]);
    } elseif ($a === 'delete_season') {
        db()->prepare("DELETE FROM episodes WHERE title_id=? AND season=?")->execute([$tid, (int)($d['season'] ?? 0)]);
    } elseif ($a === 'okids') {
        $sn = (int)($d['season'] ?? 0);
        $up = db()->prepare("UPDATE episodes SET ok_id=? WHERE title_id=? AND season=? AND ep=?");
        $n = 0; $bad = 0;
        foreach (preg_split('~\R~', (string)($d['lines'] ?? '')) as $ln) {
            $ln = trim($ln); if ($ln === '') continue;
            $p = array_map('trim', explode('|', $ln, 2));
            $ep = (int)($p[0] ?? 0); $oid = ani_okid($p[1] ?? '');
            if ($ep < 1 || !$oid) { $bad++; continue; }
            $up->execute([$oid, $tid, $sn, $ep]); $n++;
        }
        json_out(['ok' => true, 'updated' => $n, 'bad' => $bad]);
    } elseif ($a === 'season_servers') {
        $sv = ep_servers($d['servers'] ?? null);
        $mode = (($d['server_mode'] ?? 'all') === 'selected' && $sv) ? 'selected' : 'all';
        db()->prepare("UPDATE episodes SET server_mode=?, servers=? WHERE title_id=? AND season=?")
          ->execute([$mode, $mode === 'selected' ? $sv : null, $tid, (int)($d['season'] ?? 0)]);
    } else {
        json_out(['error' => 'Unknown action'], 400);
    }
    ep_sync($tid);
    json_out(['ok' => true]);
} catch (Throwable $e) {
    json_out(['error' => 'Episode request failed: ' . $e->getMessage()], 500);
}