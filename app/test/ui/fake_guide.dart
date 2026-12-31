import 'dart:async';

import 'package:flutter/services.dart';
import 'package:kevinmaps/data/routes_api.dart';
import 'package:kevinmaps/data/trip_guide.dart';

/// Remembers what the screen asked for. The test sends the updates.
class FakeTripGuide implements TripGuide {
  final sent = StreamController<TripUpdate>.broadcast();
  final newRoutes = <TripRoute>[];
  List<TripRoute> savedRoutes = const [];
  PlatformException? startProblem;
  bool isMuted = false;
  bool isStopped = false;

  @override
  Stream<TripUpdate> get updates => sent.stream;

  @override
  Future<void> start(TripRoute route) async {
    final problem = startProblem;
    if (problem != null) throw problem;
  }

  @override
  Future<void> replaceRoute(TripRoute route) async => newRoutes.add(route);

  @override
  Future<void> saveMap(List<TripRoute> routes) async => savedRoutes = routes;

  @override
  Future<void> setMuted(bool isMuted) async => this.isMuted = isMuted;

  @override
  Future<void> stop() async => isStopped = true;
}
