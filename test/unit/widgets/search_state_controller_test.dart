@Tags(['critical', 'unit', 'widgets'])
library;

import 'package:devocional_nuevo/widgets/collapsible_search_bar.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('SearchStateController', () {
    late SearchStateController controller;
    late int notifications;

    setUp(() {
      controller = SearchStateController();
      notifications = 0;
      controller.addListener(() => notifications++);
    });

    tearDown(() => controller.dispose());

    test('starts closed with an empty query', () {
      expect(controller.isOpen, isFalse);
      expect(controller.query, isEmpty);
    });

    test('open sets isOpen and notifies', () {
      controller.open();
      expect(controller.isOpen, isTrue);
      expect(notifications, 1);
    });

    test('setQuery updates the query and notifies', () {
      controller.open();
      controller.setQuery('abc');
      expect(controller.query, 'abc');
      expect(notifications, 2);
    });

    test('close clears query and text controller', () {
      controller.open();
      controller.textController.text = 'abc';
      controller.setQuery('abc');
      controller.close();
      expect(controller.isOpen, isFalse);
      expect(controller.query, isEmpty);
      expect(controller.textController.text, isEmpty);
    });

    test('close when already closed does not notify', () {
      controller.close();
      expect(notifications, 0);
    });

    test('repeated open does not notify twice', () {
      controller.open();
      controller.open();
      expect(notifications, 1);
    });
  });
}
