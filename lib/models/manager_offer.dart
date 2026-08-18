import 'package:cloud_firestore/cloud_firestore.dart';

/// Urgency level as stored in Firestore field "urgency".
enum OfferUrgency { normal, high, urgent, veryUrgent }

/// Status as stored in Firestore field "status".
enum OfferStatus { open, assigned, completed, cancelled }

class ManagerOffer {
  const ManagerOffer({
    required this.id,
    required this.createdByManagerId,
    required this.createdByManagerName,
    required this.condoId,
    required this.condoName,
    required this.title,
    required this.description,
    required this.department,
    required this.specialty,
    required this.requestedDate,
    required this.requestedTime,
    required this.estimatedDuration,
    required this.urgency,
    required this.budgetAmount,
    required this.budgetCurrency,
    required this.isNegotiable,
    required this.status,
    required this.proposalCount,
    required this.createdAt,
    this.managerPhotoBase64,
    this.condoAddress,
    this.condoImageBase64,
    this.assignedWorkerId,
    this.updatedAt,
    this.latitude,
    this.longitude,
    this.managerPhotoUrl,
    this.condoImageUrl,
    this.targetApp,
    this.createdByRole,
    this.apartmentId,
    this.apartmentName,
  });

  final String id;
  final String createdByManagerId;
  final String createdByManagerName;
  final String? managerPhotoBase64;
  final String? managerPhotoUrl;
  final String condoId;
  final String condoName;
  final String? condoAddress;
  final String? condoImageBase64;
  final String? condoImageUrl;
  final String title;
  final String description;
  final String department;
  final String specialty;
  final String requestedDate;
  final String requestedTime;
  final String estimatedDuration;
  final OfferUrgency urgency;
  final double budgetAmount;
  final String budgetCurrency;
  final bool isNegotiable;
  final OfferStatus status;
  final int proposalCount;
  final String? assignedWorkerId;
  final DateTime createdAt;
  final DateTime? updatedAt;
  final double? latitude;
  final double? longitude;
  final String? targetApp;
  final String? createdByRole;
  final String? apartmentId;
  final String? apartmentName;

  bool get isUrgent =>
      urgency == OfferUrgency.urgent || urgency == OfferUrgency.veryUrgent;

  factory ManagerOffer.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final data = doc.data()!;
    return ManagerOffer(
      id: doc.id,
      createdByManagerId: _parseString(data['createdByManagerId']),
      createdByManagerName:
          _parseString(data['createdByManagerName'], fallback: 'Gestionnaire'),
      managerPhotoBase64: _parseNullableString(data['managerPhotoBase64']),
      managerPhotoUrl: _parseNullableString(
        data['managerPhotoUrl'] ?? data['managerPhotoURL'],
      ),
      condoId: _parseString(data['condoId']),
      condoName: _parseString(data['condoName']),
      condoAddress: _parseNullableString(data['condoAddress']),
      condoImageBase64: _parseNullableString(data['condoImageBase64']),
      condoImageUrl: _extractImageUrl(data),
      title: _parseString(data['title']),
      description: _parseString(data['description']),
      department: _parseString(data['department']),
      specialty: _parseString(data['specialty']),
      requestedDate: _parseString(data['requestedDate']),
      requestedTime: _parseString(data['requestedTime']),
      estimatedDuration: _parseString(data['estimatedDuration']),
      urgency: _parseUrgency(data['urgency']),
      budgetAmount: (data['budgetAmount'] as num?)?.toDouble() ?? 0.0,
      budgetCurrency: _parseString(data['budgetCurrency'], fallback: 'DZD'),
      isNegotiable: data['isNegotiable'] == true,
      status: _parseStatus(data['status']),
      proposalCount: (data['proposalCount'] as num?)?.toInt() ?? 0,
      assignedWorkerId: _parseNullableString(data['assignedWorkerId']),
      createdAt: _toDateTime(data['createdAt']) ?? DateTime.now(),
      updatedAt: _toDateTime(data['updatedAt']),
      latitude:
          (data['condoLatitude'] as num?)?.toDouble() ??
          (data['latitude'] as num?)?.toDouble(),
      longitude:
          (data['condoLongitude'] as num?)?.toDouble() ??
          (data['longitude'] as num?)?.toDouble(),
      targetApp: _parseNullableString(data['targetApp']),
      createdByRole: _parseNullableString(data['createdByRole']),
      apartmentId: _parseNullableString(data['apartmentId']),
      apartmentName: _parseNullableString(data['apartmentName']),
    );
  }

  static String? _extractImageUrl(Map<String, dynamic> data) {
    const candidateKeys = <String>[
      'condoImageUrl',
      'imageUrl',
      'photoUrl',
      'photoURL',
      'image',
      'photo',
      'pictureUrl',
      'picture',
    ];
    for (final key in candidateKeys) {
      final value = (data[key] as String?)?.trim();
      if (value != null && value.isNotEmpty) {
        return value;
      }
    }

    final photos = data['photos'];
    if (photos is Iterable) {
      for (final item in photos) {
        if (item is Map) {
          final url = item['URL'] ?? item['url'] ?? item['imageUrl'] ?? item['photoUrl'];
          if (url is String && url.trim().isNotEmpty) {
            return url.trim();
          }
        } else if (item is String && item.trim().isNotEmpty) {
          return item.trim();
        }
      }
    }

    final attachments = data['attachments'];
    if (attachments is Iterable) {
      for (final item in attachments) {
        if (item is Map) {
          final url = item['URL'] ?? item['url'] ?? item['imageUrl'];
          if (url is String && url.trim().isNotEmpty) {
            return url.trim();
          }
        } else if (item is String && item.trim().isNotEmpty) {
          return item.trim();
        }
      }
    }

    return null;
  }

  static String _parseString(dynamic raw, {String fallback = ''}) {
    if (raw == null) return fallback;
    if (raw is String) return raw;
    if (raw is Timestamp) {
      final dt = raw.toDate();
      return '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}/${dt.year}';
    }
    if (raw is DateTime) {
      return '${raw.day.toString().padLeft(2, '0')}/${raw.month.toString().padLeft(2, '0')}/${raw.year}';
    }
    final str = raw.toString();
    return str.isNotEmpty ? str : fallback;
  }

  static String? _parseNullableString(dynamic raw) {
    if (raw == null) return null;
    if (raw is String) return raw;
    if (raw is Timestamp) {
      final dt = raw.toDate();
      return '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}/${dt.year}';
    }
    if (raw is DateTime) {
      return '${raw.day.toString().padLeft(2, '0')}/${raw.month.toString().padLeft(2, '0')}/${raw.year}';
    }
    return raw.toString();
  }

  static OfferUrgency _parseUrgency(dynamic raw) {
    switch (raw?.toString()) {
      case 'high':
        return OfferUrgency.high;
      case 'urgent':
        return OfferUrgency.urgent;
      case 'very_urgent':
        return OfferUrgency.veryUrgent;
      default:
        return OfferUrgency.normal;
    }
  }

  static OfferStatus _parseStatus(dynamic raw) {
    switch (raw?.toString()) {
      case 'assigned':
        return OfferStatus.assigned;
      case 'completed':
        return OfferStatus.completed;
      case 'cancelled':
        return OfferStatus.cancelled;
      default:
        return OfferStatus.open;
    }
  }

  static DateTime? _toDateTime(dynamic value) {
    if (value is Timestamp) return value.toDate();
    if (value is DateTime) return value;
    return null;
  }
}
