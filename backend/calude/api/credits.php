<?php
require_once __DIR__ . '/common.php';

$tmdbId = preg_replace('/[^0-9]/', '', (string)($_GET['tmdb_id'] ?? ''));
$type = ($_GET['type'] ?? 'movie') === 'tv' ? 'tv' : 'movie';

if ($tmdbId === '') {
    json_out(['configured' => false, 'cast' => [], 'genres' => []]);
}

$key = defined('TMDB_KEY') ? trim((string)TMDB_KEY) : '';
if ($key === '') {
    json_out(['configured' => false, 'cast' => [], 'genres' => []]);
}

$url = "https://api.themoviedb.org/3/{$type}/{$tmdbId}?append_to_response=credits";
$headers = ['Accept: application/json'];
if (strlen($key) > 40) {
    $headers[] = 'Authorization: Bearer ' . $key;
} else {
    $url .= '&api_key=' . urlencode($key);
}

$ch = curl_init($url);
curl_setopt_array($ch, [
    CURLOPT_RETURNTRANSFER => true,
    CURLOPT_TIMEOUT => 12,
    CURLOPT_HTTPHEADER => $headers,
]);
$resp = curl_exec($ch);
$code = (int)curl_getinfo($ch, CURLINFO_HTTP_CODE);
curl_close($ch);

if ($code !== 200 || !$resp) {
    json_out(['configured' => true, 'cast' => [], 'genres' => []]);
}

$d = json_decode($resp, true);
if (!is_array($d)) {
    json_out(['configured' => true, 'cast' => [], 'genres' => []]);
}

$genres = [];
foreach (($d['genres'] ?? []) as $g) {
    if (!empty($g['name'])) $genres[] = $g['name'];
}

$runtime = null;
if (!empty($d['runtime'])) {
    $runtime = (int)$d['runtime'];
} elseif (!empty($d['episode_run_time']) && is_array($d['episode_run_time'])) {
    $runtime = (int)($d['episode_run_time'][0] ?? 0) ?: null;
}

$cast = [];
$rawCast = $d['credits']['cast'] ?? [];
foreach (array_slice($rawCast, 0, 15) as $c) {
    if (empty($c['name'])) continue;
    $cast[] = [
        'name' => $c['name'],
        'character' => $c['character'] ?? '',
        'photo' => !empty($c['profile_path']) ? 'https://image.tmdb.org/t/p/w185' . $c['profile_path'] : '',
    ];
}

json_out([
    'configured' => true,
    'tagline' => $d['tagline'] ?? '',
    'overview' => $d['overview'] ?? '',
    'rating' => isset($d['vote_average']) ? round((float)$d['vote_average'], 1) : null,
    'runtime' => $runtime,
    'genres' => $genres,
    'cast' => $cast,
]);
