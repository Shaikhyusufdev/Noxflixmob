<?php
require_once __DIR__ . '/common.php';
$method = $_SERVER['REQUEST_METHOD'] ?? 'GET';

function dl_https_only(string $u): bool {
    return (bool)preg_match('~^https://~i', $u);
}

function dl_clean_type($t): string {
    $v = strtolower(trim((string)$t));
    return in_array($v, ['api', 'mp4', 'hls', 'web'], true) ? $v : 'web';
}

function dl_schema(): void {
    db()->exec("CREATE TABLE IF NOT EXISTS dl_servers (
        id INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
        server_key VARCHAR(64) NOT NULL UNIQUE,
        name VARCHAR(100) NOT NULL,
        source_type VARCHAR(16) NOT NULL DEFAULT 'web',
        movie_template VARCHAR(2000) NOT NULL,
        tv_template VARCHAR(2000) NOT NULL,
        enabled TINYINT(1) NOT NULL DEFAULT 1,
        download_allowed TINYINT(1) NOT NULL DEFAULT 1,
        sort_order INT NOT NULL DEFAULT 99,
        created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
    ) DEFAULT CHARSET=utf8mb4");
}

try {
    ensure_schema();
    dl_schema();

    if ($method === 'GET') {
        start_admin_session();
        $admin = !empty($_SESSION['noxflix_admin']);
        $rows = db()->query("SELECT id,server_key,name,source_type,movie_template,tv_template,enabled,download_allowed,sort_order FROM dl_servers ORDER BY sort_order,id")->fetchAll();
        if (!$admin) {
            $rows = array_values(array_filter($rows, fn($s) => (int)$s['enabled'] === 1 && (int)$s['download_allowed'] === 1));
            $rows = array_map(fn($s) => [
                'id' => (int)$s['id'],
                'server_key' => $s['server_key'],
                'name' => $s['name'],
                'source_type' => dl_clean_type($s['source_type'] ?? 'web'),
                'movie_template' => $s['movie_template'],
                'tv_template' => $s['tv_template'],
                'enabled' => true,
                'download_allowed' => true,
                'sort_order' => (int)$s['sort_order'],
            ], $rows);
        }
        json_out(['servers' => $rows]);
    }

    require_admin();
    $d = body_json();

    if ($method === 'PATCH') {
        if (isset($d['order']) && is_array($d['order'])) {
            $s = db()->prepare("UPDATE dl_servers SET sort_order=? WHERE id=?");
            foreach (array_values($d['order']) as $i => $id) {
                $s->execute([$i + 1, (int)$id]);
            }
            json_out(['ok' => true]);
        }
        $sets = [];
        $args = [];
        if (array_key_exists('enabled', $d)) {
            $sets[] = 'enabled=?';
            $args[] = !empty($d['enabled']) ? 1 : 0;
        }
        if (array_key_exists('download_allowed', $d)) {
            $sets[] = 'download_allowed=?';
            $args[] = !empty($d['download_allowed']) ? 1 : 0;
        }
        if (!$sets) json_out(['error' => 'Nothing to update'], 400);
        $args[] = (int)($d['id'] ?? 0);
        db()->prepare('UPDATE dl_servers SET ' . implode(',', $sets) . ' WHERE id=?')->execute($args);
        json_out(['ok' => true]);
    }

    if ($method === 'POST' || $method === 'PUT') {
        $name = valid_text($d['name'] ?? '', 100);
        $type = dl_clean_type($d['source_type'] ?? 'web');
        $movie = valid_text($d['movie_template'] ?? '', 2000);
        $tv = valid_text($d['tv_template'] ?? '', 2000);
        if (!$name || !$movie || !$tv) {
            json_out(['error' => 'Name, Movie template and TV template are required'], 400);
        }
        if (!dl_https_only($movie) || !dl_https_only($tv)) {
            json_out(['error' => 'URL templates must start with https://'], 400);
        }
        $enabled = !empty($d['enabled']) ? 1 : 0;
        $allowed = (!isset($d['download_allowed']) || !empty($d['download_allowed'])) ? 1 : 0;

        if ($method === 'PUT') {
            db()->prepare("UPDATE dl_servers SET name=?,source_type=?,movie_template=?,tv_template=?,enabled=?,download_allowed=? WHERE id=?")
                ->execute([$name, $type, $movie, $tv, $enabled, $allowed, (int)($d['id'] ?? 0)]);
            json_out(['ok' => true]);
        }

        $key = preg_replace('/[^a-z0-9_-]/i', '', (string)($d['server_key'] ?? ''));
        if (!$key) json_out(['error' => 'Key is required'], 400);

        db()->prepare("INSERT INTO dl_servers (server_key,name,source_type,movie_template,tv_template,enabled,download_allowed,sort_order) VALUES (?,?,?,?,?,?,?,?)")
            ->execute([$key, $name, $type, $movie, $tv, $enabled, $allowed, (int)($d['sort_order'] ?? 99)]);
        json_out(['ok' => true, 'id' => db()->lastInsertId()]);
    }

    if ($method === 'DELETE') {
        db()->prepare("DELETE FROM dl_servers WHERE id=?")->execute([(int)($d['id'] ?? 0)]);
        json_out(['ok' => true]);
    }

    json_out(['error' => 'Method not allowed'], 405);
} catch (PDOException $e) {
    json_out(['error' => 'Download server request failed: ' . $e->getMessage()], 500);
}
