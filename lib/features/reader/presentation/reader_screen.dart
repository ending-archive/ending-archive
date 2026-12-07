import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';

import '../../catalog/data/catalog_repository.dart';
import '../../settings/domain/reader_settings.dart';
import '../../settings/presentation/reader_settings_sheet.dart';
import '../../settings/presentation/settings_controller.dart';
import 'reader_document.dart';

class ReaderScreen extends ConsumerStatefulWidget {
  const ReaderScreen({super.key, required this.bookId});
  final int bookId;

  @override
  ConsumerState<ReaderScreen> createState() => _ReaderScreenState();
}

class _ReaderScreenState extends ConsumerState<ReaderScreen> {
  final _scroll = ItemScrollController();
  final _positions = ItemPositionsListener.create();
  final _percent = ValueNotifier<double>(0);
  late final CatalogRepository _repo = ref.read(catalogRepositoryProvider);

  ReaderDocument? _doc;
  String _title = '';
  Object? _error;
  bool _chrome = true;
  bool _restoring = true;
  Timer? _debounce;
  int _index = 0;
  double _fraction = 0; // portion of the top block already scrolled past

  @override
  void initState() {
    super.initState();
    _positions.itemPositions.addListener(_onScroll);
    _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _positions.itemPositions.removeListener(_onScroll);
    _save();
    _percent.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final book = await _repo.byId(widget.bookId);
      if (book == null || book.localPath == null) {
        throw const FileSystemException('Book file missing');
      }
      final doc = await ReaderDocument.fromBytes(
          await File(book.localPath!).readAsBytes());
      if (doc.blocks.isEmpty) {
        throw const FormatException('This book is empty.');
      }
      final idx = book.blockIndex.clamp(0, doc.blocks.length - 1);
      final len = doc.blocks[idx].length;
      if (!mounted) return;
      setState(() {
        _doc = doc;
        _title = book.title;
        _index = idx;
        _fraction = len == 0 ? 0 : (book.charOffset / len).clamp(0.0, 1.0);
        _percent.value = book.percent;
      });
      WidgetsBinding.instance
          .addPostFrameCallback((_) => _restore(_index, _fraction));
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  /// Re-anchors the viewport to (block, fraction-of-block) regardless of current typography.
  void _restore(int i, double f) {
    if (!mounted || !_scroll.isAttached) return;
    _scroll.jumpTo(index: i);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.isAttached) return;
      if (f > 0) {
        for (final e in _positions.itemPositions.value) {
          if (e.index == i) {
            _scroll.jumpTo(
                index: i,
                alignment: -f * (e.itemTrailingEdge - e.itemLeadingEdge));
            break;
          }
        }
      }
      _restoring = false;
    });
  }

  void _onScroll() {
    final doc = _doc;
    if (_restoring || doc == null) return;
    final vis =
        _positions.itemPositions.value.where((p) => p.itemTrailingEdge > 0.001);
    if (vis.isEmpty) return;
    final first = vis.reduce((a, b) => a.index <= b.index ? a : b);
    final extent = first.itemTrailingEdge - first.itemLeadingEdge;
    _index = first.index;
    _fraction = first.itemLeadingEdge < 0 && extent > 0
        ? (-first.itemLeadingEdge / extent).clamp(0.0, 1.0)
        : 0;
    _percent.value =
        doc.percentAt(_index, (_fraction * doc.blocks[_index].length).round());
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 500), _save);
  }

  Future<void> _save() async {
    final doc = _doc;
    if (doc == null || _restoring) return;
    await _repo.saveProgress(widget.bookId, _index,
        (_fraction * doc.blocks[_index].length).round(), _percent.value);
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(readerSettingsProvider);
    ref.listen<ReaderSettings>(readerSettingsProvider, (prev, next) {
      if (prev == null || _doc == null || !prev.layoutDiffers(next)) return;
      final i = _index, f = _fraction;
      _restoring = true;
      WidgetsBinding.instance.addPostFrameCallback((_) => _restore(i, f));
    });
    final pal = s.theme.palette;
    final theme = pal.chromeTheme();

    return Theme(
      data: theme,
      child: PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) async {
          if (didPop) return;
          _debounce?.cancel();
          await _save();
          if (context.mounted) Navigator.of(context).pop();
        },
        child: Scaffold(
          backgroundColor: pal.bg,
          body: Stack(children: [
            SafeArea(
              bottom: false,
              child: _body(s, pal),
            ),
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
                      child: Row(children: [
                        BackButton(
                            color: pal.ink,
                            onPressed: () => Navigator.maybePop(context)),
                        Expanded(
                          child: Text(_title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                  fontFamily: 'serif',
                                  fontSize: 18,
                                  color: pal.ink)),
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
                      ]),
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: ValueListenableBuilder<double>(
                valueListenable: _percent,
                builder: (_, v, __) =>
                    Column(mainAxisSize: MainAxisSize.min, children: [
                  if (_chrome)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text('${(v * 100).toStringAsFixed(1)}%',
                          style: TextStyle(color: pal.muted, fontSize: 12)),
                    ),
                  LinearProgressIndicator(
                      value: v,
                      minHeight: 2,
                      color: pal.accent,
                      backgroundColor: Colors.transparent),
                ]),
              ),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _body(ReaderSettings s, ReaderPalette pal) {
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Text('Could not open this book.\n$_error',
              textAlign: TextAlign.center, style: TextStyle(color: pal.ink)),
        ),
      );
    }
    final doc = _doc;
    if (doc == null) return const Center(child: CircularProgressIndicator());

    final style = TextStyle(
      fontFamily: s.font.family,
      fontSize: s.fontSize,
      height: s.lineHeight,
      color: pal.ink,
    );
    final align =
        s.align == ReaderAlign.justified ? TextAlign.justify : TextAlign.left;

    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTap: () => setState(() => _chrome = !_chrome),
      child: ScrollablePositionedList.builder(
        itemCount: doc.blocks.length,
        itemScrollController: _scroll,
        itemPositionsListener: _positions,
        initialScrollIndex: _index,
        padding: EdgeInsets.fromLTRB(s.hPad, 72, s.hPad, 72),
        itemBuilder: (_, i) => Padding(
          padding: EdgeInsets.symmetric(vertical: s.vPad / 2),
          child: Text(doc.blocks[i], textAlign: align, style: style),
        ),
      ),
    );
  }
}
