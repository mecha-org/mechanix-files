import 'package:equatable/equatable.dart';

abstract class RecentFilesEvent extends Equatable {
  @override
  List<Object?> get props => [];
}

class LoadRecentFiles extends RecentFilesEvent {}

class AddToRecentFiles extends RecentFilesEvent {
  final String path;
  AddToRecentFiles(this.path);
}

/// Takes a file off the Recent list; the file itself is untouched.
class RemoveFromRecentFiles extends RecentFilesEvent {
  final String path;
  RemoveFromRecentFiles(this.path);

  @override
  List<Object?> get props => [path];
}
