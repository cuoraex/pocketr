import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pocketr/desktop_smooth_scroll.dart';

void main() {
  Widget buildSubject({ScrollController? controller}) => MaterialApp(
    home: Scaffold(
      body: SizedBox(
        width: 400,
        height: 400,
        child: DesktopSmoothScroll(
          controller: controller,
          builder: (context, activeController, wrapChild) =>
              SingleChildScrollView(
                controller: activeController,
                padding: EdgeInsets.zero,
                child: wrapChild(const SizedBox(width: 400, height: 2000)),
              ),
        ),
      ),
    ),
  );

  Future<void> sendWheel(
    WidgetTester tester,
    double dy, {
    PointerDeviceKind kind = PointerDeviceKind.mouse,
  }) async {
    final pointer = TestPointer(1, kind);
    await tester.sendEventToBinding(
      pointer.hover(const Offset(200, 200)),
    );
    await tester.sendEventToBinding(
      pointer.scroll(Offset(0, dy)),
    );
  }

  testWidgets('smoothly interpolates mouse wheel scrolling across frames', (
    tester,
  ) async {
    final controller = ScrollController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(buildSubject(controller: controller));

    await sendWheel(tester, 300);
    await tester.pump();
    final firstFrameOffset = controller.offset;
    expect(firstFrameOffset, greaterThan(0));
    expect(firstFrameOffset, lessThan(300));

    await tester.pump(const Duration(milliseconds: 16));
    final secondFrameOffset = controller.offset;
    expect(secondFrameOffset, greaterThan(firstFrameOffset));
    expect(secondFrameOffset, lessThan(300));

    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(controller.offset, closeTo(300, 0.5));
  });

  testWidgets('accumulates rapid consecutive mouse wheel notches', (
    tester,
  ) async {
    final controller = ScrollController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(buildSubject(controller: controller));

    await sendWheel(tester, 120);
    await tester.pump(const Duration(milliseconds: 16));
    await sendWheel(tester, 120);
    await tester.pump(const Duration(milliseconds: 16));
    await sendWheel(tester, 120);

    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(controller.offset, closeTo(360, 0.5));
  });

  testWidgets('respects external jumpTo without snapping back', (tester) async {
    final controller = ScrollController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(buildSubject(controller: controller));

    await sendWheel(tester, 400);
    await tester.pump(const Duration(milliseconds: 16));
    expect(controller.offset, greaterThan(0));

    controller.jumpTo(0);
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(controller.offset, 0);
  });

  testWidgets('nested list does not steal an ongoing page wheel gesture', (
    tester,
  ) async {
    final outer = ScrollController();
    final inner = ScrollController();
    addTearDown(outer.dispose);
    addTearDown(inner.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 400,
            height: 400,
            child: DesktopSmoothScroll(
              controller: outer,
              builder: (context, outerController, wrapOuter) =>
                  SingleChildScrollView(
                    controller: outerController,
                    child: wrapOuter(
                      Column(
                        children: [
                          const SizedBox(height: 100),
                          SizedBox(
                            height: 300,
                            child: DesktopSmoothScroll(
                              controller: inner,
                              builder: (context, innerController, wrapInner) =>
                                  SingleChildScrollView(
                                    controller: innerController,
                                    child: wrapInner(
                                      const SizedBox(height: 1500),
                                    ),
                                  ),
                            ),
                          ),
                          const SizedBox(height: 2000),
                        ],
                      ),
                    ),
                  ),
            ),
          ),
        ),
      ),
    );

    // Start the gesture above the nested list (page scrolls).
    final pointer = TestPointer(1, PointerDeviceKind.mouse);
    await tester.sendEventToBinding(pointer.hover(const Offset(200, 50)));
    await tester.sendEventToBinding(pointer.scroll(const Offset(0, 100)));
    await tester.pump(const Duration(milliseconds: 16));
    // Keep scrolling while the cursor is now over the nested list.
    await tester.sendEventToBinding(pointer.hover(const Offset(200, 200)));
    await tester.sendEventToBinding(pointer.scroll(const Offset(0, 100)));
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(outer.offset, closeTo(200, 0.5));
    expect(inner.offset, 0);
  });

  testWidgets('leaves trackpad scroll events untouched (instant native step)', (
    tester,
  ) async {
    final controller = ScrollController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(buildSubject(controller: controller));

    await sendWheel(tester, 200, kind: PointerDeviceKind.trackpad);
    await tester.pump();
    expect(controller.offset, 200);
  });
}
