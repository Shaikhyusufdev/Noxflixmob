<?php
declare(strict_types=1);
require_once __DIR__ . '/config.php';

function db(): PDO {
    static $pdo = null;
    if ($pdo instanceof PDO) return $pdo;
    $dsn = 'mysql:host=' . DB_HOST . ';dbname=' . DB_NAME . ';charset=utf8mb4';
    $pdo = new PDO($dsn, DB_USER, DB_PASS, [
        PDO::ATTR_ERRMODE => PDO::ERRMODE_EXCEPTION,
        PDO::ATTR_DEFAULT_FETCH_MODE => PDO::FETCH_ASSOC,
        PDO::ATTR_EMULATE_PREPARES => false,
    ]);
    return $pdo;
}
function json_out($data, int $status=200): never {
    http_response_code($status);
    header('Content-Type: application/json; charset=utf-8');
    header('Cache-Control: no-store');
    echo json_encode($data, JSON_UNESCAPED_SLASHES | JSON_UNESCAPED_UNICODE);
    exit;
}
function body_json(): array {
    $raw = file_get_contents('php://input');
    $data = json_decode($raw ?: '{}', true);
    return is_array($data) ? $data : [];
}
function start_admin_session(): void {
    if (session_status() === PHP_SESSION_ACTIVE) return;
    session_name(SESSION_NAME);
    session_set_cookie_params([
        'lifetime' => 0, 'path' => '/',
        'secure' => !empty($_SERVER['HTTPS']) && $_SERVER['HTTPS'] !== 'off',
        'httponly' => true, 'samesite' => 'Strict'
    ]);
    session_start();
}
function require_admin(): void {
    start_admin_session();
    if (empty($_SESSION['noxflix_admin'])) json_out(['error'=>'Unauthorized'], 401);
}
function valid_text($value, int $max=500): string {
    $s = trim((string)($value ?? ''));
    if (mb_strlen($s) > $max) $s = mb_substr($s, 0, $max);
    return $s;
}

// Missing columns auto-add ho jate hain, migrate.php chalane ki zarurat nahi.
function ensure_schema(): void {
    static $done = false;
    if ($done) return;
    $done = true;
    try {
        $cols = [
            ['titles', 'seasons', 'SMALLINT UNSIGNED NULL'],
            ['titles', 'episodes', 'SMALLINT UNSIGNED NULL'],
            ['titles', 'visible', 'TINYINT(1) NOT NULL DEFAULT 1'],
            ['titles', 'placement', "VARCHAR(10) NOT NULL DEFAULT 'ani'"],
            ['titles', 'season_eps', 'TEXT NULL'],
            ['titles', 'servers', 'TEXT NULL'],
            ['titles', 'ep_names', 'TEXT NULL'],
            ['titles', 'cats', 'TEXT NULL'],
            ['providers', 'sandbox', 'TINYINT(1) NOT NULL DEFAULT 1'],
        ];
        foreach ($cols as [$t, $c, $def]) {
            if (!db()->query("SHOW COLUMNS FROM `$t` LIKE '$c'")->fetch()) {
                db()->exec("ALTER TABLE `$t` ADD COLUMN `$c` $def");
            }
        }
    } catch (Throwable $e) { /* ignore; endpoint apna error dega */ }
}