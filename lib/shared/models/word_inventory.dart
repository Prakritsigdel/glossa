class InventoryWord {
  const InventoryWord({
    required this.id,
    required this.newari,
    required this.romanization,
    required this.english,
    required this.category,
  });

  final String id;
  final String newari;
  final String romanization;
  final String english;
  final String category;

  factory InventoryWord.fromJson(Map<String, dynamic> json) => InventoryWord(
    id: json['id'] as String,
    newari: json['newari'] as String,
    romanization: json['romanization'] as String,
    english: json['english'] as String,
    category: json['category'] as String,
  );
}

class WordInventory {
  const WordInventory({
    required this.totalWordCount,
    required this.learnedWordCount,
    required this.categories,
    required this.words,
  });

  final int totalWordCount;
  final int learnedWordCount;
  final List<String> categories;
  final List<InventoryWord> words;

  factory WordInventory.fromJson(Map<String, dynamic> json) => WordInventory(
    totalWordCount: (json['total_word_count'] as num).toInt(),
    learnedWordCount: (json['learned_word_count'] as num).toInt(),
    categories: (json['categories'] as List).cast<String>(),
    words: (json['words'] as List)
        .map((word) => InventoryWord.fromJson(word as Map<String, dynamic>))
        .toList(),
  );
}
