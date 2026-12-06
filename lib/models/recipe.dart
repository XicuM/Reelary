import 'dart:convert';
import 'dart:typed_data';

class Recipe {
  final int? id;
  final String title;
  final String videoUrl;
  final String? screenshotPath;
  final String? videoPath;
  final String? authorComment;
  final DateTime dateCreated;
  final int? folderId;
  final String? reelId;
  final Uint8List? thumbnailData;
  final List<String> mediaPaths;
  final List<RecipeVariation> variations;

  List<Ingredient> get ingredients =>
      variations.isEmpty ? [] : variations.first.ingredients;

  List<String> get steps => variations.isEmpty ? [] : variations.first.steps;

  Recipe({
    this.id,
    required this.title,
    required this.videoUrl,
    this.screenshotPath,
    this.videoPath,
    this.authorComment,
    required this.dateCreated,
    this.folderId,
    this.reelId,
    this.thumbnailData,
    this.mediaPaths = const [],
    this.variations = const [],
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'title': title,
      'videoUrl': videoUrl,
      'screenshotPath': screenshotPath,
      'videoPath': videoPath,
      'authorComment': authorComment,
      'dateCreated': dateCreated.toIso8601String(),
      'folderId': folderId,
      'reelId': reelId,
      'thumbnailData': thumbnailData,
      'mediaPaths': jsonEncode(mediaPaths),
      'variations': jsonEncode(variations.map((x) => x.toMap()).toList()),
    };
  }

  factory Recipe.fromMap(Map<String, dynamic> map) {
    return Recipe(
      id: map['id']?.toInt(),
      title: map['title'] ?? '',
      videoUrl: map['videoUrl'] ?? '',
      screenshotPath: map['screenshotPath'],
      videoPath: map['videoPath'],
      authorComment: map['authorComment'],
      dateCreated: DateTime.parse(map['dateCreated']),
      folderId: map['folderId']?.toInt(),
      reelId: map['reelId'],
      thumbnailData: map['thumbnailData'],
      mediaPaths: map['mediaPaths'] != null
          ? List<String>.from(jsonDecode(map['mediaPaths']))
          : [],
      variations: map['variations'] != null
          ? List<RecipeVariation>.from(
              jsonDecode(map['variations']).map((x) => RecipeVariation.fromMap(x)))
          : [],
    );
  }

  Recipe copyWith({
    int? id,
    String? title,
    String? videoUrl,
    String? screenshotPath,
    String? videoPath,
    String? authorComment,
    DateTime? dateCreated,
    String? reelId,
    Uint8List? thumbnailData,
    List<String>? mediaPaths,
    List<RecipeVariation>? variations,
    Object? folderId = _keep,
  }) {
    return Recipe(
      id: id ?? this.id,
      title: title ?? this.title,
      videoUrl: videoUrl ?? this.videoUrl,
      screenshotPath: screenshotPath ?? this.screenshotPath,
      videoPath: videoPath ?? this.videoPath,
      authorComment: authorComment ?? this.authorComment,
      dateCreated: dateCreated ?? this.dateCreated,
      folderId: identical(folderId, _keep) ? this.folderId : folderId as int?,
      reelId: reelId ?? this.reelId,
      thumbnailData: thumbnailData ?? this.thumbnailData,
      mediaPaths: mediaPaths ?? this.mediaPaths,
      variations: variations ?? this.variations,
    );
  }
}

const Object _keep = Object();

class Ingredient {
  final String name;
  final String quantity;
  final String unit;

  Ingredient({
    required this.name,
    required this.quantity,
    required this.unit,
  });

  Map<String, dynamic> toMap() {
    return {
      'name': name,
      'quantity': quantity,
      'unit': unit,
    };
  }

  factory Ingredient.fromMap(Map<String, dynamic> map) {
    return Ingredient(
      name: map['name']?.toString() ?? '',
      quantity: map['quantity']?.toString() ?? '',
      unit: map['unit']?.toString() ?? '',
    );
  }
}

class RecipeVariation {
  final String name;
  final List<Ingredient> ingredients;
  final List<String> steps;
  final List<int> completedSteps;

  RecipeVariation({
    required this.name,
    required this.ingredients,
    this.steps = const [],
    this.completedSteps = const [],
  });

  Map<String, dynamic> toMap() {
    return {
      'name': name,
      'ingredients': ingredients.map((x) => x.toMap()).toList(),
      'steps': steps,
      'completedSteps': completedSteps,
    };
  }

  factory RecipeVariation.fromMap(Map<String, dynamic> map) {
    return RecipeVariation(
      name: map['name'] ?? '',
      ingredients: map['ingredients'] != null
          ? List<Ingredient>.from(
              (map['ingredients'] as List).map((x) => Ingredient.fromMap(x)))
          : [],
      steps: map['steps'] != null ? List<String>.from(map['steps']) : [],
      completedSteps: map['completedSteps'] != null
          ? List<int>.from(map['completedSteps'])
          : [],
    );
  }
}
