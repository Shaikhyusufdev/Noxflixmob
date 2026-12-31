class ShortFilm {
  final String id;
  final String title;
  final String description;
  final String okRuVideoId;
  final String thumbnailUrl;
  final String bannerUrl;
  final String creator;
  final String duration;
  final String category;
  final double rating;
  final String year;
  final String audioTag;
  final bool isNew;
  final bool isTrending;
  final bool isFeatured;
  final int? rankNumber;
  // Series/Season/Episode support
  final String? seriesId;
  final String? seriesName;
  final String? season;
  final int? episode;
  final String type; // 'film' or 'episode'

  ShortFilm({
    required this.id,
    required this.title,
    required this.description,
    required this.okRuVideoId,
    required this.thumbnailUrl,
    required this.bannerUrl,
    required this.creator,
    required this.duration,
    required this.category,
    required this.rating,
    required this.year,
    this.audioTag = 'HIN',
    this.isNew = true,
    this.isTrending = false,
    this.isFeatured = false,
    this.rankNumber,
    this.seriesId,
    this.seriesName,
    this.season,
    this.episode,
    this.type = 'film',
  });

  bool get isSeries => seriesId != null && seriesId!.isNotEmpty;

  String get embedUrl {
    final cleanId = extractOkRuId(okRuVideoId);
    return 'https://ok.ru/videoembed/$cleanId?autoplay=1&no_site=1';
  }

  static String extractOkRuId(String input) {
    if (input.isEmpty) return '';
    final RegExp regExp = RegExp(r'(\d{8,})');
    final match = regExp.firstMatch(input);
    if (match != null) return match.group(0)!;
    return input.replaceAll(RegExp(r'[^0-9]'), '');
  }

  factory ShortFilm.fromJson(Map<String, dynamic> json) {
    final rawOkId = json['okRuVideoId'] ?? json['ok_ru_id'] ?? json['okid'] ?? json['video_url'] ?? '';
    final sid = json['seriesId']?.toString() ?? json['sid']?.toString();
    return ShortFilm(
      id: json['id']?.toString() ?? DateTime.now().millisecondsSinceEpoch.toString(),
      title: json['title'] ?? 'Untitled',
      description: json['description'] ?? json['desc'] ?? '',
      okRuVideoId: extractOkRuId(rawOkId.toString()),
      thumbnailUrl: json['thumbnailUrl'] ?? json['thumb'] ?? json['thumbnail_url'] ?? '',
      bannerUrl: json['bannerUrl'] ?? json['banner_url'] ?? json['thumbnailUrl'] ?? json['thumb'] ?? '',
      creator: json['creator'] ?? 'NoxFlix Creator',
      duration: json['duration'] ?? '10 min',
      category: json['category'] ?? json['cat'] ?? 'Drama',
      rating: (json['rating'] is num) ? (json['rating'] as num).toDouble() : 8.5,
      year: json['year']?.toString() ?? '2026',
      audioTag: json['audioTag'] ?? json['audio_tag'] ?? 'HIN',
      isNew: json['isNew'] == true || json['is_new'] == 1,
      isTrending: json['isTrending'] == true || json['is_trending'] == 1,
      isFeatured: json['isFeatured'] == true || json['feat'] == 1 || json['is_featured'] == 1,
      rankNumber: json['rankNumber'] != null ? int.tryParse(json['rankNumber'].toString()) : null,
      seriesId: (sid != null && sid.isNotEmpty) ? sid : null,
      seriesName: json['seriesName']?.toString(),
      season: json['season']?.toString(),
      episode: json['episode'] != null
          ? int.tryParse(json['episode'].toString())
          : json['ep'] != null
              ? int.tryParse(json['ep'].toString())
              : null,
      type: json['type']?.toString() ?? ((sid != null && sid.isNotEmpty) ? 'episode' : 'film'),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'description': description,
        'okRuVideoId': okRuVideoId,
        'thumbnailUrl': thumbnailUrl,
        'bannerUrl': bannerUrl,
        'creator': creator,
        'duration': duration,
        'category': category,
        'rating': rating,
        'year': year,
        'audioTag': audioTag,
        'isNew': isNew,
        'isTrending': isTrending,
        'isFeatured': isFeatured,
        'rankNumber': rankNumber,
        'seriesId': seriesId,
        'seriesName': seriesName,
        'season': season,
        'episode': episode,
        'type': type,
      };
}
