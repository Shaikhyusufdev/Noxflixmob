const express = require('express');
const fs = require('fs');
const path = require('path');

const app = express();
const PORT = process.env.PORT || 3000;
const DATA_FILE = path.join(__dirname, '../videos.json');

app.use(express.json());
app.use(express.static(path.join(__dirname, '..')));

// CORS middleware
app.use((req, res, next) => {
  res.header('Access-Control-Allow-Origin', '*');
  res.header('Access-Control-Allow-Headers', 'Origin, X-Requested-With, Content-Type, Accept');
  res.header('Access-Control-Allow-Methods', 'GET, POST, OPTIONS');
  if (req.method === 'OPTIONS') return res.sendStatus(200);
  next();
});

// GET /api.php or GET /api/videos
app.get(['/api.php', '/api/videos'], (req, res) => {
  if (fs.existsSync(DATA_FILE)) {
    const data = fs.readFileSync(DATA_FILE, 'utf8');
    res.json(JSON.parse(data));
  } else {
    res.json([]);
  }
});

// POST /api.php or POST /api/videos
app.post(['/api.php', '/api/videos'], (req, res) => {
  const { title, okRuVideoId, category, duration, creator, rating, thumbnailUrl, description, isTrending, isFeatured } = req.body;
  
  if (!title || !okRuVideoId) {
    return res.status(400).json({ error: 'Title and okRuVideoId are required' });
  }

  let films = [];
  if (fs.existsSync(DATA_FILE)) {
    films = JSON.parse(fs.readFileSync(DATA_FILE, 'utf8'));
  }

  // Extract numeric ok.ru ID
  const cleanId = (okRuVideoId.match(/\d{8,}/) || [okRuVideoId])[0];

  const newFilm = {
    id: Date.now().toString(),
    title,
    okRuVideoId: cleanId,
    category: category || 'Drama',
    duration: duration || '10 min',
    creator: creator || 'Independent Creator',
    rating: parseFloat(rating) || 4.5,
    thumbnailUrl: thumbnailUrl || 'https://images.unsplash.com/photo-1536440136628-849c177e76a1?w=800',
    bannerUrl: thumbnailUrl || 'https://images.unsplash.com/photo-1536440136628-849c177e76a1?w=1200',
    description: description || '',
    isTrending: !!isTrending,
    isFeatured: !!isFeatured,
    year: new Date().getFullYear().toString()
  };

  films.unshift(newFilm);
  fs.writeFileSync(DATA_FILE, JSON.stringify(films, null, 2));

  res.json({ success: true, film: newFilm });
});

app.listen(PORT, () => {
  console.log(`NoxFlix Admin & API Server running at http://localhost:${PORT}`);
});
