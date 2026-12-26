/// A file the user opened, stored in shared preferences as JSON.
class RecentFile {
  final String path;
  final DateTime openedAt;

  const RecentFile({required this.path, required this.openedAt});

  factory RecentFile.fromJson(Map<String, dynamic> json) {
    return RecentFile(
      path: json['path'] as String,
      openedAt: DateTime.parse(json['openedAt'] as String),
    );
  }

  Map<String, dynamic> toJson() => {
    'path': path,
    'openedAt': openedAt.toIso8601String(),
  };

  @override
  String toString() => 'RecentFile(path: $path, openedAt: $openedAt)';

  RecentFile copyWith({String? path, DateTime? openedAt}) {
    return RecentFile(
      path: path ?? this.path,
      openedAt: openedAt ?? this.openedAt,
    );
  }
}
