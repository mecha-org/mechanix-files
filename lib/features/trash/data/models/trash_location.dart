import 'package:equatable/equatable.dart';
import 'package:path/path.dart' as p;

/// A trash folder: the home trash or a drive's.
class TrashLocation extends Equatable {
  /// `…/Trash`, `$topdir/.Trash-$uid` or `$topdir/.Trash/$uid`.
  final String root;

  /// Mount point the trash belongs to; null for the home trash.
  final String? topdir;

  const TrashLocation({required this.root, this.topdir});

  bool get isHome => topdir == null;

  /// The trashed items.
  String get filesDir => p.join(root, 'files');

  /// One `<name>.trashinfo` per item in [filesDir].
  String get infoDir => p.join(root, 'info');

  @override
  List<Object?> get props => [root, topdir];
}
