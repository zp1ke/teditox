import 'package:flutter_test/flutter_test.dart';
import 'package:teditox/src/features/editor/presentation/editor_layout.dart';

void main() {
  test('wide and tall tablets use the side panel, phones use a drawer', () {
    expect(editorShowsSidePanel(width: 1280, enabled: true), isTrue);
    expect(editorShowsSidePanel(width: 800, enabled: true), isTrue);
    expect(editorShowsSidePanel(width: 1280, enabled: false), isFalse);
    expect(editorUsesDrawer(400), isTrue);
    expect(editorUsesDrawer(800), isFalse);
  });

  test('narrow phones fold secondary actions into the menu', () {
    // Seven 48dp action buttons need ~336dp, which overflows a 360dp phone
    // once the title and any display scaling are accounted for.
    expect(editorUsesCompactToolbar(360), isTrue);
    expect(editorUsesCompactToolbar(411), isTrue);
    expect(editorUsesCompactToolbar(479), isTrue);
    expect(editorUsesCompactToolbar(480), isFalse);
    expect(editorUsesCompactToolbar(1280), isFalse);
    expect(editorCompactToolbarBreakpoint, lessThan(editorSidePanelBreakpoint));
  });
}
