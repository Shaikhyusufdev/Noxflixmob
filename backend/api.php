<?php
// NoxFlix API Endpoint for InfinityFree Shared Hosting
header("Access-Control-Allow-Origin: *");
header("Access-Control-Allow-Headers: Content-Type, Authorization");
header("Access-Control-Allow-Methods: GET, POST, OPTIONS");
header("Content-Type: application/json; charset=UTF-8");

if ($_SERVER['REQUEST_METHOD'] === 'OPTIONS') {
    http_response_code(200);
    exit();
}

$dataFile = __DIR__ . '/videos.json';

// Helper to extract numeric ok.ru ID from any link or raw ID
function extractOkRuId($urlOrId) {
    if (preg_match('/(\d{8,})/', $urlOrId, $matches)) {
        return $matches[1];
    }
    return preg_replace('/[^0-9]/', '', $urlOrId);
}

// Ensure database file exists with sample reference films
if (!file_exists($dataFile)) {
    $initialData = [
        [
            "id" => "1",
            "title" => "Members Only (India's Got Latent)",
            "description" => "An exclusive short comedy showcase featuring top digital creators and standup artists in a hilarious late night battle.",
            "okRuVideoId" => "16339725847243",
            "thumbnailUrl" => "https://images.unsplash.com/photo-1518709268805-4e9042af9f23?w=800&auto=format&fit=crop",
            "bannerUrl" => "https://images.unsplash.com/photo-1518709268805-4e9042af9f23?w=1200&auto=format&fit=crop",
            "creator" => "Samay Raina & Team",
            "duration" => "42 min",
            "category" => "Comedy",
            "rating" => 9.0,
            "year" => "2026",
            "audioTag" => "HIN",
            "isNew" => true,
            "isTrending" => true,
            "isFeatured" => true,
            "rankNumber" => 1
        ],
        [
            "id" => "2",
            "title" => "The Silent Canvas",
            "description" => "An emotional short story about a deaf painter in Mumbai who discovers a secret message hidden within an old cityscape canvas.",
            "okRuVideoId" => "16339725847243",
            "thumbnailUrl" => "https://images.unsplash.com/photo-1579783902614-a3fb3927b675?w=800&auto=format&fit=crop",
            "bannerUrl" => "https://images.unsplash.com/photo-1579783902614-a3fb3927b675?w=1200&auto=format&fit=crop",
            "creator" => "Shadow Studio Films",
            "duration" => "14 min",
            "category" => "Drama",
            "rating" => 8.8,
            "year" => "2026",
            "audioTag" => "MULTI",
            "isNew" => true,
            "isTrending" => true,
            "isFeatured" => true,
            "rankNumber" => 2
        ],
        [
            "id" => "3",
            "title" => "Midnight Echoes",
            "description" => "A suspenseful thriller following a late-night radio jockey who receives calls predicting real-time crimes before they happen.",
            "okRuVideoId" => "16339725847243",
            "thumbnailUrl" => "https://images.unsplash.com/photo-1509198397868-475647b2a1e5?w=800&auto=format&fit=crop",
            "bannerUrl" => "https://images.unsplash.com/photo-1509198397868-475647b2a1e5?w=1200&auto=format&fit=crop",
            "creator" => "Neon Spark Creators",
            "duration" => "18 min",
            "category" => "Thriller",
            "rating" => 8.4,
            "year" => "2026",
            "audioTag" => "DUAL",
            "isNew" => false,
            "isTrending" => true,
            "isFeatured" => true,
            "rankNumber" => 3
        ]
    ];
    file_put_contents($dataFile, json_encode($initialData, JSON_PRETTY_PRINT));
}

$method = $_SERVER['REQUEST_METHOD'];

if ($method === 'GET') {
    $json = file_get_contents($dataFile);
    echo $json;
    exit();
} 

if ($method === 'POST') {
    $rawInput = file_get_contents('php://input');
    $input = json_decode($rawInput, true);

    if (!$input || empty($input['title']) || empty($input['okRuVideoId'])) {
        http_response_code(400);
        echo json_encode(["error" => "Title and ok.ru Video URL/ID are required"]);
        exit();
    }

    $existingJson = file_get_contents($dataFile);
    $films = json_decode($existingJson, true) ?: [];

    $cleanOkId = extractOkRuId($input['okRuVideoId']);

    $newFilm = [
        "id" => strval(time()),
        "title" => htmlspecialchars($input['title']),
        "description" => htmlspecialchars($input['description'] ?? ''),
        "okRuVideoId" => $cleanOkId,
        "thumbnailUrl" => $input['thumbnailUrl'] ?? 'https://images.unsplash.com/photo-1536440136628-849c177e76a1?w=800',
        "bannerUrl" => $input['bannerUrl'] ?? $input['thumbnailUrl'] ?? 'https://images.unsplash.com/photo-1536440136628-849c177e76a1?w=1200',
        "creator" => htmlspecialchars($input['creator'] ?? 'Independent Creator'),
        "duration" => htmlspecialchars($input['duration'] ?? '10 min'),
        "category" => htmlspecialchars($input['category'] ?? 'Drama'),
        "rating" => floatval($input['rating'] ?? 8.5),
        "year" => strval($input['year'] ?? date('Y')),
        "audioTag" => htmlspecialchars($input['audioTag'] ?? 'HIN'),
        "isNew" => !empty($input['isNew']),
        "isTrending" => !empty($input['isTrending']),
        "isFeatured" => !empty($input['isFeatured']),
        "rankNumber" => intval($input['rankNumber'] ?? (count($films) + 1))
    ];

    array_unshift($films, $newFilm);

    file_put_contents($dataFile, json_encode($films, JSON_PRETTY_PRINT));

    echo json_encode(["success" => true, "film" => $newFilm]);
    exit();
}
