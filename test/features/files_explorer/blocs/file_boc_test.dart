import 'dart:async';
import 'dart:io' as io;

import 'package:bloc_test/bloc_test.dart';
import 'package:file/file.dart';
import 'package:mechanix_files/features/files_explorer/blocs/file_boc.dart';
import 'package:mechanix_files/features/files_explorer/blocs/file_event.dart';
import 'package:mechanix_files/features/files_explorer/blocs/file_state.dart';
import 'package:mechanix_files/features/files_explorer/controllers/file_manager_controller.dart';
import 'package:mechanix_files/features/files_explorer/data/models/app_settings.dart';
import 'package:mechanix_files/core/utils/storage_space.dart';
import 'package:mechanix_files/features/files_explorer/data/models/conflict_resolution_strategy.dart';
import 'package:mechanix_files/features/files_explorer/data/models/copy_progress.dart';
import 'package:mechanix_files/features/files_explorer/data/models/file_operation_error.dart';
import 'package:mechanix_files/features/files_explorer/data/repositories/app_settings_repository.dart';
import 'package:mechanix_files/features/files_explorer/data/repositories/file_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class MockFileRepository extends Mock implements FileRepository {}

class MockAppSettingsRepository extends Mock implements AppSettingsRepository {}

class MockFileManagerController extends Mock implements FileManagerController {}


void main() {
  late FilesBloc bloc;
  late MockFileRepository mockFileRepository;
  late MockAppSettingsRepository mockSettingsRepository;
  late MockFileManagerController mockController;

  setUp(() {
    mockFileRepository = MockFileRepository();
    mockSettingsRepository = MockAppSettingsRepository();
    mockController = MockFileManagerController();

    // Nothing stops a copy or move unless a test says so.
    when(
      () => mockFileRepository.checkBeforeStart(
        any(),
        any(),
        any(),
        progress: any(named: 'progress'),
      ),
    ).thenAnswer((_) async => null);

    bloc = FilesBloc(
      fileRepository: mockFileRepository,
      appSettingsRepository: mockSettingsRepository,
    );
  });

  setUpAll(() {
    registerFallbackValue(ConflictResolutionStrategy.replace);
    registerFallbackValue(FileOperation.copy);
  });

  tearDown(() {
    bloc.close();
  });

  group('FilesBloc', () {
    test('initial state is correct', () {
      expect(
        bloc.state,
        const FilesState(
          loading: false,
          error: null,
          currentSortBy: '',
          isAscending: false,
          conflictDestinationPath: '',
        ),
      );
    });

    blocTest<FilesBloc, FilesState>(
      'emits loading false with showHiddenFiles on InitializeFiles',
      build: () {
        when(
          () => mockSettingsRepository.getSettings(),
        ).thenAnswer((_) async => AppSettings(showHiddenFiles: true));

        return bloc;
      },
      act: (bloc) => bloc.add(InitializeFiles()),
      expect:
          () => [
            bloc.state.copyWith(loading: true, showHiddenFiles: false),
            bloc.state.copyWith(
              loading: false,
              showHiddenFiles: true,
              currentSortBy: 'name',
              isAscending: true,
            ),
          ],
    );

    blocTest<FilesBloc, FilesState>(
      'saves the sort on ChangeSort',
      build: () {
        when(
          () => mockSettingsRepository.updateSort(any(), any()),
        ).thenAnswer((_) async {});
        return bloc;
      },
      act: (bloc) => bloc.add(ChangeSort('size', ascending: false)),
      expect:
          () => [bloc.state.copyWith(currentSortBy: 'size', isAscending: false)],
      verify: (_) {
        verify(() => mockSettingsRepository.updateSort('size', false)).called(1);
      },
    );

    blocTest<FilesBloc, FilesState>(
      'emits loading states when CreateFolder succeeds',
      build: () {
        when(
          () => mockFileRepository.createFolder(any(), any()),
        ).thenAnswer((_) async {});

        when(() => mockController.reload()).thenAnswer((_) async {});

        when(() => mockController.markNewFolder(any())).thenReturn(null);

        return bloc;
      },
      act:
          (bloc) => bloc.add(
            CreateFolder(
              path: '/storage',
              folderName: 'New Folder',
              controller: mockController,
            ),
          ),
      expect:
          () => [
            bloc.state.copyWith(loading: true),
            bloc.state.copyWith(loading: false),
          ],
      verify: (_) {
        verify(
          () => mockFileRepository.createFolder('/storage', 'New Folder'),
        ).called(1);

        verify(
          () => mockController.markNewFolder('/storage/New Folder'),
        ).called(1);

        verify(() => mockController.reload()).called(1);
      },
    );

    blocTest<FilesBloc, FilesState>(
      'emits loading false when Rename succeeds',
      build: () {
        when(
          () => mockFileRepository.renameEntity(any(), any()),
        ).thenAnswer((_) async {});

        when(() => mockController.reload()).thenAnswer((_) async {});

        return bloc;
      },
      act:
          (bloc) => bloc.add(
            Rename(
              oldPath: '/storage/Old',
              newName: 'New',
              controller: mockController,
            ),
          ),
      expect:
          () => [
            bloc.state.copyWith(loading: true),
            bloc.state.copyWith(loading: false),
          ],
      verify: (_) {
        verify(
          () => mockFileRepository.renameEntity('/storage/Old', 'New'),
        ).called(1);

        verify(() => mockController.reload()).called(1);
      },
    );

    blocTest<FilesBloc, FilesState>(
      'enables copy mode',
      build: () => bloc,
      act: (bloc) => bloc.add(StartCopyMode(const ['/file1'])),
      expect:
          () => [
            bloc.state.copyWith(
              isCopyMode: true,
              copiedPaths: const ['/file1'],
              isMoveMode: false,
              movedPaths: [],
            ),
          ],
    );

    blocTest<FilesBloc, FilesState>(
      'cancels copy mode',
      build: () => bloc,
      seed:
          () => bloc.state.copyWith(
            isCopyMode: true,
            copiedPaths: const ['/file1'],
          ),
      act: (bloc) => bloc.add(CancelCopyMode()),
      expect: () => [bloc.state.copyWith(isCopyMode: false, copiedPaths: [])],
    );
    blocTest<FilesBloc, FilesState>(
      'toggles hidden files',
      build: () {
        when(
          () => mockSettingsRepository.updateShowHidden(any()),
        ).thenAnswer((_) async {});

        return bloc;
      },
      act: (bloc) => bloc.add(ToggleHiddenFiles()),
      expect:
          () => [
            bloc.state.copyWith(loading: true, showHiddenFiles: false),

            bloc.state.copyWith(loading: true, showHiddenFiles: true),

            bloc.state.copyWith(loading: false, showHiddenFiles: true),
          ],
      verify: (_) {
        verify(() => mockSettingsRepository.updateShowHidden(true)).called(1);
      },
    );

    blocTest<FilesBloc, FilesState>(
      'enables move mode',
      build: () => bloc,
      act: (bloc) => bloc.add(StartMoveMode(const ['/file1'])),
      expect:
          () => [
            bloc.state.copyWith(
              isMoveMode: true,
              movedPaths: const ['/file1'],
              isCopyMode: false,
              copiedPaths: [],
            ),
          ],
    );

    blocTest<FilesBloc, FilesState>(
      'cancels move mode',
      build: () => bloc,
      seed:
          () => bloc.state.copyWith(
            isMoveMode: true,
            movedPaths: const ['/file1'],
          ),
      act: (bloc) => bloc.add(CancelMoveMode()),
      expect: () => [bloc.state.copyWith(isMoveMode: false, movedPaths: [])],
    );

    blocTest<FilesBloc, FilesState>(
      'emits conflict state when Copy has conflicts',
      build: () {
        when(
          () => mockFileRepository.entityExists(any()),
        ).thenAnswer((_) async => true);

        return bloc;
      },
      act:
          (bloc) => bloc.add(
            Copy(
              sourcePaths: const ['/storage/file1.txt'],
              destinationPath: '/dest',
              controller: mockController,
            ),
          ),
      expect:
          () => [
            const FilesState(
              loading: true,
              error: null,
              conflictDestinationPath: '',
            ),
            const FilesState(
              loading: false,
              error: null,
              conflictingPaths: ['/storage/file1.txt'],
              conflictDestinationPath: '/dest',
              isCopyMode: true,
              copiedPaths: ['/storage/file1.txt'],
            ),
          ],
    );

    blocTest<FilesBloc, FilesState>(
      'copies non-conflicting files successfully',
      build: () {
        when(
          () => mockFileRepository.entityExists(any()),
        ).thenAnswer((_) async => false);

        when(
          () => mockFileRepository.copyEntities(
            any(),
            any(),
            strategy: any(named: 'strategy'),
            progress: any(named: 'progress'),
          ),
        ).thenAnswer((_) async {});

        return bloc;
      },
      act:
          (bloc) => bloc.add(
            Copy(
              sourcePaths: const ['/storage/file1.txt'],
              destinationPath: '/dest',
              controller: mockController,
            ),
          ),
      expect:
          () => [
            const FilesState(
              loading: true,
              error: null,
              conflictDestinationPath: '',
            ),
            const FilesState(
              loading: false,
              error: null,
              conflictDestinationPath: '',
            ),
          ],
      verify: (_) {
        verify(
          () => mockFileRepository.copyEntities(
            ['/storage/file1.txt'],
            '/dest',
            strategy: ConflictResolutionStrategy.replace,
            progress: any(named: 'progress'),
          ),
        ).called(1);
      },
    );

    blocTest<FilesBloc, FilesState>(
      'emits conflict state when Move has conflicts',
      build: () {
        when(
          () => mockFileRepository.entityExists(any()),
        ).thenAnswer((_) async => true);

        return bloc;
      },
      act:
          (bloc) => bloc.add(
            Move(
              sourcePaths: const ['/storage/file1.txt'],
              destinationPath: '/dest',
            ),
          ),
      expect:
          () => [
            const FilesState(
              loading: true,
              error: null,
              conflictDestinationPath: '',
            ),
            const FilesState(
              loading: false,
              error: null,
              conflictingPaths: ['/storage/file1.txt'],
              conflictDestinationPath: '/dest',
              isMoveMode: true,
              movedPaths: ['/storage/file1.txt'],
            ),
          ],
    );

    blocTest<FilesBloc, FilesState>(
      'moves non-conflicting files successfully',
      build: () {
        when(
          () => mockFileRepository.entityExists(any()),
        ).thenAnswer((_) async => false);

        when(
          () => mockFileRepository.moveEntities(
            any(),
            any(),
            strategy: any(named: 'strategy'),
          ),
        ).thenAnswer((_) async {});

        return bloc;
      },
      act:
          (bloc) => bloc.add(
            Move(
              sourcePaths: const ['/storage/file1.txt'],
              destinationPath: '/dest',
            ),
          ),
      expect:
          () => [
            bloc.state.copyWith(loading: true, error: null),
            bloc.state.copyWith(loading: false),
          ],
      verify: (_) {
        verify(
          () => mockFileRepository.moveEntities(
            ['/storage/file1.txt'],
            '/dest',
            strategy: ConflictResolutionStrategy.replace,
          ),
        ).called(1);
      },
    );

    blocTest<FilesBloc, FilesState>(
      'continues copy with conflict resolution and clears copy mode',
      build: () {
        when(
          () => mockFileRepository.copyEntities(
            any(),
            any(),
            strategy: any(named: 'strategy'),
          ),
        ).thenAnswer((_) async {});

        when(() => mockController.reload()).thenAnswer((_) async {});

        return bloc;
      },
      act:
          (bloc) => bloc.add(
            ContinueCopyWithConflictResolution(
              sourcePaths: const ['/storage/file1.txt'],
              destinationPath: '/dest',
              strategy: ConflictResolutionStrategy.replace,
              controller: mockController,
            ),
          ),
      expect:
          () => [
            bloc.state.copyWith(loading: true, error: null),
            bloc.state.copyWith(
              conflictingPaths: [],
              conflictDestinationPath: '',
              isCopyMode: false,
              loading: false,
            ),
          ],
      verify: (_) {
        verify(
          () => mockFileRepository.copyEntities(
            ['/storage/file1.txt'],
            '/dest',
            strategy: ConflictResolutionStrategy.replace,
          ),
        ).called(1);

        verify(() => mockController.reload()).called(1);
      },
    );

    blocTest<FilesBloc, FilesState>(
      'continues move with conflict resolution and clears move mode',
      build: () {
        when(
          () => mockFileRepository.moveEntities(
            any(),
            any(),
            strategy: any(named: 'strategy'),
          ),
        ).thenAnswer((_) async {});

        return bloc;
      },
      act:
          (bloc) => bloc.add(
            ContinueMoveWithConflictResolution(
              sourcePaths: const ['/storage/file1.txt'],
              destinationPath: '/dest',
              strategy: ConflictResolutionStrategy.replace,
            ),
          ),
      expect:
          () => [
            bloc.state.copyWith(loading: true, error: null),
            bloc.state.copyWith(
              conflictingPaths: [],
              conflictDestinationPath: '',
              isMoveMode: false,
              loading: false,
            ),
          ],
      verify: (_) {
        verify(
          () => mockFileRepository.moveEntities(
            ['/storage/file1.txt'],
            '/dest',
            strategy: ConflictResolutionStrategy.replace,
          ),
        ).called(1);
      },
    );

    blocTest<FilesBloc, FilesState>(
      'fetches file details successfully',
      build: () {
        final stat = FileStat.statSync('.');

        when(
          () => mockFileRepository.getFileDetails(any()),
        ).thenAnswer((_) async => stat);

        return bloc;
      },
      act: (bloc) => bloc.add(FetchFileDetails('/storage/file.txt')),
      expect:
          () => [
            const FilesState(
              loading: true,
              error: null,
              conflictDestinationPath: '',
            ),
            isA<FilesState>()
                .having((s) => s.loading, 'loading', false)
                .having((s) => s.fileDetails, 'fileDetails', isNotNull),
          ],
      verify: (_) {
        verify(
          () => mockFileRepository.getFileDetails('/storage/file.txt'),
        ).called(1);
      },
    );
  });

  group('copy and move errors', () {
    const noRoom = FileOperationError(
      operation: FileOperation.copy,
      kind: FileErrorKind.noSpace,
      failedEnd: TransferEnd.destination,
      destination: '/usb',
      needed: 2000,
      space: StorageSpace(total: 4000, free: 500),
    );

    blocTest<FilesBloc, FilesState>(
      'a copy blocked before starting copies nothing',
      build: () {
        when(
          () => mockFileRepository.checkBeforeStart(
        any(),
        any(),
        any(),
        progress: any(named: 'progress'),
      ),
        ).thenAnswer((_) async => noRoom);
        return bloc;
      },
      act:
          (bloc) => bloc.add(
            Copy(
              sourcePaths: const ['/home/video.mp4'],
              destinationPath: '/usb',
              controller: mockController,
            ),
          ),
      expect:
          () => [
            isA<FilesState>().having((s) => s.loading, 'loading', true),
            isA<FilesState>()
                .having((s) => s.loading, 'loading', false)
                .having((s) => s.error, 'error', startsWith('Failed to copy'))
                .having((s) => s.operationError, 'operationError', noRoom),
          ],
      verify: (_) {
        verifyNever(
          () => mockFileRepository.copyEntities(
            any(),
            any(),
            strategy: any(named: 'strategy'),
            progress: any(named: 'progress'),
          ),
        );
      },
    );

    blocTest<FilesBloc, FilesState>(
      'an unreadable source is reported as the source',
      build: () {
        when(
          () => mockFileRepository.entityExists(any()),
        ).thenAnswer((_) async => false);
        when(
          () => mockFileRepository.copyEntities(
            any(),
            any(),
            strategy: any(named: 'strategy'),
            progress: any(named: 'progress'),
          ),
        ).thenThrow(
          const TransferException(
            TransferEnd.source,
            '/home/project/secret',
            io.FileSystemException(
              'Cannot open file',
              '/home/project/secret',
              io.OSError('Permission denied', 13),
            ),
          ),
        );
        return bloc;
      },
      act:
          (bloc) => bloc.add(
            Copy(
              sourcePaths: const ['/home/project'],
              destinationPath: '/home/docs',
              controller: mockController,
            ),
          ),
      skip: 1,
      expect:
          () => [
            isA<FilesState>().having(
              (s) => s.operationError,
              'operationError',
              const FileOperationError(
                operation: FileOperation.copy,
                kind: FileErrorKind.noPermission,
                failedEnd: TransferEnd.source,
                destination: '/home/docs',
                path: '/home/project/secret',
              ),
            ),
          ],
    );

    final completer = Completer<void>();
    final progress = CopyProgress();

    blocTest<FilesBloc, FilesState>(
      'a cancelled move ends without asking about name conflicts',
      build: () {
        when(
          () => mockFileRepository.entityExists(any()),
        ).thenAnswer((call) async => call.positionalArguments.first == '/usb/b.txt');
        when(
          () => mockFileRepository.moveEntities(
            any(),
            any(),
            strategy: any(named: 'strategy'),
            progress: any(named: 'progress'),
          ),
        ).thenAnswer((_) async => progress.cancel());
        return bloc;
      },
      act:
          (bloc) => bloc.add(
            Move(
              sourcePaths: const ['/home/a.txt', '/home/b.txt'],
              destinationPath: '/usb',
              completer: completer,
              progress: progress,
            ),
          ),
      skip: 1,
      expect:
          () => [
            isA<FilesState>()
                .having((s) => s.loading, 'loading', false)
                .having((s) => s.conflictingPaths, 'conflictingPaths', isEmpty),
          ],
      verify: (_) {
        expect(completer.isCompleted, isTrue);
        verify(
          () => mockFileRepository.moveEntities(
            ['/home/a.txt'],
            '/usb',
            strategy: ConflictResolutionStrategy.replace,
            progress: progress,
          ),
        ).called(1);
      },
    );

    test('clearing the error clears its details', () {
      const failed = FilesState(
        conflictDestinationPath: '',
        error: 'Failed to copy: x',
        operationError: noRoom,
      );
      expect(failed.copyWith(loading: true).operationError, noRoom);
      expect(failed.copyWith(error: null).operationError, isNull);
    });
  });
}
