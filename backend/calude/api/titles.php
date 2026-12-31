<?php
require_once __DIR__ . '/common.php';
$method = $_SERVER['REQUEST_METHOD'] ?? 'GET';
function num_or_null($v, int $max) { $n = (int)$v; return $n > 0 ? min($n, $max) : null; }
function clean_placement($v): string { $p = strtolower(trim((string)$v)); return in_array($p, ['ani', 'home', 'both'], true) ? $p : 'ani'; }
function clean_imdb($v): ?string { $s = strtolower(trim((string)$v)); return preg_match('/^tt\d{7,10}$/', $s) ? $s : null; }
function clean_season_eps($v): ?string {
    if (is_string($v)) $v = json_decode($v, true);
    if (!is_array($v)) return null;
    $out = [];
    foreach (array_slice(array_values($v), 0, 100) as $n) { $out[] = max(0, min((int)$n, 5000)); }
    return $out ? json_encode($out) : null;
}
function clean_servers($v): ?string { // null = all servers
    if (is_string($v)) { $t = json_decode($v, true); if (is_array($t)) $v = $t; }
    if (!is_array($v)) return null;
    $keys = [];
    foreach ($v as $k) { $k = preg_replace('/[^A-Za-z0-9_\-]/', '', (string)$k); if ($k !== '') $keys[] = $k; }
    return $keys ? json_encode(array_values(array_unique($keys))) : null;
}
function clean_ep_names($v): ?string { // {"season-episode": "Name"}
    if (is_string($v)) $v = json_decode($v, true);
    if (!is_array($v)) return null;
    $out = [];
    foreach ($v as $k => $n) {
        $n = valid_text($n, 120);
        if (preg_match('/^\d{1,3}-\d{1,5}$/', (string)$k) && $n !== '') $out[(string)$k] = $n;
    }
    return $out ? json_encode($out, JSON_UNESCAPED_UNICODE) : null;
}
function clean_cats($v): ?string { // category ids
    if (is_string($v)) { $t = json_decode($v, true); if (is_array($t)) $v = $t; }
    if (!is_array($v)) return null;
    $ids = [];
    foreach ($v as $x) { $n = (int)$x; if ($n > 0) $ids[] = $n; }
    $ids = array_values(array_unique($ids));
    return $ids ? json_encode($ids) : null;
}
function clean_json_field($v, int $maxBytes = 65000): ?string {
    if ($v === null || $v === '') return null;
    $s = is_string($v) ? $v : json_encode($v, JSON_UNESCAPED_SLASHES | JSON_UNESCAPED_UNICODE);
    if (!is_string($s) || strlen($s) > $maxBytes) return null;
    $decoded = json_decode($s, true);
    if (!is_array($decoded)) return null;
    return json_encode($decoded, JSON_UNESCAPED_SLASHES | JSON_UNESCAPED_UNICODE);
}
function save_extras(int $id, array $d, string $type): void {
    $sets = []; $args = [];
    if (array_key_exists('servers', $d)) { $sets[] = 'servers=?'; $args[] = clean_servers($d['servers']); }
    if (array_key_exists('cats', $d)) { $sets[] = 'cats=?'; $args[] = clean_cats($d['cats']); }
    if (array_key_exists('cast_json', $d)) { $sets[] = 'cast_json=?'; $args[] = clean_json_field($d['cast_json'], 120000); }
    if (array_key_exists('meta_json', $d)) { $sets[] = 'meta_json=?'; $args[] = clean_json_field($d['meta_json'], 16000); }
    if ($type === 'movie' && array_key_exists('ok_id', $d)) { $sets[] = 'ok_id=?'; $args[] = ani_okid($d['ok_id']); }
    if ($type === 'tv') {
        if (array_key_exists('season_eps', $d)) {
            $se = clean_season_eps($d['season_eps']);
            $sets[] = 'season_eps=?'; $args[] = $se;
            if ($se) {
                $arr = json_decode($se, true);
                $sets[] = 'seasons=?'; $args[] = count($arr);
                $sets[] = 'episodes=?'; $args[] = max($arr) ?: null;
            }
        }
        if (array_key_exists('ep_names', $d)) { $sets[] = 'ep_names=?'; $args[] = clean_ep_names($d['ep_names']); }
    }
    if (!$sets) return;
    $args[] = $id;
    db()->prepare("UPDATE titles SET " . implode(',', $sets) . " WHERE id=?")->execute($args);
}
if (!function_exists('ani_okid')) {
    function ani_okid($v): ?string { // ok.ru link ya sirf ID -> sirf numeric ID
        $s = trim((string)$v);
        if ($s === '') return null;
        if (preg_match('~^\d{6,20}$~', $s)) return $s;
        if (preg_match('~ok\.ru/(?:video|videoembed|live)/(\d{6,20})~i', $s, $m)) return $m[1];
        return null;
    }
}
function ani_titles_col(): void {
    try {
        foreach ([
            ['ok_id', 'VARCHAR(40) NULL'],
            ['cast_json', 'MEDIUMTEXT NULL'],
            ['meta_json', 'TEXT NULL'],
        ] as [$c, $def]) {
            $s = db()->query("SHOW COLUMNS FROM titles LIKE '$c'");
            if (!$s->fetch()) db()->exec("ALTER TABLE titles ADD COLUMN `$c` $def");
        }
    } catch (Throwable $e) {}
}
try {
    ensure_schema();
    ani_titles_col();
    
    if ($method === 'GET') {
        start_admin_session();
        $admin = !empty($_SESSION['noxflix_admin']);
        $q = valid_text($_GET['q'] ?? '', 120);
        $type = valid_text($_GET['type'] ?? '', 10);
        $sql = "SELECT id,tmdb_id,imdb_id,title,type,year,poster_url,backdrop_url,overview,seasons,episodes,visible,placement,season_eps,servers,ep_names,cats,ok_id,cast_json,meta_json,created_at FROM titles WHERE 1=1";
        $args = [];
        if (!$admin) $sql .= " AND visible=1";
        if ($q !== '') { $sql .= " AND title LIKE ?"; $args[] = '%' . $q . '%'; }
        if (in_array($type, ['movie', 'tv'], true)) { $sql .= " AND type=?"; $args[] = $type; }
        $sql .= " ORDER BY created_at DESC LIMIT 500";
        $s = db()->prepare($sql); $s->execute($args);
        $rows = $s->fetchAll();
                $okc = [];
        try { foreach (db()->query("SELECT title_id, COUNT(*) c FROM episodes WHERE ok_id IS NOT NULL AND ok_id<>'' GROUP BY title_id")->fetchAll() as $o) $okc[(int)$o['title_id']] = (int)$o['c']; } catch (Throwable $e) {}
        foreach ($rows as &$r) {
            $r['season_eps'] = json_decode($r['season_eps'] ?? 'null', true);
            $r['servers'] = json_decode($r['servers'] ?? 'null', true);
            $r['ep_names'] = json_decode($r['ep_names'] ?? 'null', true) ?: new stdClass();
            $r['cats'] = json_decode($r['cats'] ?? 'null', true) ?: [];
            $r['cast_json'] = json_decode($r['cast_json'] ?? 'null', true) ?: [];
            $r['meta_json'] = json_decode($r['meta_json'] ?? 'null', true) ?: new stdClass();
                        $r['ok_eps'] = $okc[(int)$r['id']] ?? 0;
        }
        unset($r);
        json_out(['titles' => $rows]);
    }
    require_admin();
    $d = body_json();
    if ($method === 'PATCH') { // quick show/hide toggle (+ placement change)
        if (isset($d['placement'])) {
            db()->prepare("UPDATE titles SET placement=? WHERE id=?")->execute([clean_placement($d['placement']), (int)($d['id'] ?? 0)]);
            json_out(['ok' => true]);
        }
        db()->prepare("UPDATE titles SET visible=? WHERE id=?")->execute([!empty($d['visible']) ? 1 : 0, (int)($d['id'] ?? 0)]);
        json_out(['ok' => true]);
    }
    if ($method === 'POST' || $method === 'PUT') {
        $title = valid_text($d['title'] ?? '', 255);
        $type = ($d['type'] ?? 'movie') === 'tv' ? 'tv' : 'movie';
        if ($title === '') json_out(['error' => 'Title is required'], 400);
                if (isset($d['ok_id']) && trim((string)$d['ok_id']) !== '' && !ani_okid($d['ok_id'])) json_out(['error' => 'ok.ru link galat hai (jaise https://ok.ru/video/123456789)'], 400);
        $vals = [
            valid_text($d['tmdb_id'] ?? '', 40) ?: null,
            clean_imdb($d['imdb_id'] ?? ''),
            $title, $type, valid_text($d['year'] ?? '', 10) ?: null,
            valid_text($d['poster_url'] ?? '', 2000) ?: null,
            valid_text($d['backdrop_url'] ?? '', 2000) ?: null,
            valid_text($d['overview'] ?? '', 5000) ?: null,
            $type === 'tv' ? num_or_null($d['seasons'] ?? 0, 100) : null,
            $type === 'tv' ? num_or_null($d['episodes'] ?? 0, 5000) : null,
            (!isset($d['visible']) || !empty($d['visible'])) ? 1 : 0,
        ];
        if ($method === 'PUT') {
            $id = (int)($d['id'] ?? 0);
            db()->prepare("UPDATE titles SET tmdb_id=?,imdb_id=?,title=?,type=?,year=?,poster_url=?,backdrop_url=?,overview=?,seasons=?,episodes=?,visible=? WHERE id=?")->execute([...$vals, $id]);
            if (isset($d['placement'])) db()->prepare("UPDATE titles SET placement=? WHERE id=?")->execute([clean_placement($d['placement']), $id]);
            save_extras($id, $d, $type);
            json_out(['ok' => true, 'id' => $id]);
        }
        db()->prepare("INSERT INTO titles (tmdb_id,imdb_id,title,type,year,poster_url,backdrop_url,overview,seasons,episodes,visible,placement) VALUES (?,?,?,?,?,?,?,?,?,?,?,?)")->execute([...$vals, clean_placement($d['placement'] ?? 'ani')]);
        $newId = (int)db()->lastInsertId();
        save_extras($newId, $d, $type);
        json_out(['ok' => true, 'id' => $newId]);
    }
    if ($method === 'DELETE') {
        try { db()->prepare("DELETE FROM episodes WHERE title_id=?")->execute([(int)($d['id'] ?? 0)]); } catch (Throwable $e) {}
        db()->prepare("DELETE FROM titles WHERE id=?")->execute([(int)($d['id'] ?? 0)]);
        json_out(['ok' => true]);
    }
    json_out(['error' => 'Method not allowed'], 405);
} catch (Throwable $e) {
    json_out(['error' => 'Title request failed: ' . $e->getMessage()], 500);
}