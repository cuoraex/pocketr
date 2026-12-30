part of 'main.dart';

// ===================== CATATAN (STICKY NOTES) =====================
class _StickyNote {
  _StickyNote({
    required this.id,
    this.title = '',
    this.text = '',
    this.colorIndex = 0,
  });

  final String id;
  String title;
  String text;
  int colorIndex;

  Map<String, Object> toJson() => {
    'id': id,
    'title': title,
    'text': text,
    'color': colorIndex,
  };

  static _StickyNote? fromJson(Object? json) {
    if (json is! Map) return null;
    final id = json['id'];
    if (id is! String || id.isEmpty) return null;
    final title = json['title'];
    final text = json['text'];
    final color = json['color'];
    return _StickyNote(
      id: id,
      title: title is String ? title : '',
      text: text is String ? text : '',
      colorIndex: color is int ? color : 0,
    );
  }
}

class _NotesDialog extends StatefulWidget {
  const _NotesDialog({this.onClose, this.fullPage = false});

  final VoidCallback? onClose;
  final bool fullPage;

  @override
  State<_NotesDialog> createState() => _NotesDialogState();
}

class _NotesDialogState extends State<_NotesDialog> {
  static const _storageKey = _notesStorageKey;
  static const _noteColors = <Color>[
    Color(0xfffff1a6), // kuning
    Color(0xffc9ecd1), // hijau
    Color(0xffc8e2ff), // biru
    Color(0xffffd1dc), // pink
    Color(0xffe1d4ff), // ungu
  ];

  static SharedPreferences? _cachedPrefs;
  static String? _cachedRawJson;
  static List<_StickyNote>? _cachedNotes;

  final _notes = <_StickyNote>[];
  final _controllers = <String, TextEditingController>{};
  Timer? _saveTimer;
  bool _loaded = false;
  String? _focusId;

  Future<SharedPreferences> _preferences() async =>
      _cachedPrefs ??= await SharedPreferences.getInstance();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _saveTimer?.cancel();
    if (_loaded) unawaited(_saveNow());
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final prefs = await _preferences();
      final raw = prefs.getString(_storageKey);
      if (raw != null && raw.isNotEmpty) {
        if (raw == _cachedRawJson && _cachedNotes != null) {
          for (final note in _cachedNotes!) {
            _notes.add(
              _StickyNote(
                id: note.id,
                title: note.title,
                text: note.text,
                colorIndex: note.colorIndex,
              ),
            );
          }
        } else {
          final decoded = jsonDecode(raw);
          if (decoded is List) {
            final parsed = <_StickyNote>[];
            for (final item in decoded) {
              final note = _StickyNote.fromJson(item);
              if (note != null) {
                parsed.add(note);
                _notes.add(
                  _StickyNote(
                    id: note.id,
                    title: note.title,
                    text: note.text,
                    colorIndex: note.colorIndex,
                  ),
                );
              }
            }
            _cachedRawJson = raw;
            _cachedNotes = parsed;
          }
        }
      } else {
        _cachedRawJson = raw;
        _cachedNotes = const [];
      }
    } catch (_) {}
    if (!mounted) return;
    setState(() => _loaded = true);
  }

  // Catatan kosong tidak ikut disimpan
  Future<void> _saveNow() async {
    try {
      final prefs = await _preferences();
      final nonEmpty = [
        for (final note in _notes)
          if (note.text.trim().isNotEmpty || note.title.trim().isNotEmpty) note,
      ];
      final encoded = jsonEncode([
        for (final note in nonEmpty) note.toJson(),
      ]);
      if (encoded == _cachedRawJson) return;
      await prefs.setString(_storageKey, encoded);
      _cachedRawJson = encoded;
      _cachedNotes = [
        for (final note in nonEmpty)
          _StickyNote(
            id: note.id,
            title: note.title,
            text: note.text,
            colorIndex: note.colorIndex,
          ),
      ];
    } catch (_) {}
  }

  void _scheduleSave() {
    _saveTimer?.cancel();
    _saveTimer = Timer(
      const Duration(milliseconds: 400),
      () => unawaited(_saveNow()),
    );
  }

  TextEditingController _controllerFor(_StickyNote note) => _controllers
      .putIfAbsent(note.id, () => TextEditingController(text: note.text));

  void _addNote() {
    final note = _StickyNote(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      colorIndex: _notes.length % _noteColors.length,
    );
    setState(() {
      _notes.insert(0, note);
      _focusId = note.id;
    });
    _scheduleSave();
  }

  Future<void> _deleteNote(_StickyNote note) async {
    final confirmed = await showGeneralDialog<bool>(
      context: context,
      barrierDismissible: true,
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
      barrierColor: const Color(0x180f202c),
      transitionDuration: const Duration(milliseconds: 300),
      pageBuilder: (dialogContext, animation, secondaryAnimation) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: _FrostedSurface(
            borderRadius: BorderRadius.circular(26),
            tintColor: _popupTintColor,
            tintOpacity: _popupTintOpacity,
            padding: const EdgeInsets.all(24),
            blurSigma: 18,
            prominentShadow: true,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const AppText(
                  'Hapus catatan?',
                  style: TextStyle(
                    color: _ink,
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 12),
                const AppText(
                  'Catatan ini akan dihapus permanen.',
                  style: TextStyle(color: _ink, fontSize: 14, height: 1.45),
                ),
                const SizedBox(height: 22),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    _ImportDialogPill(
                      label: 'Batal',
                      labelOffset: -1,
                      onPressed: () => Navigator.pop(dialogContext, false),
                    ),
                    const SizedBox(width: 4),
                    _ImportDialogPill(
                      label: 'Hapus',
                      danger: true,
                      labelOffset: -1,
                      onPressed: () => Navigator.pop(dialogContext, true),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
      transitionBuilder: (context, animation, secondaryAnimation, child) =>
          _normalDialogTransition(animation, child),
    );
    if (confirmed != true || !mounted) return;
    final controller = _controllers.remove(note.id);
    setState(() => _notes.remove(note));
    WidgetsBinding.instance.addPostFrameCallback((_) => controller?.dispose());
    _scheduleSave();
  }

  // Animasi muncul bergulir (roll). Hanya di mobile (halaman penuh).
  Widget _bounceIn(_StickyNote note, Widget child) {
    return TweenAnimationBuilder<double>(
      key: ValueKey('bounce_${note.id}'),
      tween: Tween<double>(begin: 0, end: 1),
      duration: const Duration(milliseconds: 400),
      curve: Curves.easeOutCubic,
      builder: (context, value, child) => Opacity(
        opacity: value.clamp(0.0, 1.0),
        child: Transform.translate(
          offset: Offset(-160 * (1 - value), 0),
          child: child,
        ),
      ),
      child: child,
    );
  }

  Widget _noteCardV2(_StickyNote note, double width) {
    final color = _noteColors[note.colorIndex % _noteColors.length];
    final titleController = _controllers.putIfAbsent(
      '${note.id}_title',
      () => TextEditingController(text: note.title),
    );
    InputDecoration fieldDecoration(
      String hint,
      double size,
      FontWeight weight,
    ) => InputDecoration(
      hintText: localizeAppText(hint),
      hintStyle: TextStyle(color: _muted, fontSize: size, fontWeight: weight),
      filled: false,
      isCollapsed: true,
      constraints: const BoxConstraints(),
      border: InputBorder.none,
      enabledBorder: InputBorder.none,
      focusedBorder: InputBorder.none,
      errorBorder: InputBorder.none,
      focusedErrorBorder: InputBorder.none,
      contentPadding: EdgeInsets.zero,
    );
    return SizedBox(
      key: ValueKey(note.id),
      width: width,
      height: widget.fullPage ? 380 : 230,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(14),
          boxShadow: [
            BoxShadow(
              color: _ink.withValues(alpha: .14),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 10, 8),
          child: Column(
            children: [
              TextField(
                controller: titleController,
                autofocus: !widget.fullPage && note.id == _focusId,
                maxLines: 1,
                textAlignVertical: TextAlignVertical.center,
                textInputAction: TextInputAction.next,
                onSubmitted: (_) => FocusScope.of(context).nextFocus(),
                style: const TextStyle(
                  color: _ink,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  height: 1.2,
                ),
                decoration: fieldDecoration('Judul', 16, FontWeight.w700),
                onChanged: (value) {
                  note.title = value;
                  _scheduleSave();
                },
              ),
              const SizedBox(height: 8),
              Container(height: 1, color: _ink.withValues(alpha: .12)),
              const SizedBox(height: 8),
              Expanded(
                child: TextField(
                  controller: _controllerFor(note),
                  maxLines: null,
                  expands: true,
                  textAlignVertical: TextAlignVertical.top,
                  style: const TextStyle(
                    color: _ink,
                    fontSize: 15,
                    height: 1.4,
                  ),
                  decoration: fieldDecoration(
                    'Tulis catatan...',
                    15,
                    FontWeight.w400,
                  ),
                  onChanged: (value) {
                    note.text = value;
                    _scheduleSave();
                  },
                ),
              ),
              Row(
                children: [
                  for (var i = 0; i < _noteColors.length; i++)
                    GestureDetector(
                      onTap: () {
                        setState(() => note.colorIndex = i);
                        _scheduleSave();
                      },
                      child: Container(
                        margin: const EdgeInsets.only(right: 6),
                        width: 16,
                        height: 16,
                        decoration: BoxDecoration(
                          color: _noteColors[i],
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: i == note.colorIndex
                                ? _ink.withValues(alpha: .6)
                                : Colors.black.withValues(alpha: .18),
                            width: i == note.colorIndex ? 1.6 : 1,
                          ),
                        ),
                      ),
                    ),
                  const Spacer(),
                  _RowIconActionButton(
                    icon: Icons.delete_outline_rounded,
                    tooltip: 'Hapus',
                    danger: true,
                    size: 28,
                    iconSize: 16,
                    onPressed: () => _deleteNote(note),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final Widget grid = !_loaded
        ? const SizedBox(height: 120)
        : _notes.isEmpty
        ? const Padding(
            padding: EdgeInsets.symmetric(vertical: 40),
            child: Center(
              child: AppText(
                'Belum ada catatan. Tekan "Catatan baru" untuk mulai.',
                style: TextStyle(color: _muted, fontSize: 13),
              ),
            ),
          )
        : LayoutBuilder(
            builder: (context, constraints) {
              const gap = 12.0;
              final columns = constraints.maxWidth >= 560
                  ? 3
                  : constraints.maxWidth >= 360
                  ? 2
                  : 1;
              final width =
                  (constraints.maxWidth - gap * (columns - 1)) / columns;
              return Wrap(
                spacing: gap,
                runSpacing: gap,
                children: [
                  for (final note in _notes)
                    _bounceIn(note, _noteCardV2(note, width)),
                ],
              );
            },
          );

    final addButton = _ImportDialogPill(
      icon: Icons.add,
      label: 'Catatan baru',
      labelOffset: 0,
      blue: true,
      onPressed: _addNote,
    );

    // ===== MOBILE: isi halaman penuh =====
    if (widget.fullPage) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Align(alignment: Alignment.centerRight, child: addButton),
          const SizedBox(height: 12),
          grid,
        ],
      );
    }

    // ===== DESKTOP: dialog =====
    final height = MediaQuery.sizeOf(context).height;
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 760,
          maxHeight: (height - 48).clamp(320.0, 900.0).toDouble(),
        ),
        child: _FrostedSurface(
          borderRadius: BorderRadius.circular(28),
          tintColor: _popupTintColor,
          tintOpacity: _popupTintOpacity,
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 18),
          blurSigma: 12,
          prominentShadow: true,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: AppText(
                      'Catatan',
                      style: TextStyle(
                        color: _ink,
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  addButton,
                  const SizedBox(width: 8),
                  _PopIconButton(
                    tooltip: localizeAppText('Tutup'),
                    onPressed: widget.onClose,
                    style: IconButton.styleFrom(
                      foregroundColor: _muted,
                      backgroundColor: Colors.white.withValues(alpha: .5),
                      minimumSize: const Size(32, 32),
                      padding: EdgeInsets.zero,
                    ),
                    icon: const Icon(Icons.close, size: 17),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Flexible(child: _smoothScroll(child: grid)),
            ],
          ),
        ),
      ),
    );
  }
}
