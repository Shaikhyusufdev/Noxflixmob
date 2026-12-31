<?php
require_once __DIR__ . '/common.php';
$method = $_SERVER['REQUEST_METHOD'] ?? 'GET';
start_admin_session();
if ($method === 'GET') json_out(['authenticated'=>!empty($_SESSION['noxflix_admin'])]);
if ($method !== 'POST') json_out(['error'=>'Method not allowed'], 405);
$data = body_json();
$password = (string)($data['password'] ?? '');
if (ADMIN_PASSWORD_HASH === 'PASTE_PASSWORD_HASH_HERE' || !password_verify($password, ADMIN_PASSWORD_HASH)) {
    usleep(350000);
    json_out(['error'=>'Invalid password or admin password hash not configured'], 401);
}
session_regenerate_id(true);
$_SESSION['noxflix_admin'] = true;
json_out(['ok'=>true]);
