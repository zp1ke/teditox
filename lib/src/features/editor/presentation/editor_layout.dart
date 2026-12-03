/// Width at which the editor shows a persistent side panel instead of a drawer.
const editorSidePanelBreakpoint = 600.0;

/// Width below which the app bar keeps only its primary actions.
///
/// Seven 48dp action buttons need ~336dp, which leaves no room for the title on
/// a 360dp phone and overflows outright at a large display size.
const editorCompactToolbarBreakpoint = 480.0;

/// Whether a window of [width] should show the persistent navigation panel.
///
/// Portrait tablets (800×1280) and landscape desktops (1280×800) both qualify.
/// The panel is hidden when the user has collapsed it.
bool editorShowsSidePanel({required double width, required bool enabled}) =>
    width >= editorSidePanelBreakpoint && enabled;

/// Whether a window of [width] should use a navigation drawer.
bool editorUsesDrawer(double width) => width < editorSidePanelBreakpoint;

/// Whether a window of [width] needs the secondary actions folded into a menu.
bool editorUsesCompactToolbar(double width) =>
    width < editorCompactToolbarBreakpoint;
