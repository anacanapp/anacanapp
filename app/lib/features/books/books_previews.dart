// Ported from: src/components/books/BookStoreScreen.tsx `BookPreviews`, src/lib/books/catalog.ts `bookPreviews`,
//              src/components/books/books.css (.bk-previews, .bk-preview, .bk-lightbox).
//
// The first pages of a book as watermarked sample images (public book-covers bucket, previews/<id>-<n>.webp,
// rendered by scripts/books/render-previews.py). Tap one to see it full size; swipe or use the arrows. A page whose
// image does not load is left out, and the block is hidden when none loads.
import 'package:material_ui/material_ui.dart';

import '../../core/i18n/tr.dart' show trInline;
import '../../design/design.dart';
import '../settings/ui/settings_ui.dart' show px;

/// `BOOK_PREVIEW_PAGES`.
const int kBookPreviewPages = 3;
const String _previewBase = 'https://gcp.anacan.az/storage/v1/object/public/book-covers/previews/';

/// `bookPreviews(id)`.
List<String> bookPreviews(String id) => [
  for (var i = 1; i <= kBookPreviewPages; i++) '$_previewBase${Uri.encodeComponent(id)}-$i.webp',
];

/// `BookPreviews`: heading, a row of three A4 thumbnails with page numbers, a hint, and the full-size viewer.
class BookPreviews extends StatefulWidget {
  const BookPreviews({super.key, required this.bookId, required this.title, required this.t, this.onOpened, this.urls});
  final String bookId;
  final String title;
  final String Function(String key, [Map<String, Object?> vars]) t;

  /// `book_preview_opened` (page is 1-based).
  final void Function(int page)? onOpened;

  /// Tests pass their own (empty) list; defaults to [bookPreviews].
  final List<String>? urls;

  @override
  State<BookPreviews> createState() => _BookPreviewsState();
}

class _BookPreviewsState extends State<BookPreviews> {
  final Set<int> _failed = {};

  @override
  void didUpdateWidget(BookPreviews old) {
    super.didUpdateWidget(old);
    if (old.bookId != widget.bookId) _failed.clear();
  }

  void _fail(int index) {
    if (_failed.contains(index)) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() => _failed.add(index));
    });
  }

  @override
  Widget build(BuildContext context) {
    final a = context.a;
    final pages = widget.urls ?? bookPreviews(widget.bookId);
    final shown = [
      for (var i = 0; i < pages.length; i++)
        if (!_failed.contains(i)) i,
    ];
    if (shown.isEmpty) return const SizedBox.shrink();
    Widget thumb(int index) => Semantics(
      button: true,
      label: '${widget.title} · ${index + 1}',
      child: GestureDetector(
        key: ValueKey('book-preview-$index'),
        onTap: () {
          widget.onOpened?.call(index + 1);
          _openViewer(context, pages, shown, shown.indexOf(index));
        },
        child: AspectRatio(
          aspectRatio: 210 / 297,
          child: Container(
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: a.surfaceSoft,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: a.line),
            ),
            child: Stack(
              fit: StackFit.expand,
              children: [
                Image.network(
                  pages[index],
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) {
                    _fail(index);
                    return const SizedBox.shrink();
                  },
                ),
                Positioned(
                  left: 6,
                  bottom: 6,
                  child: Container(
                    constraints: const BoxConstraints(minWidth: 20),
                    height: 20,
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: const Color(0xB81D1512), borderRadius: BorderRadius.circular(999)),
                    child: Text(
                      '${index + 1}',
                      style: px(11, weight: FontWeight.w800, color: const Color(0xFFFFFFFF)),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    return Column(
      key: const ValueKey('book-previews'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(0, 16, 0, 6),
          child: Text(
            widget.t('detail_preview'),
            style: px(13, weight: FontWeight.w600, color: a.ink),
          ),
        ),
        Row(
          children: [
            for (var i = 0; i < shown.length; i++) ...[
              if (i > 0) const SizedBox(width: 8),
              Expanded(child: thumb(shown[i])),
            ],
            for (var i = shown.length; i < kBookPreviewPages; i++) ...[
              const SizedBox(width: 8),
              const Expanded(child: SizedBox()),
            ],
          ],
        ),
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(widget.t('preview_tap'), style: px(11, color: a.inkSoft)),
        ),
      ],
    );
  }

  void _openViewer(BuildContext context, List<String> pages, List<int> shown, int start) {
    Navigator.of(context, rootNavigator: true).push(
      PageRouteBuilder<void>(
        opaque: false,
        barrierDismissible: true,
        barrierLabel: widget.t('detail_preview'),
        pageBuilder: (_, _, _) =>
            _BookPreviewViewer(pages: [for (final i in shown) pages[i]], start: start, title: widget.title),
        transitionsBuilder: (_, animation, _, child) => FadeTransition(opacity: animation, child: child),
      ),
    );
  }
}

/// `.bk-lightbox`: dark full screen, the page fit inside, close button, swipe and arrows with "n / total".
class _BookPreviewViewer extends StatefulWidget {
  const _BookPreviewViewer({required this.pages, required this.start, required this.title});
  final List<String> pages;
  final int start;
  final String title;

  @override
  State<_BookPreviewViewer> createState() => _BookPreviewViewerState();
}

class _BookPreviewViewerState extends State<_BookPreviewViewer> {
  late final PageController _controller = PageController(initialPage: widget.start);
  late int _at = widget.start;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _step(int delta) {
    final n = widget.pages.length;
    final next = (_at + delta + n) % n;
    _controller.animateToPage(next, duration: const Duration(milliseconds: 220), curve: Curves.easeOut);
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    Widget round(AIconData icon, VoidCallback onTap, {Key? key, String? label}) => Semantics(
      button: true,
      label: label,
      child: GestureDetector(
        key: key,
        onTap: onTap,
        child: Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(color: const Color(0x29FFFFFF), borderRadius: BorderRadius.circular(999)),
          alignment: Alignment.center,
          child: AIcon(icon, size: 18, color: const Color(0xFFFFFFFF)),
        ),
      ),
    );
    return Semantics(
      scopesRoute: true,
      explicitChildNodes: true,
      namesRoute: true,
      label: widget.title,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => Navigator.of(context).pop(),
        child: ColoredBox(
          color: const Color(0xE60F0A08),
          child: Stack(
            children: [
              Positioned.fill(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(14, media.padding.top + 56, 14, media.padding.bottom + 18),
                  child: Column(
                    children: [
                      Expanded(
                        child: PageView.builder(
                          controller: _controller,
                          itemCount: widget.pages.length,
                          onPageChanged: (i) => setState(() => _at = i),
                          itemBuilder: (_, i) => Center(
                            child: GestureDetector(
                              onTap: () {},
                              child: InteractiveViewer(
                                maxScale: 3,
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(8),
                                  child: ColoredBox(
                                    color: const Color(0xFFFFFFFF),
                                    child: Image.network(
                                      widget.pages[i],
                                      fit: BoxFit.contain,
                                      semanticLabel: '${widget.title} · ${i + 1}',
                                      errorBuilder: (_, _, _) => const SizedBox(width: 120, height: 170),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      if (widget.pages.length > 1)
                        Padding(
                          padding: const EdgeInsets.only(top: 14),
                          child: GestureDetector(
                            onTap: () {},
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                round(
                                  AIcons.chevronLeft,
                                  () => _step(-1),
                                  key: const ValueKey('book-preview-prev'),
                                  label: trInline('BookStoreScreen.tsx', 'Previous'),
                                ),
                                const SizedBox(width: 16),
                                Text(
                                  '${_at + 1} / ${widget.pages.length}',
                                  style: px(13, weight: FontWeight.w800, color: const Color(0xFFFFFFFF)),
                                ),
                                const SizedBox(width: 16),
                                round(
                                  AIcons.chevronRight,
                                  () => _step(1),
                                  key: const ValueKey('book-preview-next'),
                                  label: trInline('BookStoreScreen.tsx', 'Next'),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              Positioned(
                top: media.padding.top + 12,
                right: 12,
                child: round(
                  AIcons.x,
                  () => Navigator.of(context).pop(),
                  key: const ValueKey('book-preview-close'),
                  label: trInline('BookStoreScreen.tsx', 'Close'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
