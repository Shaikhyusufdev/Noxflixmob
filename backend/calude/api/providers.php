<?php
require_once __DIR__ . '/common.php';
$method = $_SERVER['REQUEST_METHOD'] ?? 'GET';
function https_only(string $u): bool { return (bool)preg_match('~^https://~i', $u); }
try {
    ensure_schema();
    if ($method === 'GET') {
        start_admin_session();
        $admin = !empty($_SESSION['noxflix_admin']);
        $rows = db()->query("SELECT id,provider_key,name,movie_template,tv_template,enabled,sandbox,sort_order FROM providers ORDER BY sort_order,id")->fetchAll();
        if (!$admin) {
            $rows = array_values(array_filter($rows, fn($p) => (int)$p['enabled'] === 1));
            $rows = array_map(fn($p) => ['id'=>$p['id'],'provider_key'=>$p['provider_key'],'name'=>$p['name'],'movie_template'=>$p['movie_template'],'tv_template'=>$p['tv_template'],'enabled'=>true,'sandbox'=>(int)$p['sandbox'],'sort_order'=>$p['sort_order']], $rows);
        }
        json_out(['providers' => $rows]);
    }
    require_admin();
    $d = body_json();
    if ($method === 'PATCH') {
        if (isset($d['order']) && is_array($d['order'])) { // drag/arrow reorder: list of ids in new order
            $s = db()->prepare("UPDATE providers SET sort_order=? WHERE id=?");
            foreach (array_values($d['order']) as $i => $id) $s->execute([$i + 1, (int)$id]);
            json_out(['ok' => true]);
        }
        $sets = []; $args = [];
        if (array_key_exists('enabled', $d)) { $sets[] = 'enabled=?'; $args[] = !empty($d['enabled']) ? 1 : 0; }
        if (array_key_exists('sandbox', $d)) { $sets[] = 'sandbox=?'; $args[] = !empty($d['sandbox']) ? 1 : 0; }
        if (!$sets) json_out(['error' => 'Nothing to update'], 400);
        $args[] = (int)($d['id'] ?? 0);
        db()->prepare('UPDATE providers SET ' . implode(',', $sets) . ' WHERE id=?')->execute($args);
        json_out(['ok' => true]);
    }
    if ($method === 'POST' || $method === 'PUT') {
        $name = valid_text($d['name'] ?? '', 100);
        $movie = valid_text($d['movie_template'] ?? '', 2000);
        $tv = valid_text($d['tv_template'] ?? '', 2000);
        if (!$name || !$movie || !$tv) json_out(['error' => 'All provider fields are required'], 400);
        if (!https_only($movie) || !https_only($tv)) json_out(['error' => 'URL templates must start with https://'], 400);
        $enabled = !empty($d['enabled']) ? 1 : 0;
        $sandbox = (!isset($d['sandbox']) || !empty($d['sandbox'])) ? 1 : 0;
        if ($method === 'PUT') {
            db()->prepare("UPDATE providers SET name=?,movie_template=?,tv_template=?,enabled=?,sandbox=? WHERE id=?")->execute([$name, $movie, $tv, $enabled, $sandbox, (int)($d['id'] ?? 0)]);
            json_out(['ok' => true]);
        }
        $key = preg_replace('/[^a-z0-9_-]/i', '', (string)($d['provider_key'] ?? ''));
        if (!$key) json_out(['error' => 'Key is required'], 400);
        db()->prepare("INSERT INTO providers (provider_key,name,movie_template,tv_template,enabled,sandbox,sort_order) VALUES (?,?,?,?,?,?,?)")->execute([$key, $name, $movie, $tv, $enabled, $sandbox, (int)($d['sort_order'] ?? 99)]);
        json_out(['ok' => true, 'id' => db()->lastInsertId()]);
    }
    if ($method === 'DELETE') {
        db()->prepare("DELETE FROM providers WHERE id=?")->execute([(int)($d['id'] ?? 0)]);
        json_out(['ok' => true]);
    }
    json_out(['error' => 'Method not allowed'], 405);
} catch (PDOException $e) {
    json_out(['error' => 'Provider request failed. Duplicate key, or run api/migrate.php first.'], 500);
}
