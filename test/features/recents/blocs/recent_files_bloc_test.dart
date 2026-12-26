import 'package:bloc_test/bloc_test.dart';
import 'package:file/file.dart';
import 'package:file/local.dart';
import 'package:file/memory.dart';
import 'package:mechanix_files/core/utils/app_file_system.dart';
import 'package:mechanix_files/features/recents/blocs/recent_file_event.dart';
import 'package:mechanix_files/features/recents/blocs/recent_file_state.dart';
import 'package:mechanix_files/features/recents/blocs/recent_files_bloc.dart';
import 'package:mechanix_files/features/recents/data/models/recent_files.dart';
import 'package:mechanix_files/features/recents/data/repositories/recent_files_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class MockRecentFilesRepository extends Mock implements RecentFilesRepository {}

void main() {
  late RecentFilesBloc bloc;
  late MockRecentFilesRepository mockRecentRepo;
  late FileSystem fs;

  final existing = RecentFile(
    path: '/storage/existing.txt',
    openedAt: DateTime(2026, 12, 24, 10),
  );
  final missing = RecentFile(
    path: '/storage/missing.txt',
    openedAt: DateTime(2026, 12, 24, 9),
  );

  setUp(() {
    fs = MemoryFileSystem();
    fs.file(existing.path).createSync(recursive: true);
    AppFileSystem.instance = fs;

    mockRecentRepo = MockRecentFilesRepository();
    bloc = RecentFilesBloc(recentFilesRepository: mockRecentRepo);
  });

  tearDown(() {
    bloc.close();
    AppFileSystem.instance = const LocalFileSystem();
  });

  group('RecentFilesBloc', () {
    test('initial state is correct', () {
      expect(bloc.state, const RecentFileState());
    });

    blocTest<RecentFilesBloc, RecentFileState>(
      'loads recent files, leaving out those that no longer exist',
      build: () {
        when(
          () => mockRecentRepo.getRecentFiles(),
        ).thenAnswer((_) async => [existing, missing]);
        return bloc;
      },
      act: (bloc) => bloc.add(LoadRecentFiles()),
      expect:
          () => [
            const RecentFileState(loading: true),
            RecentFileState(files: [existing]),
          ],
    );

    blocTest<RecentFilesBloc, RecentFileState>(
      'stops loading when reading the list fails',
      build: () {
        when(
          () => mockRecentRepo.getRecentFiles(),
        ).thenThrow(Exception('error'));
        return bloc;
      },
      act: (bloc) => bloc.add(LoadRecentFiles()),
      expect:
          () => [
            const RecentFileState(loading: true),
            const RecentFileState(),
          ],
    );

    blocTest<RecentFilesBloc, RecentFileState>(
      'saves an opened file, then shows it at the top with its new time',
      build: () {
        when(
          () => mockRecentRepo.addRecentFile(any()),
        ).thenAnswer((_) async {});
        when(
          () => mockRecentRepo.getRecentFiles(),
        ).thenAnswer((_) async => [existing]);
        return bloc;
      },
      act: (bloc) => bloc.add(AddToRecentFiles(existing.path)),
      expect: () => [RecentFileState(files: [existing])],
      verify:
          (_) => verify(() => mockRecentRepo.addRecentFile(existing.path)).called(1),
    );

    final recentA = RecentFile(path: '/a.txt', openedAt: DateTime(2026));
    final recentB = RecentFile(path: '/b.txt', openedAt: DateTime(2026));

    blocTest<RecentFilesBloc, RecentFileState>(
      'removes a file from the list and the repository',
      build: () {
        when(
          () => mockRecentRepo.removeRecentFile(any()),
        ).thenAnswer((_) async => true);
        return bloc;
      },
      seed: () => RecentFileState(files: [recentA, recentB]),
      act: (bloc) => bloc.add(RemoveFromRecentFiles('/a.txt')),
      expect: () => [RecentFileState(files: [recentB])],
      verify:
          (_) => verify(() => mockRecentRepo.removeRecentFile('/a.txt')).called(1),
    );

    blocTest<RecentFilesBloc, RecentFileState>(
      'keeps a file listed when removing it could not be saved',
      build: () {
        when(
          () => mockRecentRepo.removeRecentFile(any()),
        ).thenAnswer((_) async => false);
        return bloc;
      },
      seed: () => RecentFileState(files: [recentA, recentB]),
      act: (bloc) => bloc.add(RemoveFromRecentFiles('/a.txt')),
      expect: () => <RecentFileState>[],
    );
  });
}
