import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

import 'google_places_service.dart';

class LocationTrackingService {
  LocationTrackingService._();
  static final LocationTrackingService instance = LocationTrackingService._();

  StreamSubscription<Position>? _positionSubscription;
  StreamSubscription<User?>? _authSubscription;
  Position? _lastUpdatedPosition;
  DateTime? _lastUpdateTime;
  bool _isTracking = false;
  bool _isUpdating = false;

  /// Starts listening to auth state changes and tracking worker location automatically.
  void initialize() {
    _authSubscription?.cancel();
    _authSubscription = FirebaseAuth.instance.authStateChanges().listen((user) {
      if (user != null) {
        startTracking();
      } else {
        stopTracking();
      }
    });

    if (FirebaseAuth.instance.currentUser != null) {
      startTracking();
    }
  }

  /// Starts tracking the worker's position and auto-updating address when moving.
  Future<void> startTracking() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    if (_isTracking) return;
    _isTracking = true;

    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        debugPrint('LocationTrackingService: Location services disabled.');
        return;
      }

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }

      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        debugPrint('LocationTrackingService: Location permission denied.');
        return;
      }

      // Initial quick update on startup
      final initialPosition = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
        ),
      ).catchError((_) => Position(
            longitude: 0,
            latitude: 0,
            timestamp: DateTime.now(),
            accuracy: 0,
            altitude: 0,
            altitudeAccuracy: 0,
            heading: 0,
            headingAccuracy: 0,
            speed: 0,
            speedAccuracy: 0,
          ));

      if (initialPosition.latitude != 0 || initialPosition.longitude != 0) {
        await _processPositionUpdate(initialPosition);
      }

      // Stream updates when position changes by more than 150 meters
      const locationSettings = LocationSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 150,
      );

      _positionSubscription?.cancel();
      _positionSubscription = Geolocator.getPositionStream(
        locationSettings: locationSettings,
      ).listen(
        _processPositionUpdate,
        onError: (error) {
          debugPrint('LocationTrackingService stream error: $error');
        },
      );
    } catch (e) {
      debugPrint('LocationTrackingService initialization failed: $e');
    }
  }

  /// Stops tracking position stream.
  void stopTracking() {
    _positionSubscription?.cancel();
    _positionSubscription = null;
    _isTracking = false;
    _lastUpdatedPosition = null;
    _lastUpdateTime = null;
  }

  /// Processes position change, performs reverse geocoding, and updates Firestore.
  Future<void> _processPositionUpdate(Position position) async {
    if (_isUpdating) return;

    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    // Check if worker moved significantly (> 150m) or if more than 30 mins passed
    if (_lastUpdatedPosition != null && _lastUpdateTime != null) {
      final distanceMeters = Geolocator.distanceBetween(
        _lastUpdatedPosition!.latitude,
        _lastUpdatedPosition!.longitude,
        position.latitude,
        position.longitude,
      );
      final elapsed = DateTime.now().difference(_lastUpdateTime!);
      if (distanceMeters < 150 && elapsed.inMinutes < 30) {
        return;
      }
    }

    _isUpdating = true;

    try {
      String? newAddress;
      String? city;
      String? region;

      try {
        final details = await GooglePlacesService.reverseGeocode(
          latitude: position.latitude,
          longitude: position.longitude,
        );
        newAddress = details.formattedAddress;
        city = _extractAddressPart(newAddress, offsetFromEnd: 3);
        region = _extractAddressPart(newAddress, offsetFromEnd: 2);
      } catch (e) {
        debugPrint('LocationTrackingService: Reverse geocoding fallback error: $e');
      }

      final profileData = <String, dynamic>{
        'addressLatitude': position.latitude,
        'addressLongitude': position.longitude,
        'latitude': position.latitude,
        'longitude': position.longitude,
        'jobAddressLatitude': position.latitude,
        'jobAddressLongitude': position.longitude,
        'lastLocationUpdatedAt': FieldValue.serverTimestamp(),
      };

      if (newAddress != null && newAddress.trim().isNotEmpty) {
        profileData['address'] = newAddress;
        profileData['jobAddress'] = newAddress;
      }

      final firestore = FirebaseFirestore.instance;

      // Update worker profile
      await firestore
          .collection('profiles')
          .doc(user.uid)
          .set(profileData, SetOptions(merge: true));

      // Also update any active worker_offers published by this worker
      if (newAddress != null && newAddress.trim().isNotEmpty) {
        final offerUpdate = <String, dynamic>{
          'workerAddress': newAddress,
          'workerAddressLatitude': position.latitude,
          'workerAddressLongitude': position.longitude,
          'updatedAt': FieldValue.serverTimestamp(),
        };
        if (city != null) offerUpdate['targetCity'] = city;
        if (region != null) offerUpdate['targetRegion'] = region;

        final workerOffers = await firestore
            .collection('worker_offers')
            .where('workerId', isEqualTo: user.uid)
            .get();

        final batch = firestore.batch();
        for (final doc in workerOffers.docs) {
          batch.set(doc.reference, offerUpdate, SetOptions(merge: true));
        }

        final legacyOffers = await firestore
            .collection('workers offers')
            .where('workerId', isEqualTo: user.uid)
            .get();

        for (final doc in legacyOffers.docs) {
          batch.set(doc.reference, offerUpdate, SetOptions(merge: true));
        }

        await batch.commit();
      }

      _lastUpdatedPosition = position;
      _lastUpdateTime = DateTime.now();
      debugPrint(
        'LocationTrackingService: Worker position & address auto-updated successfully (${position.latitude}, ${position.longitude}) -> $newAddress',
      );
    } catch (e) {
      debugPrint('LocationTrackingService: Failed to update position in Firestore: $e');
    } finally {
      _isUpdating = false;
    }
  }

  static String? _extractAddressPart(
    String address, {
    required int offsetFromEnd,
  }) {
    final parts = address
        .split(',')
        .map((part) => part.trim())
        .where((part) => part.isNotEmpty)
        .toList();
    if (parts.length < offsetFromEnd) return null;
    return parts[parts.length - offsetFromEnd];
  }
}
