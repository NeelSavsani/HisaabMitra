import 'dart:async';

import 'package:flutter/material.dart';

class AppToast {
  AppToast._();

  static OverlayEntry? _entry;
  static Timer? _timer;

  static void show(BuildContext context, String message) {
    _timer?.cancel();
    final previousEntry = _entry;
    if (previousEntry?.mounted == true) previousEntry!.remove();
    _entry = null;

    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final safeBottom = MediaQuery.viewPaddingOf(context).bottom;
    final lowerInset = bottomInset > safeBottom ? bottomInset : safeBottom;
    final entry = OverlayEntry(
      builder: (_) => Positioned(
        left: 16,
        right: 16,
        bottom: lowerInset + 68,
        child: IgnorePointer(
          child: Material(
            color: const Color(0xFF323232),
            borderRadius: BorderRadius.circular(4),
            elevation: 6,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              child: Text(
                message,
                style: const TextStyle(color: Colors.white, fontSize: 14),
              ),
            ),
          ),
        ),
      ),
    );
    _entry = entry;
    Overlay.of(context, rootOverlay: true).insert(entry);

    _timer = Timer(const Duration(seconds: 2), () {
      if (entry.mounted) entry.remove();
      if (identical(_entry, entry)) _entry = null;
      _timer = null;
    });
  }
}
