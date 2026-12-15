import 'dart:io' as io;

import 'package:dbus/dbus.dart';
import 'package:mechanix_files/core/services/desktop_entry.dart';
import 'package:mechanix_files/core/utils/app_file_system.dart';
import 'package:mechanix_files/core/utils/app_logger.dart';
import 'package:mechanix_files/core/utils/mime_database.dart';

/// How an "Open with" request went.
enum OpenWithResult {
  /// The app chooser was opened.
  opened,

  /// Nothing could open the file.
  failed,
}

/// Opens files in other apps over D-Bus, through the desktop portal's
/// OpenURI.OpenFile (xdg-desktop-portal), the standard way sandboxed and
/// Wayland apps hand a file to another app.
class OpenWithService {
  static const _portalName = 'org.freedesktop.portal.Desktop';
  static const _portalPath = '/org/freedesktop/portal/desktop';
  static const _openUriInterface = 'org.freedesktop.portal.OpenURI';

  /// This app's desktop entry; it is never "another app" to hand files to.
  static const _selfDesktopId = 'org.mechanix.files.desktop';

  /// Opens [path] with an app the user picks.
  static Future<OpenWithResult> openWith(String path) async {
    if (await _openFileViaPortal(path, ask: true)) return OpenWithResult.opened;
    return OpenWithResult.failed;
  }

  /// Opens [path] in its default app without asking (used on tap).
  ///
  /// A DBusActivatable default gets `org.freedesktop.Application.Open`
  /// over D-Bus: the session bus starts it if needed, never this app, and
  /// no chooser appears. Other defaults go through the portal (ask: false).
  /// False when neither works, so the caller falls back to this app's own
  /// preview for types it supports.
  static Future<bool> openDefault(String path) async {
    final mimeType = MimeDatabase.instance.mimeTypeFor(path);
    if (mimeType == null) return false;

    final app = await _defaultAppFor(mimeType);
    if (app == null || app == _selfDesktopId) return false;

    if (await _openViaDBusActivation(app, path)) return true;
    return _openFileViaPortal(path, ask: false);
  }

  /// Desktop entries read this session, by ID (null: not found).
  static final Map<String, DesktopEntry?> _entries = {};

  static Future<DesktopEntry?> _entryFor(String id) async {
    if (_entries.containsKey(id)) return _entries[id];
    final entry = await findDesktopEntry(
      AppFileSystem.instance,
      id,
      applicationDirs(io.Platform.environment),
    );
    _entries[id] = entry;
    return entry;
  }

  /// `org.freedesktop.Application.Open([uri], {})` on desktop entry [id]'s
  /// bus name. False if the entry isn't DBusActivatable (or is hidden) or
  /// the call fails.
  static Future<bool> _openViaDBusActivation(String id, String path) async {
    final entry = await _entryFor(id);
    if (entry == null || entry.hidden || !entry.dbusActivatable) return false;

    final client = DBusClient.session();
    try {
      final app = DBusRemoteObject(
        client,
        name: entry.busName,
        path: DBusObjectPath(entry.objectPath),
      );
      await app.callMethod('org.freedesktop.Application', 'Open', [
        DBusArray.string([Uri.file(path).toString()]),
        DBusDict.stringVariant({}),
      ], replySignature: DBusSignature(''));
      return true;
    } catch (e) {
      AppLogger.e('D-Bus Open on ${entry.busName} failed for $path: $e');
      return false;
    } finally {
      await client.close();
    }
  }

  /// The default app's desktop entry for [mimeType] (from mimeapps.list),
  /// e.g. "org.gnome.Papers.desktop", or null if there is none.
  static Future<String?> _defaultAppFor(String mimeType) async {
    // Asked once per type for the session: on the Comet starting a process
    // on every tap is noticeable.
    if (_defaultApps.containsKey(mimeType)) return _defaultApps[mimeType];
    if (_noXdgMime) return null;
    final app = await _queryDefaultApp(mimeType);
    _defaultApps[mimeType] = app;
    return app;
  }

  /// Default app per MIME type, as found this session (null: none).
  static final Map<String, String?> _defaultApps = {};

  /// Set once `xdg-mime` turns out to be missing, so it isn't tried again.
  static bool _noXdgMime = false;

  static Future<String?> _queryDefaultApp(String mimeType) async {
    try {
      final result = await io.Process.run('xdg-mime', [
        'query',
        'default',
        mimeType,
      ]);
      final app = (result.stdout as String).trim();
      return result.exitCode == 0 && app.isNotEmpty ? app : null;
    } on io.ProcessException {
      // xdg-mime not installed: no defaults for the rest of the session.
      _noXdgMime = true;
      return null;
    } catch (_) {
      return null;
    }
  }

  /// Calls the portal's OpenFile with the file as an open descriptor.
  static Future<bool> _openFileViaPortal(
    String path, {
    required bool ask,
  }) async {
    final client = DBusClient.session();
    io.RandomAccessFile? file;
    try {
      file = await io.File(path).open();
      final portal = DBusRemoteObject(
        client,
        name: _portalName,
        path: DBusObjectPath(_portalPath),
      );

      await portal.callMethod(
        _openUriInterface,
        'OpenFile',
        [
          // No parent window handle on this compositor.
          const DBusString(''),
          DBusUnixFd(io.ResourceHandle.fromFile(file)),
          DBusDict.stringVariant({
            'ask': DBusBoolean(ask),
            'handle_token': DBusString(
              'mechanix_files_${DateTime.now().millisecondsSinceEpoch}',
            ),
          }),
        ],
        // Returns the request object; the choice happens in the portal.
        replySignature: DBusSignature('o'),
      );
      return true;
    } catch (e) {
      AppLogger.e('Portal OpenFile (ask: $ask) failed for $path: $e');
      return false;
    } finally {
      await file?.close();
      await client.close();
    }
  }
}
