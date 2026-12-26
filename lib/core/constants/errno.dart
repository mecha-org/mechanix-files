/// Linux error numbers, as in `OSError.errorCode`.
class Errno {
  /// EPERM: not permitted.
  static const int notPermitted = 1;

  /// ENOENT: no such file or folder.
  static const int notFound = 2;

  /// EACCES: permission denied.
  static const int accessDenied = 13;

  /// EXDEV: a rename can't cross storages.
  static const int crossDevice = 18;

  /// ENOSPC: the storage is full.
  static const int noSpace = 28;

  /// EROFS: read-only storage.
  static const int readOnly = 30;
}
