import 'package:flutter/services.dart' show LogicalKeyboardKey, KeyDownEvent;

import 'dart:async';

import 'package:flutter/cupertino.dart' as ios;
import 'package:go_router/go_router.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

class SearchField extends StatefulWidget {
  const SearchField({
    super.key,
    this.placeholder = 'Search shows and movies',
    this.initialQuery = '',
    this.onQueryChanged,
    this.onSubmitted,
  });

  final String placeholder;
  final String initialQuery;
  final ValueChanged<String>? onQueryChanged;
  final ValueChanged<String>? onSubmitted;

  @override
  State<SearchField> createState() => _SearchFieldState();
}

class _SearchFieldState extends State<SearchField> {
  late final _textController = TextEditingController(text: widget.initialQuery);

  Timer? _debounce;
  late TextEditingValue _lastValue;
  final _submitFocus = FocusNode(skipTraversal: true, canRequestFocus: false);
  @override
  void initState() {
    super.initState();
    _lastValue = _textController.value;
    _textController.addListener(_changed);
  }

  void _changed() {
    final previous = _lastValue;
    final current = _lastValue = _textController.value;
    if (previous.text == current.text &&
        previous.composing == current.composing) {
      return;
    }
    _debounce?.cancel();
    final query = current.text.trim();
    if (widget.onQueryChanged == null ||
        !current.composing.isCollapsed ||
        query == widget.initialQuery) {
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 350), () {
      if (mounted) widget.onQueryChanged?.call(query);
    });
  }

  @override
  void didUpdateWidget(covariant SearchField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialQuery != widget.initialQuery &&
        _textController.text.trim() != widget.initialQuery) {
      _textController.text = widget.initialQuery;
      _debounce?.cancel();
    }
  }

  void _openResults() {
    _debounce?.cancel();
    final q = _textController.text.trim();
    FocusManager.instance.primaryFocus?.unfocus();
    final submit = widget.onSubmitted ?? widget.onQueryChanged;
    if (submit != null) {
      submit(q);
      return;
    }
    if (q.isEmpty) return;
    context.go(Uri(path: '/search', queryParameters: {'q': q}).toString());
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Focus(
      focusNode: _submitFocus,
      onKeyEvent: (node, event) {
        if (event is KeyDownEvent &&
            (event.logicalKey == LogicalKeyboardKey.enter ||
                event.logicalKey == LogicalKeyboardKey.numpadEnter) &&
            _textController.value.composing.isCollapsed) {
          _openResults();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: ios.CupertinoSearchTextField(
        controller: _textController,
        placeholder: widget.placeholder,
        backgroundColor: scheme.muted,
        itemColor: scheme.mutedForeground,
        style: TextStyle(color: scheme.foreground),
        placeholderStyle: TextStyle(color: scheme.mutedForeground),
        onSubmitted: (_) => _openResults(),
      ),
    );
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _submitFocus.dispose();
    _textController.removeListener(_changed);
    _textController.dispose();
    super.dispose();
  }
}
