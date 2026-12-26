// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get filesHomeTitle => 'Locations';

  @override
  String get downloads => 'Downloads';

  @override
  String get homeDirectory => 'Home directory';

  @override
  String get home => 'Home';

  @override
  String get documents => 'Documents';

  @override
  String get recent => 'Recents';

  @override
  String get onThisDevice => 'On this Device';

  @override
  String get music => 'Music';

  @override
  String get videos => 'Videos';

  @override
  String get usbDrive => 'USB drive';

  @override
  String get usbDriveConnected => 'USB drive connected';

  @override
  String get usbDriveRemoved => 'USB drive removed';

  @override
  String get ok => 'OK';

  @override
  String get allowFileTransfer => 'Allow file transfer in its USB settings.';

  @override
  String get phoneNotSharing => 'Allow file transfer';

  @override
  String get hardDriveTitle => 'Hard Drive';

  @override
  String get root => 'Root ( / )';

  @override
  String get fileInfo => 'Info';

  @override
  String get rename => 'Rename';

  @override
  String get select => 'Select';

  @override
  String get newFolder => 'New folder';

  @override
  String get hideFiles => 'Hide hidden files';

  @override
  String get showFiles => 'Show hidden files';

  @override
  String get type => 'Type';

  @override
  String get size => 'Size';

  @override
  String get calculating => 'Calculating…';

  @override
  String get modified => 'Modified';

  @override
  String get accessed => 'Accessed';

  @override
  String get changed => 'Changed';

  @override
  String get readable => 'Readable';

  @override
  String get writable => 'Writable';

  @override
  String get hidden => 'Hidden';

  @override
  String get emptyFolderMessage => 'This folder is empty';

  @override
  String get emptyFolderHint => 'Paste or create files here';

  @override
  String get selectAll => 'Select all';

  @override
  String get sortBy => 'Sort by';

  @override
  String get sortName => 'Name';

  @override
  String get dateModified => 'Date modified';

  @override
  String get apply => 'Apply';

  @override
  String get crop => 'Crop';

  @override
  String get rotate => 'Rotate';

  @override
  String get discardChangesTitle => 'Discard changes?';

  @override
  String get discardChangesMessage => 'Your edit will be lost.';

  @override
  String get keepEditing => 'Keep editing';

  @override
  String get discard => 'Discard';

  @override
  String get imageEditFailed => 'Couldn\'t save the edited image';

  @override
  String get cantShowImage => 'Can\'t show this image';

  @override
  String get cantPlayVideo => 'Can\'t play this video';

  @override
  String get cantOpenDocument => 'Can\'t open this document';

  @override
  String get imageFileEmpty => 'Image file is empty';

  @override
  String get searchInDocument => 'Search in document';

  @override
  String get noMatches => 'No matches';

  @override
  String pageOfTotal(int current, int total) {
    return 'Page $current of $total';
  }

  @override
  String matchOfTotal(int current, int total) {
    return '$current of $total';
  }

  @override
  String matchOfTotalMore(int current, int total) {
    return '$current of $total+';
  }

  @override
  String lineColumn(int line, int column) {
    return 'Ln $line, Col $column';
  }

  @override
  String get fileSaved => 'Saved';

  @override
  String get fileSaveFailed => 'Couldn\'t save the file';

  @override
  String get cantEditFile => 'This file can\'t be edited here';

  @override
  String savedAs(String name) {
    return 'Saved as $name';
  }

  @override
  String get recentSearches => 'Recent';

  @override
  String get clearAll => 'Clear all';

  @override
  String get checkSpellingAndRetry => 'Check spelling and retry';

  @override
  String get searchTagPdf => 'PDFs';

  @override
  String get searchTagImages => 'Images';

  @override
  String get searchTagAudio => 'Audio';

  @override
  String get searchTagVideo => 'Videos';

  @override
  String get searchTagDocs => 'Docs';

  @override
  String get searchTagZip => 'Archives';

  @override
  String searchIn(String folder) {
    return 'Search in $folder';
  }

  @override
  String noTagsMatch(String tag) {
    return 'No tags match \"$tag\"';
  }

  @override
  String noResultsFor(String query) {
    return 'No results found for \'$query\'';
  }

  @override
  String noResultsIn(String name) {
    return 'No results in $name';
  }

  @override
  String itemsSelected(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count items selected',
      one: '1 item selected',
    );
    return '$_temp0';
  }

  @override
  String newFolderWithItems(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'New folder with $count items',
      one: 'New folder with 1 item',
    );
    return '$_temp0';
  }

  @override
  String get copyTo => 'Copy to';

  @override
  String get moveTo => 'Move to';

  @override
  String get openWith => 'Open with';

  @override
  String get removeFromRecent => 'Remove from Recent';

  @override
  String get cannotOpenFile => 'No app can open this file';

  @override
  String copyingItems(int count, int percent) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Copying $count items · $percent%',
      one: 'Copying 1 item · $percent%',
    );
    return '$_temp0';
  }

  @override
  String get copyCancelled => 'Copy cancelled';

  @override
  String movingItems(int count, int percent) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Moving $count items · $percent%',
      one: 'Moving 1 item · $percent%',
    );
    return '$_temp0';
  }

  @override
  String get moveCancelled => 'Move cancelled';

  @override
  String readyToPaste(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count items ready to paste',
      one: '1 item ready to paste',
    );
    return '$_temp0';
  }

  @override
  String get pictures => 'Pictures';

  @override
  String get view => 'View';

  @override
  String itemCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count items',
      one: '1 item',
    );
    return '$_temp0';
  }

  @override
  String itemsMovedTo(int count, String folder) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count items moved to $folder',
      one: '1 item moved to $folder',
    );
    return '$_temp0';
  }

  @override
  String get copy => 'Copy';

  @override
  String get cut => 'Cut';

  @override
  String get move => 'Move';

  @override
  String get moveToTrash => 'Move to trash';

  @override
  String get newFolderWithSingleItem => 'New folder with this item';

  @override
  String get paste => 'Paste';

  @override
  String get cancel => 'Cancel';

  @override
  String get replace => 'Replace';

  @override
  String get skip => 'Skip';

  @override
  String get close => 'Close';

  @override
  String get continueLabel => 'Continue';

  @override
  String fileAlreadyExists(String name) {
    return '‘$name’ already exists';
  }

  @override
  String applyToAllFiles(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Apply to all $count files',
      one: 'Apply to 1 file',
    );
    return '$_temp0';
  }

  @override
  String get skipAll => 'Skip all';

  @override
  String get cannotMoveFileOverItself => 'You cannot move a file over itself';

  @override
  String get cannotCopyIntoItself => 'Can\'t copy a folder into itself';

  @override
  String moveItems(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Move $count items',
      one: 'Move 1 item',
    );
    return '$_temp0';
  }

  @override
  String copyItems(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Copy $count items',
      one: 'Copy 1 item',
    );
    return '$_temp0';
  }

  @override
  String get trash => 'Trash';

  @override
  String get moveItemToTrashConfirmation => 'Move this item to Trash?';

  @override
  String get moveItemsToTrashConfirmation => 'Move selected items to Trash?';

  @override
  String moveNamedItemToTrash(String name) {
    return 'Move “$name” to trash?';
  }

  @override
  String moveCountItemsToTrash(int count) {
    return 'Move $count items to trash?';
  }

  @override
  String itemsMovedToTrash(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count items moved to trash',
      one: 'Moved to trash',
    );
    return '$_temp0';
  }

  @override
  String itemsNotMovedToTrash(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Couldn\'t move $count items to trash',
      one: 'Couldn\'t move to trash',
    );
    return '$_temp0';
  }

  @override
  String get openTrash => 'Open trash';

  @override
  String get restore => 'Restore';

  @override
  String get trashIsEmpty => 'Trash is empty';

  @override
  String itemsRestored(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count items restored',
      one: 'Restored',
    );
    return '$_temp0';
  }

  @override
  String itemsNotRestored(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Couldn\'t restore $count items',
      one: 'Couldn\'t restore',
    );
    return '$_temp0';
  }

  @override
  String get delete => 'Delete';

  @override
  String get deletePermanently => 'Delete permanently';

  @override
  String deleteNamedItem(String name) {
    return 'Delete “$name”?';
  }

  @override
  String get cannotBeUndone => 'This can\'t be undone.';

  @override
  String get fileWillBeDeletedPermanently =>
      'This file will be deleted permanently.';

  @override
  String get folderWillBeDeletedPermanently =>
      'This folder will be deleted permanently.';

  @override
  String get selectedWillBeDeletedPermanently =>
      'Selected files will be deleted permanently.';

  @override
  String deleteCountItems(int count) {
    return 'Delete $count items?';
  }

  @override
  String get emptyTrash => 'Empty trash';

  @override
  String deletingItems(int done, int total) {
    return 'Deleting · $done of $total';
  }

  @override
  String cantTrashNamedItem(String name) {
    return '“$name” can\'t be moved to trash. Delete it permanently?';
  }

  @override
  String cantTrashCountItems(int count) {
    return '$count items can\'t be moved to trash. Delete them permanently?';
  }

  @override
  String emptyingTrash(int done, int total) {
    return 'Emptying trash · $done of $total';
  }

  @override
  String get emptyTrashQuestion => 'Empty trash?';

  @override
  String get emptyTrashMessage =>
      'All items in the trash will be permanently deleted';

  @override
  String itemsDeleted(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count items deleted permanently',
      one: 'Deleted permanently',
    );
    return '$_temp0';
  }

  @override
  String itemsNotDeleted(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Couldn\'t delete $count items',
      one: 'Couldn\'t delete',
    );
    return '$_temp0';
  }

  @override
  String get unknownLocation => 'Unknown location';

  @override
  String get enterPassword => 'Enter password';

  @override
  String get incorrectPassword => 'Incorrect password. Try again.';

  @override
  String get fileLoadError => 'Failed to load file';

  @override
  String get emptyRecentFolderMessage => 'No recent files';

  @override
  String get unsupportedFileTypeErrorMessage => 'Unsupported file type.';

  @override
  String cantOpenNamed(String name) {
    return 'Can\'t open $name';
  }

  @override
  String get noPermissionMessage => 'You don\'t have permission.';

  @override
  String get fileMayBeDamaged => 'File may be damaged.';

  @override
  String get notEnoughSpace => 'Not enough space';

  @override
  String spaceNeededFree(String needed, String free) {
    return 'Needs $needed · $free free';
  }

  @override
  String spaceFree(String free) {
    return '$free free';
  }

  @override
  String get cantCopyHere => 'Can\'t copy here';

  @override
  String get cantMoveHere => 'Can\'t move here';

  @override
  String cantMoveNamed(String name) {
    return 'Can\'t move $name';
  }

  @override
  String get cantExtractHere => 'Can\'t extract here';

  @override
  String get cantCompressHere => 'Can\'t compress here';

  @override
  String get noSelection => 'No selection';

  @override
  String selectedItems(int count) {
    return '$count selected';
  }

  @override
  String get now => 'Now';

  @override
  String errorMessage(Object error) {
    return 'Error: $error';
  }

  @override
  String movedItemsToFolder(int count, String folderName) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Moved $count items to $folderName',
      one: 'Moved 1 item to $folderName',
    );
    return '$_temp0';
  }

  @override
  String get enterName => 'Enter name';

  @override
  String get nameCannotBeEmpty => 'Name cannot be empty';

  @override
  String get itemAlreadyExists => 'An item with this name already exists';

  @override
  String get invalidName => 'This name isn\'t allowed';

  @override
  String get invalidCharacters => 'Can\'t use / \\ : * ? \" < > |';

  @override
  String get nameAlreadyExists => 'Name already exists';

  @override
  String get createFolderFailed => 'Couldn\'t create the folder';

  @override
  String get copyFailed => 'Couldn\'t copy the items';

  @override
  String get moveFailed => 'Couldn\'t move the items';

  @override
  String get renamed => 'Renamed';

  @override
  String get undo => 'Undo';

  @override
  String renameItem(Object name) {
    return 'Rename \'$name\'';
  }

  @override
  String movedItemToFolder(Object item, Object folder) {
    return 'Moved $item to $folder';
  }

  @override
  String get replaceQuestion => 'Would you like to replace?';

  @override
  String get searchHint => 'Search here';

  @override
  String get noItemsMoved => 'No items were moved';

  @override
  String itemsCopied(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count items copied',
      one: '1 item copied',
    );
    return '$_temp0';
  }

  @override
  String itemsMoved(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count items moved',
      one: '1 item moved',
    );
    return '$_temp0';
  }

  @override
  String copiedItemsToFolder(int count, String folderName) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Copied $count items to $folderName',
      one: 'Copied 1 item to $folderName',
    );
    return '$_temp0';
  }

  @override
  String copiedItemToFolder(Object item, Object folder) {
    return 'Copied $item to $folder';
  }

  @override
  String get noItemsCopied => 'No items were copied';

  @override
  String itemCountWithSize(int count, String size) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count items',
      one: '1 item',
    );
    return '$_temp0 · $size';
  }

  @override
  String get notMounted => 'Not mounted';

  @override
  String mountFailed(String name) {
    return 'Couldn\'t open $name';
  }

  @override
  String get mountFailedDamaged =>
      'It needs repair, or its format isn\'t supported. Check it on another computer.';

  @override
  String get mountFailedNotAllowed => 'You don\'t have permission to open it.';

  @override
  String get mountFailedNoFiles => 'It has no files to open.';

  @override
  String get mountFailedOther => 'Try unplugging it and plugging it in again.';

  @override
  String get cantBeOpened => 'Can\'t be opened';

  @override
  String ejected(String name) {
    return '$name can be removed';
  }

  @override
  String ejectFailed(String name) {
    return 'Couldn\'t eject $name';
  }

  @override
  String get created => 'Created';

  @override
  String get location => 'Location';

  @override
  String get permissions => 'Permissions';

  @override
  String get folderType => 'Folder';

  @override
  String get plainFileType => 'File';

  @override
  String get readAndWrite => 'Read & write';

  @override
  String get readOnly => 'Read only';

  @override
  String get writeOnly => 'Write only';

  @override
  String get noAccess => 'No access';

  @override
  String imageFileType(String type) {
    return '$type image';
  }

  @override
  String audioFileType(String type) {
    return '$type audio';
  }

  @override
  String videoFileType(String type) {
    return '$type video';
  }

  @override
  String spreadsheetFileType(String type) {
    return '$type spreadsheet';
  }

  @override
  String archiveFileType(String type) {
    return '$type archive';
  }

  @override
  String documentFileType(String type) {
    return '$type document';
  }

  @override
  String otherFileType(String type) {
    return '$type file';
  }

  @override
  String extractNamed(String name) {
    return 'Extract $name';
  }

  @override
  String get extractTo => 'Extract to';

  @override
  String get extractToEllipsis => 'Extract to…';

  @override
  String get extractHere => 'Extract here';

  @override
  String extractingNamed(String name, int percent) {
    return 'Extracting $name · $percent%';
  }

  @override
  String itemsExtracted(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count items extracted',
      one: '1 item extracted',
    );
    return '$_temp0';
  }

  @override
  String extractedTo(String folder) {
    return 'Extracted to $folder';
  }

  @override
  String extractFailed(String name) {
    return 'Couldn\'t extract $name';
  }

  @override
  String zipPasswordProtected(String name) {
    return '$name is password-protected';
  }

  @override
  String get extractCancelled => 'Extraction cancelled';

  @override
  String get extractInProgress => 'Wait for the current extraction to finish';

  @override
  String zipEmpty(String name) {
    return '$name is empty';
  }

  @override
  String get compress => 'Compress';

  @override
  String compressItems(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Compress $count items',
      one: 'Compress 1 item',
    );
    return '$_temp0';
  }

  @override
  String get compressTo => 'Compress to';

  @override
  String get archiveDefaultName => 'Archive';

  @override
  String compressingNamed(String name, int percent) {
    return 'Compressing $name · $percent%';
  }

  @override
  String compressedTo(String name) {
    return 'Compressed to $name';
  }

  @override
  String compressFailed(String name) {
    return 'Couldn\'t create $name';
  }

  @override
  String compressUnreadable(String name) {
    return 'Couldn\'t read $name';
  }

  @override
  String get compressCancelled => 'Compression cancelled';

  @override
  String get compressInProgress => 'Wait for the current compression to finish';
}
