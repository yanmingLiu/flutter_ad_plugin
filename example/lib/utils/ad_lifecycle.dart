import 'dart:async';

import 'package:flutter_fgbg/flutter_fgbg.dart';

class AdLifecycle {
  AdLifecycle({required this.onForeground});

  final void Function() onForeground;
  StreamSubscription<FGBGType>? _sub;

  void start() {
    _sub ??= FGBGEvents.instance.stream.listen((state) {
      if (state == FGBGType.foreground) {
        onForeground();
      }
    });
  }

  void dispose() {
    _sub?.cancel();
    _sub = null;
  }
}
