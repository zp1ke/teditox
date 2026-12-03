import 'package:flutter/rendering.dart';
import 'package:teditox/src/features/editor/presentation/text_search.dart';

/// Paints find matches behind the editor text.
///
/// Only matches intersecting the viewport are turned into boxes, so the cost
/// per frame tracks what is on screen rather than the size of the document.
class SearchHighlightPainter extends RenderEditablePainter {
  /// Creates a painter with no matches.
  SearchHighlightPainter();

  /// Matches to paint. Indexes are into the editor buffer.
  List<TextMatch> matches = const [];

  /// Index of the current match, or -1.
  int activeIndex = -1;

  /// Color for every match except the current one.
  Color color = const Color(0x66FFF59D);

  /// Color for [activeIndex].
  Color activeColor = const Color(0x99FFB74D);

  /// Replaces the painted matches and repaints when they changed.
  void update({
    required List<TextMatch> matches,
    required int activeIndex,
    required Color color,
    required Color activeColor,
  }) {
    if (activeIndex == this.activeIndex &&
        color == this.color &&
        activeColor == this.activeColor &&
        sameMatches(matches, this.matches)) {
      return;
    }
    this.matches = matches;
    this.activeIndex = activeIndex;
    this.color = color;
    this.activeColor = activeColor;
    notifyListeners();
  }

  @override
  void paint(Canvas canvas, Size size, RenderEditable renderEditable) {
    if (matches.isEmpty) return;
    final textLength = renderEditable.plainText.length;
    if (textLength == 0) return;

    // Restrict work to the visible window. Without this a document with many
    // matches re-queries every one of them on each caret blink and each scroll
    // frame.
    final range = _visibleIndexRange(renderEditable, size, textLength);
    if (range == null) return;

    final paint = Paint();
    for (var i = range.$1; i <= range.$2; i++) {
      final match = matches[i];
      if (match.start < 0 ||
          match.end > textLength ||
          match.end <= match.start) {
        continue;
      }
      paint.color = i == activeIndex ? activeColor : color;
      final boxes = renderEditable.getBoxesForSelection(
        TextSelection(baseOffset: match.start, extentOffset: match.end),
      );
      for (final box in boxes) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(box.toRect(), const Radius.circular(2)),
          paint,
        );
      }
    }
  }

  /// First and last index in [matches] that can intersect the viewport.
  ///
  /// Caret rectangles are already scroll-adjusted and their vertical position
  /// is non-decreasing in document order, so both ends come from a binary
  /// search rather than a per-match box query. Returns null when metrics are
  /// not ready yet.
  (int, int)? _visibleIndexRange(
    RenderEditable renderEditable,
    Size size,
    int textLength,
  ) {
    // One viewport of slack either side so a partially visible match, or one
    // whose caret rect rounds oddly, is never dropped.
    final slack = size.height;
    try {
      double topAt(int offset) => renderEditable
          .getLocalRectForCaret(
            TextPosition(offset: offset.clamp(0, textLength)),
          )
          .top;

      var first = 0;
      var low = 0;
      var high = matches.length - 1;
      while (low <= high) {
        final mid = (low + high) >> 1;
        if (topAt(matches[mid].end) < -slack) {
          low = mid + 1;
        } else {
          first = mid;
          high = mid - 1;
        }
      }

      var last = matches.length - 1;
      low = first;
      high = matches.length - 1;
      while (low <= high) {
        final mid = (low + high) >> 1;
        if (topAt(matches[mid].start) > size.height + slack) {
          high = mid - 1;
        } else {
          last = mid;
          low = mid + 1;
        }
      }
      return first <= last ? (first, last) : null;
    } on Exception {
      return null;
    }
  }

  @override
  bool shouldRepaint(RenderEditablePainter? oldDelegate) {
    if (identical(oldDelegate, this)) return false;
    if (oldDelegate is! SearchHighlightPainter) return true;
    return oldDelegate.activeIndex != activeIndex ||
        oldDelegate.color != color ||
        oldDelegate.activeColor != activeColor ||
        !sameMatches(oldDelegate.matches, matches);
  }
}
