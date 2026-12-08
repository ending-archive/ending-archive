import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';

import '../../catalog/data/catalog_repository.dart';
import '../../settings/domain/reader_settings.dart';
import '../../settings/presentation/reader_settings_sheet.dart';
import '../../settings/presentation/settings_controller.dart';
import 'reader_document.dart';

/// The ONE text style used both to render paragraphs and to measure them.
/// `inherit: false` guarantees nothing is merged in from a DefaultTextStyle,
/// so the TextPainter and the Text widget always wrap identically.
TextStyle readerTextStyle(ReaderSettings s, ReaderPalette pal) => TextStyle(
  inherit: false,
  fontFamily: s.font.family,
  fontSize: s.fontSize,
  height: s.lineHeight,
  fontWeight: FontWeight.w400,
  fontStyle: FontStyle.normal,
  letterSpacing: 0,
  wordSpacing: 0,
  color: pal.ink,
);

class ReaderScreen extends ConsumerStatefulWidget {
  const ReaderScreen({super.key, required this.bookId});
  final int bookId;

  @override
  ConsumerState<ReaderScreen> createState() => _ReaderScreenState();
}

class _ReaderScreenState extends ConsumerState<ReaderScreen>
    with WidgetsBindingObserver {
  static const _maxRestoreAttempts = 6;
  static const _readingAnchor = 56.0;

  final _scroll = ItemScrollController();
  final _scrollOffset = ScrollOffsetController();
  final _positions = ItemPositionsListener.create();
  final _percent = ValueNotifier<double>(0);
  late final CatalogRepository _repo = ref.read(catalogRepositoryProvider);

  ReaderDocument? _doc;
  String _title = '';
  Object? _error;
  bool _chrome = true;

  /// True while a position restore is in progress (scroll tracking is paused).
  bool _restoring = true;

  /// False until the first restore finishes. Only then is the page hidden
  /// behind a spinner; later relayouts (settings changes) stay visible.
  bool _loadedOnce = false;

  /// Bumped for every new restore request. Older restore chains compare their
  /// captured value and silently stop, so rapid setting changes cannot race.
  int _restoreGen = 0;

  Timer? _debounce;
  int _index = 0;
  int _charOffset = 0;
  double _viewportHeight = 0;
  double _textWidth = 0;
  int? _metricsIndex;
  ReaderSettings? _metricsSettings;
  TextScaler? _metricsTextScaler;
  TextDirection? _metricsTextDirection;
  double? _metricsTextWidth;
  TextPainter? _metricsPainter;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _positions.itemPositions.addListener(_onScroll);
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _debounce?.cancel();
    _positions.itemPositions.removeListener(_onScroll);
    _restoreGen++; // invalidate any pending restore callbacks
    _save();
    _metricsPainter?.dispose();
    _percent.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) return;
    _debounce?.cancel();
    _save();
  }

  Future<void> _load() async {
    try {
      final book = await _repo.byId(widget.bookId);
      if (book == null || book.localPath == null) {
        throw const FileSystemException('Book file missing');
      }
      final doc = await ReaderDocument.fromBytes(
        await File(book.localPath!).readAsBytes(),
      );
      if (doc.blocks.isEmpty) {
        throw const FormatException('This book is empty.');
      }
      final idx = book.blockIndex.clamp(0, doc.blocks.length - 1);
      final len = doc.blocks[idx].length;
      final charOffset = book.charOffset.clamp(0, len);
      if (!mounted) return;
      final gen = ++_restoreGen;
      setState(() {
        _doc = doc;
        _title = book.title;
        _index = idx;
        _charOffset = charOffset;
        _percent.value = doc.percentAt(idx, charOffset);
      });
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _restore(_index, _charOffset, gen),
      );
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  bool _stale(int gen) => !mounted || gen != _restoreGen;

  void _restore(int i, int charOffset, int gen, [int attempt = 0]) {
    if (_stale(gen)) return;
    if (!_scroll.isAttached || _viewportHeight <= 0 || _textWidth <= 0) {
      _retryRestore(i, charOffset, gen, attempt);
      return;
    }
    final doc = _doc;
    if (doc == null) return;
    final settings = ref.read(readerSettingsProvider);
    final painter = _paragraphMetrics(i, settings);
    final offset = charOffset.clamp(0, doc.blocks[i].length);
    final caretY = painter
        .getOffsetForCaret(TextPosition(offset: offset), Rect.zero)
        .dy;
    _scroll.jumpTo(index: i);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_stale(gen)) return;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_stale(gen)) return;
        ItemPosition? position;
        for (final item in _positions.itemPositions.value) {
          if (item.index == i) {
            position = item;
            break;
          }
        }
        if (position == null || !_scroll.isAttached) {
          _retryRestore(i, charOffset, gen, attempt);
          return;
        }
        final currentCaretY =
            position.itemLeadingEdge * _viewportHeight +
            settings.vPad / 2 +
            caretY;
        final scrollDelta = currentCaretY - _readingAnchor;
        if (scrollDelta.abs() < 0.5) {
          _finishRestore(gen);
          return;
        }
        _scrollOffset
            .animateScroll(
              offset: scrollDelta,
              duration: const Duration(milliseconds: 1),
            )
            .then((_) {
              if (_stale(gen)) return;
              WidgetsBinding.instance.addPostFrameCallback((_) {
                _finishRestore(gen);
              });
            });
      });
    });
  }

  void _retryRestore(int i, int charOffset, int gen, int attempt) {
    if (attempt >= _maxRestoreAttempts) {
      _finishRestore(gen);
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _restore(i, charOffset, gen, attempt + 1),
    );
  }

  TextPainter _paragraphMetrics(int index, ReaderSettings settings) {
    final scaler = MediaQuery.textScalerOf(context);
    final direction = Directionality.of(context);
    if (_metricsIndex == index &&
        _metricsSettings == settings &&
        _metricsTextScaler == scaler &&
        _metricsTextDirection == direction &&
        _metricsTextWidth == _textWidth) {
      return _metricsPainter!;
    }

    _metricsPainter?.dispose();
    final painter = TextPainter(
      text: TextSpan(
        text: _doc!.blocks[index],
        style: readerTextStyle(settings, settings.theme.palette),
      ),
      textAlign: settings.align == ReaderAlign.justified
          ? TextAlign.justify
          : TextAlign.left,
      textDirection: direction,
      textScaler: scaler,
    )..layout(maxWidth: _textWidth);

    _metricsIndex = index;
    _metricsSettings = settings;
    _metricsTextScaler = scaler;
    _metricsTextDirection = direction;
    _metricsTextWidth = _textWidth;
    return _metricsPainter = painter;
  }

  void _finishRestore(int gen) {
    if (_stale(gen) || !_restoring) return;
    setState(() {
      _restoring = false;
      _loadedOnce = true;
    });
  }

  void _onScroll() {
    final doc = _doc;
    if (_restoring || doc == null || _viewportHeight <= 0 || _textWidth <= 0) {
      return;
    }
    final visible = _positions.itemPositions.value.toList()
      ..sort((a, b) => a.index.compareTo(b.index));
    if (visible.isEmpty) return;
    final lastPosition = visible.last;
    final bottomInset = MediaQuery.viewPaddingOf(context).bottom;
    final endLimit = _viewportHeight - _readingAnchor - bottomInset + 2;
    final atDocumentEnd =
        lastPosition.index == doc.blocks.length - 1 &&
        lastPosition.itemTrailingEdge * _viewportHeight <= endLimit;
    final readingPosition = visible.where(
      (p) => p.itemTrailingEdge * _viewportHeight > _readingAnchor,
    );
    final position = readingPosition.isEmpty
        ? visible.last
        : readingPosition.first;
    final settings = ref.read(readerSettingsProvider);
    final painter = _paragraphMetrics(position.index, settings);
    final textY =
        (_readingAnchor -
                position.itemLeadingEdge * _viewportHeight -
                settings.vPad / 2)
            .clamp(0.0, painter.height)
            .toDouble();
    _index = atDocumentEnd ? lastPosition.index : position.index;
    final textX = Directionality.of(context) == TextDirection.rtl
        ? _textWidth
        : 0.0;
    _charOffset = atDocumentEnd
        ? doc.blocks[_index].length
        : painter
              .getPositionForOffset(Offset(textX, textY))
              .offset
              .clamp(0, doc.blocks[_index].length);
    _percent.value = atDocumentEnd ? 1 : doc.percentAt(_index, _charOffset);
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 500), _save);
  }

  Future<void> _save() async {
    final doc = _doc;
    if (doc == null || _restoring) return;
    try {
      await _repo.saveProgress(
        widget.bookId,
        _index,
        _charOffset,
        _percent.value,
      );
    } catch (_) {
      // Never let a failed progress write crash the reader (or dispose()).
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(readerSettingsProvider);
    ref.listen<ReaderSettings>(readerSettingsProvider, (prev, next) {
      if (prev == null || _doc == null || !prev.layoutDiffers(next)) return;
      final i = _index, offset = _charOffset;
      final gen = ++_restoreGen; // cancels any restore already in flight
      setState(() => _restoring = true);
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _restore(i, offset, gen),
      );
    });
    final pal = s.theme.palette;
    final theme = pal.chromeTheme();
    final bottomInset = MediaQuery.viewPaddingOf(context).bottom;

    final iconBrightness = pal.brightness == Brightness.dark
        ? Brightness.light
        : Brightness.dark;
    final overlay = SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: iconBrightness,
      statusBarBrightness: pal.brightness,
      // Android 15+ is edge-to-edge and ignores a solid nav bar color, so we
      // go transparent and pad content by the inset ourselves.
      systemNavigationBarColor: Colors.transparent,
      systemNavigationBarDividerColor: Colors.transparent,
      systemNavigationBarContrastEnforced: false,
      systemNavigationBarIconBrightness: iconBrightness,
    );

    return Theme(
      data: theme,
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: overlay,
        child: PopScope(
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) return;
            _debounce?.cancel();
            _save();
          },
          child: Scaffold(
            backgroundColor: pal.bg,
            body: Stack(
              children: [
                SafeArea(bottom: false, child: _body(s, pal)),
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  child: AnimatedSlide(
                    offset: Offset(0, _chrome ? 0 : -1),
                    duration: const Duration(milliseconds: 200),
                    child: Material(
                      color: pal.bg,
                      child: SafeArea(
                        bottom: false,
                        child: SizedBox(
                          height: 56,
                          child: Row(
                            children: [
                              BackButton(
                                color: pal.ink,
                                onPressed: () => Navigator.maybePop(context),
                              ),
                              Expanded(
                                child: Text(
                                  _title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontFamily: 'serif',
                                    fontSize: 18,
                                    color: pal.ink,
                                  ),
                                ),
                              ),
                              IconButton(
                                tooltip: 'Reading settings',
                                icon: Icon(Icons.text_fields, color: pal.ink),
                                onPressed: () => showModalBottomSheet<void>(
                                  context: context,
                                  backgroundColor: Colors.transparent,
                                  elevation: 0,
                                  isScrollControlled: true,
                                  clipBehavior: Clip.antiAlias,
                                  builder: (_) => const ReaderSettingsSheet(),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                // Progress sits ABOVE the system gesture / nav bar inset.
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: bottomInset,
                  child: ValueListenableBuilder<double>(
                    valueListenable: _percent,
                    builder: (_, v, __) => Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (_chrome)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 4),
                            child: Text(
                              '${(v * 100).toStringAsFixed(1)}%',
                              style: TextStyle(color: pal.muted, fontSize: 12),
                            ),
                          ),
                        LinearProgressIndicator(
                          value: v,
                          minHeight: 2,
                          color: pal.accent,
                          backgroundColor: Colors.transparent,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _body(ReaderSettings s, ReaderPalette pal) {
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Text(
            'Could not open this book.\n$_error',
            textAlign: TextAlign.center,
            style: TextStyle(color: pal.ink),
          ),
        ),
      );
    }
    final doc = _doc;
    if (doc == null) return const Center(child: CircularProgressIndicator());

    // Same style object the TextPainter uses (see readerTextStyle).
    final style = readerTextStyle(s, pal);
    final align = s.align == ReaderAlign.justified
        ? TextAlign.justify
        : TextAlign.left;

    // Only the very first load hides the page. Later relayouts keep the text
    // visible so the effect of a setting change can be seen immediately.
    final hide = _restoring && !_loadedOnce;

    final reader = LayoutBuilder(
      builder: (context, constraints) {
        _viewportHeight = constraints.maxHeight;
        _textWidth = constraints.maxWidth - s.hPad * 2;
        final bottomInset = MediaQuery.viewPaddingOf(context).bottom;
        return GestureDetector(
          behavior: HitTestBehavior.translucent,
          onTap: () => setState(() => _chrome = !_chrome),
          child: ScrollablePositionedList.builder(
            itemCount: doc.blocks.length,
            itemScrollController: _scroll,
            scrollOffsetController: _scrollOffset,
            itemPositionsListener: _positions,
            initialScrollIndex: _index,
            padding: EdgeInsets.fromLTRB(
              s.hPad,
              _readingAnchor,
              s.hPad,
              _readingAnchor + bottomInset,
            ),
            itemBuilder: (_, i) => Padding(
              padding: EdgeInsets.symmetric(vertical: s.vPad / 2),
              child: Text(doc.blocks[i], textAlign: align, style: style),
            ),
          ),
        );
      },
    );

    return Stack(
      fit: StackFit.expand,
      children: [
        IgnorePointer(
          ignoring: _restoring,
          child: Opacity(opacity: hide ? 0 : 1, child: reader),
        ),
        if (hide) Center(child: CircularProgressIndicator(color: pal.accent)),
      ],
    );
  }
}
