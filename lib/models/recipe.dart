import 'dart:convert';
import 'dart:typed_data';

class Recipe {
  final int? id;
  final String title;
  final String videoUrl;
  final String? screenshotPath;
  final String? videoPath;
  final List<Ingredient> ingredients;
  final List<String> steps;
  final String? authorComment;
  final DateTime dateCreated;
  final int? folderId;
  final String? reelId;
  final Uint8List? thumbnailData;
  final List<String> mediaPaths;
  final List<RecipeVariation> variations;
  final List<int> completedSteps;

  Recipe({
    this.id,
    required this.title,
    required this.videoUrl,
    this.screenshotPath,
    this.videoPath,
    required this.ingredients,
    required this.steps,
    this.authorComment,
    required this.dateCreated,
    this.folderId,
    this.reelId,
    this.thumbnailData,
    this.mediaPaths = const [],
    this.variations = const [],
    this.completedSteps = const [],
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'title': title,
      'videoUrl': videoUrl,
      'screenshotPath': screenshotPath,
      'videoPath': videoPath,
      'ingredients': jsonEncode(ingredients.map((x) => x.toMap()).toList()),
      'steps': jsonEncode(steps),
      'authorComment': authorComment,
      'dateCreated': dateCreated.toIso8601String(),
      'folderId': folderId,
      'reelId': reelId,
      'thumbnailData': thumbnailData,
      'mediaPaths': jsonEncode(mediaPaths),
      'variations': jsonEncode(variations.map((x) => x.toMap()).toList()),
      'completedSteps': jsonEncode(completedSteps),
    };
  }

  factory Recipe.fromMap(Map<String, dynamic> map) {
    return Recipe(
      id: map['id']?.toInt(),
      title: map['title'] ?? '',
      videoUrl: map['videoUrl'] ?? '',
      screenshotPath: map['screenshotPath'],
      videoPath: map['videoPath'],
      ingredients: map['ingredients'] != null
          ? List<Ingredient>.from(
              jsonDecode(map['ingredients'])?.map((x) => Ingredient.fromMap(x)))
          : [],
      steps: map['steps'] != null
          ? List<String>.from(jsonDecode(map['steps']))
          : [],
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
      completedSteps: map['completedSteps'] != null
          ? List<int>.from(jsonDecode(map['completedSteps']))
          : [],
    );
  }

  Recipe copyWith({
    int? id,
    String? title,
    String? videoUrl,
    String? screenshotPath,
    String? videoPath,
    List<Ingredient>? ingredients,
    List<String>? steps,
    String? authorComment,
    DateTime? dateCreated,
    String? reelId,
    Uint8List? thumbnailData,
    List<String>? mediaPaths,
    List<RecipeVariation>? variations,
    List<int>? completedSteps,
    Object? folderId = _keep,
  }) {
    return Recipe(
      id: id ?? this.id,
      title: title ?? this.title,
      videoUrl: videoUrl ?? this.videoUrl,
      screenshotPath: screenshotPath ?? this.screenshotPath,
      videoPath: videoPath ?? this.videoPath,
      ingredients: ingredients ?? this.ingredients,
      steps: steps ?? this.steps,
      authorComment: authorComment ?? this.authorComment,
      dateCreated: dateCreated ?? this.dateCreated,
      folderId: identical(folderId, _keep) ? this.folderId : folderId as int?,
      reelId: reelId ?? this.reelId,
      thumbnailData: thumbnailData ?? this.thumbnailData,
      mediaPaths: mediaPaths ?? this.mediaPaths,
      variations: variations ?? this.variations,
      completedSteps: completedSteps ?? this.completedSteps,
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

  RecipeVariation({
    required this.name,
    required this.ingredients,
  });

  Map<String, dynamic> toMap() {
    return {
      'name': name,
      'ingredients': ingredients.map((x) => x.toMap()).toList(),
    };
  }

  factory RecipeVariation.fromMap(Map<String, dynamic> map) {
    return RecipeVariation(
      name: map['name'] ?? '',
      ingredients: map['ingredients'] != null
          ? List<Ingredient>.from(
              (map['ingredients'] as List).map((x) => Ingredient.fromMap(x)))
          : [],
    );
  }
}
