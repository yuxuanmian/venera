import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:venera/components/components.dart';
import 'package:venera/foundation/comic_source/comic_source.dart';
import 'package:venera/foundation/res.dart';
import 'package:venera/pages/comic_details_page/comic_page.dart';
import 'package:venera/pages/reader/reader.dart';
import 'package:venera/utils/translations.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(AppTranslation.init);

  testWidgets('comic comments sweep while loading and after a retry', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(360, 760));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final first = Completer<Res<List<Comment>>>();
    final retry = Completer<Res<List<Comment>>>();
    final requests = [first, retry].iterator;
    final source = _CommentsSource(() {
      expect(requests.moveNext(), isTrue);
      return requests.current.future;
    });
    await tester.pumpWidget(
      MaterialApp(
        home: CommentsPage(
          data: ComicDetails.fromJson({
            'comicId': 'comic',
            'sourceKey': 'comment-test',
            'title': 'Comic',
            'cover': '',
            'tags': <String, List<String>>{},
          }),
          source: source,
        ),
      ),
    );

    final skeleton = find.byType(CommentListSkeleton);
    final sweep = find.descendant(
      of: skeleton,
      matching: find.byType(ShaderMask),
    );
    expect(skeleton, findsOneWidget);
    expect(sweep, findsWidgets);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    await tester.pump(const Duration(milliseconds: 500));
    expect(sweep, findsWidgets);
    await tester.pump(const Duration(milliseconds: 800));
    expect(sweep, findsNothing);
    expect(skeleton, findsOneWidget);

    first.complete(const Res.error('Comments unavailable'));
    await tester.pumpAndSettle();
    expect(skeleton, findsNothing);
    expect(find.text('Comments unavailable'), findsOneWidget);

    await tester.tap(find.text('Retry'.tl));
    await tester.pump();
    expect(skeleton, findsOneWidget);
    expect(sweep, findsWidgets);

    retry.complete(Res([_comment('Loaded comment')], subData: 1));
    await tester.pumpAndSettle();
    expect(skeleton, findsNothing);
    expect(find.text('Loaded comment'), findsOneWidget);
  });

  testWidgets('chapter replies replace the skeleton once loaded', (
    tester,
  ) async {
    final response = Completer<Res<List<Comment>>>();
    final parent = _comment('Parent comment');
    await tester.pumpWidget(
      MaterialApp(
        home: ChapterCommentsPage(
          comicId: 'comic',
          epId: 'chapter',
          source: _CommentsSource(() => response.future),
          comicTitle: 'Comic',
          chapterTitle: 'Chapter',
          replyComment: parent,
        ),
      ),
    );

    expect(find.byType(CommentListSkeleton), findsOneWidget);
    expect(find.text('Chapter'), findsOneWidget);

    response.complete(Res([_comment('Chapter reply')], subData: 1));
    await tester.pumpAndSettle();
    expect(find.byType(CommentListSkeleton), findsNothing);
    expect(find.text('Parent comment'), findsOneWidget);
    expect(find.text('Chapter reply'), findsOneWidget);
  });

  testWidgets(
    'wide comment skeleton uses both columns and honors reduced motion',
    (tester) async {
      const placeholderColor = Color(0xff304651);
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark().copyWith(
            colorScheme: const ColorScheme.dark(
              surfaceContainer: placeholderColor,
            ),
          ),
          home: const MediaQuery(
            data: MediaQueryData(disableAnimations: true),
            child: Scaffold(body: CommentListSkeleton(columns: 2)),
          ),
        ),
      );

      final avatar = find.byWidgetPredicate(
        (widget) => widget is SkeletonBlock && widget.radius == 18,
      );
      final left = tester.getTopLeft(avatar.at(0));
      final right = tester.getTopLeft(avatar.at(1));
      expect(left.dy, right.dy);
      expect(left.dx, lessThan(right.dx));
      final decoration =
          tester
                  .widget<DecoratedBox>(
                    find.descendant(
                      of: avatar.first,
                      matching: find.byType(DecoratedBox),
                    ),
                  )
                  .decoration
              as BoxDecoration;
      expect(decoration.color, placeholderColor);
      expect(find.byType(ShaderMask), findsNothing);
    },
  );
}

Comment _comment(String content) => Comment.fromJson({
  'userName': 'Commenter',
  'content': content,
  'id': content,
});

class _CommentsSource extends Fake implements ComicSource {
  _CommentsSource(this.load);

  final Future<Res<List<Comment>>> Function() load;

  @override
  CommentsLoader get commentsLoader =>
      (_, _, _, _) => load();

  @override
  ChapterCommentsLoader get chapterCommentsLoader =>
      (_, _, _, _) => load();

  @override
  SendCommentFunc? get sendCommentFunc => null;

  @override
  SendChapterCommentFunc? get sendChapterCommentFunc => null;
}
