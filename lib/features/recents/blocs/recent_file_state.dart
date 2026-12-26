import 'package:equatable/equatable.dart';
import 'package:mechanix_files/features/recents/data/models/recent_files.dart';

class RecentFileState extends Equatable {
  /// While the list is being read.
  final bool loading;

  /// Recent files that still exist, newest first, with when they were opened.
  final List<RecentFile> files;

  const RecentFileState({this.loading = false, this.files = const []});

  RecentFileState copyWith({bool? loading, List<RecentFile>? files}) {
    return RecentFileState(
      loading: loading ?? this.loading,
      files: files ?? this.files,
    );
  }

  @override
  List<Object?> get props => [loading, files];
}
