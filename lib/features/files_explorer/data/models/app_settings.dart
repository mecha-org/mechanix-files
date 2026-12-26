/// User settings stored in shared preferences.
class AppSettings {
  final bool showHiddenFiles;

  /// How folders are sorted: a `SortBy` name such as "name" or "size".
  final String sortBy;
  final bool sortAscending;

  const AppSettings({
    required this.showHiddenFiles,
    this.sortBy = 'name',
    this.sortAscending = true,
  });

  @override
  String toString() =>
      'AppSettings(showHiddenFiles: $showHiddenFiles, sortBy: $sortBy, '
      'sortAscending: $sortAscending)';

  AppSettings copyWith({
    bool? showHiddenFiles,
    String? sortBy,
    bool? sortAscending,
  }) {
    return AppSettings(
      showHiddenFiles: showHiddenFiles ?? this.showHiddenFiles,
      sortBy: sortBy ?? this.sortBy,
      sortAscending: sortAscending ?? this.sortAscending,
    );
  }
}
