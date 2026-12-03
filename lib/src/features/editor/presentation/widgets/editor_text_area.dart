import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:teditox/src/core/theme/app_theme.dart';
import 'package:teditox/src/features/editor/presentation/editor_controller.dart';
import 'package:teditox/src/features/editor/presentation/line_number_layout.dart';
import 'package:teditox/src/features/editor/presentation/search_highlight.dart';
import 'package:teditox/src/features/editor/presentation/widgets/line_number_gutter.dart';
import 'package:teditox/src/features/settings/presentation/settings_controller.dart';

/// A text area widget with optional line numbers and wrapping.
///
/// This widget provides a customizable text editing area that can display
/// line numbers and supports text wrapping. It uses a [TextField] for text
/// input and manages scrolling for both the text area and line numbers.
class EditorTextArea extends StatefulWidget {
  /// Creates an editor text area widget.
  ///
  /// The [showLineNumbers] parameter controls whether line numbers are
  /// displayed.
  /// The [wrap] parameter controls whether text wrapping is enabled.
  const EditorTextArea({
    required this.showLineNumbers,
    required this.wrap,
    super.key,
  });

  /// Whether to show line numbers alongside the text area.
  ////
  /// If true, line numbers will be displayed; otherwise, they will be hidden.
  final bool showLineNumbers;

  /// Whether to enable text wrapping in the text area.
  ////
  /// If true, text will wrap within the visible area; otherwise, horizontal
  /// scrolling will be enabled.
  final bool wrap;

  @override
  State<EditorTextArea> createState() => _EditorTextAreaState();
}

class _EditorTextAreaState extends State<EditorTextArea> {
  final ScrollController _verticalScrollController = ScrollController();
  final ScrollController _horizontalScrollController = ScrollController();
  final GlobalKey _fieldKey = GlobalKey();
  final SearchHighlightPainter _highlights = SearchHighlightPainter();
  RenderEditable? _editable;
  bool _highlightSyncScheduled = false;

  @override
  void dispose() {
    // The text field disposes its RenderEditable before this State. Clearing
    // the painter then adopts a child on that disposed object.
    _editable = null;
    _highlights.dispose();
    _verticalScrollController.dispose();
    _horizontalScrollController.dispose();
    super.dispose();
  }

  void _attachHighlights() {
    // Walking the render subtree is only needed until the field is found, or
    // again if it is recreated. Doing it on every frame made each keystroke pay
    // for a full subtree traversal.
    final current = _editable;
    if (current == null || !current.attached) {
      final editable = _findEditable(
        _fieldKey.currentContext?.findRenderObject(),
      );
      _editable = editable;
      if (editable != null && editable.attached) {
        editable.painter = _highlights;
      }
    }
    if (!mounted || _editable == null) return;
    final controller = context.read<EditorController>();
    final scheme = Theme.of(context).colorScheme;
    _highlights.update(
      matches: controller.searchMatches,
      activeIndex: controller.searchActiveIndex,
      color: scheme.tertiaryContainer.withValues(alpha: 0.85),
      activeColor: scheme.primary.withValues(alpha: 0.45),
    );
  }

  /// Schedules at most one post-frame highlight sync per frame.
  void _scheduleHighlightSync() {
    if (_highlightSyncScheduled) return;
    _highlightSyncScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _highlightSyncScheduled = false;
      if (mounted) _attachHighlights();
    });
  }

  RenderEditable? _findEditable(RenderObject? node) {
    if (node == null) return null;
    if (node is RenderEditable) return node;
    RenderEditable? found;
    node.visitChildren((child) {
      found ??= _findEditable(child);
    });
    return found;
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<EditorController>();
    final textController = controller.controller;
    final settings = context.watch<SettingsController>();

    final textStyle = getTextStyle(
      settings.editorFontFamily,
      fontSize: settings.editorFontSize,
      height: 1.4, // Match TextField's default line height
    );

    // TextField's content padding
    const textFieldPadding = EdgeInsets.symmetric(horizontal: 12, vertical: 8);

    _scheduleHighlightSync();

    Widget textField = TextField(
      key: _fieldKey,
      autofocus: true,
      showCursor: true,
      controller: textController,
      scrollController: _verticalScrollController,
      expands: true,
      maxLines: null,
      keyboardType: TextInputType.multiline,
      style: textStyle,
      decoration: const InputDecoration(
        border: InputBorder.none,
        contentPadding: textFieldPadding,
        isDense: true,
      ),
      scrollPhysics: const BouncingScrollPhysics(),
    );

    if (!widget.wrap) {
      textField = SingleChildScrollView(
        controller: _horizontalScrollController,
        scrollDirection: Axis.horizontal,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 1000),
          child: textField,
        ),
      );
    }

    if (!widget.showLineNumbers) {
      return textField;
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final scaler = MediaQuery.textScalerOf(context);
        final numberColor = Theme.of(context).colorScheme.onSurfaceVariant;
        final numberStyle = lineNumberStyle(textStyle, numberColor);
        final lineCount = LineNumberLayout.countLines(textController.text);
        // Measured, not estimated, and shared with the gutter below so the wrap
        // width used for line heights matches the width actually taken.
        final gutterWidth = measureGutterWidth(
          lineCount: lineCount,
          style: numberStyle,
          textScaler: scaler,
        );
        final textMaxWidth =
            (constraints.maxWidth - gutterWidth) - textFieldPadding.horizontal;
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                color: Theme.of(
                  context,
                ).colorScheme.surfaceContainerHighest.withValues(alpha: 0.4),
                border: Border(
                  right: BorderSide(
                    color: Theme.of(context).dividerColor,
                    width: 0.5,
                  ),
                ),
              ),
              child: ExcludeSemantics(
                child: LineNumberGutter(
                  textController: textController,
                  scrollController: _verticalScrollController,
                  textStyle: textStyle,
                  numberStyle: numberStyle,
                  width: gutterWidth,
                  wrap: widget.wrap,
                  contentPadding: textFieldPadding,
                  textMaxWidth: textMaxWidth,
                ),
              ),
            ),
            Expanded(child: textField),
          ],
        );
      },
    );
  }
}
