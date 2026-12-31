class SeriesModel {
  final String id;
  final String name;
  final String category;
  final String thumbnailUrl;
  final String bannerUrl;
  final String description;
  final String creator;
  final double rating;
  final String year;
  final bool isFeatured;

  const SeriesModel({
    required this.id,
    required this.name,
    required this.category,
    required this.thumbnailUrl,
    required this.bannerUrl,
    required this.description,
    required this.creator,
    required this.rating,
    required this.year,
    this.isFeatured = false,
  });

  factory SeriesModel.fromJson(Map<String, dynamic> json) {
    return SeriesModel(
      id: json['id']?.toString() ?? '',
      name: json['name'] ?? 'Untitled Series',
      category: json['category'] ?? json['cat'] ?? 'Drama',
      thumbnailUrl: json['thumbnailUrl'] ?? json['thumb'] ?? '',
      bannerUrl: json['bannerUrl'] ?? json['thumbnailUrl'] ?? json['thumb'] ?? '',
      description: json['description'] ?? json['desc'] ?? '',
      creator: json['creator'] ?? 'NoxFlix Creator',
      rating: (json['rating'] is num) ? (json['rating'] as num).toDouble() : 8.5,
      year: json['year']?.toString() ?? '2026',
      isFeatured: json['isFeatured'] == true || json['feat'] == 1,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'category': category,
        'thumbnailUrl': thumbnailUrl,
        'bannerUrl': bannerUrl,
        'description': description,
        'creator': creator,
        'rating': rating,
        'year': year,
        'isFeatured': isFeatured,
      };
}
