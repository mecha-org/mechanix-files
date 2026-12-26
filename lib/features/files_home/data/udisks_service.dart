import 'dart:async';
import 'dart:convert';

import 'package:dbus/dbus.dart';
import 'package:mechanix_files/core/utils/app_logger.dart';

const _service = 'org.freedesktop.UDisks2';
const _blockIface = 'org.freedesktop.UDisks2.Block';
const _filesystemIface = 'org.freedesktop.UDisks2.Filesystem';
const _driveIface = 'org.freedesktop.UDisks2.Drive';

/// A USB drive's filesystem as udisks reports it.
/// Why udisks couldn't mount a drive.
enum MountFailure {
  /// Unknown or damaged filesystem, e.g. NTFS left "dirty" by pulling the
  /// drive out without ejecting it.
  unsupportedOrDamaged,

  /// Not allowed by the system's policy.
  notAuthorized,

  /// Nothing to mount (no filesystem on it).
  noFilesystem,

  other;

  /// Reads the reason from a udisks error.
  static MountFailure of(Object error) {
    final text = error.toString().toLowerCase();
    if (text.contains('notauthorized') || text.contains('not authorized')) {
      return notAuthorized;
    }
    if (text.contains('wrong fs type') ||
        text.contains('bad superblock') ||
        text.contains('unknown filesystem type') ||
        text.contains('volume is dirty') ||
        text.contains('missing codepage or helper')) {
      return unsupportedOrDamaged;
    }
    if (text.contains('notsupported') ||
        text.contains('no filesystem') ||
        text.contains('not a mountable filesystem')) {
      return noFilesystem;
    }
    return other;
  }
}

class UsbVolume {
  /// udisks block object, e.g. /org/freedesktop/UDisks2/block_devices/sdb1.
  final DBusObjectPath block;

  /// udisks drive object the filesystem is on.
  final DBusObjectPath? drive;

  /// Label, or vendor and model, or the device file.
  final String name;

  /// Where it is mounted; null when not mounted.
  final String? mountPoint;

  /// Whether the drive can be powered off (ejected).
  final bool canPowerOff;

  const UsbVolume({
    required this.block,
    required this.drive,
    required this.name,
    required this.mountPoint,
    required this.canPowerOff,
  });
}

/// USB drives from udisksd over D-Bus: listing, change events, mount and eject.
class UDisksService {
  UDisksService({this.settleDelay = const Duration(milliseconds: 300)});

  final Duration settleDelay;

  DBusClient? _client;
  DBusRemoteObjectManager? _manager;
  StreamSubscription<DBusSignal>? _signals;
  Timer? _settle;
  final _changes = StreamController<void>.broadcast();

  /// Interfaces and properties of every udisks object, by path.
  final Map<DBusObjectPath, Map<String, Map<String, DBusValue>>> _objects = {};

  /// Fires after drives were added, removed, mounted or unmounted.
  Stream<void> get changes => _changes.stream;

  /// Whether udisksd answered; if not, callers fall back to /proc/mounts.
  bool get isAvailable => _manager != null;

  /// Connects to udisksd. Returns false if it is not available.
  Future<bool> start() async {
    if (isAvailable) return true;
    final client = DBusClient.system();
    final manager = DBusRemoteObjectManager(
      client,
      name: _service,
      path: DBusObjectPath('/org/freedesktop/UDisks2'),
    );

    try {
      // Subscribe first, so no change between listing and listening is lost.
      _signals = manager.signals.listen(
        _onSignal,
        onError: (Object e) => AppLogger.e('udisks2 signals: $e'),
      );
      _objects
        ..clear()
        ..addAll(await manager.getManagedObjects());
      _client = client;
      _manager = manager;
      return true;
    } catch (e) {
      AppLogger.e('udisks2 is not available: $e');
      await _signals?.cancel();
      _signals = null;
      await client.close();
      return false;
    }
  }

  void _onSignal(DBusSignal signal) {
    if (signal is DBusObjectManagerInterfacesAddedSignal) {
      _objects
          .putIfAbsent(signal.changedPath, () => {})
          .addAll(signal.interfacesAndProperties);
    } else if (signal is DBusObjectManagerInterfacesRemovedSignal) {
      final object = _objects[signal.changedPath];
      if (object == null) return;
      signal.interfaces.forEach(object.remove);
      if (object.isEmpty) _objects.remove(signal.changedPath);
    } else if (signal is DBusPropertiesChangedSignal) {
      final props = _objects[signal.path]?[signal.propertiesInterface];
      if (props == null) return;
      props.addAll(signal.changedProperties);
      signal.invalidatedProperties.forEach(props.remove);
    } else {
      return;
    }
    _notify();
  }

  void _notify() {
    _settle?.cancel();
    _settle = Timer(settleDelay, () {
      if (!_changes.isClosed) _changes.add(null);
    });
  }

  /// Filesystems on USB or removable drives, mounted or not.
  List<UsbVolume> get volumes {
    final volumes = <UsbVolume>[];
    _objects.forEach((path, interfaces) {
      final block = interfaces[_blockIface];
      final filesystem = interfaces[_filesystemIface];
      if (block == null || filesystem == null) return;
      if (_bool(block['HintIgnore'])) return;

      final drivePath = _objectPath(block['Drive']);
      final drive = drivePath == null ? null : _objects[drivePath]?[_driveIface];
      if (drive == null) return;
      final isUsb = _string(drive['ConnectionBus']) == 'usb';
      if (!isUsb && !_bool(drive['Removable'])) return;

      final mountPoints = _byteStrings(filesystem['MountPoints']);
      volumes.add(
        UsbVolume(
          block: path,
          drive: drivePath,
          name: _volumeName(block, drive),
          mountPoint: mountPoints.isEmpty ? null : mountPoints.first,
          canPowerOff: _bool(drive['CanPowerOff']),
        ),
      );
    });
    return volumes;
  }

  /// Mounts [volume] (under /media/<user>/<label>) and returns where.
  Future<String> mount(UsbVolume volume) async {
    final result = await _object(volume.block).callMethod(
      _filesystemIface,
      'Mount',
      [DBusDict.stringVariant({})],
      replySignature: DBusSignature('s'),
      allowInteractiveAuthorization: true,
    );
    return result.returnValues.first.asString();
  }

  /// Unmounts every filesystem on [volume]'s drive, then powers it off so
  /// it can be pulled out safely.
  Future<void> eject(UsbVolume volume) async {
    for (final other in volumes) {
      if (other.drive != volume.drive || other.mountPoint == null) continue;
      await _object(other.block).callMethod(
        _filesystemIface,
        'Unmount',
        [DBusDict.stringVariant({})],
        replySignature: DBusSignature(''),
        allowInteractiveAuthorization: true,
      );
    }

    final drive = volume.drive;
    if (drive != null && volume.canPowerOff) {
      await _object(drive).callMethod(
        _driveIface,
        'PowerOff',
        [DBusDict.stringVariant({})],
        replySignature: DBusSignature(''),
        allowInteractiveAuthorization: true,
      );
    }
  }

  DBusRemoteObject _object(DBusObjectPath path) =>
      DBusRemoteObject(_client!, name: _service, path: path);

  /// Disconnects from udisksd.
  Future<void> dispose() async {
    _settle?.cancel();
    await _signals?.cancel();
    await _changes.close();
    await _client?.close();
    _client = null;
    _manager = null;
  }
}

String _volumeName(Map<String, DBusValue> block, Map<String, DBusValue> drive) {
  final label = _string(block['IdLabel']);
  if (label.isNotEmpty) return label;

  final model = '${_string(drive['Vendor'])} ${_string(drive['Model'])}'.trim();
  if (model.isNotEmpty) return model;

  final device = _byteStrings(block['Device']);
  return device.isEmpty ? 'USB' : device.first.split('/').last;
}

bool _bool(DBusValue? value) => value is DBusBoolean && value.value;

String _string(DBusValue? value) => value is DBusString ? value.value : '';

DBusObjectPath? _objectPath(DBusValue? value) {
  if (value is! DBusObjectPath || value.value == '/') return null;
  return value;
}

List<int> _bytes(DBusValue? value) {
  if (value is! DBusArray) return const [];
  return value.children.whereType<DBusByte>().map((b) => b.value).toList();
}

/// Decodes `ay` (one NUL-terminated path) or `aay` (several) into strings.
List<String> _byteStrings(DBusValue? value) {
  if (value is! DBusArray) return const [];
  final children = value.children;
  if (children.isNotEmpty && children.first is DBusByte) {
    return [_decodePath(_bytes(value))];
  }
  return [
    for (final child in children)
      if (_bytes(child).isNotEmpty) _decodePath(_bytes(child)),
  ];
}

String _decodePath(List<int> bytes) {
  final end = bytes.indexOf(0);
  return utf8.decode(
    end < 0 ? bytes : bytes.sublist(0, end),
    allowMalformed: true,
  );
}
