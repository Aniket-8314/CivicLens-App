import 'dart:async';

import 'package:flutter/material.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../../../../core/utils/place_search.dart';

/// Reusable debounced place search bar (powered by free OpenStreetMap Nominatim).
/// Used on both the Community Map and Report Issue pin picker screens.
class PlaceSearchBar extends StatefulWidget {
  final String hintText;
  final ValueChanged<PlaceSuggestion> onPlaceSelected;

  const PlaceSearchBar({
    super.key,
    this.hintText = 'Search place, street, or landmark...',
    required this.onPlaceSelected,
  });

  @override
  State<PlaceSearchBar> createState() => _PlaceSearchBarState();
}

class _PlaceSearchBarState extends State<PlaceSearchBar> {
  final _ctrl = TextEditingController();
  final _speech = SpeechToText();
  Timer? _debounce;
  List<PlaceSuggestion> _results = const [];
  bool _searching = false;
  bool _listening = false;
  bool _noResults = false;

  @override
  void dispose() {
    _speech.stop();
    _debounce?.cancel();
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _toggleVoice() async {
    if (_listening) {
      await _speech.stop();
      setState(() => _listening = false);
      return;
    }
    final ready = await _speech.initialize();
    if (!ready || !mounted) return;
    setState(() => _listening = true);
    await _speech.listen(
      onResult: (res) {
        if (!mounted) return;
        _ctrl.text = res.recognizedWords;
        _onChanged(res.recognizedWords);
        if (res.finalResult) setState(() => _listening = false);
      },
    );
  }

  void _onChanged(String value) {
    _debounce?.cancel();
    final trimmed = value.trim();
    if (trimmed.length < 3) {
      setState(() {
        _results = const [];
        _searching = false;
        _noResults = false;
      });
      return;
    }

    _debounce = Timer(const Duration(milliseconds: 500), () async {
      if (!mounted) return;
      setState(() {
        _searching = true;
        _noResults = false;
      });
      final items = await PlaceSearchService.search(trimmed);
      if (!mounted) return;
      setState(() {
        _results = items;
        _searching = false;
        _noResults = items.isEmpty;
      });
    });
  }

  void _select(PlaceSuggestion place) {
    FocusScope.of(context).unfocus();
    setState(() {
      _ctrl.text = place.shortName;
      _results = const [];
      _noResults = false;
    });
    widget.onPlaceSelected(place);
  }

  void _clear() {
    _debounce?.cancel();
    _ctrl.clear();
    setState(() {
      _results = const [];
      _searching = false;
      _noResults = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Material(
          elevation: 2,
          borderRadius: BorderRadius.circular(14),
          color: Theme.of(context).cardColor,
          child: TextField(
            controller: _ctrl,
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              hintText: widget.hintText,
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: _searching
                  ? const Padding(
                      padding: EdgeInsets.all(12),
                      child: SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    )
                  : Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          icon: Icon(
                            _listening ? Icons.mic_rounded : Icons.mic_none_rounded,
                            color: _listening ? Colors.redAccent : null,
                          ),
                          tooltip: 'Speak place name',
                          onPressed: _toggleVoice,
                        ),
                        if (_ctrl.text.isNotEmpty)
                          IconButton(
                            icon: const Icon(Icons.clear_rounded),
                            onPressed: _clear,
                          ),
                      ],
                    ),
            ),
            onChanged: _onChanged,
          ),
        ),
        if (_results.isNotEmpty)
          Container(
            margin: const EdgeInsets.only(top: 6),
            constraints: const BoxConstraints(maxHeight: 220),
            decoration: BoxDecoration(
              color: Theme.of(context).cardColor,
              borderRadius: BorderRadius.circular(14),
              boxShadow: const [BoxShadow(blurRadius: 10, color: Colors.black12)],
            ),
            child: ListView.separated(
              shrinkWrap: true,
              padding: const EdgeInsets.symmetric(vertical: 4),
              itemCount: _results.length,
              separatorBuilder: (_, __) => const Divider(height: 1),
              itemBuilder: (_, i) {
                final item = _results[i];
                return ListTile(
                  dense: true,
                  leading: const Icon(Icons.location_on_outlined, size: 20),
                  title: Text(
                    item.shortName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(
                    item.displayName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  onTap: () => _select(item),
                );
              },
            ),
          )
        else if (_noResults)
          Container(
            width: double.infinity,
            margin: const EdgeInsets.only(top: 6),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: Theme.of(context).cardColor,
              borderRadius: BorderRadius.circular(12),
              boxShadow: const [BoxShadow(blurRadius: 8, color: Colors.black12)],
            ),
            child: Text(
              'No places found. Try a broader area or landmark name.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
      ],
    );
  }
}
