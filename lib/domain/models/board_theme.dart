class BoardTheme {
  final String id;
  final String name;
  final String description;

  BoardTheme({
    required this.id,
    required this.name,
    required this.description,
  });

  factory BoardTheme.fromMap(Map<String, dynamic> map, String docId) {
    return BoardTheme(
      id: docId,
      name: map['name'] as String? ?? 'Custom Theme',
      description: map['description'] as String? ?? '',
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'name': name,
      'description': description,
    };
  }
}
