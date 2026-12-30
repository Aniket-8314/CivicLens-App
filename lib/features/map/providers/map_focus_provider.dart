import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../issues/models/issue_models.dart';

/// Request to switch to the inbuilt Map tab and smoothly focus an issue pin.
class MapFocusRequest {
  final IssueModel issue;
  final int nonce;

  const MapFocusRequest({required this.issue, required this.nonce});
}

class MapFocusNotifier extends StateNotifier<MapFocusRequest?> {
  MapFocusNotifier() : super(null);
  int _counter = 0;

  void focusIssue(IssueModel issue) {
    _counter++;
    state = MapFocusRequest(issue: issue, nonce: _counter);
  }

  void clear() {
    state = null;
  }
}

final mapFocusProvider =
    StateNotifierProvider<MapFocusNotifier, MapFocusRequest?>((ref) {
  return MapFocusNotifier();
});
