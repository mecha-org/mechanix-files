import 'package:mechanix_files/core/constants/icons.dart';
import 'package:mechanix_files/features/files_home/data/models/file_item.dart';
import 'package:mechanix_files/l10n/app_localizations.dart';
import 'package:path/path.dart' as p;

/// File type filters for search, typed as `/pdf`, `/images` and so on.
enum SearchTag {
  pdf({'.pdf'}),
  images({...imageFileTypes, '.heic', '.tif', '.tiff', '.ico'}),
  audio({...audioFileTypes, '.aac', '.wma'}),
  video({...videoFileTypes, '.webm', '.m4v', '.3gp'}),
  docs({
    '.doc',
    '.docx',
    '.odt',
    '.rtf',
    '.txt',
    '.md',
    '.xls',
    '.xlsx',
    '.ods',
    '.csv',
    '.ppt',
    '.pptx',
    '.odp',
  }),
  zip({'.zip', '.rar', '.7z', '.tar', '.gz', '.tgz', '.bz2', '.xz', '.zst'});

  const SearchTag(this.extensions);

  /// Lower-case extensions with the dot, e.g. ".pdf".
  final Set<String> extensions;

  /// What's typed after the slash, e.g. "pdf".
  String get slug => name;

  /// Chip text, e.g. "PDF".
  String get label => name.toUpperCase();

  bool matches(String path) =>
      extensions.contains(p.extension(path).toLowerCase());

  String get icon => switch (this) {
    SearchTag.pdf => FileIcons.pdfFile,
    SearchTag.images => FileIcons.imageFile,
    SearchTag.audio => FileIcons.audio,
    SearchTag.video => FileIcons.videoFile,
    SearchTag.docs => FileIcons.docFile,
    SearchTag.zip => FileIcons.archiveFile,
  };

  /// Plural name for messages, e.g. "No results in Videos".
  String displayName(AppLocalizations l10n) => switch (this) {
    SearchTag.pdf => l10n.searchTagPdf,
    SearchTag.images => l10n.searchTagImages,
    SearchTag.audio => l10n.searchTagAudio,
    SearchTag.video => l10n.searchTagVideo,
    SearchTag.docs => l10n.searchTagDocs,
    SearchTag.zip => l10n.searchTagZip,
  };

  static SearchTag? fromSlug(String slug) =>
      SearchTag.values.asNameMap()[slug.toLowerCase()];
}
