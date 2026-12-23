import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:file/file.dart';
import 'package:mechanix_files/features/trash/bloc/trash_bloc.dart';
import 'package:mechanix_files/features/trash/bloc/trash_event.dart';
import 'package:mechanix_files/features/trash/bloc/trash_state.dart';
import 'package:mechanix_files/features/trash/data/models/delete_progress.dart';
import 'package:mechanix_files/features/trash/data/models/trash_entry.dart';
import 'package:mechanix_files/features/trash/data/models/trash_location.dart';
import 'package:mechanix_files/features/trash/data/models/trash_result.dart';
import 'package:mechanix_files/features/trash/data/repositories/trash_repository.dart';
import 'package:mocktail/mocktail.dart';
import 'package:flutter_test/flutter_test.dart';

class MockTrashRepository extends Mock implements TrashRepository {}

void main() {
  late TrashBloc bloc;
  late MockTrashRepository mockRepo;

  setUpAll(() {
    registerFallbackValue(<TrashEntry>[]);
    registerFallbackValue(DeleteProgress());
  });

  setUp(() {
    mockRepo = MockTrashRepository();
    when(() => mockRepo.changes()).thenAnswer((_) => const Stream.empty());
    when(() => mockRepo.listTrash()).thenAnswer((_) async => []);
    when(() => mockRepo.trashSize(any())).thenAnswer((_) async => 0);
    bloc = TrashBloc(trashRepository: mockRepo);
  });

  tearDown(() {
    bloc.close();
  });

  final entry = TrashEntry(
    location: const TrashLocation(root: '/t'),
    name: 'new.txt',
    originalPath: '/home/new.txt',
    type: FileSystemEntityType.file,
  );

  group('TrashBloc', () {
    test('initial state is correct', () {
      expect(bloc.state, const TrashState());
    });

    blocTest<TrashBloc, TrashState>(
      'loads the trash, then its size',
      build: () {
        when(() => mockRepo.listTrash()).thenAnswer((_) async => [entry]);
        when(() => mockRepo.trashSize(any())).thenAnswer((_) async => 42);
        return bloc;
      },
      act: (bloc) => bloc.add(LoadTrash()),
      expect:
          () => [
            const TrashState(loading: true),
            TrashState(entries: [entry]),
            TrashState(entries: [entry], size: 42),
          ],
    );

    blocTest<TrashBloc, TrashState>(
      'moves items to trash, relists and completes with the result',
      build: () {
        when(() => mockRepo.moveToTrash(any())).thenAnswer(
          (_) async =>
              const TrashResult(failed: {'/x': TrashFailure.notTrashable}),
        );
        when(() => mockRepo.listTrash()).thenAnswer((_) async => [entry]);
        return bloc;
      },
      act: (bloc) async {
        final completer = Completer<TrashResult>();
        bloc.add(MoveToTrash(const ['/a.txt', '/x'], completer: completer));
        final result = await completer.future;
        expect(result.failed, {'/x': TrashFailure.notTrashable});
      },
      expect:
          () => [
            TrashState(entries: [entry]),
            TrashState(entries: [entry], size: 0),
          ],
      verify: (_) {
        verify(() => mockRepo.moveToTrash(['/a.txt', '/x'])).called(1);
        verify(() => mockRepo.listTrash()).called(1);
      },
    );

    blocTest<TrashBloc, TrashState>(
      'fails the completer and relists nothing when moving throws',
      build: () {
        when(() => mockRepo.moveToTrash(any())).thenThrow(Exception('fail'));
        return bloc;
      },
      act: (bloc) async {
        final completer = Completer<TrashResult>();
        bloc.add(MoveToTrash(const ['/a.txt'], completer: completer));
        await expectLater(completer.future, throwsException);
      },
      expect: () => <TrashState>[],
      verify: (_) => verifyNever(() => mockRepo.listTrash()),
    );

    blocTest<TrashBloc, TrashState>(
      'empties the trash, with actions off meanwhile',
      build: () {
        when(
          () => mockRepo.emptyTrash(progress: any(named: 'progress')),
        ).thenAnswer((_) async => const DeleteResult(deleted: ['/t/a']));
        return bloc;
      },
      act: (bloc) async {
        final completer = Completer<DeleteResult>();
        bloc.add(EmptyTrash(completer: completer));
        expect((await completer.future).deleted, ['/t/a']);
      },
      expect:
          () => [
            const TrashState(emptying: true),
            const TrashState(emptying: true, size: 0),
            const TrashState(size: 0),
          ],
      verify:
          (_) => verify(
            () => mockRepo.emptyTrash(progress: any(named: 'progress')),
          ).called(1),
    );

    blocTest<TrashBloc, TrashState>(
      'deletes paths outside the trash without relisting',
      build: () {
        when(
          () => mockRepo.deletePaths(any(), progress: any(named: 'progress')),
        ).thenAnswer((_) async => const DeleteResult(deleted: ['/p/a']));
        return bloc;
      },
      act: (bloc) async {
        final completer = Completer<DeleteResult>();
        bloc.add(DeletePaths(const ['/p/a'], completer: completer));
        expect((await completer.future).deleted, ['/p/a']);
      },
      expect: () => <TrashState>[],
      verify: (_) => verifyNever(() => mockRepo.listTrash()),
    );

    test('a slower, older listing does not replace a newer one', () async {
      final older = Completer<List<TrashEntry>>();
      var calls = 0;
      when(() => mockRepo.listTrash()).thenAnswer(
        (_) => ++calls == 1 ? older.future : Future.value([entry]),
      );

      Future<void> settle() async {
        for (var tick = 0; tick < 10; tick++) {
          await Future<void>.delayed(Duration.zero);
        }
      }

      bloc.add(LoadTrash());
      bloc.add(LoadTrash());
      await settle();
      expect(bloc.state.entries, [entry]);

      older.complete([]);
      await settle();
      expect(bloc.state.entries, [entry]);
    });
  });
}
