import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations? of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations);
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[Locale('en')];

  /// No description provided for @filesHomeTitle.
  ///
  /// In en, this message translates to:
  /// **'Locations'**
  String get filesHomeTitle;

  /// No description provided for @downloads.
  ///
  /// In en, this message translates to:
  /// **'Downloads'**
  String get downloads;

  /// No description provided for @homeDirectory.
  ///
  /// In en, this message translates to:
  /// **'Home directory'**
  String get homeDirectory;

  /// No description provided for @home.
  ///
  /// In en, this message translates to:
  /// **'Home'**
  String get home;

  /// No description provided for @documents.
  ///
  /// In en, this message translates to:
  /// **'Documents'**
  String get documents;

  /// No description provided for @recent.
  ///
  /// In en, this message translates to:
  /// **'Recents'**
  String get recent;

  /// No description provided for @onThisDevice.
  ///
  /// In en, this message translates to:
  /// **'On this Device'**
  String get onThisDevice;

  /// No description provided for @music.
  ///
  /// In en, this message translates to:
  /// **'Music'**
  String get music;

  /// No description provided for @videos.
  ///
  /// In en, this message translates to:
  /// **'Videos'**
  String get videos;

  /// No description provided for @usbDrive.
  ///
  /// In en, this message translates to:
  /// **'USB drive'**
  String get usbDrive;

  /// No description provided for @usbDriveConnected.
  ///
  /// In en, this message translates to:
  /// **'USB drive connected'**
  String get usbDriveConnected;

  /// No description provided for @usbDriveRemoved.
  ///
  /// In en, this message translates to:
  /// **'USB drive removed'**
  String get usbDriveRemoved;

  /// No description provided for @ok.
  ///
  /// In en, this message translates to:
  /// **'OK'**
  String get ok;

  /// No description provided for @allowFileTransfer.
  ///
  /// In en, this message translates to:
  /// **'Allow file transfer in its USB settings.'**
  String get allowFileTransfer;

  /// No description provided for @phoneNotSharing.
  ///
  /// In en, this message translates to:
  /// **'Allow file transfer'**
  String get phoneNotSharing;

  /// No description provided for @hardDriveTitle.
  ///
  /// In en, this message translates to:
  /// **'Hard Drive'**
  String get hardDriveTitle;

  /// No description provided for @root.
  ///
  /// In en, this message translates to:
  /// **'Root ( / )'**
  String get root;

  /// No description provided for @fileInfo.
  ///
  /// In en, this message translates to:
  /// **'Info'**
  String get fileInfo;

  /// No description provided for @rename.
  ///
  /// In en, this message translates to:
  /// **'Rename'**
  String get rename;

  /// No description provided for @select.
  ///
  /// In en, this message translates to:
  /// **'Select'**
  String get select;

  /// No description provided for @newFolder.
  ///
  /// In en, this message translates to:
  /// **'New folder'**
  String get newFolder;

  /// No description provided for @hideFiles.
  ///
  /// In en, this message translates to:
  /// **'Hide hidden files'**
  String get hideFiles;

  /// No description provided for @showFiles.
  ///
  /// In en, this message translates to:
  /// **'Show hidden files'**
  String get showFiles;

  /// No description provided for @type.
  ///
  /// In en, this message translates to:
  /// **'Type'**
  String get type;

  /// No description provided for @size.
  ///
  /// In en, this message translates to:
  /// **'Size'**
  String get size;

  /// No description provided for @calculating.
  ///
  /// In en, this message translates to:
  /// **'Calculating…'**
  String get calculating;

  /// No description provided for @modified.
  ///
  /// In en, this message translates to:
  /// **'Modified'**
  String get modified;

  /// No description provided for @accessed.
  ///
  /// In en, this message translates to:
  /// **'Accessed'**
  String get accessed;

  /// No description provided for @changed.
  ///
  /// In en, this message translates to:
  /// **'Changed'**
  String get changed;

  /// No description provided for @readable.
  ///
  /// In en, this message translates to:
  /// **'Readable'**
  String get readable;

  /// No description provided for @writable.
  ///
  /// In en, this message translates to:
  /// **'Writable'**
  String get writable;

  /// No description provided for @hidden.
  ///
  /// In en, this message translates to:
  /// **'Hidden'**
  String get hidden;

  /// No description provided for @emptyFolderMessage.
  ///
  /// In en, this message translates to:
  /// **'This folder is empty'**
  String get emptyFolderMessage;

  /// No description provided for @emptyFolderHint.
  ///
  /// In en, this message translates to:
  /// **'Paste or create files here'**
  String get emptyFolderHint;

  /// No description provided for @selectAll.
  ///
  /// In en, this message translates to:
  /// **'Select all'**
  String get selectAll;

  /// No description provided for @sortBy.
  ///
  /// In en, this message translates to:
  /// **'Sort by'**
  String get sortBy;

  /// No description provided for @sortName.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get sortName;

  /// No description provided for @dateModified.
  ///
  /// In en, this message translates to:
  /// **'Date modified'**
  String get dateModified;

  /// No description provided for @apply.
  ///
  /// In en, this message translates to:
  /// **'Apply'**
  String get apply;

  /// No description provided for @crop.
  ///
  /// In en, this message translates to:
  /// **'Crop'**
  String get crop;

  /// No description provided for @rotate.
  ///
  /// In en, this message translates to:
  /// **'Rotate'**
  String get rotate;

  /// No description provided for @discardChangesTitle.
  ///
  /// In en, this message translates to:
  /// **'Discard changes?'**
  String get discardChangesTitle;

  /// No description provided for @discardChangesMessage.
  ///
  /// In en, this message translates to:
  /// **'Your edit will be lost.'**
  String get discardChangesMessage;

  /// No description provided for @keepEditing.
  ///
  /// In en, this message translates to:
  /// **'Keep editing'**
  String get keepEditing;

  /// No description provided for @discard.
  ///
  /// In en, this message translates to:
  /// **'Discard'**
  String get discard;

  /// No description provided for @imageEditFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t save the edited image'**
  String get imageEditFailed;

  /// No description provided for @cantShowImage.
  ///
  /// In en, this message translates to:
  /// **'Can\'t show this image'**
  String get cantShowImage;

  /// No description provided for @cantPlayVideo.
  ///
  /// In en, this message translates to:
  /// **'Can\'t play this video'**
  String get cantPlayVideo;

  /// No description provided for @cantOpenDocument.
  ///
  /// In en, this message translates to:
  /// **'Can\'t open this document'**
  String get cantOpenDocument;

  /// No description provided for @imageFileEmpty.
  ///
  /// In en, this message translates to:
  /// **'Image file is empty'**
  String get imageFileEmpty;

  /// No description provided for @searchInDocument.
  ///
  /// In en, this message translates to:
  /// **'Search in document'**
  String get searchInDocument;

  /// No description provided for @noMatches.
  ///
  /// In en, this message translates to:
  /// **'No matches'**
  String get noMatches;

  /// No description provided for @pageOfTotal.
  ///
  /// In en, this message translates to:
  /// **'Page {current} of {total}'**
  String pageOfTotal(int current, int total);

  /// No description provided for @matchOfTotal.
  ///
  /// In en, this message translates to:
  /// **'{current} of {total}'**
  String matchOfTotal(int current, int total);

  /// No description provided for @matchOfTotalMore.
  ///
  /// In en, this message translates to:
  /// **'{current} of {total}+'**
  String matchOfTotalMore(int current, int total);

  /// No description provided for @lineColumn.
  ///
  /// In en, this message translates to:
  /// **'Ln {line}, Col {column}'**
  String lineColumn(int line, int column);

  /// No description provided for @fileSaved.
  ///
  /// In en, this message translates to:
  /// **'Saved'**
  String get fileSaved;

  /// No description provided for @fileSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t save the file'**
  String get fileSaveFailed;

  /// No description provided for @cantEditFile.
  ///
  /// In en, this message translates to:
  /// **'This file can\'t be edited here'**
  String get cantEditFile;

  /// No description provided for @savedAs.
  ///
  /// In en, this message translates to:
  /// **'Saved as {name}'**
  String savedAs(String name);

  /// No description provided for @recentSearches.
  ///
  /// In en, this message translates to:
  /// **'Recent'**
  String get recentSearches;

  /// No description provided for @clearAll.
  ///
  /// In en, this message translates to:
  /// **'Clear all'**
  String get clearAll;

  /// No description provided for @checkSpellingAndRetry.
  ///
  /// In en, this message translates to:
  /// **'Check spelling and retry'**
  String get checkSpellingAndRetry;

  /// No description provided for @searchTagPdf.
  ///
  /// In en, this message translates to:
  /// **'PDFs'**
  String get searchTagPdf;

  /// No description provided for @searchTagImages.
  ///
  /// In en, this message translates to:
  /// **'Images'**
  String get searchTagImages;

  /// No description provided for @searchTagAudio.
  ///
  /// In en, this message translates to:
  /// **'Audio'**
  String get searchTagAudio;

  /// No description provided for @searchTagVideo.
  ///
  /// In en, this message translates to:
  /// **'Videos'**
  String get searchTagVideo;

  /// No description provided for @searchTagDocs.
  ///
  /// In en, this message translates to:
  /// **'Docs'**
  String get searchTagDocs;

  /// No description provided for @searchTagZip.
  ///
  /// In en, this message translates to:
  /// **'Archives'**
  String get searchTagZip;

  /// No description provided for @searchIn.
  ///
  /// In en, this message translates to:
  /// **'Search in {folder}'**
  String searchIn(String folder);

  /// No description provided for @noTagsMatch.
  ///
  /// In en, this message translates to:
  /// **'No tags match \"{tag}\"'**
  String noTagsMatch(String tag);

  /// No description provided for @noResultsFor.
  ///
  /// In en, this message translates to:
  /// **'No results found for \'{query}\''**
  String noResultsFor(String query);

  /// No description provided for @noResultsIn.
  ///
  /// In en, this message translates to:
  /// **'No results in {name}'**
  String noResultsIn(String name);

  /// No description provided for @itemsSelected.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 item selected} other{{count} items selected}}'**
  String itemsSelected(int count);

  /// No description provided for @newFolderWithItems.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{New folder with 1 item} other{New folder with {count} items}}'**
  String newFolderWithItems(int count);

  /// No description provided for @copyTo.
  ///
  /// In en, this message translates to:
  /// **'Copy to'**
  String get copyTo;

  /// No description provided for @moveTo.
  ///
  /// In en, this message translates to:
  /// **'Move to'**
  String get moveTo;

  /// No description provided for @openWith.
  ///
  /// In en, this message translates to:
  /// **'Open with'**
  String get openWith;

  /// No description provided for @removeFromRecent.
  ///
  /// In en, this message translates to:
  /// **'Remove from Recent'**
  String get removeFromRecent;

  /// No description provided for @cannotOpenFile.
  ///
  /// In en, this message translates to:
  /// **'No app can open this file'**
  String get cannotOpenFile;

  /// No description provided for @copyingItems.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Copying 1 item · {percent}%} other{Copying {count} items · {percent}%}}'**
  String copyingItems(int count, int percent);

  /// No description provided for @copyCancelled.
  ///
  /// In en, this message translates to:
  /// **'Copy cancelled'**
  String get copyCancelled;

  /// No description provided for @movingItems.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Moving 1 item · {percent}%} other{Moving {count} items · {percent}%}}'**
  String movingItems(int count, int percent);

  /// No description provided for @moveCancelled.
  ///
  /// In en, this message translates to:
  /// **'Move cancelled'**
  String get moveCancelled;

  /// No description provided for @readyToPaste.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 item ready to paste} other{{count} items ready to paste}}'**
  String readyToPaste(int count);

  /// No description provided for @pictures.
  ///
  /// In en, this message translates to:
  /// **'Pictures'**
  String get pictures;

  /// No description provided for @view.
  ///
  /// In en, this message translates to:
  /// **'View'**
  String get view;

  /// No description provided for @itemCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 item} other{{count} items}}'**
  String itemCount(int count);

  /// No description provided for @itemsMovedTo.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 item moved to {folder}} other{{count} items moved to {folder}}}'**
  String itemsMovedTo(int count, String folder);

  /// No description provided for @copy.
  ///
  /// In en, this message translates to:
  /// **'Copy'**
  String get copy;

  /// No description provided for @cut.
  ///
  /// In en, this message translates to:
  /// **'Cut'**
  String get cut;

  /// No description provided for @move.
  ///
  /// In en, this message translates to:
  /// **'Move'**
  String get move;

  /// No description provided for @moveToTrash.
  ///
  /// In en, this message translates to:
  /// **'Move to trash'**
  String get moveToTrash;

  /// No description provided for @newFolderWithSingleItem.
  ///
  /// In en, this message translates to:
  /// **'New folder with this item'**
  String get newFolderWithSingleItem;

  /// No description provided for @paste.
  ///
  /// In en, this message translates to:
  /// **'Paste'**
  String get paste;

  /// No description provided for @cancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancel;

  /// No description provided for @replace.
  ///
  /// In en, this message translates to:
  /// **'Replace'**
  String get replace;

  /// No description provided for @skip.
  ///
  /// In en, this message translates to:
  /// **'Skip'**
  String get skip;

  /// No description provided for @close.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get close;

  /// No description provided for @continueLabel.
  ///
  /// In en, this message translates to:
  /// **'Continue'**
  String get continueLabel;

  /// No description provided for @fileAlreadyExists.
  ///
  /// In en, this message translates to:
  /// **'‘{name}’ already exists'**
  String fileAlreadyExists(String name);

  /// No description provided for @applyToAllFiles.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Apply to 1 file} other{Apply to all {count} files}}'**
  String applyToAllFiles(int count);

  /// No description provided for @skipAll.
  ///
  /// In en, this message translates to:
  /// **'Skip all'**
  String get skipAll;

  /// No description provided for @cannotMoveFileOverItself.
  ///
  /// In en, this message translates to:
  /// **'You cannot move a file over itself'**
  String get cannotMoveFileOverItself;

  /// No description provided for @cannotCopyIntoItself.
  ///
  /// In en, this message translates to:
  /// **'Can\'t copy a folder into itself'**
  String get cannotCopyIntoItself;

  /// No description provided for @moveItems.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Move 1 item} other{Move {count} items}}'**
  String moveItems(int count);

  /// No description provided for @copyItems.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Copy 1 item} other{Copy {count} items}}'**
  String copyItems(int count);

  /// No description provided for @trash.
  ///
  /// In en, this message translates to:
  /// **'Trash'**
  String get trash;

  /// No description provided for @moveItemToTrashConfirmation.
  ///
  /// In en, this message translates to:
  /// **'Move this item to Trash?'**
  String get moveItemToTrashConfirmation;

  /// No description provided for @moveItemsToTrashConfirmation.
  ///
  /// In en, this message translates to:
  /// **'Move selected items to Trash?'**
  String get moveItemsToTrashConfirmation;

  /// No description provided for @moveNamedItemToTrash.
  ///
  /// In en, this message translates to:
  /// **'Move “{name}” to trash?'**
  String moveNamedItemToTrash(String name);

  /// No description provided for @moveCountItemsToTrash.
  ///
  /// In en, this message translates to:
  /// **'Move {count} items to trash?'**
  String moveCountItemsToTrash(int count);

  /// No description provided for @itemsMovedToTrash.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Moved to trash} other{{count} items moved to trash}}'**
  String itemsMovedToTrash(int count);

  /// No description provided for @itemsNotMovedToTrash.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Couldn\'t move to trash} other{Couldn\'t move {count} items to trash}}'**
  String itemsNotMovedToTrash(int count);

  /// No description provided for @openTrash.
  ///
  /// In en, this message translates to:
  /// **'Open trash'**
  String get openTrash;

  /// No description provided for @restore.
  ///
  /// In en, this message translates to:
  /// **'Restore'**
  String get restore;

  /// No description provided for @trashIsEmpty.
  ///
  /// In en, this message translates to:
  /// **'Trash is empty'**
  String get trashIsEmpty;

  /// No description provided for @itemsRestored.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Restored} other{{count} items restored}}'**
  String itemsRestored(int count);

  /// No description provided for @itemsNotRestored.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Couldn\'t restore} other{Couldn\'t restore {count} items}}'**
  String itemsNotRestored(int count);

  /// No description provided for @delete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get delete;

  /// No description provided for @deletePermanently.
  ///
  /// In en, this message translates to:
  /// **'Delete permanently'**
  String get deletePermanently;

  /// No description provided for @deleteNamedItem.
  ///
  /// In en, this message translates to:
  /// **'Delete “{name}”?'**
  String deleteNamedItem(String name);

  /// No description provided for @cannotBeUndone.
  ///
  /// In en, this message translates to:
  /// **'This can\'t be undone.'**
  String get cannotBeUndone;

  /// No description provided for @fileWillBeDeletedPermanently.
  ///
  /// In en, this message translates to:
  /// **'This file will be deleted permanently.'**
  String get fileWillBeDeletedPermanently;

  /// No description provided for @folderWillBeDeletedPermanently.
  ///
  /// In en, this message translates to:
  /// **'This folder will be deleted permanently.'**
  String get folderWillBeDeletedPermanently;

  /// No description provided for @selectedWillBeDeletedPermanently.
  ///
  /// In en, this message translates to:
  /// **'Selected files will be deleted permanently.'**
  String get selectedWillBeDeletedPermanently;

  /// No description provided for @deleteCountItems.
  ///
  /// In en, this message translates to:
  /// **'Delete {count} items?'**
  String deleteCountItems(int count);

  /// No description provided for @emptyTrash.
  ///
  /// In en, this message translates to:
  /// **'Empty trash'**
  String get emptyTrash;

  /// No description provided for @deletingItems.
  ///
  /// In en, this message translates to:
  /// **'Deleting · {done} of {total}'**
  String deletingItems(int done, int total);

  /// No description provided for @cantTrashNamedItem.
  ///
  /// In en, this message translates to:
  /// **'“{name}” can\'t be moved to trash. Delete it permanently?'**
  String cantTrashNamedItem(String name);

  /// No description provided for @cantTrashCountItems.
  ///
  /// In en, this message translates to:
  /// **'{count} items can\'t be moved to trash. Delete them permanently?'**
  String cantTrashCountItems(int count);

  /// No description provided for @emptyingTrash.
  ///
  /// In en, this message translates to:
  /// **'Emptying trash · {done} of {total}'**
  String emptyingTrash(int done, int total);

  /// No description provided for @emptyTrashQuestion.
  ///
  /// In en, this message translates to:
  /// **'Empty trash?'**
  String get emptyTrashQuestion;

  /// No description provided for @emptyTrashMessage.
  ///
  /// In en, this message translates to:
  /// **'All items in the trash will be permanently deleted'**
  String get emptyTrashMessage;

  /// No description provided for @itemsDeleted.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Deleted permanently} other{{count} items deleted permanently}}'**
  String itemsDeleted(int count);

  /// No description provided for @itemsNotDeleted.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Couldn\'t delete} other{Couldn\'t delete {count} items}}'**
  String itemsNotDeleted(int count);

  /// No description provided for @unknownLocation.
  ///
  /// In en, this message translates to:
  /// **'Unknown location'**
  String get unknownLocation;

  /// No description provided for @enterPassword.
  ///
  /// In en, this message translates to:
  /// **'Enter password'**
  String get enterPassword;

  /// No description provided for @incorrectPassword.
  ///
  /// In en, this message translates to:
  /// **'Incorrect password. Try again.'**
  String get incorrectPassword;

  /// No description provided for @fileLoadError.
  ///
  /// In en, this message translates to:
  /// **'Failed to load file'**
  String get fileLoadError;

  /// No description provided for @emptyRecentFolderMessage.
  ///
  /// In en, this message translates to:
  /// **'No recent files'**
  String get emptyRecentFolderMessage;

  /// No description provided for @unsupportedFileTypeErrorMessage.
  ///
  /// In en, this message translates to:
  /// **'Unsupported file type.'**
  String get unsupportedFileTypeErrorMessage;

  /// No description provided for @cantOpenNamed.
  ///
  /// In en, this message translates to:
  /// **'Can\'t open {name}'**
  String cantOpenNamed(String name);

  /// No description provided for @noPermissionMessage.
  ///
  /// In en, this message translates to:
  /// **'You don\'t have permission.'**
  String get noPermissionMessage;

  /// No description provided for @fileMayBeDamaged.
  ///
  /// In en, this message translates to:
  /// **'File may be damaged.'**
  String get fileMayBeDamaged;

  /// No description provided for @notEnoughSpace.
  ///
  /// In en, this message translates to:
  /// **'Not enough space'**
  String get notEnoughSpace;

  /// No description provided for @spaceNeededFree.
  ///
  /// In en, this message translates to:
  /// **'Needs {needed} · {free} free'**
  String spaceNeededFree(String needed, String free);

  /// No description provided for @spaceFree.
  ///
  /// In en, this message translates to:
  /// **'{free} free'**
  String spaceFree(String free);

  /// No description provided for @cantCopyHere.
  ///
  /// In en, this message translates to:
  /// **'Can\'t copy here'**
  String get cantCopyHere;

  /// No description provided for @cantMoveHere.
  ///
  /// In en, this message translates to:
  /// **'Can\'t move here'**
  String get cantMoveHere;

  /// No description provided for @cantMoveNamed.
  ///
  /// In en, this message translates to:
  /// **'Can\'t move {name}'**
  String cantMoveNamed(String name);

  /// No description provided for @cantExtractHere.
  ///
  /// In en, this message translates to:
  /// **'Can\'t extract here'**
  String get cantExtractHere;

  /// No description provided for @cantCompressHere.
  ///
  /// In en, this message translates to:
  /// **'Can\'t compress here'**
  String get cantCompressHere;

  /// No description provided for @noSelection.
  ///
  /// In en, this message translates to:
  /// **'No selection'**
  String get noSelection;

  /// No description provided for @selectedItems.
  ///
  /// In en, this message translates to:
  /// **'{count} selected'**
  String selectedItems(int count);

  /// No description provided for @now.
  ///
  /// In en, this message translates to:
  /// **'Now'**
  String get now;

  /// No description provided for @errorMessage.
  ///
  /// In en, this message translates to:
  /// **'Error: {error}'**
  String errorMessage(Object error);

  /// No description provided for @movedItemsToFolder.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Moved 1 item to {folderName}} other{Moved {count} items to {folderName}}}'**
  String movedItemsToFolder(int count, String folderName);

  /// No description provided for @enterName.
  ///
  /// In en, this message translates to:
  /// **'Enter name'**
  String get enterName;

  /// No description provided for @nameCannotBeEmpty.
  ///
  /// In en, this message translates to:
  /// **'Name cannot be empty'**
  String get nameCannotBeEmpty;

  /// No description provided for @itemAlreadyExists.
  ///
  /// In en, this message translates to:
  /// **'An item with this name already exists'**
  String get itemAlreadyExists;

  /// No description provided for @invalidName.
  ///
  /// In en, this message translates to:
  /// **'This name isn\'t allowed'**
  String get invalidName;

  /// No description provided for @invalidCharacters.
  ///
  /// In en, this message translates to:
  /// **'Can\'t use / \\ : * ? \" < > |'**
  String get invalidCharacters;

  /// No description provided for @nameAlreadyExists.
  ///
  /// In en, this message translates to:
  /// **'Name already exists'**
  String get nameAlreadyExists;

  /// No description provided for @createFolderFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t create the folder'**
  String get createFolderFailed;

  /// No description provided for @copyFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t copy the items'**
  String get copyFailed;

  /// No description provided for @moveFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t move the items'**
  String get moveFailed;

  /// No description provided for @renamed.
  ///
  /// In en, this message translates to:
  /// **'Renamed'**
  String get renamed;

  /// No description provided for @undo.
  ///
  /// In en, this message translates to:
  /// **'Undo'**
  String get undo;

  /// No description provided for @renameItem.
  ///
  /// In en, this message translates to:
  /// **'Rename \'{name}\''**
  String renameItem(Object name);

  /// No description provided for @movedItemToFolder.
  ///
  /// In en, this message translates to:
  /// **'Moved {item} to {folder}'**
  String movedItemToFolder(Object item, Object folder);

  /// No description provided for @replaceQuestion.
  ///
  /// In en, this message translates to:
  /// **'Would you like to replace?'**
  String get replaceQuestion;

  /// No description provided for @searchHint.
  ///
  /// In en, this message translates to:
  /// **'Search here'**
  String get searchHint;

  /// No description provided for @noItemsMoved.
  ///
  /// In en, this message translates to:
  /// **'No items were moved'**
  String get noItemsMoved;

  /// No description provided for @itemsCopied.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 item copied} other{{count} items copied}}'**
  String itemsCopied(int count);

  /// No description provided for @itemsMoved.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 item moved} other{{count} items moved}}'**
  String itemsMoved(int count);

  /// No description provided for @copiedItemsToFolder.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Copied 1 item to {folderName}} other{Copied {count} items to {folderName}}}'**
  String copiedItemsToFolder(int count, String folderName);

  /// No description provided for @copiedItemToFolder.
  ///
  /// In en, this message translates to:
  /// **'Copied {item} to {folder}'**
  String copiedItemToFolder(Object item, Object folder);

  /// No description provided for @noItemsCopied.
  ///
  /// In en, this message translates to:
  /// **'No items were copied'**
  String get noItemsCopied;

  /// No description provided for @itemCountWithSize.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 item} other{{count} items}} · {size}'**
  String itemCountWithSize(int count, String size);

  /// No description provided for @notMounted.
  ///
  /// In en, this message translates to:
  /// **'Not mounted'**
  String get notMounted;

  /// No description provided for @mountFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t open {name}'**
  String mountFailed(String name);

  /// No description provided for @mountFailedDamaged.
  ///
  /// In en, this message translates to:
  /// **'It needs repair, or its format isn\'t supported. Check it on another computer.'**
  String get mountFailedDamaged;

  /// No description provided for @mountFailedNotAllowed.
  ///
  /// In en, this message translates to:
  /// **'You don\'t have permission to open it.'**
  String get mountFailedNotAllowed;

  /// No description provided for @mountFailedNoFiles.
  ///
  /// In en, this message translates to:
  /// **'It has no files to open.'**
  String get mountFailedNoFiles;

  /// No description provided for @mountFailedOther.
  ///
  /// In en, this message translates to:
  /// **'Try unplugging it and plugging it in again.'**
  String get mountFailedOther;

  /// No description provided for @cantBeOpened.
  ///
  /// In en, this message translates to:
  /// **'Can\'t be opened'**
  String get cantBeOpened;

  /// No description provided for @ejected.
  ///
  /// In en, this message translates to:
  /// **'{name} can be removed'**
  String ejected(String name);

  /// No description provided for @ejectFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t eject {name}'**
  String ejectFailed(String name);

  /// No description provided for @created.
  ///
  /// In en, this message translates to:
  /// **'Created'**
  String get created;

  /// No description provided for @location.
  ///
  /// In en, this message translates to:
  /// **'Location'**
  String get location;

  /// No description provided for @permissions.
  ///
  /// In en, this message translates to:
  /// **'Permissions'**
  String get permissions;

  /// No description provided for @folderType.
  ///
  /// In en, this message translates to:
  /// **'Folder'**
  String get folderType;

  /// No description provided for @plainFileType.
  ///
  /// In en, this message translates to:
  /// **'File'**
  String get plainFileType;

  /// No description provided for @readAndWrite.
  ///
  /// In en, this message translates to:
  /// **'Read & write'**
  String get readAndWrite;

  /// No description provided for @readOnly.
  ///
  /// In en, this message translates to:
  /// **'Read only'**
  String get readOnly;

  /// No description provided for @writeOnly.
  ///
  /// In en, this message translates to:
  /// **'Write only'**
  String get writeOnly;

  /// No description provided for @noAccess.
  ///
  /// In en, this message translates to:
  /// **'No access'**
  String get noAccess;

  /// No description provided for @imageFileType.
  ///
  /// In en, this message translates to:
  /// **'{type} image'**
  String imageFileType(String type);

  /// No description provided for @audioFileType.
  ///
  /// In en, this message translates to:
  /// **'{type} audio'**
  String audioFileType(String type);

  /// No description provided for @videoFileType.
  ///
  /// In en, this message translates to:
  /// **'{type} video'**
  String videoFileType(String type);

  /// No description provided for @spreadsheetFileType.
  ///
  /// In en, this message translates to:
  /// **'{type} spreadsheet'**
  String spreadsheetFileType(String type);

  /// No description provided for @archiveFileType.
  ///
  /// In en, this message translates to:
  /// **'{type} archive'**
  String archiveFileType(String type);

  /// No description provided for @documentFileType.
  ///
  /// In en, this message translates to:
  /// **'{type} document'**
  String documentFileType(String type);

  /// No description provided for @otherFileType.
  ///
  /// In en, this message translates to:
  /// **'{type} file'**
  String otherFileType(String type);

  /// No description provided for @extractNamed.
  ///
  /// In en, this message translates to:
  /// **'Extract {name}'**
  String extractNamed(String name);

  /// No description provided for @extractTo.
  ///
  /// In en, this message translates to:
  /// **'Extract to'**
  String get extractTo;

  /// No description provided for @extractToEllipsis.
  ///
  /// In en, this message translates to:
  /// **'Extract to…'**
  String get extractToEllipsis;

  /// No description provided for @extractHere.
  ///
  /// In en, this message translates to:
  /// **'Extract here'**
  String get extractHere;

  /// No description provided for @extractingNamed.
  ///
  /// In en, this message translates to:
  /// **'Extracting {name} · {percent}%'**
  String extractingNamed(String name, int percent);

  /// No description provided for @itemsExtracted.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 item extracted} other{{count} items extracted}}'**
  String itemsExtracted(int count);

  /// No description provided for @extractedTo.
  ///
  /// In en, this message translates to:
  /// **'Extracted to {folder}'**
  String extractedTo(String folder);

  /// No description provided for @extractFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t extract {name}'**
  String extractFailed(String name);

  /// No description provided for @zipPasswordProtected.
  ///
  /// In en, this message translates to:
  /// **'{name} is password-protected'**
  String zipPasswordProtected(String name);

  /// No description provided for @extractCancelled.
  ///
  /// In en, this message translates to:
  /// **'Extraction cancelled'**
  String get extractCancelled;

  /// No description provided for @extractInProgress.
  ///
  /// In en, this message translates to:
  /// **'Wait for the current extraction to finish'**
  String get extractInProgress;

  /// No description provided for @zipEmpty.
  ///
  /// In en, this message translates to:
  /// **'{name} is empty'**
  String zipEmpty(String name);

  /// No description provided for @compress.
  ///
  /// In en, this message translates to:
  /// **'Compress'**
  String get compress;

  /// No description provided for @compressItems.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Compress 1 item} other{Compress {count} items}}'**
  String compressItems(int count);

  /// No description provided for @compressTo.
  ///
  /// In en, this message translates to:
  /// **'Compress to'**
  String get compressTo;

  /// No description provided for @archiveDefaultName.
  ///
  /// In en, this message translates to:
  /// **'Archive'**
  String get archiveDefaultName;

  /// No description provided for @compressingNamed.
  ///
  /// In en, this message translates to:
  /// **'Compressing {name} · {percent}%'**
  String compressingNamed(String name, int percent);

  /// No description provided for @compressedTo.
  ///
  /// In en, this message translates to:
  /// **'Compressed to {name}'**
  String compressedTo(String name);

  /// No description provided for @compressFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t create {name}'**
  String compressFailed(String name);

  /// No description provided for @compressUnreadable.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t read {name}'**
  String compressUnreadable(String name);

  /// No description provided for @compressCancelled.
  ///
  /// In en, this message translates to:
  /// **'Compression cancelled'**
  String get compressCancelled;

  /// No description provided for @compressInProgress.
  ///
  /// In en, this message translates to:
  /// **'Wait for the current compression to finish'**
  String get compressInProgress;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
