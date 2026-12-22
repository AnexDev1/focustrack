import 'package:flutter/foundation.dart';

/// Whether slow work gets an isolate of its own.
///
/// Not in debug builds: an IDE may start the app with every new isolate
/// paused and then only resume the main one, so the work would never finish
/// and pages would stay empty.
const useIsolates = !kDebugMode;

/// `compute`, or a plain call in debug builds.
Future<R> inBackground<M, R>(R Function(M) work, M message) async =>
    useIsolates ? await compute(work, message) : work(message);
