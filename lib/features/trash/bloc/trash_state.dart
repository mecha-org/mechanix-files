import 'package:equatable/equatable.dart';
import 'package:mechanix_files/features/trash/data/models/trash_entry.dart';

class TrashState extends Equatable {
  final bool loading;

  /// Items in all trashes, as listed by the LoadTrash event.
  final List<TrashEntry> entries;

  /// Total size in bytes; null until measured.
  final int? size;

  /// While emptying; the Trash page's actions are off.
  final bool emptying;

  const TrashState({
    this.loading = false,
    this.entries = const [],
    this.size,
    this.emptying = false,
  });

  TrashState copyWith({
    bool? loading,
    List<TrashEntry>? entries,
    int? size,
    bool? emptying,
  }) {
    return TrashState(
      loading: loading ?? this.loading,
      entries: entries ?? this.entries,
      size: size ?? this.size,
      emptying: emptying ?? this.emptying,
    );
  }

  @override
  List<Object?> get props => [loading, entries, size, emptying];
}
